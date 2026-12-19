//! The login of the two novel websites without an api (Novel Updates, NovelList): the site's own login page in a
//! window of the app. The user logs in there; this only reads the session cookie the site sets (never the password)
//! and closes the window once it is there. The window keeps nothing after it closes (no stored cookies), so the next
//! login starts clean and the cookies live only in the OS keychain session. Nothing is automated.

use std::{
    sync::{atomic::AtomicBool, atomic::Ordering, Arc},
    time::Duration,
};

use tauri::{webview::PageLoadEvent, AppHandle, Manager, Runtime, WebviewUrl, WebviewWindowBuilder};
use yorin_track::{
    model::{Session, TrackError, TrackerId},
    novellist, novelupdates,
};

use super::{commands::finish_login, TrackingState};
use crate::commands::AppError;

const LABEL: &str = "tracker-login";

/// The login page, and the site whose cookies are read.
fn site(tracker: TrackerId) -> Option<(&'static str, &'static str)> {
    match tracker {
        TrackerId::NovelUpdates => Some((novelupdates::LOGIN_URL, novelupdates::BASE)),
        TrackerId::NovelList => Some((novellist::LOGIN_URL, novellist::SITE)),
        _ => None,
    }
}

/// The session a site's cookies make, when the user is logged in.
pub fn session_from_cookies(tracker: TrackerId, cookies: &str) -> Option<Session> {
    match tracker {
        TrackerId::NovelUpdates => novelupdates::is_logged_in_cookie(cookies).then(|| Session {
            access_token: cookies.to_string(),
            ..Default::default()
        }),
        TrackerId::NovelList => novellist::token_from_cookies(cookies).map(|t| novellist::session_from_token(&t)),
        _ => None,
    }
}

/// Opens the login window and watches it; the result goes out as a `tracking-login` event. Returns the page's URL.
pub fn start<R: Runtime>(
    app: &AppHandle<R>,
    state: Arc<TrackingState>,
    tracker: TrackerId,
    cancel: Arc<AtomicBool>,
) -> Result<String, AppError> {
    let (login, base) = site(tracker).ok_or_else(|| AppError::Source("This tracker has no login page".into()))?;
    if let Some(old) = app.get_webview_window(LABEL) {
        let _ = old.destroy();
    }
    let page = url::Url::parse(login).map_err(|e| AppError::Io(e.to_string()))?;
    let site_url = url::Url::parse(base).map_err(|e| AppError::Io(e.to_string()))?;
    // Cloudflare ties its clearance to the browser's identity: the requests use the same one
    let ua = match tracker {
        TrackerId::NovelUpdates => novelupdates::USER_AGENT.to_string(),
        _ => state.http.0.user_agent_for(site_url.host_str().unwrap_or_default()),
    };
    // Set once a page finished loading: only then is it safe to ask the web view for its cookies.
    let loaded = Arc::new(AtomicBool::new(false));
    let loaded_w = loaded.clone();
    let window = WebviewWindowBuilder::new(app, LABEL, WebviewUrl::External(page.clone()))
        .title(format!("Log in to {}", tracker.name()))
        .inner_size(980.0, 760.0)
        .user_agent(&ua)
        .incognito(true)
        .on_page_load(move |_, payload| {
            if matches!(payload.event(), PageLoadEvent::Finished) {
                loaded_w.store(true, Ordering::SeqCst);
            }
        })
        .build()
        .map_err(|e| AppError::Io(e.to_string()))?;
    let app = app.clone();
    tauri::async_runtime::spawn(async move {
        loop {
            tokio::time::sleep(Duration::from_millis(1500)).await;
            if cancel.load(Ordering::Relaxed) {
                let _ = window.destroy();
                return;
            }
            if app.get_webview_window(LABEL).is_none() {
                finish_login(
                    &app,
                    &state,
                    tracker,
                    Err(TrackError::Api(
                        "The login window was closed before you logged in.".into(),
                    )),
                );
                return;
            }
            if !loaded.load(Ordering::SeqCst) {
                continue;
            }
            // The cookie shows up some time after the page that sets it has loaded
            let cookies = window.cookies_for_url(site_url.clone()).unwrap_or_default();
            let header = cookies
                .iter()
                .map(|c| format!("{}={}", c.name(), c.value()))
                .collect::<Vec<_>>()
                .join("; ");
            if let Some(session) = session_from_cookies(tracker, &header) {
                cancel.store(true, Ordering::Relaxed);
                let _ = window.destroy();
                finish_login(&app, &state, tracker, Ok(session));
                return;
            }
        }
    });
    Ok(page.to_string())
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn the_sites_cookies_make_a_session_only_when_logged_in() {
        let nu = "cf_clearance=1; wordpress_logged_in_abc=x";
        assert_eq!(
            session_from_cookies(TrackerId::NovelUpdates, nu).map(|s| s.access_token),
            Some(nu.to_string())
        );
        assert!(session_from_cookies(TrackerId::NovelUpdates, "cf_clearance=1").is_none());
        assert!(session_from_cookies(TrackerId::NovelList, "a=b").is_none());
        let nl = session_from_cookies(TrackerId::NovelList, "novellist=eyJa.eyJb.sig").unwrap();
        assert_eq!(nl.access_token, "eyJa.eyJb.sig");
        assert!(session_from_cookies(TrackerId::AniList, nu).is_none());
    }
}
