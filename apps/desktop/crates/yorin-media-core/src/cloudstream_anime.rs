//! CloudStream extensions on the Yorin server (managed Stremio add-ons) in Anime and in Movies & TV
//! (`contracts/fixtures/cloudstream-anime`; iOS `CloudStreamModes`/`CloudStreamAnimeMatch`, Android
//! `CloudStreamModes.kt`).
//!
//! - [`serves`]: which Browse modes an extension belongs to from its `tvTypes`. All anime types (Anime, AnimeMovie,
//!   OVA): Anime only. Mixed: both. No anime type, or unknown types: Movies & TV only.
//! - [`best`]: "Watching from" an extension, which of its search results is the anime. Its ids are its own, so the
//!   match is strict: the name must score [`titles::MATCH_ACCEPT`] against one of the anime's titles (a different
//!   season number caps the score), and a year known on both sides must be within a year.

use serde::Serialize;

use crate::titles;

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize)]
#[serde(rename_all = "camelCase")]
pub struct Serves {
    pub anime: bool,
    pub movies_tv: bool,
}

/// Anime, AnimeMovie and OVA are anime types.
pub fn is_anime_type(kind: &str) -> bool {
    let lowered = kind.to_lowercase();
    lowered.contains("anime") || lowered == "ova"
}

pub fn serves(types: Option<&[String]>) -> Serves {
    let Some(types) = types.filter(|t| !t.is_empty()) else {
        return Serves {
            anime: false,
            movies_tv: true,
        };
    };
    let anime = types.iter().any(|t| is_anime_type(t));
    let other = types.iter().any(|t| !is_anime_type(t));
    Serves {
        anime,
        movies_tv: other || !anime,
    }
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Candidate {
    pub id: String,
    pub kind: String,
    pub name: String,
    pub year: Option<i64>,
}

pub fn score(candidate: &Candidate, titles: &[String]) -> i32 {
    titles
        .iter()
        .map(|t| titles::score(t, &candidate.name))
        .max()
        .unwrap_or(0)
}

/// The CloudStream extension an anime was switched to ("Watching from") is asked for the episode's streams first, even
/// when its manifest wouldn't claim the id: `ids` with `chosen` first, added when the usual selection left it out.
pub fn ordered<T: PartialEq + Clone>(ids: &[T], chosen: Option<&T>) -> Vec<T> {
    match chosen {
        None => ids.to_vec(),
        Some(c) => std::iter::once(c.clone())
            .chain(ids.iter().filter(|i| *i != c).cloned())
            .collect(),
    }
}

/// The best candidate at or above the accept score; the first wins a tie (the extension's own order).
pub fn best<'a>(titles: &[String], year: Option<i64>, candidates: &'a [Candidate]) -> Option<&'a Candidate> {
    let mut best: Option<(&Candidate, i32)> = None;
    for candidate in candidates {
        if let (Some(ours), Some(theirs)) = (year, candidate.year) {
            if (ours - theirs).abs() > 1 {
                continue;
            }
        }
        let s = score(candidate, titles);
        if s >= titles::MATCH_ACCEPT && s > best.map_or(0, |b| b.1) {
            best = Some((candidate, s));
        }
    }
    best.map(|b| b.0)
}
