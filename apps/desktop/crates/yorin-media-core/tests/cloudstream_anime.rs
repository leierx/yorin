//! `contracts/fixtures/cloudstream-anime` (iOS `CloudStreamModesTests`/`CloudStreamAnimeMatchTests` and Android
//! `CloudStreamModesTest` check the same cases).

use std::path::PathBuf;

use serde_json::Value;
use yorin_media_core::cloudstream_anime::{self, Candidate, Serves};

fn fixture() -> Value {
    let path =
        PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("../../../../contracts/fixtures/cloudstream-anime/cases.json");
    serde_json::from_slice(&std::fs::read(&path).unwrap()).unwrap()
}

fn strings(v: &Value) -> Vec<String> {
    v.as_array()
        .into_iter()
        .flatten()
        .filter_map(|s| s.as_str().map(str::to_string))
        .collect()
}

#[test]
fn every_modes_case() {
    let cases = fixture()["modes"].as_array().unwrap().clone();
    assert!(cases.len() >= 10);
    for case in cases {
        let types = case["types"].as_array().map(|_| strings(&case["types"]));
        let expect = Serves {
            anime: case["anime"].as_bool().unwrap(),
            movies_tv: case["moviesTV"].as_bool().unwrap(),
        };
        assert_eq!(cloudstream_anime::serves(types.as_deref()), expect, "{}", case["name"]);
    }
}

#[test]
fn every_match_case() {
    let cases = fixture()["matches"].as_array().unwrap().clone();
    assert!(cases.len() >= 10);
    for case in cases {
        let candidates: Vec<Candidate> = case["candidates"]
            .as_array()
            .unwrap()
            .iter()
            .map(|c| Candidate {
                id: c["id"].as_str().unwrap().to_string(),
                kind: c["type"].as_str().unwrap_or_default().to_string(),
                name: c["name"].as_str().unwrap_or_default().to_string(),
                year: c["year"].as_i64(),
            })
            .collect();
        let found = cloudstream_anime::best(&strings(&case["titles"]), case["year"].as_i64(), &candidates);
        assert_eq!(
            found.map(|c| c.id.as_str()),
            case["expect"].as_str(),
            "{}",
            case["name"]
        );
    }
}

#[test]
fn the_chosen_extension_is_asked_first() {
    let ids = |v: &[&str]| v.iter().map(|s| s.to_string()).collect::<Vec<_>>();
    let c = "c".to_string();
    let x = "x".to_string();
    assert_eq!(
        cloudstream_anime::ordered(&ids(&["a", "b", "c"]), Some(&c)),
        ids(&["c", "a", "b"])
    );
    assert_eq!(
        cloudstream_anime::ordered(&ids(&["a", "b"]), Some(&x)),
        ids(&["x", "a", "b"])
    );
    assert_eq!(cloudstream_anime::ordered(&ids(&["a", "b"]), None), ids(&["a", "b"]));
}
