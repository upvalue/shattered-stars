use std::io::{BufRead, BufReader, Write};
use std::os::unix::net::UnixListener;
use std::sync::atomic::{AtomicBool, Ordering};
use std::sync::Arc;
use std::thread;

use tracing::{debug, error, info};

use crate::scripting;

pub fn serve(socket: &str, scripts_dir: &str) -> anyhow::Result<()> {
    let _ = std::fs::remove_file(socket);

    let shutdown = Arc::new(AtomicBool::new(false));

    let lua_dispatch = scripting::start(scripts_dir, shutdown.clone(), socket.to_string())?;

    let listener = UnixListener::bind(socket)?;
    info!(socket, "server listening");

    for stream in listener.incoming() {
        if shutdown.load(Ordering::SeqCst) {
            break;
        }
        match stream {
            Ok(conn) => {
                debug!("accepted connection");
                let dispatch = lua_dispatch.clone();
                thread::spawn(move || {
                    let reader = BufReader::new(match conn.try_clone() {
                        Ok(c) => c,
                        Err(e) => {
                            error!(%e, "failed to clone connection");
                            return;
                        }
                    });

                    let mut writer = conn;
                    for line in reader.lines() {
                        let line = match line {
                            Ok(l) => l,
                            Err(e) => {
                                error!(%e, "read error");
                                return;
                            }
                        };

                        if line.is_empty() {
                            continue;
                        }

                        let response = dispatch.eval(&line);

                        if writeln!(writer, "{response}").is_err() {
                            return;
                        }
                    }
                });
            }
            Err(e) => {
                error!(%e, "accept failed");
                break;
            }
        }
    }

    info!("server shutting down");
    let _ = std::fs::remove_file(socket);
    Ok(())
}
