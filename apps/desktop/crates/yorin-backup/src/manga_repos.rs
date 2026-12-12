//! Manga source repos in backups (`ShioriExtras.mangaRepos`, field 7): desktop's `desktop_repo` rows, Yorin JS
//! repos and Aidoku source lists in one table. APK repos never go here (Android writes Mihon's in top-level 106).
//!
//! A restore merges (`contracts/fixtures/backup/manga_repos_cases.json`): a repo whose URL, normalised as the setup
//! keys, matches one already here is skipped; the others are added; nothing is removed. Kinds desktop doesn't run
//! are skipped and not kept.

use std::collections::{HashMap, HashSet};

use yorin_db::rusqlite::{params, Connection, Transaction};

use crate::model::{Backup, BackupMangaRepo};
use crate::{Error, ExportContext, RestoreSummary, DESKTOP_APP_ID};

/// A Yorin JS `index.json`.
pub const YORIN_JS: &str = "yorin-js";
/// An Aidoku source list.
pub const AIDOKU: &str = "aidoku";
/// The kinds desktop runs.
pub const RUNS: [&str; 2] = [YORIN_JS, AIDOKU];

/// The setup URL normalisation (`setup-keys.json`), or the trimmed text when it isn't a URL.
pub fn key(url: &str) -> String {
    yorin_account::setup::normalize(url).unwrap_or_else(|| url.trim().to_string())
}

/// The repos of `backup` to add to a device that has the repos at `local` and runs `runs`, in backup order, with
/// their URL trimmed. A repo is skipped when its kind isn't run, its URL is empty, or its `key` (the normalised URL)
/// matches one already there under any kind, or one added before it: one address is one repo.
pub fn to_restore(
    backup: &[BackupMangaRepo],
    local: &[&str],
    runs: &[&str],
    key: impl Fn(&str) -> String,
) -> Vec<BackupMangaRepo> {
    let mut seen: HashSet<String> = local.iter().map(|u| key(u)).collect();
    let mut added = Vec::new();
    for repo in backup.iter().filter(|r| runs.contains(&r.kind.as_str())) {
        let url = repo.url.trim();
        if url.is_empty() || !seen.insert(key(url)) {
            continue;
        }
        added.push(BackupMangaRepo::new(url, repo.name.clone(), repo.kind.clone()));
    }
    added
}

/// The kind to export for a repo: the stored one when it is a kind desktop runs; else (a row from before the column)
/// `aidoku` for an `index.min.json` address, else what the app read this session, else `aidoku` when an Aidoku
/// package was installed from it, else `yorin-js`.
pub fn choose_kind(stored: Option<&str>, url: &str, session: Option<&str>, aidoku_installed: bool) -> String {
    if let Some(kind) = stored.filter(|k| RUNS.contains(k)) {
        return kind.to_string();
    }
    let path = url.split(['?', '#']).next().unwrap_or(url);
    if path.ends_with("/index.min.json") {
        return AIDOKU.to_string();
    }
    if let Some(kind) = session.filter(|k| RUNS.contains(k)) {
        return kind.to_string();
    }
    if aidoku_installed { AIDOKU } else { YORIN_JS }.to_string()
}

/// Adds `desktop_repo` to the backup's extras, each with its kind (see [`choose_kind`]).
pub(crate) fn add_manga_repos(conn: &Connection, backup: &mut Backup, context: &ExportContext) -> Result<(), Error> {
    let known: HashMap<&str, &str> = context
        .manga_repo_kinds
        .iter()
        .map(|(url, kind)| (url.as_str(), kind.as_str()))
        .collect();
    let aidoku: HashSet<String> = {
        let mut stmt = conn.prepare("SELECT DISTINCT repo_url FROM desktop_extension WHERE pkg LIKE 'aidoku:%'")?;
        let rows = stmt.query_map([], |r| r.get::<_, String>(0))?;
        rows.collect::<Result<_, _>>()?
    };
    let repos: Vec<BackupMangaRepo> = {
        let mut stmt = conn.prepare("SELECT url, name, kind FROM desktop_repo ORDER BY added_at, url")?;
        let rows = stmt.query_map([], |r| {
            Ok((
                r.get::<_, String>(0)?,
                r.get::<_, String>(1)?,
                r.get::<_, Option<String>>(2)?,
            ))
        })?;
        rows.collect::<Result<Vec<_>, _>>()?
            .into_iter()
            .map(|(url, name, stored)| {
                let kind = choose_kind(
                    stored.as_deref(),
                    &url,
                    known.get(url.as_str()).copied(),
                    aidoku.contains(&url),
                );
                BackupMangaRepo { url, name, kind }
            })
            .collect()
    };
    if !repos.is_empty() {
        let extras = backup
            .extras
            .get_or_insert_with(|| crate::ShioriExtras::new(DESKTOP_APP_ID));
        extras.manga_repos = repos;
    }
    Ok(())
}

/// Merges the backup's manga repos into `desktop_repo`.
pub(crate) fn restore_manga_repos(
    tx: &Transaction,
    backup: &Backup,
    now: i64,
    summary: &mut RestoreSummary,
) -> Result<(), Error> {
    let Some(extras) = &backup.extras else {
        return Ok(());
    };
    let local: Vec<String> = {
        let mut stmt = tx.prepare("SELECT url FROM desktop_repo")?;
        let rows = stmt.query_map([], |r| r.get::<_, String>(0))?;
        rows.collect::<Result<_, _>>()?
    };
    let local: Vec<&str> = local.iter().map(String::as_str).collect();
    for repo in to_restore(&extras.manga_repos, &local, &RUNS, key) {
        let name = if repo.name.is_empty() {
            host(&repo.url)
        } else {
            repo.name.clone()
        };
        summary.manga_repos_added += tx.execute(
            "INSERT OR IGNORE INTO desktop_repo (url, name, added_at, kind) VALUES (?1, ?2, ?3, ?4)",
            params![repo.url, name, now, repo.kind],
        )? as u32;
    }
    Ok(())
}

/// The host of `url`, or the URL itself, for a repo the backup gives no name.
fn host(url: &str) -> String {
    url.split_once("://")
        .and_then(|(_, rest)| rest.split(['/', '?', '#']).next())
        .map(|authority| authority.rsplit('@').next().unwrap_or(authority).to_string())
        .filter(|h| !h.is_empty())
        .unwrap_or_else(|| url.to_string())
}
