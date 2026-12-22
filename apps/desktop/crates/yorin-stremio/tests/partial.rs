//! Engine-served add-ons: the longer stream timeout and the `"partial": true` flag of a streams answer.

use std::{
    sync::{Arc, Mutex},
    time::Duration,
};

use yorin_stremio::{
    client::{stream_timeout_for, ENGINE_STREAM_TIMEOUT, STREAM_TIMEOUT},
    models::{streams_partial, Ref},
    AddonRef, BoxFuture, Fetch, Manifest, StremioClient,
};

struct Stub {
    body: &'static str,
    timeouts: Mutex<Vec<Duration>>,
}

impl Fetch for Stub {
    fn get(&self, _url: &str, timeout: Duration) -> BoxFuture<Result<(u16, Vec<u8>), String>> {
        self.timeouts.lock().unwrap().push(timeout);
        let body = self.body.as_bytes().to_vec();
        Box::pin(async move { Ok((200, body)) })
    }
}

fn addon() -> AddonRef {
    let m =
        Manifest::parse(br#"{"id":"x","version":"1","name":"X","resources":["stream"],"types":["movie"]}"#).unwrap();
    AddonRef::new("https://a.example/manifest.json", m, true, 0)
}

#[test]
fn engine_add_ons_wait_a_minute_others_unchanged() {
    assert_eq!(stream_timeout_for(true, STREAM_TIMEOUT), ENGINE_STREAM_TIMEOUT);
    assert_eq!(ENGINE_STREAM_TIMEOUT, Duration::from_secs(60));
    assert_eq!(stream_timeout_for(false, STREAM_TIMEOUT), STREAM_TIMEOUT);
    assert_eq!(
        stream_timeout_for(false, Duration::from_secs(10)),
        Duration::from_secs(10)
    );
}

#[test]
fn partial_flag_parses() {
    assert!(streams_partial(br#"{"streams":[],"partial":true}"#));
    assert!(!streams_partial(br#"{"streams":[],"partial":false}"#));
    assert!(!streams_partial(br#"{"streams":[]}"#));
    assert!(!streams_partial(br#"{"streams":[],"partial":"yes"}"#));
    assert!(!streams_partial(b"nope"));
}

#[tokio::test]
async fn partial_answers_are_flagged_and_use_the_given_timeout() {
    let stub = Arc::new(Stub {
        body: r#"{"streams":[{"url":"https://v.example/a.mp4","name":"A"}],"partial":true}"#,
        timeouts: Mutex::new(vec![]),
    });
    let client = StremioClient::new(stub.clone(), None);
    let out = client
        .streams_for_within(vec![(addon(), Ref::new("movie", "tt1"))], ENGINE_STREAM_TIMEOUT)
        .await;
    let r = out[0].value.as_ref().unwrap();
    assert!(r.partial);
    assert_eq!(r.playable.len(), 1);
    assert_eq!(stub.timeouts.lock().unwrap().as_slice(), [ENGINE_STREAM_TIMEOUT]);

    let complete = Arc::new(Stub {
        body: r#"{"streams":[]}"#,
        timeouts: Mutex::new(vec![]),
    });
    let out = StremioClient::new(complete, None)
        .streams_for(vec![(addon(), Ref::new("movie", "tt1"))])
        .await;
    assert!(!out[0].value.as_ref().unwrap().partial);
}
