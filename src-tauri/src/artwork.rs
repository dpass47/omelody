//! Explicit, user-triggered remote artwork fallback.
//!
//! Normal scanning is offline. This module only contacts the public iTunes
//! Search API when the user chooses "Fetch missing artwork" in settings.

use std::time::Duration;

use reqwest::Client;
use serde::{Deserialize, Serialize};

use crate::{library::ArtworkCache, storage::Database};

const MAX_LOOKUPS_PER_RUN: usize = 100;

#[derive(Debug, Serialize)]
#[serde(rename_all = "camelCase")]
pub struct ArtworkFetchReport {
    pub considered: usize,
    pub downloaded: usize,
    pub unavailable: usize,
    pub failed: usize,
    pub limited: bool,
}

#[derive(Deserialize)]
#[serde(rename_all = "camelCase")]
struct SearchResponse {
    results: Vec<SearchResult>,
}

#[derive(Deserialize)]
#[serde(rename_all = "camelCase")]
struct SearchResult {
    collection_name: Option<String>,
    artist_name: Option<String>,
    artwork_url100: Option<String>,
}

pub async fn fetch_missing_artwork(
    database: Database,
    cache: ArtworkCache,
) -> Result<ArtworkFetchReport, String> {
    let albums = database
        .albums_missing_artwork()
        .map_err(|error| error.to_string())?;
    let limited = albums.len() > MAX_LOOKUPS_PER_RUN;
    let client = Client::builder()
        .timeout(Duration::from_secs(12))
        .user_agent("Omelody/0.1 local artwork fetcher")
        .build()
        .map_err(|error| format!("Could not prepare artwork lookup: {error}"))?;
    let mut report = ArtworkFetchReport {
        considered: 0,
        downloaded: 0,
        unavailable: 0,
        failed: 0,
        limited,
    };

    for album in albums.into_iter().take(MAX_LOOKUPS_PER_RUN) {
        if album.title == "Unknown album" || album.artist == "Unknown artist" {
            report.unavailable += 1;
            continue;
        }
        report.considered += 1;
        match fetch_album(&client, &album.title, &album.artist).await {
            Ok(Some((bytes, content_type))) => {
                match cache.store_remote(&bytes, content_type.as_deref()) {
                    Some(artwork) => match database.set_album_artwork(
                        &album.title,
                        &album.artist,
                        &artwork.path,
                        artwork.accent.as_deref(),
                    ) {
                        Ok(()) => report.downloaded += 1,
                        Err(error) => {
                            eprintln!("[omelody] could not save fetched artwork: {error}");
                            report.failed += 1;
                        }
                    },
                    None => report.failed += 1,
                }
            }
            Ok(None) => report.unavailable += 1,
            Err(error) => {
                eprintln!(
                    "[omelody] artwork lookup failed for {} — {}: {error}",
                    album.artist, album.title
                );
                report.failed += 1;
            }
        }
        async_std::task::sleep(Duration::from_millis(150)).await;
    }
    Ok(report)
}

async fn fetch_album(
    client: &Client,
    title: &str,
    artist: &str,
) -> Result<Option<(Vec<u8>, Option<String>)>, reqwest::Error> {
    let response = client
        .get("https://itunes.apple.com/search")
        .query(&[
            ("term", format!("{artist} {title}")),
            ("entity", "album".to_owned()),
            ("limit", "10".to_owned()),
        ])
        .send()
        .await?
        .error_for_status()?
        .json::<SearchResponse>()
        .await?;
    let title_key = normalized(title);
    let artist_key = normalized(artist);
    let result = response.results.into_iter().find(|result| {
        result
            .collection_name
            .as_deref()
            .is_some_and(|name| normalized(name) == title_key)
            && result
                .artist_name
                .as_deref()
                .is_some_and(|name| normalized(name) == artist_key)
    });
    let Some(url) = result.and_then(|result| result.artwork_url100) else {
        return Ok(None);
    };
    let url = url.replace("100x100bb", "600x600bb");
    let response = client.get(url).send().await?.error_for_status()?;
    let content_type = response
        .headers()
        .get(reqwest::header::CONTENT_TYPE)
        .and_then(|value| value.to_str().ok())
        .map(str::to_owned);
    let bytes = response.bytes().await?;
    Ok(Some((bytes.to_vec(), content_type)))
}

fn normalized(value: &str) -> String {
    value
        .chars()
        .filter(|character| character.is_alphanumeric())
        .flat_map(char::to_lowercase)
        .collect()
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn normalizes_album_search_keys_conservatively() {
        assert_eq!(normalized("The Rise & Fall"), normalized("the rise fall"));
        assert_ne!(normalized("Discovery"), normalized("Discovery (Deluxe)"));
    }
}
