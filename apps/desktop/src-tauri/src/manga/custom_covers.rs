//! Custom covers (iOS `CustomCovers.swift`, J2K's `customCoverCacheDir`): a cover the user picked, kept per manga
//! id apart from the source's, so refreshes leave it alone and "Reset" brings the source's back. Files live in
//! `<data dir>/covers/custom/<mangaId>`; the cover URL carries a version (the file's change time) so the webview
//! never serves an old one. A small log (`.sync.json`) records when each cover was set or reset and the name of its
//! copy in the sync folder, which is what folder sync publishes (`AppSyncExtras`).

use std::{
    collections::HashMap,
    path::{Path, PathBuf},
    sync::{OnceLock, RwLock},
};

use serde::{Deserialize, Serialize};

use crate::commands::AppError;

/// The longest side of a synced cover, in pixels (`AppSyncExtras.coverSize`).
pub const SYNC_SIZE: u32 = 600;

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct SyncEntry {
    pub changed_at: i64,
    pub name: Option<String>,
}

struct Store {
    dir: PathBuf,
    versions: HashMap<u32, i64>,
    log: HashMap<u32, SyncEntry>,
}

static STORE: OnceLock<RwLock<Store>> = OnceLock::new();

fn now() -> i64 {
    yorin_db::manga::now_ms()
}

fn store() -> Option<&'static RwLock<Store>> {
    STORE.get()
}

/// Reads which covers exist from the folder; versions start at the files' modification times.
pub fn init(data_dir: &Path) {
    let dir = data_dir.join("covers").join("custom");
    let _ = std::fs::create_dir_all(&dir);
    let mut versions = HashMap::new();
    for entry in std::fs::read_dir(&dir).into_iter().flatten().flatten() {
        let Some(id) = entry.file_name().to_str().and_then(|n| n.parse::<u32>().ok()) else {
            continue;
        };
        let at = entry
            .metadata()
            .and_then(|m| m.modified())
            .ok()
            .and_then(|t| t.duration_since(std::time::UNIX_EPOCH).ok())
            .map_or(0, |d| d.as_millis() as i64);
        versions.insert(id, at);
    }
    let log = std::fs::read(dir.join(".sync.json"))
        .ok()
        .and_then(|b| serde_json::from_slice::<HashMap<u32, SyncEntry>>(&b).ok())
        .unwrap_or_default();
    let _ = STORE.set(RwLock::new(Store { dir, versions, log }));
}

/// The version in the cover URL when the manga has a custom cover.
pub fn version(id: u32) -> Option<i64> {
    store()?.read().ok()?.versions.get(&id).copied()
}

pub fn has(id: u32) -> bool {
    version(id).is_some()
}

pub fn read(id: u32) -> Option<Vec<u8>> {
    let s = store()?.read().ok()?;
    s.versions
        .contains_key(&id)
        .then(|| std::fs::read(s.dir.join(id.to_string())).ok())?
}

fn is_image(bytes: &[u8]) -> bool {
    image::guess_format(bytes).is_ok() && image::load_from_memory(bytes).is_ok()
}

fn save_log(s: &Store) {
    if let Ok(json) = serde_json::to_vec(&s.log) {
        let _ = std::fs::write(s.dir.join(".sync.json"), json);
    }
}

fn write(s: &mut Store, id: u32, bytes: &[u8]) -> Result<(), AppError> {
    if !is_image(bytes) {
        return Err(AppError::Io("That file is not an image.".into()));
    }
    std::fs::write(s.dir.join(id.to_string()), bytes).map_err(|e| AppError::Io(e.to_string()))?;
    let next = now().max(s.versions.get(&id).copied().unwrap_or(0) + 1);
    s.versions.insert(id, next);
    Ok(())
}

/// Saves image bytes as the manga's cover (`setCustomCoverToCache`).
pub fn set(id: u32, bytes: &[u8]) -> Result<(), AppError> {
    let mut s = store()
        .ok_or_else(|| AppError::Io("covers not ready".into()))?
        .write()
        .unwrap();
    write(&mut s, id, bytes)?;
    s.log.insert(
        id,
        SyncEntry {
            changed_at: now(),
            name: None,
        },
    );
    save_log(&s);
    Ok(())
}

/// Removes the custom cover so the source's shows again.
pub fn reset(id: u32) {
    let Some(lock) = store() else { return };
    let mut s = lock.write().unwrap();
    remove(&mut s, id);
    s.log.insert(
        id,
        SyncEntry {
            changed_at: now(),
            name: None,
        },
    );
    save_log(&s);
}

fn remove(s: &mut Store, id: u32) {
    let _ = std::fs::remove_file(s.dir.join(id.to_string()));
    s.versions.remove(&id);
}

/// Copies a cover to another manga, as migration does.
pub fn copy(from: u32, to: u32) {
    if let Some(bytes) = read(from) {
        let _ = set(to, &bytes);
    }
}

pub fn log() -> HashMap<u32, SyncEntry> {
    store()
        .and_then(|s| s.read().ok())
        .map(|s| s.log.clone())
        .unwrap_or_default()
}

pub fn log_change(id: u32, entry: SyncEntry) {
    if let Some(lock) = store() {
        let mut s = lock.write().unwrap();
        s.log.insert(id, entry);
        save_log(&s);
    }
}

/// Another device's cover (or its reset): `bytes` is the synced copy itself, so its name stays its hash here.
pub fn apply_synced(id: u32, bytes: Option<&[u8]>, name: Option<String>, changed_at: i64) -> Result<(), AppError> {
    let mut s = store()
        .ok_or_else(|| AppError::Io("covers not ready".into()))?
        .write()
        .unwrap();
    match bytes {
        Some(b) => write(&mut s, id, b)?,
        None => remove(&mut s, id),
    }
    s.log.insert(id, SyncEntry { changed_at, name });
    save_log(&s);
    Ok(())
}

/// The synced copy of a cover as iOS writes it (`AppSyncExtras.syncCopy`): a real JPEG at quality 0.8, at most
/// [`SYNC_SIZE`] on the long side, and its name (the first 16 bytes of its SHA-256, hex).
pub fn sync_copy(bytes: &[u8]) -> Option<(String, Vec<u8>)> {
    let mut img = image::load_from_memory(bytes).ok()?;
    if img.width().max(img.height()) > SYNC_SIZE {
        img = img.resize(SYNC_SIZE, SYNC_SIZE, image::imageops::FilterType::Lanczos3);
    }
    let rgb = img.to_rgb8();
    let mut data = Vec::new();
    image::codecs::jpeg::JpegEncoder::new_with_quality(&mut data, 80)
        .encode_image(&rgb)
        .ok()?;
    let name = super::sha256_hex(&data)[..32].to_string();
    Some((name, data))
}

#[cfg(test)]
mod tests {
    use super::*;

    fn png(w: u32, h: u32) -> Vec<u8> {
        let mut out = std::io::Cursor::new(Vec::new());
        image::RgbaImage::new(w, h)
            .write_to(&mut out, image::ImageFormat::Png)
            .unwrap();
        out.into_inner()
    }

    #[test]
    fn covers_are_stored_versioned_and_reset() {
        let dir = std::env::temp_dir().join(format!("yorin-covers-{}", now()));
        init(&dir);
        assert!(!has(7));
        assert!(set(7, b"not an image").is_err());
        set(7, &png(10, 15)).unwrap();
        let v1 = version(7).unwrap();
        set(7, &png(10, 15)).unwrap();
        assert!(version(7).unwrap() > v1);
        assert!(read(7).is_some());
        assert_eq!(log()[&7].name, None);
        reset(7);
        assert!(!has(7) && read(7).is_none());
        assert!(log().contains_key(&7));
        let _ = std::fs::remove_dir_all(dir);
    }

    #[test]
    fn synced_copies_are_small_and_named_by_content() {
        let (name, data) = sync_copy(&png(1200, 1800)).unwrap();
        let img = image::load_from_memory(&data).unwrap();
        assert_eq!(img.height(), SYNC_SIZE);
        assert_eq!(name.len(), 32);
        assert_eq!(&data[..3], &[0xFF, 0xD8, 0xFF]);
        let small = sync_copy(&png(100, 150)).unwrap().1;
        assert_eq!(&small[..3], &[0xFF, 0xD8, 0xFF]);
        assert_eq!(image::load_from_memory(&small).unwrap().width(), 100);
    }
}
