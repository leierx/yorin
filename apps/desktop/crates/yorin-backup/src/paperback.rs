//! A Paperback backup (`.pas4`) turned into a [`Backup`], so the usual restore brings it in. A port of iOS
//! `PaperbackBackup.swift`.
//!
//! A `.pas4` is a ZIP of JSON files, each a dictionary keyed by UUID: `__LIBRARY_MANGA_V4`, `__SOURCE_MANGA_V4`,
//! `__MANGA_INFO_V4`, `__CHAPTER_V4`, `__CHAPTER_PROGRESS_MARKER_V4-<n>` and, with categories, `__LIBRARY_TAB_V4`.
//! Dates are seconds since 2001-01-01. Every part is read defensively: a missing or odd part or entry is skipped.
//!
//! Paperback extensions don't run here, so each Paperback source becomes a placeholder source (a stable id from
//! `paperback:<sourceId>`, named like the Paperback source): the Paperback manga and chapter ids are stored as the
//! urls and don't fit an installed source's url scheme, so a later migration finds each title by name.

use std::collections::{BTreeMap, HashMap, HashSet};
use std::io::{Cursor, Read};

use md5::{Digest, Md5};
use serde::Serialize;
use serde_json::Value;

use crate::model::{Backup, BackupCategory, BackupChapter, BackupHistory, BackupManga, BackupSource};

const PART_LIMIT: u64 = 512 * 1024 * 1024;
const REFERENCE_OFFSET: f64 = 978_307_200.0;

/// One Paperback source in the backup and what became of it.
#[derive(Debug, Clone, PartialEq, Eq, Serialize)]
pub struct PaperbackSource {
    /// The placeholder source id the titles are stored under (a string: ids exceed 2^53).
    pub id: String,
    pub name: String,
    pub titles: u32,
    /// The id of the installed source with the same name, when there is one: the suggested migration target.
    pub installed_id: Option<String>,
}

/// The backup, ready for `restore`, with the counts the result screen shows.
#[derive(Debug, Clone, PartialEq)]
pub struct Import {
    pub backup: Backup,
    pub sources: Vec<PaperbackSource>,
    pub titles: u32,
    pub categories: u32,
    pub chapters: u32,
    pub read: u32,
}

#[derive(Debug, thiserror::Error, PartialEq, Eq)]
pub enum Failure {
    #[error("This is not a Paperback backup.")]
    NotPaperback,
}

type Record = serde_json::Map<String, Value>;
type Records = Vec<(String, Record)>;
type Parts = BTreeMap<String, Vec<Vec<u8>>>;

fn base_name(path: &str) -> &str {
    path.rsplit('/').next().unwrap_or(path)
}

/// Whether `data` is a ZIP with Paperback's parts, so a file is recognised by what is in it, not by its name.
pub fn is_paperback(data: &[u8]) -> bool {
    if data.len() <= 22 || !data.starts_with(b"PK") {
        return false;
    }
    let Ok(zip) = zip::ZipArchive::new(Cursor::new(data)) else {
        return false;
    };
    let names: Vec<String> = zip
        .file_names()
        .filter_map(Result::ok)
        .map(std::borrow::Cow::into_owned)
        .collect();
    names.iter().any(|name| {
        let base = base_name(name);
        base.starts_with("__LIBRARY_MANGA_V4")
            || base.starts_with("__SOURCE_MANGA_V4")
            || base.starts_with("__MANGA_INFO_V4")
    })
}

/// Reads a `.pas4`. `installed` are the installed sources (id and name) to match Paperback sources against.
pub fn read(data: &[u8], installed: &[(i64, String)]) -> Result<Import, Failure> {
    let mut zip = zip::ZipArchive::new(Cursor::new(data)).map_err(|_| Failure::NotPaperback)?;
    let mut names: Vec<String> = zip
        .file_names()
        .filter_map(Result::ok)
        .map(std::borrow::Cow::into_owned)
        .collect();
    names.sort();
    let mut parts = Parts::new();
    for path in names {
        let name = base_name(&path);
        if !name.starts_with("__") || path.starts_with("__MACOSX") {
            continue;
        }
        let base = name.split('-').next().unwrap_or(name).to_owned();
        let Ok(file) = zip.by_name(&path) else { continue };
        let mut bytes = Vec::new();
        if file.take(PART_LIMIT).read_to_end(&mut bytes).is_ok() {
            parts.entry(base).or_default().push(bytes);
        }
    }
    if !parts.contains_key("__LIBRARY_MANGA_V4") && !parts.contains_key("__SOURCE_MANGA_V4") {
        return Err(Failure::NotPaperback);
    }
    Ok(map(&parts, installed))
}

/// The entries of a part: a dictionary of objects keyed by UUID, or a plain array of objects.
fn records_in(data: &[u8]) -> Records {
    match serde_json::from_slice::<Value>(data) {
        Ok(Value::Object(map)) => {
            let mut keys: Vec<&String> = map.keys().collect();
            keys.sort();
            keys.into_iter()
                .filter_map(|k| map[k].as_object().map(|o| (k.clone(), o.clone())))
                .collect()
        }
        Ok(Value::Array(items)) => items
            .iter()
            .enumerate()
            .filter_map(|(i, v)| {
                v.as_object()
                    .map(|o| (string(o.get("id")).unwrap_or_else(|| format!("#{i}")), o.clone()))
            })
            .collect(),
        _ => Vec::new(),
    }
}

fn records(parts: &Parts, name: &str) -> Records {
    parts
        .get(name)
        .map(|list| list.iter().flat_map(|d| records_in(d)).collect())
        .unwrap_or_default()
}

fn record_id(key: &str, value: &Record) -> String {
    string(value.get("id")).unwrap_or_else(|| key.to_owned())
}

fn by_id(list: Records) -> HashMap<String, Record> {
    let mut out = HashMap::new();
    for (key, value) in list {
        out.entry(record_id(&key, &value)).or_insert(value);
    }
    out
}

fn nested_id(value: &Record, key: &str) -> Option<String> {
    string(value.get(key).and_then(|v| v.get("id")))
}

#[allow(clippy::too_many_lines, clippy::cast_possible_wrap, clippy::cast_possible_truncation)]
fn map(raw: &Parts, installed: &[(i64, String)]) -> Import {
    let library = records(raw, "__LIBRARY_MANGA_V4");
    let source_manga = by_id(records(raw, "__SOURCE_MANGA_V4"));
    let infos = by_id(records(raw, "__MANGA_INFO_V4"));
    let mut progress: HashMap<String, Record> = HashMap::new();
    for (key, marker) in records(raw, "__CHAPTER_PROGRESS_MARKER_V4") {
        let chapter_id = nested_id(&marker, "chapter").unwrap_or(key);
        progress.insert(chapter_id, marker);
    }
    let mut chapters_by_manga: HashMap<String, Vec<Record>> = HashMap::new();
    let mut seen = HashSet::new();
    for (key, chapter) in records(raw, "__CHAPTER_V4") {
        let chapter_id = record_id(&key, &chapter);
        if !seen.insert(chapter_id.clone()) {
            continue;
        }
        let Some(manga_id) = nested_id(&chapter, "sourceManga") else {
            continue;
        };
        let mut value = chapter;
        value.insert("id".into(), Value::String(chapter_id));
        chapters_by_manga.entry(manga_id).or_default().push(value);
    }

    // Categories: Paperback's library tabs, in their sort order, numbered 0… as a Mihon backup's `order`.
    let mut tabs: Vec<(String, String, f64)> = records(raw, "__LIBRARY_TAB_V4")
        .iter()
        .map(|(k, v)| {
            (
                record_id(k, v),
                string(v.get("name")).unwrap_or_default(),
                double(v.get("sortOrder")).unwrap_or(0.0),
            )
        })
        .filter(|t| !t.1.is_empty())
        .collect();
    tabs.sort_by(|a, b| a.2.total_cmp(&b.2).then_with(|| a.1.cmp(&b.1)));
    let mut backup = Backup::default();
    let mut order_by_tab: HashMap<String, i64> = HashMap::new();
    for (index, tab) in tabs.iter().enumerate() {
        let order = index as i64;
        backup.categories.push(BackupCategory::new(tab.1.clone(), order));
        order_by_tab.insert(tab.0.clone(), order);
    }

    let mut sources: HashMap<String, PaperbackSource> = HashMap::new();
    let mut source_order: Vec<String> = Vec::new();
    let mut read = 0u32;
    let mut chapter_count = 0u32;
    let empty = Record::new();
    for (_, entry) in &library {
        let primary = string(entry.get("primarySource").and_then(|v| v.get("id")));
        let secondary = entry
            .get("secondarySources")
            .and_then(Value::as_array)
            .and_then(|list| list.iter().find_map(|s| string(s.get("id"))));
        let Some(source_manga_id) = primary.or(secondary) else {
            continue;
        };
        let Some(link) = source_manga.get(&source_manga_id) else {
            continue;
        };
        let Some(paperback_source) = string(link.get("sourceId")).filter(|s| !s.is_empty()) else {
            continue;
        };
        let Some(manga_url) = string(link.get("mangaId")).filter(|s| !s.is_empty()) else {
            continue;
        };
        let info_id = nested_id(link, "mangaInfo");

        let key = normalized(&paperback_source);
        let source = sources.entry(key.clone()).or_insert_with(|| {
            source_order.push(key.clone());
            PaperbackSource {
                id: placeholder_id(&paperback_source).to_string(),
                name: paperback_source.clone(),
                titles: 0,
                installed_id: installed
                    .iter()
                    .find(|(_, name)| normalized(name) == key)
                    .map(|(id, _)| id.to_string()),
            }
        });
        source.titles += 1;
        let source_id = source.id.parse::<i64>().unwrap_or(0);

        let mut manga = BackupManga::new(source_id, manga_url);
        fill(&mut manga, info_id.and_then(|i| infos.get(&i)).unwrap_or(&empty));
        manga.date_added = milliseconds(entry.get("dateBookmarked")).unwrap_or(0);
        manga.categories = entry
            .get("libraryTabs")
            .and_then(Value::as_array)
            .map(|list| {
                list.iter()
                    .filter_map(|t| string(Some(t)))
                    .filter_map(|t| order_by_tab.get(&t).copied())
                    .collect()
            })
            .unwrap_or_default();
        let mut rows = chapters_by_manga.remove(&source_manga_id).unwrap_or_default();
        rows.sort_by(|a, b| {
            double(a.get("sortingIndex"))
                .unwrap_or(0.0)
                .total_cmp(&double(b.get("sortingIndex")).unwrap_or(0.0))
        });
        let total = rows.len();
        for (index, row) in rows.iter().enumerate() {
            let marker = string(row.get("id")).and_then(|id| progress.get(&id));
            let added = manga.date_added;
            let Some(chapter) = chapter(row, (total - 1 - index) as i64, added, marker, &mut manga.history) else {
                continue;
            };
            read += u32::from(chapter.read);
            chapter_count += 1;
            manga.chapters.push(chapter);
        }
        backup.manga.push(manga);
    }
    let ordered: Vec<PaperbackSource> = source_order.iter().filter_map(|k| sources.remove(k)).collect();
    backup.sources = ordered
        .iter()
        .map(|s| BackupSource::new(s.name.clone(), s.id.parse().unwrap_or(0)))
        .collect();
    Import {
        titles: u32::try_from(backup.manga.len()).unwrap_or(u32::MAX),
        categories: u32::try_from(backup.categories.len()).unwrap_or(u32::MAX),
        sources: ordered,
        backup,
        chapters: chapter_count,
        read,
    }
}

/// A title's details from its `__MANGA_INFO_V4` entry.
fn fill(manga: &mut BackupManga, info: &Record) {
    manga.title = info
        .get("titles")
        .and_then(Value::as_array)
        .and_then(|list| list.iter().filter_map(|t| string(Some(t))).find(|t| !t.is_empty()))
        .unwrap_or_else(|| manga.url.clone());
    manga.artist = string(info.get("artist"));
    manga.author = string(info.get("author"));
    manga.description = string(info.get("desc"));
    manga.thumbnail_url = string(info.get("image")).or_else(|| {
        info.get("covers")
            .and_then(Value::as_array)
            .and_then(|list| list.iter().find_map(|c| string(Some(c))))
    });
    manga.status = status(info.get("status"));
    manga.genre = labels(info.get("tags"));
}

/// A chapter with its read state and last page, and its history entry. None without a chapter id.
#[allow(clippy::cast_possible_truncation)]
fn chapter(
    row: &Record,
    order: i64,
    added: i64,
    marker: Option<&Record>,
    history: &mut Vec<BackupHistory>,
) -> Option<BackupChapter> {
    let url = string(row.get("chapterId")).filter(|u| !u.is_empty())?;
    let number = double(row.get("chapNum")).unwrap_or(0.0);
    let mut chapter = BackupChapter::new(url.clone(), chapter_name(row, number));
    chapter.scanlator = string(row.get("group")).filter(|g| !g.is_empty());
    chapter.chapter_number = number as f32;
    chapter.date_upload = milliseconds(row.get("time")).unwrap_or(0);
    chapter.date_fetch = added;
    // Paperback numbers oldest first; a Mihon backup counts from the newest chapter.
    chapter.source_order = order;
    let Some(marker) = marker else {
        return Some(chapter);
    };
    let completed = boolean(marker.get("completed"));
    let page = count(marker.get("lastPage"));
    let total = count(marker.get("totalPages"));
    chapter.read = completed;
    if !completed {
        chapter.last_page_read = page;
        chapter.pages_left = if total > page { total - page } else { 0 };
    }
    if completed || page > 0 {
        if let Some(time) = milliseconds(marker.get("time")).filter(|t| *t > 0) {
            history.push(BackupHistory::new(url, time, 0));
        }
    }
    Some(chapter)
}

/// The placeholder source id for a Paperback source: the same on every device and every restore
/// (`SourceID.generate(name: "paperback:<source>", lang: "paperback")`).
#[allow(clippy::cast_possible_wrap)]
pub fn placeholder_id(paperback_source: &str) -> i64 {
    let key = format!("paperback:{paperback_source}/paperback/1").to_lowercase();
    let digest = Md5::digest(key.as_bytes());
    let mut bytes = [0u8; 8];
    bytes.copy_from_slice(&digest[..8]);
    (u64::from_be_bytes(bytes) & i64::MAX as u64) as i64
}

/// Case- and space-insensitive form of a source name.
fn normalized(name: &str) -> String {
    name.to_lowercase().chars().filter(|c| !c.is_whitespace()).collect()
}

fn string(value: Option<&Value>) -> Option<String> {
    match value? {
        Value::String(s) => Some(s.clone()),
        Value::Number(n) => Some(n.to_string()),
        _ => None,
    }
}

fn double(value: Option<&Value>) -> Option<f64> {
    match value? {
        Value::Number(n) => n.as_f64(),
        Value::String(s) => s.trim().parse().ok(),
        _ => None,
    }
}

/// A non-negative whole number, clamped so odd values can't overflow.
#[allow(clippy::cast_possible_truncation)]
fn count(value: Option<&Value>) -> i64 {
    double(value).unwrap_or(0.0).clamp(0.0, 1e9) as i64
}

fn boolean(value: Option<&Value>) -> bool {
    match value {
        Some(Value::Bool(b)) => *b,
        Some(Value::Number(n)) => n.as_f64().is_some_and(|f| f != 0.0),
        Some(Value::String(s)) => matches!(s.to_lowercase().as_str(), "true" | "1" | "yes"),
        _ => false,
    }
}

/// Seconds since 2001-01-01 as milliseconds since 1970; None when absent or not a date.
#[allow(clippy::cast_possible_truncation)]
fn milliseconds(value: Option<&Value>) -> Option<i64> {
    let seconds = double(value)?;
    (seconds.is_finite() && seconds > 0.0 && seconds < 1e10).then_some(((seconds + REFERENCE_OFFSET) * 1000.0) as i64)
}

#[allow(clippy::cast_possible_truncation)]
fn status(value: Option<&Value>) -> i64 {
    if let Some(Value::Number(n)) = value {
        let n = n.as_f64().unwrap_or(0.0) as i64;
        return if (0..=6).contains(&n) { n } else { 0 };
    }
    match string(value).map(|s| s.trim().to_lowercase()).as_deref() {
        Some("ongoing" | "publishing") => 1,
        Some("completed" | "complete" | "finished") => 2,
        Some("licensed") => 3,
        Some("cancelled" | "canceled" | "dropped") => 5,
        Some("hiatus" | "on hiatus" | "on_hiatus") => 6,
        _ => 0,
    }
}

/// Every tag label of every tag group.
fn labels(value: Option<&Value>) -> Vec<String> {
    let mut out: Vec<String> = Vec::new();
    for group in value.and_then(Value::as_array).into_iter().flatten() {
        for tag in group.get("tags").and_then(Value::as_array).into_iter().flatten() {
            if let Some(label) = string(tag.get("label")).filter(|l| !l.is_empty()) {
                if !out.contains(&label) {
                    out.push(label);
                }
            }
        }
    }
    out
}

#[allow(clippy::cast_possible_truncation)]
fn chapter_name(row: &Record, number: f64) -> String {
    if let Some(name) = string(row.get("name"))
        .map(|n| n.trim().to_owned())
        .filter(|n| !n.is_empty())
    {
        return name;
    }
    let text = if number == number.round() && number.abs() < 1e9 {
        format!("{}", number as i64)
    } else {
        format!("{number}")
    };
    match double(row.get("volume")) {
        Some(volume) if volume > 0.0 => format!("Vol. {} Chapter {text}", volume as i64),
        _ => format!("Chapter {text}"),
    }
}

#[cfg(test)]
mod tests {
    use std::io::Write;

    use serde_json::json;

    use super::*;

    fn zip_of(files: &[(&str, Vec<u8>)]) -> Vec<u8> {
        let mut out = Cursor::new(Vec::new());
        {
            let mut w = zip::ZipWriter::new(&mut out);
            let options = zip::write::SimpleFileOptions::default().compression_method(zip::CompressionMethod::Stored);
            for (name, body) in files {
                w.start_file(*name, options).unwrap();
                w.write_all(body).unwrap();
            }
            w.finish().unwrap();
        }
        out.into_inner()
    }

    fn j(value: &Value) -> Vec<u8> {
        serde_json::to_vec(value).unwrap()
    }

    fn sample(tabs: bool) -> Vec<u8> {
        let mut files: Vec<(&str, Vec<u8>)> = vec![
            (
                "__LIBRARY_MANGA_V4",
                j(&json!({
                    "L1": {"id": "L1", "primarySource": {"id": "S1"}, "libraryTabs": ["T2"], "dateBookmarked": 800_000_000.5, "secondarySources": []},
                    "L2": {"id": "L2", "primarySource": {"id": "S2"}, "libraryTabs": []},
                    "L3": {"id": "L3", "primarySource": {"id": "S3"}, "libraryTabs": ["T1", "T2"]},
                    "L4": {"id": "L4", "primarySource": {"id": "missing"}},
                })),
            ),
            (
                "__SOURCE_MANGA_V4",
                j(&json!({
                    "S1": {"id": "S1", "sourceId": "Example Reader", "mangaId": "series-one", "mangaInfo": {"id": "I1"}},
                    "S2": {"id": "S2", "sourceId": "example reader", "mangaId": "series-two", "mangaInfo": {"id": "I2"}},
                    "S3": {"id": "S3", "sourceId": "Moon Gate", "mangaId": 77, "mangaInfo": {"id": "I3"}},
                })),
            ),
            (
                "__MANGA_INFO_V4",
                j(&json!({
                    "I1": {"id": "I1", "titles": ["", "Series One"], "image": "https://example.org/1.jpg", "desc": "About one",
                        "author": "A. Writer", "artist": "A. Drawer", "status": "Ongoing",
                        "tags": [{"id": "genres", "label": "genres", "tags": [{"id": "a", "label": "Action"}, {"id": "b", "label": "Drama"}]}]},
                    "I2": {"id": "I2", "titles": ["Series Two"], "status": "Completed", "tags": []},
                    "I3": {"id": "I3", "titles": ["Series Three"], "status": 1},
                })),
            ),
            (
                "__CHAPTER_V4",
                j(&json!({
                    "C1": {"id": "C1", "chapterId": "ch-1", "sourceManga": {"id": "S1"}, "chapNum": 1, "name": "The start", "time": 800_000_000, "sortingIndex": 1, "group": "Team A"},
                    "C2": {"id": "C2", "chapterId": "ch-2", "sourceManga": {"id": "S1"}, "chapNum": "2.5", "name": "", "time": 800_000_100.0, "sortingIndex": 2, "volume": 3},
                    "C3": {"id": "C3", "chapterId": "ch-3", "sourceManga": {"id": "S1"}, "chapNum": 3, "sortingIndex": 3},
                    "C4": {"id": "C4", "chapterId": "t-1", "sourceManga": {"id": "S2"}, "chapNum": 1, "sortingIndex": 1},
                    "C5": {"id": "C5", "sourceManga": {"id": "S2"}},
                })),
            ),
            (
                "__CHAPTER_PROGRESS_MARKER_V4-1",
                j(
                    &json!({"P1": {"chapter": {"id": "C1"}, "completed": true, "lastPage": 0, "totalPages": 0, "time": 805_000_000.25}}),
                ),
            ),
            (
                "__CHAPTER_PROGRESS_MARKER_V4-2",
                j(&json!({
                    "P2": {"chapter": {"id": "C2"}, "completed": false, "lastPage": 4, "totalPages": 10, "time": 805_000_100},
                    "P3": {"chapter": {"id": "C4"}, "completed": false, "lastPage": 0, "totalPages": 8},
                })),
            ),
            ("__UNKNOWN_V4", b"not json".to_vec()),
        ];
        if tabs {
            files.push((
                "__LIBRARY_TAB_V4",
                j(&json!({
                    "T1": {"id": "T1", "name": "Reading", "sortOrder": 5},
                    "T2": {"id": "T2", "name": "Favourites", "sortOrder": 1},
                })),
            ));
        }
        zip_of(&files)
    }

    #[test]
    fn recognises_a_pas4_by_its_contents() {
        assert!(is_paperback(&sample(true)));
        assert!(!is_paperback(&zip_of(&[("notes.txt", b"hi there".to_vec())])));
        assert!(!is_paperback(&[
            0x1F, 0x8B, 8, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0
        ]));
        assert!(!is_paperback(&[]));
    }

    #[test]
    fn maps_titles_chapters_categories_and_progress() {
        let result = read(&sample(true), &[(42, "Moon  Gate".into())]).unwrap();
        assert_eq!(
            (result.titles, result.categories, result.chapters, result.read),
            (3, 2, 4, 1)
        );
        let names: Vec<_> = result.backup.categories.iter().map(|c| c.name.as_str()).collect();
        assert_eq!(names, ["Favourites", "Reading"]);
        let placeholder = placeholder_id("Example Reader");
        let moon = placeholder_id("Moon Gate");
        let ids: Vec<_> = result.sources.iter().map(|s| s.id.clone()).collect();
        assert_eq!(ids, [placeholder.to_string(), moon.to_string()]);
        assert_eq!(result.sources[0].installed_id, None);
        assert_eq!(result.sources[1].installed_id.as_deref(), Some("42"));
        assert_eq!(result.sources.iter().map(|s| s.titles).collect::<Vec<_>>(), [2, 1]);

        let one = result.backup.manga.iter().find(|m| m.url == "series-one").unwrap();
        assert_eq!(one.source, placeholder);
        assert_eq!(one.title, "Series One");
        assert_eq!(one.status, 1);
        assert_eq!(one.genre, ["Action", "Drama"]);
        assert_eq!(one.author.as_deref(), Some("A. Writer"));
        assert_eq!(one.categories, [0]);
        assert_eq!(one.date_added, ((800_000_000.5 + 978_307_200.0) * 1000.0) as i64);
        assert_eq!(
            one.chapters.iter().map(|c| c.url.as_str()).collect::<Vec<_>>(),
            ["ch-1", "ch-2", "ch-3"]
        );
        assert_eq!(
            one.chapters.iter().map(|c| c.source_order).collect::<Vec<_>>(),
            [2, 1, 0]
        );
        assert_eq!(
            one.chapters.iter().map(|c| c.name.as_str()).collect::<Vec<_>>(),
            ["The start", "Vol. 3 Chapter 2.5", "Chapter 3"]
        );
        assert!(one.chapters[0].read);
        assert_eq!(one.chapters[0].scanlator.as_deref(), Some("Team A"));
        assert_eq!(
            (
                one.chapters[1].last_page_read,
                one.chapters[1].pages_left,
                one.chapters[1].read
            ),
            (4, 6, false)
        );
        assert_eq!(
            one.history.iter().map(|h| h.url.as_str()).collect::<Vec<_>>(),
            ["ch-1", "ch-2"]
        );

        let three = result.backup.manga.iter().find(|m| m.title == "Series Three").unwrap();
        assert_eq!(three.url, "77");
        assert_eq!(three.source, moon);
        let mut cats = three.categories.clone();
        cats.sort_unstable();
        assert_eq!(cats, [0, 1]);
        assert_eq!(
            result
                .backup
                .manga
                .iter()
                .find(|m| m.url == "series-two")
                .unwrap()
                .status,
            2
        );
    }

    #[test]
    fn skips_missing_parts_and_rejects_other_zips() {
        let library = zip_of(&[("__LIBRARY_MANGA_V4", j(&json!({"L": {"id": "L"}})))]);
        let empty = read(&library, &[]).unwrap();
        assert_eq!(empty.titles, 0);
        assert!(empty.sources.is_empty());
        assert_eq!(
            read(&zip_of(&[("a.txt", vec![])]), &[]).unwrap_err(),
            Failure::NotPaperback
        );
        assert_eq!(read(b"nope", &[]).unwrap_err(), Failure::NotPaperback);
        let no_tabs = read(&sample(false), &[]).unwrap();
        assert_eq!(no_tabs.categories, 0);
        assert!(no_tabs.backup.manga.iter().all(|m| m.categories.is_empty()));
    }

    #[test]
    fn restores_into_the_library_and_twice_is_idempotent() {
        let imported = read(&sample(true), &[]).unwrap();
        let mut conn = yorin_db::open_in_memory().unwrap();
        let options = crate::RestoreOptions::default();
        let first = crate::restore(&mut conn, &imported.backup, &options).unwrap();
        assert_eq!(
            (first.mangas, first.chapters_added, first.categories_created),
            (3, 4, 2)
        );
        let second = crate::restore(&mut conn, &imported.backup, &options).unwrap();
        assert_eq!((second.chapters_added, second.categories_created), (0, 0));
    }
}
