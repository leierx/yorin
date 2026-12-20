//! Novel Updates (novelupdates.com, tracker id 7710, novels only): a reading list without an api. The login is the
//! site's cookie from a login window ([`LOGIN_URL`]); pages are read and the site's own ajax calls are made like the
//! browser makes them. It only reads and writes what the user asks for (search, bind, a chapter read), never the
//! whole library. Follows Android's `NovelUpdatesApi` and the open-source Tsundoku app (Apache-2.0).
//!
//! - The reading list (Reading, Completed, Plan to Read, On Hold, Dropped) is the status.
//! - Chapters read live in the entry's notes as `total chapters read: N`; the rest of the notes and the tags are
//!   sent back unchanged.
//! - There is no score and no start or finish date on the site, and no call to take a series off the list is known:
//!   [`remove`] only drops the local link.
//!
//! Units: `remote_id` = the series' post id; the novel's chapter count is the entry's `total`.

use std::{collections::HashMap, sync::Mutex};

use regex::Regex;
use serde_json::Value;
use yorin_html::Document;

use crate::{
    http::HttpRequest,
    model::*,
    websites::{refused, Gate},
    Ctx, ListItem, Result,
};

pub const BASE: &str = "https://www.novelupdates.com";
pub const LOGIN_URL: &str = "https://www.novelupdates.com/login";
const AJAX: &str = "https://www.novelupdates.com/wp-admin/admin-ajax.php";
const NAME: &str = "Novel Updates";
/// Cloudflare ties its clearance to the browser's identity: the login window and every request use this one.
pub const USER_AGENT: &str = "Mozilla/5.0 (Windows NT 10.0; Win64; x64; rv:141.0) Gecko/20100101 Firefox/141.0";
/// The cookie WordPress sets once the user is logged in.
const LOGIN_COOKIE: &str = "wordpress_logged_in";

static GATE: Gate = Gate::new();
/// The list each series was last moved to in this run, so a chapter read doesn't move it again.
static MOVED: Mutex<Option<HashMap<i64, i64>>> = Mutex::new(None);

pub fn is_logged_in_cookie(cookies: &str) -> bool {
    cookies.contains(LOGIN_COOKIE)
}

/// The reading lists every account has: 0 Reading, 1 Completed, 2 Plan to Read, 3 On Hold, 4 Dropped, as the stored
/// (manga-style) status. A list the user made counts as Reading.
pub fn status_of_list(list: i64) -> i64 {
    match list {
        1 => 2,
        2 => 5,
        3 => 3,
        4 => 4,
        _ => 1,
    }
}

pub fn list_of_status(stored: i64) -> i64 {
    match stored {
        2 => 1,
        5 => 2,
        3 => 3,
        4 => 4,
        // Reading and Rereading
        _ => 0,
    }
}

#[derive(Debug, Clone, PartialEq)]
pub struct Hit {
    pub id: i64,
    pub title: String,
    pub url: String,
    pub cover: Option<String>,
}

/// The series-finder results; a result without a numeric id is left out (nothing can be sent for it).
pub fn parse_search(html: &str) -> Vec<Hit> {
    let doc = Document::parse(html, BASE);
    let root = doc.root();
    let sid = Regex::new(r"sid(\d+)").expect("regex");
    let boxes = doc.select(root, "div.search_main_box_nu").unwrap_or_default();
    boxes
        .into_iter()
        .filter_map(|b| {
            let link = doc.select_first(b, "div.search_title a").ok().flatten()?;
            let id = doc
                .select_first(b, "span[id^=sid]")
                .ok()
                .flatten()
                .and_then(|n| sid.captures(&doc.id(n)).and_then(|c| c[1].parse::<i64>().ok()))?;
            let title = doc.text(link).trim().to_string();
            if title.is_empty() {
                return None;
            }
            let href = doc.abs_url(link, "href");
            let url = if href.is_empty() { doc.attr(link, "href") } else { href };
            let cover = doc
                .select_first(b, "div.search_img_nu img")
                .ok()
                .flatten()
                .map(|n| doc.abs_url(n, "src"))
                .filter(|s| !s.is_empty());
            Some(Hit { id, title, url, cover })
        })
        .collect()
}

/// Whether the page is a search result page at all, as opposed to a challenge or a changed layout.
pub fn looks_like_search(html: &str) -> bool {
    html.contains("search_main_box_nu") || html.contains("series-finder") || html.contains("search_results")
}

/// What a series page says about the user's list.
#[derive(Debug, Clone, PartialEq)]
pub enum Listing {
    /// No list control: logged out, or a layout this app doesn't know.
    Unknown,
    NotListed,
    On(i64),
}

pub fn parse_listing(html: &str) -> Listing {
    let doc = Document::parse(html, BASE);
    let Some(boxed) = doc.select_first(doc.root(), "div.sticon").ok().flatten() else {
        return Listing::Unknown;
    };
    if doc.select_first(boxed, "img[src*=addme.png]").ok().flatten().is_some() {
        return Listing::NotListed;
    }
    let href = doc
        .select_first(boxed, "span.sttitle a")
        .ok()
        .flatten()
        .map(|n| doc.attr(n, "href"))
        .unwrap_or_default();
    Regex::new(r"list=(\d+)")
        .expect("regex")
        .captures(&href)
        .and_then(|c| c[1].parse().ok())
        .map(Listing::On)
        .unwrap_or(Listing::Unknown)
}

/// The user's notes and tags of a series' reading-list entry, as the site keeps them.
#[derive(Debug, Clone, PartialEq)]
pub struct Notes {
    pub notes: String,
    pub tags: String,
}

/// Reads the `wi_notestagsfic` answer: a JSON object that WordPress follows with a stray `0`. `None` when the answer
/// isn't that (nothing may be written then, or it would replace the user's notes).
pub fn parse_notes(body: &str) -> Option<Notes> {
    let (start, end) = (body.find('{')?, body.rfind('}')?);
    if end <= start {
        return None;
    }
    let v: Value = serde_json::from_str(&body[start..=end]).ok()?;
    let obj = v.as_object()?;
    if !obj.contains_key("notes") && !obj.contains_key("tags") {
        return None;
    }
    let text = |k: &str| obj.get(k).and_then(Value::as_str).unwrap_or_default().to_string();
    Some(Notes {
        notes: text("notes"),
        tags: text("tags"),
    })
}

fn progress_pattern() -> Regex {
    Regex::new(r"(?i)total\s+chapters\s+read:\s*(\d+)").expect("regex")
}

/// The chapters read the notes record, 0 when they don't.
pub fn progress_of(notes: &str) -> i64 {
    progress_pattern()
        .captures(notes)
        .and_then(|c| c[1].parse().ok())
        .unwrap_or(0)
}

/// `notes` with the chapter count set to `chapters`; every other word, line and tag stays as it is.
pub fn with_progress(notes: &str, chapters: i64) -> String {
    let line = format!("total chapters read: {chapters}");
    let re = progress_pattern();
    if re.is_match(notes) {
        return re.replace(notes, line.as_str()).into_owned();
    }
    if notes.trim().is_empty() {
        return line;
    }
    let separator = if notes.to_lowercase().contains("<br") {
        "<br/>"
    } else {
        "\n"
    };
    format!("{notes}{separator}{line}")
}

/// A Cloudflare challenge or block, which no login of ours can answer.
pub fn is_challenge(status: u16, body: &str) -> bool {
    status == 403 || status == 503 || body.contains("<title>Just a moment...</title>")
}

fn needs_login() -> TrackError {
    TrackError::Unauthorized
}

fn moved(id: i64) -> Option<i64> {
    MOVED
        .lock()
        .unwrap_or_else(|e| e.into_inner())
        .as_ref()
        .and_then(|m| m.get(&id).copied())
}

fn set_moved(id: i64, list: i64) {
    MOVED
        .lock()
        .unwrap_or_else(|e| e.into_inner())
        .get_or_insert_with(HashMap::new)
        .insert(id, list);
}

/// One request with the login's cookies; a challenge or a refused login asks the user to log in again.
async fn send(ctx: &Ctx<'_>, session: &Session, req: HttpRequest) -> Result<String> {
    if session.access_token.is_empty() {
        return Err(needs_login());
    }
    let req = req
        .header("Cookie", session.access_token.clone())
        .header("User-Agent", USER_AGENT)
        .header("Referer", format!("{BASE}/"))
        .header("Accept-Language", "en-US,en;q=0.7");
    let reply = GATE.send(ctx, req).await?;
    let body = reply.text();
    if is_challenge(reply.status, &body) {
        return Err(needs_login());
    }
    if !reply.ok() {
        return Err(refused(NAME, reply.status));
    }
    Ok(body)
}

fn scoped(kind: Kind) -> Result<()> {
    if kind == Kind::Novel {
        Ok(())
    } else {
        Err(TrackError::Api("Novel Updates only tracks novels.".into()))
    }
}

pub async fn search(ctx: &Ctx<'_>, session: Option<&Session>, kind: Kind, query: &str) -> Result<Vec<SearchHit>> {
    scoped(kind)?;
    let Some(session) = session else {
        return Err(TrackError::NotLoggedIn);
    };
    if query.trim().is_empty() {
        return Ok(vec![]);
    }
    let mut url = url::Url::parse(&format!("{BASE}/series-finder/")).expect("url");
    url.query_pairs_mut()
        .append_pair("sf", "1")
        .append_pair("sh", query.trim())
        .append_pair("sort", "sdate")
        .append_pair("order", "desc");
    let body = send(ctx, session, HttpRequest::get(url.to_string())).await?;
    let hits = parse_search(&body);
    if hits.is_empty() && !looks_like_search(&body) {
        return Err(TrackError::Api(
            "Novel Updates answered with a page this app can't read. Try again later.".into(),
        ));
    }
    Ok(hits
        .into_iter()
        .map(|h| SearchHit {
            tracker_id: TrackerId::NovelUpdates.id(),
            remote_id: h.id,
            title: h.title,
            cover_url: h.cover,
            url: h.url,
            ..Default::default()
        })
        .collect())
}

async fn listing(ctx: &Ctx<'_>, session: &Session, id: i64) -> Result<Listing> {
    let body = send(ctx, session, HttpRequest::get(format!("{BASE}/series/?p={id}"))).await?;
    Ok(parse_listing(&body))
}

async fn notes(ctx: &Ctx<'_>, session: &Session, id: i64) -> Result<Notes> {
    let req = HttpRequest::new("POST", AJAX).form(&[("action", "wi_notestagsfic"), ("strSID", &id.to_string())]);
    let body = send(ctx, session, req).await?;
    parse_notes(&body)
        .ok_or_else(|| TrackError::Api("Novel Updates didn't return your notes in a form this app can read.".into()))
}

fn base_entry(hit: &SearchHit) -> TrackEntry {
    TrackEntry {
        tracker_id: TrackerId::NovelUpdates.id(),
        remote_id: hit.remote_id,
        title: hit.title.clone(),
        total: hit.total,
        status: manga_status::planning(TrackerId::NovelUpdates),
        remote_url: hit.url.clone(),
        ..Default::default()
    }
}

/// The user's entry for `base`'s series, `None` when it isn't on their list.
async fn entry_of(ctx: &Ctx<'_>, session: &Session, base: &TrackEntry) -> Result<Option<TrackEntry>> {
    let id = base.remote_id;
    let list = match listing(ctx, session, id).await? {
        Listing::NotListed => return Ok(None),
        Listing::Unknown => return Err(needs_login()),
        Listing::On(list) => list,
    };
    set_moved(id, list);
    let n = notes(ctx, session, id).await?;
    let mut e = base.clone();
    e.status = status_of_list(list);
    // Notes without the marker say nothing: what is known here stays
    if progress_pattern().is_match(&n.notes) {
        e.progress = progress_of(&n.notes) as f64;
    }
    if e.remote_url.is_empty() {
        e.remote_url = format!("{BASE}/?p={id}");
    }
    Ok(Some(e))
}

/// The user's list entry for the chosen series, or a new Plan to read entry (one request: the move to the list).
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

/// Moves the series to the list of the entry's status when it isn't there, and records the chapters read in the
/// notes when they differ. Nothing else is sent.
pub async fn push(
    ctx: &Ctx<'_>,
    session: &Session,
    kind: Kind,
    entry: &TrackEntry,
    _previous: Option<&TrackEntry>,
) -> Result<TrackEntry> {
    scoped(kind)?;
    let id = entry.remote_id;
    let list = list_of_status(entry.status);
    if moved(id) != Some(list) {
        let url = format!("{BASE}/updatelist.php?sid={id}&lid={list}&act=move");
        send(ctx, session, HttpRequest::get(url)).await?;
        set_moved(id, list);
    }
    let chapters = entry.progress as i64;
    if chapters >= 1 {
        let current = notes(ctx, session, id).await?;
        if progress_of(&current.notes) != chapters {
            let sent = with_progress(&current.notes, chapters);
            let req = HttpRequest::new("POST", AJAX).form(&[
                ("action", "wi_rlnotes"),
                ("strSID", &id.to_string()),
                ("strNotes", &sent),
                ("strTags", &current.tags),
            ]);
            send(ctx, session, req).await?;
        }
    }
    Ok(entry.clone())
}

/// The site offers no call this app knows to take a series off the list: only the local link is removed.
pub async fn remove(_ctx: &Ctx<'_>, _session: &Session, _kind: Kind, _entry: &TrackEntry) -> Result<()> {
    Ok(())
}

/// The site has no list call this app uses (it never reads the whole library).
pub async fn list(_ctx: &Ctx<'_>, _session: &Session, _kind: Kind) -> Result<Vec<ListItem>> {
    Ok(vec![])
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::{http::MockHttp, oauth::Clients};

    fn session() -> Session {
        Session {
            access_token: "wordpress_logged_in_x=abc; other=1".into(),
            ..Default::default()
        }
    }

    const SEARCH: &str = r#"<div class="search_main_box_nu"><div class="search_img_nu"><img src="/img/a.jpg"></div>
        <div class="search_body_nu"><div class="search_title"><span id="sid4242" class="rl_icons_en"></span>
        <a href="https://www.novelupdates.com/series/example-novel/">Example Novel</a></div></div></div>
        <div class="search_main_box_nu"><div class="search_title"><a href="/series/x/">No id</a></div></div>"#;

    #[test]
    fn parses_search_and_drops_results_without_an_id() {
        let hits = parse_search(SEARCH);
        assert_eq!(hits.len(), 1);
        assert_eq!(hits[0].id, 4242);
        assert_eq!(hits[0].title, "Example Novel");
        assert_eq!(hits[0].cover.as_deref(), Some("https://www.novelupdates.com/img/a.jpg"));
        assert!(looks_like_search(SEARCH));
        assert!(!looks_like_search("<html>Just a moment</html>"));
    }

    #[test]
    fn listings() {
        assert_eq!(parse_listing("<html></html>"), Listing::Unknown);
        assert_eq!(
            parse_listing(r#"<div class="sticon"><img src="/img/addme.png"></div>"#),
            Listing::NotListed
        );
        assert_eq!(
            parse_listing(
                r#"<div class="sticon"><span class="sttitle"><a href="/reading-list/?list=3">On hold</a></span></div>"#
            ),
            Listing::On(3)
        );
    }

    #[test]
    fn status_and_list_map_both_ways() {
        for (stored, list) in [(1, 0), (2, 1), (5, 2), (3, 3), (4, 4)] {
            assert_eq!(list_of_status(stored), list);
            assert_eq!(status_of_list(list), stored);
        }
        assert_eq!(list_of_status(6), 0);
        assert_eq!(status_of_list(9), 1);
    }

    #[test]
    fn notes_progress_keeps_the_rest() {
        let n = parse_notes(r#"{"notes":"love it\nTotal Chapters Read: 12","tags":"fav"}0"#).unwrap();
        assert_eq!(n.tags, "fav");
        assert_eq!(progress_of(&n.notes), 12);
        assert_eq!(with_progress(&n.notes, 13), "love it\ntotal chapters read: 13");
        assert_eq!(with_progress("", 3), "total chapters read: 3");
        assert_eq!(with_progress("a<br/>b", 3), "a<br/>b<br/>total chapters read: 3");
        assert_eq!(with_progress("hi", 3), "hi\ntotal chapters read: 3");
        assert!(parse_notes("<html>login</html>").is_none());
        assert!(parse_notes(r#"{"x":1}"#).is_none());
    }

    #[test]
    fn challenges() {
        assert!(is_challenge(403, ""));
        assert!(is_challenge(200, "<title>Just a moment...</title>"));
        assert!(!is_challenge(200, "ok"));
    }

    #[tokio::test]
    async fn search_sends_the_cookie_and_returns_hits() {
        let http = MockHttp::new().on("GET", "series-finder", 200, SEARCH);
        let clients = Clients::defaults();
        let ctx = Ctx {
            http: &http,
            clients: &clients,
        };
        let hits = search(&ctx, Some(&session()), Kind::Novel, "example").await.unwrap();
        assert_eq!(hits[0].remote_id, 4242);
        assert_eq!(hits[0].tracker_id, 7710);
        let sent = http.last("series-finder").unwrap();
        assert!(sent.url.contains("sh=example"));
        assert_eq!(sent.header_value("Cookie"), Some("wordpress_logged_in_x=abc; other=1"));
        assert_eq!(sent.header_value("User-Agent"), Some(USER_AGENT));
        // A challenge asks for a new login
        let blocked = MockHttp::new().on("GET", "series-finder", 403, "");
        let ctx = Ctx {
            http: &blocked,
            clients: &clients,
        };
        assert_eq!(
            search(&ctx, Some(&session()), Kind::Novel, "x").await,
            Err(TrackError::Unauthorized)
        );
    }

    #[tokio::test]
    async fn a_chapter_read_moves_the_list_once_and_writes_only_the_notes_line() {
        let http = MockHttp::new()
            .on("GET", "updatelist.php", 200, "ok")
            .on_body(
                "POST",
                "admin-ajax",
                "wi_notestagsfic",
                200,
                r#"{"notes":"keep me","tags":"t1"}0"#,
            )
            .on_body("POST", "admin-ajax", "wi_rlnotes", 200, "1");
        let clients = Clients::defaults();
        let ctx = Ctx {
            http: &http,
            clients: &clients,
        };
        let entry = TrackEntry {
            tracker_id: 7710,
            remote_id: 777_001,
            status: 1,
            progress: 5.0,
            ..Default::default()
        };
        push(&ctx, &session(), Kind::Novel, &entry, None).await.unwrap();
        push(
            &ctx,
            &session(),
            Kind::Novel,
            &TrackEntry {
                progress: 6.0,
                ..entry.clone()
            },
            None,
        )
        .await
        .unwrap();
        let sent = http.sent();
        assert_eq!(sent.iter().filter(|r| r.url.contains("updatelist.php")).count(), 1);
        let write = sent.iter().find(|r| r.body_text().contains("wi_rlnotes")).unwrap();
        let body = write.body_text();
        assert!(body.contains("strNotes=keep+me%0Atotal+chapters+read%3A+5"), "{body}");
        assert!(body.contains("strTags=t1"));
        // Never more than one request at a time is asked of the mock: every write was a single request each
        assert_eq!(sent.iter().filter(|r| r.body_text().contains("wi_rlnotes")).count(), 2);
    }

    #[tokio::test]
    async fn pull_and_bind_read_the_list() {
        let series =
            r#"<div class="sticon"><span class="sttitle"><a href="/reading-list/?list=1">Completed</a></span></div>"#;
        let http = MockHttp::new().on("GET", "/series/?p=555", 200, series).on_body(
            "POST",
            "admin-ajax",
            "wi_notestagsfic",
            200,
            r#"{"notes":"total chapters read: 40","tags":""}"#,
        );
        let clients = Clients::defaults();
        let ctx = Ctx {
            http: &http,
            clients: &clients,
        };
        let hit = SearchHit {
            tracker_id: 7710,
            remote_id: 555,
            title: "T".into(),
            total: 90,
            ..Default::default()
        };
        let e = bind(&ctx, &session(), Kind::Novel, &hit).await.unwrap();
        assert_eq!((e.status, e.progress, e.total), (2, 40.0, 90));
        let not_listed = MockHttp::new().on(
            "GET",
            "/series/?p=9",
            200,
            r#"<div class="sticon"><img src="addme.png"></div>"#,
        );
        let ctx = Ctx {
            http: &not_listed,
            clients: &clients,
        };
        let e = TrackEntry {
            remote_id: 9,
            ..Default::default()
        };
        assert_eq!(pull(&ctx, &session(), Kind::Novel, &e).await, Ok(None));
    }

    #[tokio::test]
    async fn an_unknown_page_asks_for_a_login_and_books_are_refused() {
        let http = MockHttp::new().on("GET", "/series/?p=8", 200, "<html>login form</html>");
        let clients = Clients::defaults();
        let ctx = Ctx {
            http: &http,
            clients: &clients,
        };
        let e = TrackEntry {
            remote_id: 8,
            ..Default::default()
        };
        assert_eq!(
            pull(&ctx, &session(), Kind::Novel, &e).await,
            Err(TrackError::Unauthorized)
        );
        assert!(pull(&ctx, &session(), Kind::Manga, &e).await.is_err());
    }
}
