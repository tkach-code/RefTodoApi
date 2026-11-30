//! Composition root: configuration from the environment, wiring, the HTTP server with graceful
//! shutdown, and the container's `healthcheck` subcommand.

mod application;
mod domain;
mod http;
mod infrastructure;

use std::process::ExitCode;
use std::sync::Arc;
use std::time::Duration;

use tokio::io::{AsyncReadExt, AsyncWriteExt};
use tokio::net::{TcpListener, TcpStream};

use application::TodoItems;
use http::AppState;
use infrastructure::{PgHealthProbe, PgRepository};

#[tokio::main]
async fn main() -> ExitCode {
    let port = std::env::var("PORT").unwrap_or_else(|_| "8080".into());

    // `todo-api healthcheck` is the container's HEALTHCHECK: the distroless image has no shell or wget.
    if std::env::args().nth(1).as_deref() == Some("healthcheck") {
        return healthcheck(&port).await;
    }

    tracing_subscriber::fmt()
        .json()
        .flatten_event(true)
        .with_current_span(true)
        .with_span_list(false)
        .with_target(false)
        .init();

    match run(&port).await {
        Ok(()) => ExitCode::SUCCESS,
        Err(error) => {
            tracing::error!(error = %error, "fatal");
            ExitCode::FAILURE
        }
    }
}

/// DB_ACQUIRE_TIMEOUT_SECS: how long a request waits for a pooled connection (default 3). Raise it
/// when stepping through code in a debugger, where a paused process otherwise times out on resume.
fn acquire_timeout() -> Result<Duration, String> {
    match std::env::var("DB_ACQUIRE_TIMEOUT_SECS") {
        Err(_) => Ok(Duration::from_secs(3)),
        Ok(value) => match value.trim().parse::<u64>() {
            Ok(secs) if secs > 0 => Ok(Duration::from_secs(secs)),
            _ => Err(format!("DB_ACQUIRE_TIMEOUT_SECS must be a positive whole number of seconds, got {value:?}")),
        },
    }
}

async fn run(port: &str) -> Result<(), Box<dyn std::error::Error>> {
    let database_url = std::env::var("DATABASE_URL")
        .map_err(|_| "DATABASE_URL is not set, e.g. postgres://todo:todo@localhost:5432/todo")?;
    let pool = infrastructure::connect(&database_url, acquire_timeout()?)?;

    let state = AppState {
        todos: TodoItems::new(Arc::new(PgRepository::new(pool.clone()))),
        health: Arc::new(PgHealthProbe::new(pool.clone())),
    };

    let listener = TcpListener::bind(format!("0.0.0.0:{port}")).await?;
    tracing::info!(addr = %listener.local_addr()?, "listening");
    axum::serve(listener, http::router(state)).with_graceful_shutdown(shutdown_signal()).await?;

    // In-flight requests are done; close the pool.
    pool.close().await;
    Ok(())
}

/// Resolves on Ctrl+C, or SIGTERM on Unix (what `docker stop` sends).
async fn shutdown_signal() {
    let ctrl_c = async {
        let _ = tokio::signal::ctrl_c().await;
    };
    #[cfg(unix)]
    let terminate = async {
        if let Ok(mut signal) = tokio::signal::unix::signal(tokio::signal::unix::SignalKind::terminate()) {
            signal.recv().await;
        }
    };
    #[cfg(not(unix))]
    let terminate = std::future::pending::<()>();

    tokio::select! {
        () = ctrl_c => {},
        () = terminate => {},
    }
    tracing::info!("shutting down");
}

/// Calls this process's own /health with a minimal HTTP/1.1 request (no HTTP client dependency).
async fn healthcheck(port: &str) -> ExitCode {
    let check = async {
        let mut stream = TcpStream::connect(format!("127.0.0.1:{port}")).await.ok()?;
        stream.write_all(b"GET /health HTTP/1.1\r\nHost: localhost\r\nConnection: close\r\n\r\n").await.ok()?;
        let mut response = Vec::new();
        stream.read_to_end(&mut response).await.ok()?;
        Some(response.starts_with(b"HTTP/1.1 200"))
    };
    match tokio::time::timeout(std::time::Duration::from_secs(3), check).await {
        Ok(Some(true)) => ExitCode::SUCCESS,
        _ => ExitCode::FAILURE,
    }
}
