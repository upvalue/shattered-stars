mod client;
mod scripting;
mod server;

use clap::Parser;
use tracing::info;

#[derive(Parser)]
#[command(name = "shattered-stars", about = "Shattered Stars game engine.")]
struct Cli {
    #[arg(
        long,
        env = "SHATTERED_STARS_SOCKET",
        default_value = "/tmp/shattered-stars.sock"
    )]
    socket: String,

    #[arg(long, default_value = "./scripts/")]
    scripts_dir: String,

    #[command(subcommand)]
    command: Command,
}

#[derive(clap::Subcommand)]
enum Command {
    /// Start the server.
    Serve,
    /// Connect to the server (interactive Lua REPL).
    Connect,
    /// Eval a Lua expression on the server.
    Send {
        /// Lua code to evaluate (e.g. 'ttt.new()').
        code: Vec<String>,
    },
}

fn main() -> anyhow::Result<()> {
    tracing_subscriber::fmt::init();

    let cli = Cli::parse();

    match cli.command {
        Command::Serve => {
            info!(socket = %cli.socket, scripts_dir = %cli.scripts_dir, "starting server");
            server::serve(&cli.socket, &cli.scripts_dir)
        }
        Command::Connect => client::interactive(&cli.socket),
        Command::Send { code } => client::send_one(&cli.socket, &code.join(" ")),
    }
}
