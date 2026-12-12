//! Manga source repos in a backup (`ShioriExtras` 7): the golden fixture `manga_repos_small.tachibk` (made by
//! iOS), the restore merge cases in `manga_repos_cases.json`, and export and restore through `desktop_repo`.

mod common;

use common::{fixture_dir, raw, sha256, top_level_fields};
use serde_json::Value;
use yorin_backup::manga_repos::{self, RUNS};
use yorin_backup::*;
use yorin_db::rusqlite::{params, Connection};

fn json(name: &str) -> Value {
    serde_json::from_str(&std::fs::read_to_string(fixture_dir().join(name)).unwrap()).unwrap()
}

fn text(v: &Value, key: &str) -> String {
    v[key].as_str().unwrap_or_default().to_string()
}

fn repos(v: &Value) -> Vec<BackupMangaRepo> {
    v.as_array()
        .unwrap()
        .iter()
        .map(|r| BackupMangaRepo::new(text(r, "url"), text(r, "name"), text(r, "kind")))
        .collect()
}

fn pairs(v: &Value) -> Vec<(String, String)> {
    v.as_array()
        .unwrap()
        .iter()
        .map(|r| (text(r, "url"), text(r, "kind")))
        .collect()
}

#[test]
fn fixture_decodes_and_writes_the_same_bytes() {
    let bytes = raw("manga_repos_small");
    let expected = &json("manga_repos_expected.json")["manga_repos_small"];
    assert_eq!(sha256(&bytes), text(expected, "protobufSha256"));
    let backup = Backup::from_protobuf(&bytes).unwrap();
    let extras = backup.extras.as_ref().unwrap();
    assert_eq!(extras.app_id, text(&expected["extras"], "appId"));
    assert_eq!(extras.manga_repos, repos(&expected["extras"]["mangaRepos"]));
    assert_eq!(backup.to_protobuf(), bytes, "re-encoding changes the bytes");
    let fields: Vec<u64> = expected["topLevelFields"]
        .as_array()
        .unwrap()
        .iter()
        .map(|f| f.as_u64().unwrap())
        .collect();
    assert_eq!(top_level_fields(&bytes), fields);
}

#[test]
fn restore_cases() {
    let root = json("manga_repos_cases.json");
    let cases = root["cases"].as_array().unwrap();
    assert!(cases.len() >= 5);
    for case in cases {
        let name = text(case, "name");
        let local = pairs(&case["local"]);
        let local_urls: Vec<&str> = local.iter().map(|(u, _)| u.as_str()).collect();
        let runs: Vec<String> = case["runs"]
            .as_array()
            .unwrap()
            .iter()
            .map(|k| k.as_str().unwrap().to_string())
            .collect();
        let runs: Vec<&str> = runs.iter().map(String::as_str).collect();
        let added = manga_repos::to_restore(&repos(&case["backup"]), &local_urls, &runs, manga_repos::key);
        let added: Vec<(String, String)> = added.into_iter().map(|r| (r.url, r.kind)).collect();
        assert_eq!(added, pairs(&case["added"]), "{name}");
        let result: Vec<(String, String)> = local.into_iter().chain(added).collect();
        assert_eq!(result, pairs(&case["result"]), "{name}");
    }
}

fn add_repo(conn: &Connection, url: &str, name: &str, at: i64) {
    conn.execute(
        "INSERT INTO desktop_repo (url, name, added_at) VALUES (?1, ?2, ?3)",
        params![url, name, at],
    )
    .unwrap();
}

fn repo_urls(conn: &Connection) -> Vec<String> {
    let mut stmt = conn
        .prepare("SELECT url FROM desktop_repo ORDER BY added_at, url")
        .unwrap();
    let rows = stmt.query_map([], |r| r.get(0)).unwrap();
    rows.collect::<Result<_, _>>().unwrap()
}

#[test]
fn export_writes_desktop_repos_with_their_kind() {
    let conn = yorin_db::open_in_memory().unwrap();
    add_repo(&conn, "https://example.org/yorin/index.json", "Example JS", 1);
    add_repo(&conn, "https://example.org/aidoku/index.min.json", "Example Aidoku", 2);
    add_repo(&conn, "https://example.org/told/index.json", "Told", 3);
    conn.execute(
        "INSERT INTO desktop_extension (pkg, name, lang, nsfw, version_code, version_name, api, repo_url, sha256, \
         icon_url, sources_json, installed_at) VALUES ('aidoku:en.example', 'Example', 'en', 0, 1, '1', 1, \
         'https://example.org/aidoku/index.min.json', '', NULL, '[]', 0)",
        [],
    )
    .unwrap();
    let context = ExportContext {
        manga_repo_kinds: vec![("https://example.org/told/index.json".into(), "aidoku".into())],
        ..ExportContext::default()
    };
    let backup = build_backup(&conn, &ExportOptions::default(), &context).unwrap();
    let extras = backup.extras.unwrap();
    assert_eq!(
        extras.manga_repos,
        vec![
            BackupMangaRepo::new("https://example.org/yorin/index.json", "Example JS", "yorin-js"),
            BackupMangaRepo::new("https://example.org/aidoku/index.min.json", "Example Aidoku", "aidoku"),
            BackupMangaRepo::new("https://example.org/told/index.json", "Told", "aidoku"),
        ]
    );
    assert_eq!(extras.app_id, DESKTOP_APP_ID);
}

#[test]
fn no_repos_no_extras() {
    let conn = yorin_db::open_in_memory().unwrap();
    let backup = build_backup(&conn, &ExportOptions::default(), &ExportContext::default()).unwrap();
    assert!(backup.extras.is_none());
}

#[test]
fn restore_merges_the_fixture_into_desktop_repo() {
    let mut conn = yorin_db::open_in_memory().unwrap();
    add_repo(&conn, "HTTPS://Example.ORG:443/yorin/index.json", "Mine", 1);
    let backup = Backup::from_protobuf(&raw("manga_repos_small")).unwrap();
    let summary = restore(&mut conn, &backup, &RestoreOptions::default()).unwrap();
    // The JS repo is already here written another way; the Aidoku list is added; the unknown kind is skipped.
    assert_eq!(summary.manga_repos_added, 1);
    assert_eq!(
        repo_urls(&conn),
        vec![
            "HTTPS://Example.ORG:443/yorin/index.json".to_string(),
            "https://example.org/aidoku/index.min.json".to_string(),
        ]
    );
    let again = restore(&mut conn, &backup, &RestoreOptions::default()).unwrap();
    assert_eq!(again.manga_repos_added, 0);
    assert_eq!(RUNS, ["yorin-js", "aidoku"]);
}

#[test]
fn restore_without_manga_leaves_repos_alone() {
    let mut conn = yorin_db::open_in_memory().unwrap();
    let backup = Backup::from_protobuf(&raw("manga_repos_small")).unwrap();
    let options = RestoreOptions {
        manga: false,
        ..RestoreOptions::default()
    };
    restore(&mut conn, &backup, &options).unwrap();
    assert!(repo_urls(&conn).is_empty());
}

fn kind_of(conn: &Connection, url: &str) -> Option<String> {
    conn.query_row("SELECT kind FROM desktop_repo WHERE url = ?1", [url], |r| r.get(0))
        .unwrap()
}

#[test]
fn kind_choice_prefers_the_stored_kind_then_the_address_then_the_session() {
    let js = "https://example.org/yorin/index.json";
    let aidoku = "https://example.org/aidoku/index.min.json";
    // A stored kind wins over everything.
    assert_eq!(
        manga_repos::choose_kind(Some("aidoku"), js, Some("yorin-js"), false),
        "aidoku"
    );
    assert_eq!(
        manga_repos::choose_kind(Some("yorin-js"), aidoku, None, true),
        "yorin-js"
    );
    // No kind (or one desktop doesn't run): index.min.json is Aidoku, then the session, then installed packages.
    assert_eq!(
        manga_repos::choose_kind(None, aidoku, Some("yorin-js"), false),
        "aidoku"
    );
    assert_eq!(manga_repos::choose_kind(Some("told"), aidoku, None, false), "aidoku");
    assert_eq!(manga_repos::choose_kind(None, js, Some("aidoku"), false), "aidoku");
    assert_eq!(manga_repos::choose_kind(None, js, None, true), "aidoku");
    assert_eq!(manga_repos::choose_kind(None, js, None, false), "yorin-js");
}

#[test]
fn an_unread_restored_aidoku_list_is_exported_as_aidoku() {
    let mut conn = yorin_db::open_in_memory().unwrap();
    let backup = Backup::from_protobuf(&raw("manga_repos_small")).unwrap();
    restore(&mut conn, &backup, &RestoreOptions::default()).unwrap();
    // Restored with its kind, even with a URL that doesn't say Aidoku.
    conn.execute(
        "UPDATE desktop_repo SET url = 'https://example.org/list.json' WHERE kind = 'aidoku'",
        [],
    )
    .unwrap();
    assert_eq!(
        kind_of(&conn, "https://example.org/list.json").as_deref(),
        Some("aidoku")
    );
    let exported = build_backup(&conn, &ExportOptions::default(), &ExportContext::default()).unwrap();
    let repos = exported.extras.unwrap().manga_repos;
    let list = repos.iter().find(|r| r.url == "https://example.org/list.json").unwrap();
    assert_eq!(list.kind, "aidoku");
}

#[test]
fn rows_from_before_the_kind_column_are_inferred() {
    let conn = yorin_db::open_in_memory().unwrap();
    add_repo(&conn, "https://example.org/aidoku/index.min.json", "A", 1);
    assert_eq!(kind_of(&conn, "https://example.org/aidoku/index.min.json"), None);
    let exported = build_backup(&conn, &ExportOptions::default(), &ExportContext::default()).unwrap();
    assert_eq!(exported.extras.unwrap().manga_repos[0].kind, "aidoku");
}
