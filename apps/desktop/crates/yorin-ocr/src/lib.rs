//! Live text for the manga reader: offline OCR of a page image, the desktop counterpart of iOS' VisionKit Live
//! Text. The engine is `ocrs` on the pure-Rust `rten` runtime, so it is the same on Windows, macOS and Linux and
//! needs no cloud service. Its two models (about 12 MB) are not bundled: the app downloads them once on first use
//! into its data folder ([`download`]'s URLs and checksums below) and works offline from then on.
//!
//! [`Engine::read`] decodes a page, finds text lines and words, and returns them with boxes as fractions of the
//! page (0…1), so the webview can lay a transparent, selectable text layer over the page at any zoom.

use std::path::{Path, PathBuf};

use ocrs::{ImageSource, OcrEngine, OcrEngineParams, TextItem};
use rten::Model;
use serde::Serialize;
use sha2::{Digest, Sha256};

pub const DETECTION_FILE: &str = "text-detection.onnx";
pub const RECOGNITION_FILE: &str = "text-recognition.onnx";

/// A model the app downloads, with what it must be.
pub struct ModelSpec {
    pub file: &'static str,
    pub url: &'static str,
    pub sha256: &'static str,
    pub bytes: u64,
}

/// The official ocrs models (`github.com/robertknight/ocrs-models`), as the ocrs command line tool fetches them.
pub const MODELS: [ModelSpec; 2] = [
    ModelSpec {
        file: DETECTION_FILE,
        url: "https://ocrs-models.s3-accelerate.amazonaws.com/text-detection.onnx",
        sha256: "a917b23dbd9524b465df7e922641b3ff2981623df4ded5a0234004ef2fee7cfe",
        bytes: 2_499_479,
    },
    ModelSpec {
        file: RECOGNITION_FILE,
        url: "https://ocrs-models.s3-accelerate.amazonaws.com/text-recognition.onnx",
        sha256: "86c145c2edb96c8caed5b1ebb8f44d706408922211451c309c625157dd6061c5",
        bytes: 9_713_177,
    },
];

/// Total download size in bytes.
pub fn download_size() -> u64 {
    MODELS.iter().map(|m| m.bytes).sum()
}

#[derive(Debug, thiserror::Error)]
pub enum Error {
    #[error("The text models are not downloaded yet.")]
    NoModels,
    #[error("The page could not be read as an image: {0}")]
    Image(String),
    #[error("Text recognition failed: {0}")]
    Ocr(String),
}

/// Whether `bytes` is the model `spec` names.
pub fn verify(spec: &ModelSpec, bytes: &[u8]) -> bool {
    hex(&Sha256::digest(bytes)) == spec.sha256
}

fn hex(bytes: &[u8]) -> String {
    bytes.iter().map(|b| format!("{b:02x}")).collect()
}

pub fn model_path(dir: &Path, spec: &ModelSpec) -> PathBuf {
    dir.join(spec.file)
}

/// Whether both models are in `dir`.
pub fn is_ready(dir: &Path) -> bool {
    MODELS.iter().all(|m| model_path(dir, m).is_file())
}

/// One recognised word, with its box as fractions of the page.
#[derive(Debug, Clone, PartialEq, Serialize)]
pub struct Word {
    pub text: String,
    pub x: f32,
    pub y: f32,
    pub w: f32,
    pub h: f32,
}

/// One line of text: the line's box and its words, in reading order.
#[derive(Debug, Clone, PartialEq, Serialize)]
pub struct Line {
    pub text: String,
    pub x: f32,
    pub y: f32,
    pub w: f32,
    pub h: f32,
    pub words: Vec<Word>,
}

pub struct Engine {
    engine: OcrEngine,
}

impl Engine {
    /// Loads the models from `dir`; [`Error::NoModels`] when they are not there.
    pub fn load(dir: &Path) -> Result<Engine, Error> {
        if !is_ready(dir) {
            return Err(Error::NoModels);
        }
        let load = |spec: &ModelSpec| Model::load_file(model_path(dir, spec)).map_err(|e| Error::Ocr(e.to_string()));
        let params = OcrEngineParams {
            detection_model: Some(load(&MODELS[0])?),
            recognition_model: Some(load(&MODELS[1])?),
            ..Default::default()
        };
        Ok(Engine {
            engine: OcrEngine::new(params).map_err(|e| Error::Ocr(e.to_string()))?,
        })
    }

    /// The text of an encoded page image (png, jpeg, webp, gif).
    pub fn read(&self, encoded: &[u8]) -> Result<Vec<Line>, Error> {
        let img = image::load_from_memory(encoded)
            .map_err(|e| Error::Image(e.to_string()))?
            .into_rgb8();
        self.read_rgb(img.as_raw(), img.dimensions())
    }

    /// The text of RGB pixels (row major, 3 bytes a pixel).
    pub fn read_rgb(&self, rgb: &[u8], (width, height): (u32, u32)) -> Result<Vec<Line>, Error> {
        let ocr = |e: ocrs::OcrError| Error::Ocr(e.to_string());
        let source = ImageSource::from_bytes(rgb, (width, height)).map_err(|e| Error::Image(e.to_string()))?;
        let input = self.engine.prepare_input(source).map_err(ocr)?;
        let words = self.engine.detect_words(&input).map_err(ocr)?;
        let lines = self.engine.find_text_lines(&input, &words);
        let texts = self.engine.recognize_text(&input, &lines).map_err(ocr)?;
        let (fw, fh) = (width.max(1) as f32, height.max(1) as f32);
        let frac = |r: rten_imageproc::Rect| {
            let left = r.left().max(0) as f32;
            let top = r.top().max(0) as f32;
            let w = (r.width().max(0) as f32).min(fw - left);
            let h = (r.height().max(0) as f32).min(fh - top);
            (left / fw, top / fh, w / fw, h / fh)
        };
        let mut out = Vec::new();
        for line in texts.iter().flatten() {
            let text = line.to_string();
            // Filter likely spurious detections, as the ocrs tool does.
            if text.trim().chars().count() < 2 {
                continue;
            }
            let (x, y, w, h) = frac(line.bounding_rect());
            let words = line
                .words()
                .map(|word| {
                    let (x, y, w, h) = frac(word.bounding_rect());
                    Word {
                        text: word.to_string(),
                        x,
                        y,
                        w,
                        h,
                    }
                })
                .collect();
            out.push(Line {
                text,
                x,
                y,
                w,
                h,
                words,
            });
        }
        // Reading order: top to bottom (a line is placed by its middle), left to right on a tie.
        out.sort_by(|a, b| {
            (a.y + a.h / 2.0)
                .total_cmp(&(b.y + b.h / 2.0))
                .then(a.x.total_cmp(&b.x))
        });
        Ok(out)
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    /// 5x7 glyphs for the test page, one string of 7 rows per letter.
    fn glyph(c: char) -> [&'static str; 7] {
        match c {
            'H' => ["X...X", "X...X", "X...X", "XXXXX", "X...X", "X...X", "X...X"],
            'E' => ["XXXXX", "X....", "X....", "XXXX.", "X....", "X....", "XXXXX"],
            'L' => ["X....", "X....", "X....", "X....", "X....", "X....", "XXXXX"],
            'O' => [".XXX.", "X...X", "X...X", "X...X", "X...X", "X...X", ".XXX."],
            'W' => ["X...X", "X...X", "X...X", "X.X.X", "X.X.X", "XX.XX", "X...X"],
            'R' => ["XXXX.", "X...X", "X...X", "XXXX.", "X.X..", "X..X.", "X...X"],
            'D' => ["XXXX.", "X...X", "X...X", "X...X", "X...X", "X...X", "XXXX."],
            _ => [".....", ".....", ".....", ".....", ".....", ".....", "....."],
        }
    }

    /// A white page with `text` in black block letters, `scale` pixels a dot, at (40, 40).
    fn page(text: &str, scale: usize) -> (Vec<u8>, (u32, u32)) {
        let (w, h) = (text.len() * 6 * scale + 80, 7 * scale + 80);
        let mut rgb = vec![255u8; w * h * 3];
        for (i, c) in text.chars().enumerate() {
            for (row, line) in glyph(c).iter().enumerate() {
                for (col, dot) in line.chars().enumerate() {
                    if dot != 'X' {
                        continue;
                    }
                    for dy in 0..scale {
                        for dx in 0..scale {
                            let x = 40 + (i * 6 + col) * scale + dx;
                            let y = 40 + row * scale + dy;
                            let o = (y * w + x) * 3;
                            rgb[o..o + 3].fill(0);
                        }
                    }
                }
            }
        }
        // Soften the hard pixel edges, as a scanned page's are.
        let mut soft = rgb.clone();
        for y in 1..h - 1 {
            for x in 1..w - 1 {
                for c in 0..3 {
                    let mut sum = 0u32;
                    for (dy, dx) in (0..3).flat_map(|a| (0..3).map(move |b| (a, b))) {
                        sum += rgb[((y + dy - 1) * w + x + dx - 1) * 3 + c] as u32;
                    }
                    soft[(y * w + x) * 3 + c] = (sum / 9) as u8;
                }
            }
        }
        (soft, (w as u32, h as u32))
    }

    #[test]
    fn model_checksums_are_well_formed() {
        for m in &MODELS {
            assert_eq!(m.sha256.len(), 64);
            assert!(m.sha256.bytes().all(|b| b.is_ascii_hexdigit()));
            assert!(m.url.starts_with("https://"));
        }
        assert_eq!(download_size(), 12_212_656);
        assert!(!verify(&MODELS[0], b"not the model"));
    }

    #[test]
    fn no_models_is_reported() {
        let dir = std::env::temp_dir().join("yorin-ocr-none");
        assert!(!is_ready(&dir));
        assert!(matches!(Engine::load(&dir), Err(Error::NoModels)));
    }

    /// Needs the models: `YORIN_OCR_MODELS=<dir with the two .onnx files>`; skipped without them.
    #[test]
    fn reads_a_generated_page() {
        let Some(dir) = std::env::var_os("YORIN_OCR_MODELS").map(PathBuf::from) else {
            eprintln!("skipped: set YORIN_OCR_MODELS to a folder with the ocrs models");
            return;
        };
        let engine = Engine::load(&dir).expect("models load");
        let (rgb, size) = page("HELLO WORLD", 5);
        let lines = engine.read_rgb(&rgb, size).expect("reads");
        let text: String = lines
            .iter()
            .map(|l| l.text.to_uppercase())
            .collect::<Vec<_>>()
            .join(" ");
        eprintln!("recognised: {text:?}");
        assert!(text.contains("HELLO"), "got {text:?}");
        assert!(text.contains("WORLD"), "got {text:?}");
        let line = &lines[0];
        // The line sits where it was drawn: left part of the page, fractions inside 0..1.
        assert!(line.x > 0.0 && line.x + line.w <= 1.0 && line.y > 0.0 && line.y + line.h <= 1.0);
        assert!(!line.words.is_empty());
    }
}
