//! NovelList (novellist.co, tracker id 7711, novels only): its web app's own api, with the JWT the login page leaves
//! in the `novellist` cookie. Reads and writes the user's reading-list entry of one novel (status, chapters, rating
//! 1–10) only when the user binds or reads a chapter; never lists or refreshes the library. Follows Android's
//! `NovelListApi` and the open-source Tsundoku app (Apache-2.0).
//!
//! Novels are uuids, the track row holds a number: `remote_id` is the first 60 bits of the uuid and the full uuid
//! rides in `remote_url` after `#` (`https://www.novellist.co/novels/<slug>#<uuid>`), as on Android.

use base64::Engine;
use regex::Regex;
use serde_json::{json, Value};

use crate::{
    http::{HttpRequest, HttpResponse},
    model::*,
    websites::{id_of_uuid, refused, Gate},
    Ctx, ListItem, Result,
};

pub const SITE: &str = "https://www.novellist.co";
pub const LOGIN_URL: &str = "https://www.novellist.co/login";
const API: &str = "https://novellist-be-960019704910.asia-east1.run.app";
const NAME: &str = "NovelList";

static GATE: Gate = Gate::new();

// MARK: The login cookie

/// The JWT in a cookie header (`a=b; novellist.0=...`): the session cookie is named `novellist`, or `novellist.0`,
/// `novellist.1`, … when it is too long for one cookie (`base64-` and the base64 of a JSON session whose
/// `access_token` is the JWT the api wants).
pub fn token_from_cookies(header: &str) -> Option<String> {
    let single = Regex::new(r"(?:^|;\s*)novellist=([^;]*)").expect("regex");
    let chunk = Regex::new(r"(?:^|;\s*)novellist\.(\d+)=([^;]*)").expect("regex");
    let whole = single
        .captures(header)
        .map(|c| c[1].to_string())
        .filter(|s| !s.is_empty());
    let joined = whole.or_else(|| {
        let mut parts: Vec<(u32, String)> = chunk
            .captures_iter(header)
            .filter_map(|c| Some((c[1].parse().ok()?, c[2].to_string())))
            .collect();
        parts.sort_by_key(|p| p.0);
        let joined: String = parts.into_iter().map(|p| p.1).collect();
        (!joined.is_empty()).then_some(joined)
    })?;
    token_from_session(&joined)
}

/// The JWT in one cookie value: the session JSON or a bare token (with or without `Bearer `).
pub fn token_from_session(value: &str) -> Option<String> {
    let raw = percent_decode(value.trim().trim_matches('"'));
    if raw.is_empty() {
        return None;
    }
    let access = Regex::new(r#""access_token"\s*:\s*"([^"]+)""#).expect("regex");
    let jwt = Regex::new(r"eyJ[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+").expect("regex");
    let blob = Regex::new(r"base64-([A-Za-z0-9+/=_-]+)").expect("regex");
    if let Some(json) = blob.captures(&raw).and_then(|c| decode(&c[1])) {
        if let Some(c) = access.captures(&json) {
            return Some(c[1].to_string());
        }
    }
    if let Some(c) = access.captures(&raw) {
        return Some(c[1].to_string());
    }
    jwt.find(&raw).map(|m| m.as_str().to_string())
}

fn percent_decode(text: &str) -> String {
    if !text.contains('%') {
        return text.to_string();
    }
    let fixed = text.replace('+', "%2B");
    url::form_urlencoded::parse(format!("v={fixed}").as_bytes())
        .next()
        .map(|(_, v)| v.into_owned())
        .unwrap_or_else(|| text.to_string())
}

/// Decodes base64 or base64url, tolerating a cut-off end: the access token is at the start of the session, so a
/// first chunk alone decodes far enough to hold it.
fn decode(blob: &str) -> Option<String> {
    let clean = blob.replace('-', "+").replace('_', "/");
    let clean = clean.trim_end_matches('=');
    // One character over a whole group can't be decoded; two or three are the end of the data
    let whole = if clean.len() % 4 == 1 {
        &clean[..clean.len() - 1]
    } else {
        clean
    };
    let bytes = base64::engine::general_purpose::STANDARD_NO_PAD.decode(whole).ok()?;
    Some(String::from_utf8_lossy(&bytes).into_owned())
}

/// The token's `exp` in epoch seconds, `None` when it can't be read.
pub fn expires_at(token: &str) -> Option<i64> {
    let payload = token.split('.').nth(1)?;
    let bytes = base64::engine::general_purpose::URL_SAFE_NO_PAD
        .decode(payload.trim_end_matches('='))
        .ok()?;
    let v: Value = serde_json::from_slice(&bytes).ok()?;
    v["exp"].as_i64()
}

/// Expired, or about to be (a minute's margin). A token whose end can't be read counts as valid.
pub fn is_expired(token: &str, now_seconds: i64) -> bool {
    expires_at(token).is_some_and(|e| e <= now_seconds + 60)
}

/// A session for a token found in the login window's cookies.
pub fn session_from_token(token: &str) -> Session {
    Session {
        access_token: token.to_string(),
        expires_at: expires_at(token).map(|e| e * 1000).unwrap_or(0),
        ..Default::default()
    }
}

// MARK: Answers

/// A stable positive number from a uuid: its first 60 bits.
pub fn remote_id_of(uuid: &str) -> i64 {
    id_of_uuid(uuid)
}

/// The uuid after `#` in a track's url.
pub fn uuid_of_url(url: &str) -> Option<String> {
    url.split_once('#')
        .map(|(_, u)| u.to_string())
        .filter(|u| !u.trim().is_empty())
}

fn text(v: &Value, key: &str) -> Option<String> {
    v.get(key)
        .and_then(Value::as_str)
        .map(str::to_string)
        .filter(|s| !s.trim().is_empty())
}

/// The results of `/api/novels/filter`: an array, or an object holding one; a result without an id is dropped.
pub fn parse_search(body: &Value) -> Vec<SearchHit> {
    let array = match body {
        Value::Array(a) => a,
        Value::Object(o) => match ["novels", "results", "data", "items"]
            .iter()
            .find_map(|k| o.get(*k).and_then(Value::as_array))
        {
            Some(a) => a,
            None => return vec![],
        },
        _ => return vec![],
    };
    array
        .iter()
        .filter_map(|n| {
            let uuid = text(n, "id")?;
            let titles: Vec<String> = ["english_title", "raw_title", "title"]
                .iter()
                .filter_map(|k| text(n, k))
                .collect();
            let title = titles.first()?.clone();
            let slug = text(n, "slug").unwrap_or_else(|| uuid.clone());
            Some(SearchHit {
                tracker_id: TrackerId::NovelList.id(),
                remote_id: remote_id_of(&uuid),
                title,
                cover_url: text(n, "cover_image_link").or_else(|| text(n, "image_url")),
                url: format!("{SITE}/novels/{slug}#{uuid}"),
                ..Default::default()
            })
        })
        .collect()
}

/// NovelList's status → the stored one. On hold isn't known to be accepted by the site, so it is kept as Planned.
pub fn status_of_api(status: &str) -> i64 {
    match status.to_uppercase().as_str() {
        "COMPLETED" => 2,
        "PLANNED" | "PLAN_TO_READ" => 5,
        "DROPPED" => 4,
        "ON_HOLD" | "PAUSED" => 3,
        _ => 1,
    }
}

pub fn api_of_status(stored: i64) -> &'static str {
    match stored {
        2 => "COMPLETED",
        5 | 3 => "PLANNED",
        4 => "DROPPED",
        _ => "IN_PROGRESS",
    }
}

#[derive(Debug, Clone, PartialEq)]
pub struct Entry {
    pub status: i64,
    pub chapters: i64,
    pub rating: i64,
}

/// The user's entry: `None` when the answer has no status (the novel isn't on their list) or isn't an object.
pub fn parse_entry(body: &Value) -> Option<Entry> {
    let status = text(body, "status")?;
    let number = |k: &str| {
        body.get(k)
            .and_then(|v| v.as_i64().or_else(|| v.as_f64().map(|f| f as i64)))
            .unwrap_or(0)
    };
    Some(Entry {
        status: status_of_api(&status),
        chapters: number("chapter_count").max(0),
        rating: number("rating").clamp(0, 10),
    })
}

/// The PUT body; the rating is left out below 1, which the api answers with a 422.
pub fn update_body(stored_status: i64, chapters: i64, rating: i64) -> Value {
    let mut body = json!({ "status": api_of_status(stored_status), "chapter_count": chapters.max(0) });
    if rating >= 1 {
        body["rating"] = json!(rating.min(10));
    }
    body
}

// MARK: Calls

fn scoped(kind: Kind) -> Result<()> {
    if kind == Kind::Novel {
        Ok(())
    } else {
        Err(TrackError::Api("NovelList only tracks novels.".into()))
    }
}

fn request(method: &str, path: &str, token: Option<&str>) -> HttpRequest {
    let mut r = HttpRequest::new(method, format!("{API}{path}"))
        .header("Accept", "application/json")
        .header("Origin", SITE)
        .header("Referer", format!("{SITE}/"));
    if let Some(t) = token {
        r = r.bearer(t);
    }
    r
}

/// The stored token, unless it has run out (then the user logs in again: the window's cookies hold the new one).
fn token(session: &Session) -> Result<&str> {
    let t = session.access_token.as_str();
    if t.is_empty() || is_expired(t, now_ms() / 1000) {
        return Err(TrackError::Unauthorized);
    }
    Ok(t)
}

/// One call with the login: a refused token (401, 403) asks the user to log in again.
async fn authed(
    ctx: &Ctx<'_>,
    session: &Session,
    method: &str,
    path: &str,
    body: Option<&Value>,
) -> Result<HttpResponse> {
    let mut req = request(method, path, Some(token(session)?));
    if let Some(b) = body {
        req = req.json(b);
    }
    let reply = GATE.send(ctx, req).await?;
    if reply.status == 401 || reply.status == 403 {
        return Err(TrackError::Unauthorized);
    }
    Ok(reply)
}

pub async fn search(ctx: &Ctx<'_>, _session: Option<&Session>, kind: Kind, query: &str) -> Result<Vec<SearchHit>> {
    scoped(kind)?;
    if query.trim().is_empty() {
        return Ok(vec![]);
    }
    let body = json!({
        "page": 1,
        "sort_order": "MOST_TRENDING",
        "title_search_query": query.trim(),
        "language": "UNKNOWN",
        "label_ids": [],
        "excluded_label_ids": [],
    });
    let reply = GATE
        .send(ctx, request("POST", "/api/novels/filter", None).json(&body))
        .await?;
    if !reply.ok() {
        return Err(refused(NAME, reply.status));
    }
    Ok(parse_search(&reply.json()))
}

fn base_entry(hit: &SearchHit) -> TrackEntry {
    TrackEntry {
        tracker_id: TrackerId::NovelList.id(),
        remote_id: hit.remote_id,
        title: hit.title.clone(),
        total: hit.total,
        status: manga_status::planning(TrackerId::NovelList),
        remote_url: hit.url.clone(),
        ..Default::default()
    }
}

fn uuid_for(entry: &TrackEntry) -> Result<String> {
    uuid_of_url(&entry.remote_url).ok_or_else(|| TrackError::Api("NovelList: pick this novel again to link it.".into()))
}

async fn entry_of(ctx: &Ctx<'_>, session: &Session, base: &TrackEntry) -> Result<Option<TrackEntry>> {
    let uuid = uuid_for(base)?;
    let reply = authed(
        ctx,
        session,
        "GET",
        &format!("/api/users/current/reading-list/{uuid}"),
        None,
    )
    .await?;
    if reply.status == 404 {
        return Ok(None);
    }
    if !reply.ok() {
        return Err(refused(NAME, reply.status));
    }
    let Some(found) = parse_entry(&reply.json()) else {
        return Err(TrackError::Api(
            "NovelList answered in a form this app can't read.".into(),
        ));
    };
    let mut e = base.clone();
    e.status = found.status;
    e.progress = found.chapters as f64;
    e.score = found.rating as f64;
    Ok(Some(e))
}

/// The user's entry for the chosen novel, or a new Plan to read entry.
pub async fn bind(ctx: &Ctx<'_>, session: &Session, kind: Kind, hit: &SearchHit) -> Result<TrackEntry> {
    scoped(kind)?;
    let base = base_entry(hit);
    if let Some(e) = entry_of(ctx, session, &base).await? {
        return Ok(e);
    }
    push(ctx, session, kind, &base, None).await
}

pub async fn pull(ctx: &Ctx<'_>, session: &Session, kind: Kind, entry: &TrackEntry) -> Result<Option<TrackEntry>> {
    scoped(kind)?;
    entry_of(ctx, session, entry).await
}

pub async fn push(
    ctx: &Ctx<'_>,
    session: &Session,
    kind: Kind,
    entry: &TrackEntry,
    _previous: Option<&TrackEntry>,
) -> Result<TrackEntry> {
    scoped(kind)?;
    let uuid = uuid_for(entry)?;
    let body = update_body(entry.status, entry.progress as i64, entry.score as i64);
    let reply = authed(
        ctx,
        session,
        "PUT",
        &format!("/api/users/current/reading-list/{uuid}"),
        Some(&body),
    )
    .await?;
    if reply.status == 422 {
        return Err(TrackError::Api(format!(
            "NovelList didn't accept this update (status {}).",
            reply.status
        )));
    }
    if !reply.ok() {
        return Err(refused(NAME, reply.status));
    }
    Ok(entry.clone())
}

/// No removal call is known for the web app's api: only the local link is removed.
pub async fn remove(_ctx: &Ctx<'_>, _session: &Session, _kind: Kind, _entry: &TrackEntry) -> Result<()> {
    Ok(())
}

/// The library is never listed.
pub async fn list(_ctx: &Ctx<'_>, _session: &Session, _kind: Kind) -> Result<Vec<ListItem>> {
    Ok(vec![])
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::{http::MockHttp, oauth::Clients};

    const UUID: &str = "0f5c7a52-1c2e-4d7e-9a11-aaaabbbbcccc";

    fn jwt(exp: i64) -> String {
        let enc = |s: &str| base64::engine::general_purpose::URL_SAFE_NO_PAD.encode(s);
        format!("eyJhbGciOiJIUzI1NiJ9.{}.sig", enc(&format!(r#"{{"exp":{exp}}}"#)))
    }

    fn session() -> Session {
        session_from_token(&jwt(now_ms() / 1000 + 3600))
    }

    fn url() -> String {
        format!("{SITE}/novels/example#{UUID}")
    }

    #[test]
    fn token_from_a_single_or_chunked_cookie() {
        let session_json = r#"{"access_token":"eyJa.eyJb.sig","user":{}}"#;
        let blob = base64::engine::general_purpose::URL_SAFE_NO_PAD.encode(session_json);
        let whole = format!("a=b; novellist=base64-{blob}; c=d");
        assert_eq!(token_from_cookies(&whole).as_deref(), Some("eyJa.eyJb.sig"));
        let (first, second) = blob.split_at(10);
        let chunked = format!("novellist.1={second}; novellist.0=base64-{first}");
        assert_eq!(token_from_cookies(&chunked).as_deref(), Some("eyJa.eyJb.sig"));
        // A bare token, with a Bearer prefix and percent-encoding
        assert_eq!(
            token_from_cookies("novellist=Bearer%20eyJx.eyJy.z").as_deref(),
            Some("eyJx.eyJy.z")
        );
        assert_eq!(token_from_cookies("other=1"), None);
        assert_eq!(token_from_cookies(""), None);
    }

    #[test]
    fn expiry() {
        assert!(is_expired(&jwt(100), 1000));
        assert!(is_expired(&jwt(1030), 1000));
        assert!(!is_expired(&jwt(5000), 1000));
        assert!(!is_expired("not-a-jwt", 1000));
        assert_eq!(session_from_token(&jwt(5000)).expires_at, 5_000_000);
    }

    #[test]
    fn ids_and_urls() {
        assert_eq!(remote_id_of(UUID), i64::from_str_radix("0f5c7a521c2e4d7", 16).unwrap());
        assert_eq!(uuid_of_url(&url()).as_deref(), Some(UUID));
        assert_eq!(uuid_of_url("https://x/y"), None);
    }

    #[test]
    fn statuses_and_bodies() {
        assert_eq!(status_of_api("in_progress"), 1);
        assert_eq!(status_of_api("PLANNED"), 5);
        assert_eq!(api_of_status(3), "PLANNED");
        assert_eq!(api_of_status(6), "IN_PROGRESS");
        let b = update_body(2, 12, 0);
        assert_eq!(b, json!({"status": "COMPLETED", "chapter_count": 12}));
        assert_eq!(update_body(1, -3, 15)["rating"], 10);
        let e = parse_entry(&json!({"status":"COMPLETED","chapter_count":7.0,"rating":9})).unwrap();
        assert_eq!(
            e,
            Entry {
                status: 2,
                chapters: 7,
                rating: 9
            }
        );
        assert!(parse_entry(&json!({"detail":"none"})).is_none());
    }

    #[test]
    fn search_results_in_any_shape() {
        let a = json!([{"id": UUID, "english_title": "Eng", "raw_title": "Raw", "slug": "eng", "cover_image_link": "https://c/1.jpg"}, {"title": "no id"}]);
        let hits = parse_search(&a);
        assert_eq!(hits.len(), 1);
        assert_eq!(hits[0].title, "Eng");
        assert_eq!(hits[0].url, format!("{SITE}/novels/eng#{UUID}"));
        assert_eq!(parse_search(&json!({"results": a})).len(), 1);
        assert!(parse_search(&json!({"x": 1})).is_empty());
    }

    #[tokio::test]
    async fn bind_takes_the_entry_on_the_list_and_creates_one_otherwise() {
        let clients = Clients::defaults();
        let hit = SearchHit {
            tracker_id: 7711,
            remote_id: remote_id_of(UUID),
            title: "T".into(),
            url: url(),
            total: 50,
            ..Default::default()
        };
        let on = MockHttp::new().on(
            "GET",
            "reading-list/",
            200,
            r#"{"status":"IN_PROGRESS","chapter_count":12,"rating":8}"#,
        );
        let ctx = Ctx {
            http: &on,
            clients: &clients,
        };
        let e = bind(&ctx, &session(), Kind::Novel, &hit).await.unwrap();
        assert_eq!((e.status, e.progress, e.score, e.total), (1, 12.0, 8.0, 50));
        let sent = on.last("reading-list/").unwrap();
        assert!(sent.header_value("Authorization").unwrap().starts_with("Bearer eyJ"));
        assert_eq!(sent.header_value("Origin"), Some(SITE));

        let off = MockHttp::new()
            .on("GET", "reading-list/", 404, "{}")
            .on("PUT", "reading-list/", 200, "{}");
        let ctx = Ctx {
            http: &off,
            clients: &clients,
        };
        let e = bind(&ctx, &session(), Kind::Novel, &hit).await.unwrap();
        assert_eq!(e.status, 5);
        let put = off.last("reading-list/").unwrap();
        assert_eq!(put.method, "PUT");
        assert_eq!(
            serde_json::from_str::<Value>(&put.body_text()).unwrap(),
            json!({"chapter_count": 0, "status": "PLANNED"})
        );
    }

    #[tokio::test]
    async fn push_sends_one_put_and_judges_the_answer() {
        let clients = Clients::defaults();
        let entry = TrackEntry {
            tracker_id: 7711,
            remote_id: remote_id_of(UUID),
            remote_url: url(),
            status: 1,
            progress: 9.0,
            score: 7.0,
            ..Default::default()
        };
        let ok = MockHttp::new().on("PUT", "reading-list/", 200, "{}");
        let ctx = Ctx {
            http: &ok,
            clients: &clients,
        };
        push(&ctx, &session(), Kind::Novel, &entry, None).await.unwrap();
        assert_eq!(ok.sent().len(), 1);
        assert_eq!(
            serde_json::from_str::<Value>(&ok.last("reading-list/").unwrap().body_text()).unwrap(),
            json!({"chapter_count": 9, "rating": 7, "status": "IN_PROGRESS"})
        );
        for (code, class) in [
            (422, FailureClass::Rejected),
            (401, FailureClass::Login),
            (503, FailureClass::Transient),
        ] {
            let http = MockHttp::new().on("PUT", "reading-list/", code, "{}");
            let ctx = Ctx {
                http: &http,
                clients: &clients,
            };
            let err = push(&ctx, &session(), Kind::Novel, &entry, None).await.unwrap_err();
            assert_eq!(err.class(), class, "{code}");
        }
        // No uuid in the url: the user picks the novel again
        let lost = TrackEntry {
            remote_url: "https://x".into(),
            ..entry.clone()
        };
        let ctx = Ctx {
            http: &ok,
            clients: &clients,
        };
        assert!(push(&ctx, &session(), Kind::Novel, &lost, None).await.is_err());
        // An expired token asks for a login without sending anything
        let old = session_from_token(&jwt(10));
        let quiet = MockHttp::new();
        let ctx = Ctx {
            http: &quiet,
            clients: &clients,
        };
        assert_eq!(
            push(&ctx, &old, Kind::Novel, &entry, None).await,
            Err(TrackError::Unauthorized)
        );
        assert!(quiet.sent().is_empty());
    }
}
