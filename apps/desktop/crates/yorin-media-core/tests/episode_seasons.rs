//! `contracts/fixtures/episode-seasons` (iOS `EpisodeSeasonInferenceTests` and Android `EpisodeSeasonInferenceTest`
//! check the same cases).

use std::path::PathBuf;

use serde_json::Value;
use yorin_media_core::episode_seasons::{self, Entry};

fn fixture() -> Value {
    let path =
        PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("../../../../contracts/fixtures/episode-seasons/cases.json");
    serde_json::from_slice(&std::fs::read(&path).unwrap()).unwrap()
}

#[test]
fn every_case() {
    let cases = fixture()["cases"].as_array().unwrap().clone();
    assert!(cases.len() >= 10);
    for case in cases {
        let entries: Vec<Entry> = case["episodes"]
            .as_array()
            .unwrap()
            .iter()
            .map(|e| Entry {
                title: e["title"].as_str().map(str::to_string),
                number: e["number"].as_f64().unwrap(),
                season: e["season"].as_f64(),
            })
            .collect();
        let expect: Vec<f64> = case["expect"]
            .as_array()
            .unwrap()
            .iter()
            .map(|v| v.as_f64().unwrap())
            .collect();
        assert_eq!(episode_seasons::seasons(&entries), expect, "{}", case["name"]);
    }
}

#[test]
fn season_named() {
    for pair in fixture()["seasonNamed"].as_array().unwrap() {
        let name = pair[0].as_str().unwrap();
        assert_eq!(episode_seasons::season_named(name), pair[1].as_f64(), "{name}");
    }
}
