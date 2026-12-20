//! The user's edits to a manga's details (`manga_custom_info`, iOS `AppDatabase+CustomInfo.swift`, J2K's
//! `CustomMangaManager`): the `mangas` row holds the edited values so every screen shows them, and this table keeps
//! what the source last said, so a refresh keeps the edits and "Reset" brings the source's back. Only fields that
//! differ from the source are stored.

use rusqlite::{params, Connection, OptionalExtension};
use serde::{Deserialize, Serialize};
use specta::Type;

use crate::manga::{self as db, MangaRow, NetworkManga};
use crate::Result;

/// What the user typed in the edit sheet. `None` or blank keeps the source's value.
#[derive(Debug, Clone, Default, PartialEq, Serialize, Deserialize, Type)]
#[serde(rename_all = "camelCase")]
pub struct MangaInfoEdit {
    pub title: Option<String>,
    pub author: Option<String>,
    pub artist: Option<String>,
    pub description: Option<String>,
    pub genres: Option<Vec<String>>,
    pub status: Option<i32>,
}

/// The source's genres, `", "`-joined in the column.
pub fn split_genres(genre: Option<&str>) -> Vec<String> {
    genre
        .unwrap_or_default()
        .split(',')
        .map(|g| g.trim().to_string())
        .filter(|g| !g.is_empty())
        .collect()
}

impl MangaInfoEdit {
    /// Only the fields that differ from what the source says, trimmed; the rest become `None` so later source
    /// changes to them still show (`MangaInfoEdit.changes(from:)`).
    pub fn changes_from(&self, source: &MangaRow) -> MangaInfoEdit {
        fn changed(value: &Option<String>, original: &Option<String>) -> Option<String> {
            let trimmed = value.as_deref()?.trim();
            (!trimmed.is_empty() && Some(trimmed) != original.as_deref()).then(|| trimmed.to_string())
        }
        let tags: Vec<String> = self
            .genres
            .iter()
            .flatten()
            .map(|g| g.trim().to_string())
            .filter(|g| !g.is_empty())
            .collect();
        let original = split_genres(source.genre.as_deref());
        MangaInfoEdit {
            title: changed(&self.title, &Some(source.title.clone())),
            author: changed(&self.author, &source.author),
            artist: changed(&self.artist, &source.artist),
            description: changed(&self.description, &source.description),
            genres: (!(tags.is_empty() || tags == original)).then_some(tags),
            status: self.status.filter(|s| *s != source.status),
        }
    }

    pub fn is_empty(&self) -> bool {
        *self == MangaInfoEdit::default()
    }
}

#[derive(Debug, Clone, PartialEq)]
struct Info {
    edit: MangaInfoEdit,
    genre: Option<String>,
    source: MangaRow,
}

fn load(conn: &Connection, id: i64, manga: &MangaRow) -> Result<Option<Info>> {
    let row = conn
        .query_row(
            "SELECT title, author, artist, description, genre, status, source_title, source_author, source_artist, \
             source_description, source_genre, source_status FROM manga_custom_info WHERE manga_id = ?",
            [id],
            |r| {
                let genre: Option<String> = r.get(4)?;
                let mut source = manga.clone();
                source.title = r.get(6)?;
                source.author = r.get(7)?;
                source.artist = r.get(8)?;
                source.description = r.get(9)?;
                source.genre = r.get(10)?;
                source.status = r.get(11)?;
                Ok(Info {
                    edit: MangaInfoEdit {
                        title: r.get(0)?,
                        author: r.get(1)?,
                        artist: r.get(2)?,
                        description: r.get(3)?,
                        genres: genre.as_deref().map(|g| split_genres(Some(g))),
                        status: r.get(5)?,
                    },
                    genre,
                    source,
                })
            },
        )
        .optional()?;
    Ok(row)
}

fn write_manga(conn: &Connection, id: i64, m: &MangaRow) -> Result<()> {
    conn.execute(
        "UPDATE mangas SET title = ?, author = ?, artist = ?, description = ?, genre = ?, status = ? WHERE _id = ?",
        params![m.title, m.author, m.artist, m.description, m.genre, m.status, id],
    )?;
    Ok(())
}

fn apply_edits(manga: &mut MangaRow, edit: &MangaInfoEdit, source: &MangaRow) {
    manga.title = edit.title.clone().unwrap_or_else(|| source.title.clone());
    manga.author = edit.author.clone().or_else(|| source.author.clone());
    manga.artist = edit.artist.clone().or_else(|| source.artist.clone());
    manga.description = edit.description.clone().or_else(|| source.description.clone());
    manga.genre = edit
        .genres
        .as_ref()
        .map(|g| g.join(", "))
        .or_else(|| source.genre.clone());
    manga.status = edit.status.unwrap_or(source.status);
}

/// The manga as the source has it, without the edits (what the edit sheet shows as placeholders).
pub fn source_manga(conn: &Connection, id: i64) -> Result<Option<MangaRow>> {
    let Some(manga) = db::manga(conn, id)? else {
        return Ok(None);
    };
    Ok(Some(load(conn, id, &manga)?.map_or(manga, |i| i.source)))
}

/// Saves the user's edits (`setCustomInfo`): only fields that differ from the source are kept, and an edit that
/// changes nothing removes the entry. The `mangas` row gets the edited values.
pub fn set_custom_info(conn: &Connection, id: i64, edit: &MangaInfoEdit) -> Result<Option<MangaRow>> {
    let Some(mut manga) = db::manga(conn, id)? else {
        return Ok(None);
    };
    let existing = load(conn, id, &manga)?;
    let source = existing.as_ref().map_or_else(|| manga.clone(), |i| i.source.clone());
    let changes = edit.changes_from(&source);
    if changes.is_empty() {
        conn.execute("DELETE FROM manga_custom_info WHERE manga_id = ?", [id])?;
        manga = source;
    } else {
        conn.execute(
            "INSERT INTO manga_custom_info (manga_id, title, author, artist, description, genre, status, \
             source_title, source_author, source_artist, source_description, source_genre, source_status) \
             VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?) ON CONFLICT(manga_id) DO UPDATE SET \
             title = excluded.title, author = excluded.author, artist = excluded.artist, \
             description = excluded.description, genre = excluded.genre, status = excluded.status",
            params![
                id,
                changes.title,
                changes.author,
                changes.artist,
                changes.description,
                changes.genres.as_ref().map(|g| g.join(", ")),
                changes.status,
                source.title,
                source.author,
                source.artist,
                source.description,
                source.genre,
                source.status
            ],
        )?;
        apply_edits(&mut manga, &changes, &source);
    }
    write_manga(conn, id, &manga)?;
    Ok(Some(manga))
}

/// Drops the edits and puts the source's values back.
pub fn reset_custom_info(conn: &Connection, id: i64) -> Result<Option<MangaRow>> {
    set_custom_info(conn, id, &MangaInfoEdit::default())
}

/// The edits as the sheet shows them: `None` when the manga has none.
pub fn custom_edit(conn: &Connection, id: i64) -> Result<Option<MangaInfoEdit>> {
    let Some(manga) = db::manga(conn, id)? else {
        return Ok(None);
    };
    Ok(load(conn, id, &manga)?.map(|i| i.edit))
}

/// [`db::update_details`] that keeps the user's edits on top of whatever the source now says.
pub fn update_details_keeping_edits(conn: &Connection, id: i64, network: &NetworkManga) -> Result<()> {
    let Some(manga) = db::manga(conn, id)? else {
        return Ok(());
    };
    let Some(info) = load(conn, id, &manga)? else {
        return db::update_details(conn, id, network);
    };
    write_manga(conn, id, &info.source)?;
    db::update_details(conn, id, network)?;
    let mut fresh = db::manga(conn, id)?.expect("manga");
    conn.execute(
        "UPDATE manga_custom_info SET source_title = ?, source_author = ?, source_artist = ?, \
         source_description = ?, source_genre = ?, source_status = ? WHERE manga_id = ?",
        params![
            fresh.title,
            fresh.author,
            fresh.artist,
            fresh.description,
            fresh.genre,
            fresh.status,
            id
        ],
    )?;
    let source = fresh.clone();
    apply_edits(&mut fresh, &info.edit, &source);
    write_manga(conn, id, &fresh)
}

/// The scanlators a manga hides (`ScanlatorFilter.decode`): `[a][b]`; a value without brackets is one name.
pub fn decode_scanlators(stored: Option<&str>) -> Vec<String> {
    let Some(s) = stored.filter(|s| !s.is_empty()) else {
        return Vec::new();
    };
    if !(s.starts_with('[') && s.ends_with(']') && s.chars().count() >= 2) {
        return vec![s.to_string()];
    }
    let mut names: Vec<String> = s[1..s.len() - 1]
        .split("][")
        .filter(|n| !n.is_empty())
        .map(str::to_string)
        .collect();
    names.sort();
    names.dedup();
    names
}

pub fn encode_scanlators(names: &[String]) -> Option<String> {
    let mut set: Vec<&String> = names.iter().filter(|n| !n.is_empty()).collect();
    set.sort();
    set.dedup();
    (!set.is_empty()).then(|| set.into_iter().map(|n| format!("[{n}]")).collect())
}

/// Hides these scanlators' chapters on a manga (empty shows all again).
pub fn set_excluded_scanlators(conn: &Connection, id: i64, names: &[String]) -> Result<()> {
    conn.execute(
        "UPDATE mangas SET filtered_scanlators = ? WHERE _id = ?",
        params![encode_scanlators(names), id],
    )?;
    Ok(())
}

#[cfg(test)]
mod tests {
    use super::*;

    fn manga(conn: &Connection) -> MangaRow {
        db::network_to_local(
            conn,
            42,
            &NetworkManga {
                url: "/u".into(),
                title: "Weekly".into(),
                author: Some("Ann".into()),
                genre: Some("Action, Drama".into()),
                ..Default::default()
            },
        )
        .unwrap()
    }

    fn edit(title: &str) -> MangaInfoEdit {
        MangaInfoEdit {
            title: Some(title.into()),
            ..Default::default()
        }
    }

    #[test]
    fn edits_apply_reset_and_survive_a_refresh() {
        let conn = crate::open_in_memory().unwrap();
        let m = manga(&conn);
        let id = m.id as i64;
        let saved = set_custom_info(&conn, id, &edit("  Mine ")).unwrap().unwrap();
        assert_eq!(saved.title, "Mine");
        assert_eq!(db::manga(&conn, id).unwrap().unwrap().title, "Mine");
        assert_eq!(source_manga(&conn, id).unwrap().unwrap().title, "Weekly");
        // The source changes the author and the title: the edit stays, the rest follows.
        let net = NetworkManga {
            url: "/u".into(),
            title: "Weekly 2".into(),
            author: Some("Bob".into()),
            ..Default::default()
        };
        update_details_keeping_edits(&conn, id, &net).unwrap();
        let now = db::manga(&conn, id).unwrap().unwrap();
        assert_eq!((now.title.as_str(), now.author.as_deref()), ("Mine", Some("Bob")));
        let back = reset_custom_info(&conn, id).unwrap().unwrap();
        assert_eq!(back.title, "Weekly 2");
        assert!(custom_edit(&conn, id).unwrap().is_none());
    }

    #[test]
    fn only_differences_are_kept() {
        let conn = crate::open_in_memory().unwrap();
        let m = manga(&conn);
        let same = MangaInfoEdit {
            title: Some("Weekly".into()),
            author: Some("Ann".into()),
            genres: Some(vec!["Action".into(), "Drama".into()]),
            status: Some(m.status),
            ..Default::default()
        };
        set_custom_info(&conn, m.id as i64, &same).unwrap();
        assert!(custom_edit(&conn, m.id as i64).unwrap().is_none());
        let tags = MangaInfoEdit {
            genres: Some(vec!["Horror".into()]),
            status: Some(2),
            ..Default::default()
        };
        let saved = set_custom_info(&conn, m.id as i64, &tags).unwrap().unwrap();
        assert_eq!((saved.genre.as_deref(), saved.status), (Some("Horror"), 2));
    }

    #[test]
    fn scanlator_filter_round_trips() {
        let names = vec!["Beta Scans".to_string(), "Alpha".to_string()];
        let stored = encode_scanlators(&names).unwrap();
        assert_eq!(stored, "[Alpha][Beta Scans]");
        assert_eq!(decode_scanlators(Some(&stored)), vec!["Alpha", "Beta Scans"]);
        assert_eq!(encode_scanlators(&[]), None);
        assert_eq!(decode_scanlators(Some("Solo")), vec!["Solo"]);
        let conn = crate::open_in_memory().unwrap();
        let m = manga(&conn);
        set_excluded_scanlators(&conn, m.id as i64, &names).unwrap();
        let row = db::manga(&conn, m.id as i64).unwrap().unwrap();
        assert_eq!(row.filtered_scanlators.as_deref(), Some("[Alpha][Beta Scans]"));
    }
}
