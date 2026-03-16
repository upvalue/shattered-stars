use std::io::{self, BufRead, BufReader, Write};
use std::os::unix::net::UnixStream;

use serde_json::Value;

fn connect(socket: &str) -> anyhow::Result<UnixStream> {
    UnixStream::connect(socket).map_err(|e| anyhow::anyhow!("could not connect to server: {e}"))
}

fn send_line(conn: &mut UnixStream, reader: &mut BufReader<UnixStream>, code: &str) -> anyhow::Result<String> {
    writeln!(conn, "{code}")?;

    let mut response = String::new();
    reader.read_line(&mut response)?;
    if response.is_empty() {
        anyhow::bail!("server closed connection");
    }
    Ok(response.trim().to_string())
}

fn pretty_json(raw: &str) -> String {
    match serde_json::from_str::<Value>(raw) {
        Ok(v) => serde_json::to_string_pretty(&v).unwrap_or_else(|_| raw.to_string()),
        Err(_) => raw.to_string(),
    }
}

/// Send a single Lua expression and print the response.
pub fn send_one(socket: &str, code: &str) -> anyhow::Result<()> {
    let mut conn = connect(socket)?;
    let mut reader = BufReader::new(conn.try_clone()?);
    let response = send_line(&mut conn, &mut reader, code)?;
    println!("{}", pretty_json(&response));
    Ok(())
}

/// Interactive Lua REPL over the socket.
pub fn interactive(socket: &str) -> anyhow::Result<()> {
    let mut conn = connect(socket)?;
    let mut reader = BufReader::new(conn.try_clone()?);

    let stdin = io::stdin();
    let mut input = String::new();

    println!("Connected. Type Lua expressions:");
    println!("  ttt.new()");
    println!("  ttt.move(\"1\", 5)");
    println!("  ttt.board(\"1\")");
    println!("  shutdown()");
    println!();

    loop {
        eprint!("> ");
        io::stderr().flush()?;

        input.clear();
        if stdin.lock().read_line(&mut input)? == 0 {
            break;
        }

        let trimmed = input.trim();
        if trimmed.is_empty() {
            continue;
        }

        match send_line(&mut conn, &mut reader, trimmed) {
            Ok(response) => println!("{}", pretty_json(&response)),
            Err(e) => {
                eprintln!("error: {e}");
                break;
            }
        }
    }

    Ok(())
}
