//! What the two novel websites without an api (Novel Updates, NovelList) share: one request at a time with a short
//! pause between two, and how a refusal is told to the caller. Their logins are the site's own session (a cookie or
//! a token the login window leaves), kept as the [`crate::Session`]'s `access_token` in the OS keychain.

use std::time::{Duration, Instant};

use tokio::sync::Mutex;

use crate::{
    http::{HttpRequest, HttpResponse},
    model::TrackError,
    Ctx, Result,
};

/// The pause between two requests to one site (none in tests).
#[cfg(not(test))]
const PAUSE: Duration = Duration::from_millis(600);
#[cfg(test)]
const PAUSE: Duration = Duration::ZERO;

/// One request at a time to a site, a pause after each: how these sites are asked.
pub struct Gate {
    last: Mutex<Option<Instant>>,
}

impl Gate {
    pub const fn new() -> Self {
        Self {
            last: Mutex::const_new(None),
        }
    }

    /// Sends `req` when the gate is free and the pause since the last one has passed.
    pub async fn send(&self, ctx: &Ctx<'_>, req: HttpRequest) -> Result<HttpResponse> {
        let mut last = self.last.lock().await;
        if let Some(at) = *last {
            let wait = (at + PAUSE).saturating_duration_since(Instant::now());
            if !wait.is_zero() {
                tokio::time::sleep(wait).await;
            }
        }
        let reply = ctx.http.send(req).await;
        *last = Some(Instant::now());
        reply
    }
}

impl Default for Gate {
    fn default() -> Self {
        Self::new()
    }
}

/// An answer's status as an error: 5xx are transient, anything else non-2xx is a refusal with its code.
pub fn refused(site: &str, status: u16) -> TrackError {
    match status {
        429 => TrackError::RateLimited(site.into()),
        500..=599 => TrackError::Network(format!("{site}: HTTP {status}")),
        _ => TrackError::Api(format!("{site} refused the request (HTTP {status}).")),
    }
}

/// The first 16 hex digits of a uuid as a stable positive number (60 bits), as Android's `remoteIdOf`.
pub fn id_of_uuid(uuid: &str) -> i64 {
    let hex: String = uuid.chars().filter(|c| c.is_alphanumeric()).take(15).collect();
    i64::from_str_radix(&hex, 16).unwrap_or_else(|_| {
        let mut h: i64 = 0;
        for c in uuid.chars() {
            h = h.wrapping_mul(31).wrapping_add(c as i64);
        }
        h & 0x7fff_ffff
    })
}
