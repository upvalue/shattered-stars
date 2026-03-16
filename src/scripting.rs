use std::path::Path;
use std::sync::atomic::{AtomicBool, Ordering};
use std::sync::mpsc;
use std::sync::Arc;
use std::thread;

use mlua::prelude::*;
use serde_json::Value;
use tracing::{debug, error, info, warn};

/// The Lua engine — owns the VM, loads scripts, evals code.
/// Usable directly in tests or wrapped in a thread for the server.
pub struct LuaEngine {
    lua: Lua,
}

impl LuaEngine {
    /// Create a new engine and load scripts from the given directory.
    /// `shutdown` and `socket_path` are optional (pass None in tests).
    pub fn new(
        scripts_dir: &str,
        shutdown: Option<(Arc<AtomicBool>, String)>,
    ) -> Result<Self, String> {
        let lua = Lua::new();

        // log table
        let log_table = lua.create_table().map_err(|e| e.to_string())?;
        log_table.set(
            "info",
            lua.create_function(|_, msg: String| {
                info!(target: "lua", "{}", msg);
                Ok(())
            }).map_err(|e| e.to_string())?,
        ).map_err(|e| e.to_string())?;
        log_table.set(
            "debug",
            lua.create_function(|_, msg: String| {
                debug!(target: "lua", "{}", msg);
                Ok(())
            }).map_err(|e| e.to_string())?,
        ).map_err(|e| e.to_string())?;
        log_table.set(
            "warn",
            lua.create_function(|_, msg: String| {
                warn!(target: "lua", "{}", msg);
                Ok(())
            }).map_err(|e| e.to_string())?,
        ).map_err(|e| e.to_string())?;
        lua.globals().set("log", log_table).map_err(|e| e.to_string())?;

        // shutdown() — real implementation or no-op for tests
        if let Some((flag, sock)) = shutdown {
            let shutdown_fn = lua.create_function(move |_, ()| {
                info!("shutdown requested from Lua");
                flag.store(true, Ordering::SeqCst);
                let _ = std::os::unix::net::UnixStream::connect(&sock);
                Ok(())
            }).map_err(|e| e.to_string())?;
            lua.globals().set("shutdown", shutdown_fn).map_err(|e| e.to_string())?;
        } else {
            let shutdown_fn = lua.create_function(|_, ()| {
                Ok(())
            }).map_err(|e| e.to_string())?;
            lua.globals().set("shutdown", shutdown_fn).map_err(|e| e.to_string())?;
        }

        // Load all *.lua scripts from scripts_dir.
        let dir = Path::new(scripts_dir);
        if dir.is_dir() {
            let mut entries: Vec<_> = std::fs::read_dir(dir)
                .map_err(|e| e.to_string())?
                .filter_map(|e| e.ok())
                .filter(|e| e.path().extension().is_some_and(|ext| ext == "lua"))
                .collect();
            entries.sort_by_key(|e| e.file_name());

            for entry in entries {
                let path = entry.path();
                info!(path = %path.display(), "loading Lua script");
                let code = std::fs::read_to_string(&path).map_err(|e| e.to_string())?;
                lua.load(&code)
                    .set_name(path.to_string_lossy())
                    .exec()
                    .map_err(|e| format!("error loading {}: {e}", path.display()))?;
            }
        } else {
            warn!(scripts_dir, "scripts directory not found");
        }

        Ok(Self { lua })
    }

    /// Load and execute an additional Lua file (e.g. a test script).
    pub fn load_file(&self, path: &str) -> Result<(), String> {
        let code = std::fs::read_to_string(path).map_err(|e| e.to_string())?;
        self.lua
            .load(&code)
            .set_name(path)
            .exec()
            .map_err(|e| format!("{e}"))
    }

    /// Eval a line of Lua and return the JSON-encoded result.
    pub fn eval(&self, code: &str) -> String {
        // Try as expression first (return a value), fall back to statement.
        let chunk = self.lua.load(format!("return {code}"));
        let result = match chunk.eval::<LuaValue>() {
            Ok(val) => val,
            Err(_) => match self.lua.load(code).eval::<LuaValue>() {
                Ok(val) => val,
                Err(e) => {
                    let err = serde_json::json!({ "ok": false, "error": format!("{e}") });
                    return serde_json::to_string(&err).unwrap();
                }
            },
        };

        // Convert Lua value to JSON.
        match self.lua.from_value::<Value>(result) {
            Ok(val) => {
                if val.is_object() && val.get("ok").is_some() {
                    serde_json::to_string(&val).unwrap()
                } else {
                    let wrapped = serde_json::json!({ "ok": true, "data": val });
                    serde_json::to_string(&wrapped).unwrap()
                }
            }
            Err(e) => {
                let err = serde_json::json!({ "ok": false, "error": format!("{e}") });
                serde_json::to_string(&err).unwrap()
            }
        }
    }
}

// --- Server plumbing (thread + channel dispatch) ---

struct LuaRequest {
    code: String,
    reply: mpsc::Sender<String>,
}

#[derive(Clone)]
pub struct LuaDispatch {
    tx: mpsc::Sender<LuaRequest>,
}

impl LuaDispatch {
    pub fn eval(&self, code: &str) -> String {
        let (reply_tx, reply_rx) = mpsc::channel();
        let req = LuaRequest {
            code: code.to_string(),
            reply: reply_tx,
        };
        if self.tx.send(req).is_err() {
            return r#"{"ok":false,"error":"scripting engine unavailable"}"#.to_string();
        }
        reply_rx
            .recv()
            .unwrap_or_else(|_| r#"{"ok":false,"error":"scripting engine dropped response"}"#.to_string())
    }
}

pub fn start(
    scripts_dir: &str,
    shutdown: Arc<AtomicBool>,
    socket_path: String,
) -> anyhow::Result<LuaDispatch> {
    let (tx, rx) = mpsc::channel::<LuaRequest>();
    let scripts_dir = scripts_dir.to_string();

    thread::spawn(move || {
        let engine = match LuaEngine::new(
            &scripts_dir,
            Some((shutdown, socket_path)),
        ) {
            Ok(e) => e,
            Err(e) => {
                error!(error = %e, "lua engine init failed");
                return;
            }
        };

        for req in rx {
            let result = engine.eval(&req.code);
            let _ = req.reply.send(result);
        }
    });

    Ok(LuaDispatch { tx })
}
