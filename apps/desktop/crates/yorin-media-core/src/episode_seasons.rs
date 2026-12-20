//! Which season each episode of an anime source's flat list belongs to (iOS `EpisodeSeasonInference`, Android
//! `EpisodeSeasonInference`, checked against `contracts/fixtures/episode-seasons`), so the title page shows the
//! season picker as a Movies & TV show does. A source that gives season numbers is trusted; otherwise "S2E5",
//! "Season 2" or "2x05" in the names, then a restart in the numbering. Nothing found, or a single season, gives
//! [`UNSET`] for every episode.

use std::collections::HashSet;
use std::sync::LazyLock;

use regex::Regex;

/// The stored value of "no season" (`media_episode.season_number`).
pub const UNSET: f64 = -1.0;

/// One episode of the source's list.
#[derive(Debug, Clone, PartialEq)]
pub struct Entry {
    pub title: Option<String>,
    pub number: f64,
    /// The season the source itself gave, if any.
    pub season: Option<f64>,
}

/// One season number per entry, in the same order ([`UNSET`] when the list is one season).
pub fn seasons(entries: &[Entry]) -> Vec<f64> {
    let none = vec![UNSET; entries.len()];
    if entries.len() <= 1 {
        return none;
    }
    let found = from_source(entries)
        .or_else(|| from_names(entries))
        .or_else(|| from_restarts(entries));
    match found {
        Some(found) if found.iter().map(|s| s.to_bits()).collect::<HashSet<_>>().len() > 1 => found,
        _ => none,
    }
}

fn from_source(entries: &[Entry]) -> Option<Vec<f64>> {
    let given = |e: &Entry| e.season.filter(|s| *s >= 0.0);
    entries
        .iter()
        .any(|e| given(e).is_some())
        .then(|| entries.iter().map(|e| given(e).unwrap_or(1.0)).collect())
}

static PATTERNS: LazyLock<[Regex; 3]> = LazyLock::new(|| {
    [
        Regex::new(r"(?i)\bS(\d{1,2})\s*[ .·:-]?\s*E(?:P)?\s*\d").unwrap(),
        Regex::new(r"(?i)\bseason\s*(\d{1,2})\b").unwrap(),
        Regex::new(r"\b(\d{1,2})x\d{1,3}\b").unwrap(),
    ]
});

/// The season a name gives ("S2E5", "Season 2", "2x05"), if any.
pub fn season_named(title: &str) -> Option<f64> {
    PATTERNS.iter().find_map(|p| {
        p.captures(title)
            .and_then(|c| c.get(1))
            .and_then(|m| m.as_str().parse().ok())
    })
}

/// Every episode must say its season, or follow one that does (the list's first or last must).
fn from_names(entries: &[Entry]) -> Option<Vec<f64>> {
    let named: Vec<Option<f64>> = entries
        .iter()
        .map(|e| e.title.as_deref().and_then(season_named))
        .collect();
    let count = named.iter().flatten().count();
    let ends = named.first().copied().flatten().is_some() || named.last().copied().flatten().is_some();
    if !ends || count * 2 < entries.len() {
        return None;
    }
    // Names that start late: the leading ones belong to the first season named.
    let first = named.iter().flatten().next().copied().unwrap_or(1.0);
    let mut previous = None;
    Some(
        named
            .iter()
            .map(|value| {
                previous = value.or(previous);
                previous.unwrap_or(first)
            })
            .collect(),
    )
}

/// A numbering that starts over. Lists run oldest or newest first; each run needs three episodes, and a list that has
/// Sub and Dub copies of the same episodes is not seasons.
fn from_restarts(entries: &[Entry]) -> Option<Vec<f64>> {
    let titles = entries
        .iter()
        .filter_map(|e| e.title.as_deref())
        .collect::<Vec<_>>()
        .join(" ")
        .to_lowercase();
    if titles.contains("dub") || titles.contains("(sub") {
        return None;
    }
    let numbers: Vec<f64> = entries.iter().map(|e| e.number).collect();
    let (mut up, mut down) = (0, 0);
    for pair in numbers.windows(2) {
        if pair[1] > pair[0] {
            up += 1;
        } else if pair[1] < pair[0] {
            down += 1;
        }
    }
    let ascending = up >= down;
    let mut runs: Vec<Vec<usize>> = vec![vec![0]];
    for i in 1..numbers.len() {
        let restart = if ascending {
            numbers[i] <= numbers[i - 1]
        } else {
            numbers[i] >= numbers[i - 1]
        };
        if restart {
            runs.push(vec![i]);
        } else if let Some(run) = runs.last_mut() {
            run.push(i);
        }
    }
    if runs.len() < 2 || runs.iter().any(|r| r.len() < 3) {
        return None;
    }
    let mut result = vec![UNSET; entries.len()];
    let total = runs.len();
    for (position, run) in runs.iter().enumerate() {
        let season = if ascending { position + 1 } else { total - position } as f64;
        for &i in run {
            result[i] = season;
        }
    }
    Some(result)
}
