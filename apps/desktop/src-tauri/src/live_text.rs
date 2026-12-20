//! Live text in the manga reader (iOS: VisionKit Live Text): OCR of a page, offline, with `yorin-ocr`. The two
//! models (about 12 MB) are downloaded once, on first use, into the app data folder, checked against their
//! SHA-256 and kept; after that nothing here touches the network. Pages are read in `spawn_blocking`, never on
//! the UI thread, and the result is kept per page.

use std::collections::{HashMap, VecDeque};
use std::path::PathBuf;
use std::sync::{Arc, Mutex};

use serde::Serialize;
use sha2::{Digest, Sha256};
use specta::Type;
use tauri::{AppHandle, Emitter, Manager, State};
use yorin_net::Request;
use yorin_ocr::{Engine, MODELS};

use crate::commands::AppError;
use crate::manga::MangaState;

pub const EVENT_PROGRESS: &str = "live-text://progress";
const CACHE_LIMIT: usize = 100;

/// Text by page address, and the addresses oldest first.
type PageCache = (HashMap<String, Vec<TextLine>>, VecDeque<String>);

#[derive(Default)]
pub struct LiveTextState {
    engine: Mutex<Option<Arc<Engine>>>,
    pages: Mutex<PageCache>,
    downloading: Mutex<bool>,
}

fn models_dir(app: &AppHandle) -> Result<PathBuf, AppError> {
    Ok(app
        .path()
        .app_data_dir()
        .map_err(|e| AppError::Io(e.to_string()))?
        .join("ocr-models"))
}

#[derive(Debug, Clone, Serialize, Type)]
#[serde(rename_all = "camelCase")]
pub struct LiveTextStatus {
    pub ready: bool,
    /// What the first-use download is, in bytes.
    pub download_bytes: f64,
}

#[derive(Debug, Clone, Serialize, Type)]
#[serde(rename_all = "camelCase")]
pub struct TextWord {
    pub text: String,
    pub x: f32,
    pub y: f32,
    pub w: f32,
    pub h: f32,
}

/// A line of text with boxes as fractions of the page.
#[derive(Debug, Clone, Serialize, Type)]
#[serde(rename_all = "camelCase")]
pub struct TextLine {
    pub text: String,
    pub x: f32,
    pub y: f32,
    pub w: f32,
    pub h: f32,
    pub words: Vec<TextWord>,
}

#[derive(Debug, Clone, Serialize, Type)]
#[serde(rename_all = "camelCase")]
pub struct DownloadProgress {
    pub done: f64,
    pub total: f64,
}

#[tauri::command]
#[specta::specta]
pub async fn live_text_status(app: AppHandle) -> Result<LiveTextStatus, AppError> {
    Ok(LiveTextStatus {
        ready: yorin_ocr::is_ready(&models_dir(&app)?),
        download_bytes: yorin_ocr::download_size() as f64,
    })
}

/// Downloads the models (progress on `live-text://progress`), verifying each before it is kept.
#[tauri::command]
#[specta::specta]
pub async fn live_text_download(
    app: AppHandle,
    state: State<'_, Arc<LiveTextState>>,
    manga: State<'_, Arc<MangaState>>,
) -> Result<(), AppError> {
    let dir = models_dir(&app)?;
    if yorin_ocr::is_ready(&dir) {
        return Ok(());
    }
    {
        let mut busy = state.downloading.lock().unwrap_or_else(|e| e.into_inner());
        if *busy {
            return Err(AppError::Io("The text models are already downloading.".into()));
        }
        *busy = true;
    }
    let result = download(&app, &manga, &dir).await;
    *state.downloading.lock().unwrap_or_else(|e| e.into_inner()) = false;
    result
}

async fn download(app: &AppHandle, manga: &MangaState, dir: &std::path::Path) -> Result<(), AppError> {
    tokio::fs::create_dir_all(dir).await?;
    let total = yorin_ocr::download_size() as f64;
    let mut done = 0.0;
    for spec in &MODELS {
        let target = yorin_ocr::model_path(dir, spec);
        if target.is_file() {
            done += spec.bytes as f64;
            continue;
        }
        let mut stream = manga.net.open(Request::get(spec.url)).await?;
        if stream.status != 200 {
            return Err(AppError::Network(format!(
                "The text model download failed ({}).",
                stream.status
            )));
        }
        let mut hash = Sha256::new();
        let mut bytes = Vec::with_capacity(spec.bytes as usize);
        while let Some(chunk) = stream.chunk().await? {
            hash.update(&chunk);
            bytes.extend_from_slice(&chunk);
            let _ = app.emit(
                EVENT_PROGRESS,
                DownloadProgress {
                    done: done + bytes.len() as f64,
                    total,
                },
            );
        }
        if !yorin_ocr::verify(spec, &bytes) {
            return Err(AppError::Integrity(format!(
                "The downloaded text model {} did not match its checksum.",
                spec.file
            )));
        }
        let tmp = target.with_extension("part");
        tokio::fs::write(&tmp, &bytes).await?;
        tokio::fs::rename(&tmp, &target).await?;
        done += spec.bytes as f64;
    }
    let _ = app.emit(EVENT_PROGRESS, DownloadProgress { done: total, total });
    Ok(())
}

/// The text of a page by its image address (`yorin://…/page/<chapter>/<index>`), kept per page.
#[tauri::command]
#[specta::specta]
pub async fn live_text_read(
    app: AppHandle,
    state: State<'_, Arc<LiveTextState>>,
    manga: State<'_, Arc<MangaState>>,
    src: String,
) -> Result<Vec<TextLine>, AppError> {
    let path = url::Url::parse(&src)
        .map_err(|_| AppError::NotFound("That page has no image address.".into()))?
        .path()
        .to_string();
    if let Some(hit) = state.pages.lock().unwrap_or_else(|e| e.into_inner()).0.get(&path) {
        return Ok(hit.clone());
    }
    let dir = models_dir(&app)?;
    let engine = {
        let cached = state.engine.lock().unwrap_or_else(|e| e.into_inner()).clone();
        match cached {
            Some(engine) => engine,
            None => {
                let loaded = tauri::async_runtime::spawn_blocking(move || Engine::load(&dir))
                    .await
                    .map_err(|e| AppError::Io(e.to_string()))?
                    .map_err(|e| AppError::NotFound(e.to_string()))?;
                let engine = Arc::new(loaded);
                *state.engine.lock().unwrap_or_else(|e| e.into_inner()) = Some(engine.clone());
                engine
            }
        }
    };
    let response = crate::manga::protocol::handle(manga.inner().clone(), path.clone(), String::new()).await;
    if !response.status().is_success() {
        return Err(AppError::NotFound("The page has not loaded.".into()));
    }
    let bytes = response.into_body();
    let lines = tauri::async_runtime::spawn_blocking(move || engine.read(&bytes))
        .await
        .map_err(|e| AppError::Io(e.to_string()))?
        .map_err(|e| AppError::Source(e.to_string()))?;
    let lines: Vec<TextLine> = lines
        .into_iter()
        .map(|l| TextLine {
            text: l.text,
            x: l.x,
            y: l.y,
            w: l.w,
            h: l.h,
            words: l
                .words
                .into_iter()
                .map(|w| TextWord {
                    text: w.text,
                    x: w.x,
                    y: w.y,
                    w: w.w,
                    h: w.h,
                })
                .collect(),
        })
        .collect();
    let mut pages = state.pages.lock().unwrap_or_else(|e| e.into_inner());
    if pages.0.insert(path.clone(), lines.clone()).is_none() {
        pages.1.push_back(path);
    }
    while pages.1.len() > CACHE_LIMIT {
        if let Some(old) = pages.1.pop_front() {
            pages.0.remove(&old);
        }
    }
    Ok(lines)
}
