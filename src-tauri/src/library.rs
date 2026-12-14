use std::{
    collections::{HashMap, HashSet},
    path::{Path, PathBuf},
};

use image::{ImageReader, Limits};
use lofty::{
    file::AudioFile,
    picture::{MimeType, PictureType},
    prelude::{Accessor, TaggedFileExt},
    probe::Probe,
};
use serde::Serialize;
use sha2::{Digest, Sha256};
use thiserror::Error;
use walkdir::WalkDir;

const SUPPORTED_EXTENSIONS: &[&str] = &[
    "aac", "aiff", "alac", "ape", "flac", "m4a", "m4b", "mp3", "oga", "ogg", "opus", "wav", "wma",
];
const MAX_ARTWORK_BYTES: usize = 20 * 1024 * 1024;
const SIDECAR_ARTWORK_NAMES: &[&str] = &["cover", "folder", "front", "album"];

#[derive(Debug, Clone)]
pub struct ScannedTrack {
    pub path: String,
    pub title: String,
    pub artist: Option<String>,
    pub album: Option<String>,
    pub duration_seconds: Option<i64>,
    pub file_size: i64,
    pub modified_at: Option<i64>,
    pub artwork_path: Option<String>,
    pub artwork_accent: Option<String>,
}

#[derive(Clone)]
pub struct ArtworkCache {
    directory: PathBuf,
}

impl ArtworkCache {
    pub fn new(directory: PathBuf) -> Self {
        Self { directory }
    }

    fn store(&self, tagged: &lofty::file::TaggedFile) -> Option<Artwork> {
        let pictures = tagged.tags().iter().flat_map(|tag| tag.pictures());
        let picture = pictures
            .clone()
            .find(|picture| picture.pic_type() == PictureType::CoverFront)
            .or_else(|| tagged.tags().iter().flat_map(|tag| tag.pictures()).next())?;
        let extension = match picture.mime_type()? {
            MimeType::Jpeg => "jpg",
            MimeType::Png => "png",
            MimeType::Gif => "gif",
            _ => return None,
        };
        self.store_bytes(picture.data(), extension, MAX_ARTWORK_BYTES)
    }

    fn store_sidecar(&self, audio_path: &Path) -> Option<Artwork> {
        let directory = audio_path.parent()?;
        let entries = std::fs::read_dir(directory).ok()?;
        for entry in entries.flatten() {
            let path = entry.path();
            let Some(stem) = path
                .file_stem()
                .and_then(|stem| stem.to_str())
                .map(str::to_ascii_lowercase)
            else {
                continue;
            };
            let Some(extension) = path
                .extension()
                .and_then(|extension| extension.to_str())
                .map(str::to_ascii_lowercase)
            else {
                continue;
            };
            if SIDECAR_ARTWORK_NAMES.contains(&stem.as_str())
                && matches!(extension.as_str(), "jpg" | "jpeg" | "png" | "gif")
                && let Ok(data) = std::fs::read(path)
            {
                let extension = if extension == "jpeg" {
                    "jpg"
                } else {
                    &extension
                };
                if let Some(artwork) = self.store_bytes(&data, extension, MAX_ARTWORK_BYTES) {
                    return Some(artwork);
                }
            }
        }
        None
    }

    pub fn store_remote(&self, data: &[u8], content_type: Option<&str>) -> Option<Artwork> {
        let extension = match content_type.unwrap_or_default().split(';').next()?.trim() {
            "image/jpeg" | "image/jpg" => "jpg",
            "image/png" => "png",
            "image/gif" => "gif",
            _ => return None,
        };
        self.store_bytes(data, extension, MAX_ARTWORK_BYTES)
    }

    fn store_bytes(&self, data: &[u8], extension: &str, max_bytes: usize) -> Option<Artwork> {
        if data.is_empty() || data.len() > max_bytes {
            return None;
        }
        let digest = Sha256::digest(data);
        let path = self.directory.join(format!("{digest:x}.{extension}"));
        if !path.exists()
            && let Err(error) =
                std::fs::create_dir_all(&self.directory).and_then(|_| std::fs::write(&path, data))
        {
            eprintln!("[omelody] could not cache embedded artwork: {error}");
            return None;
        }
        Some(Artwork {
            path: path.display().to_string(),
            accent: artwork_accent(data),
        })
    }
}

pub struct Artwork {
    pub path: String,
    pub accent: Option<String>,
}

fn artwork_accent(data: &[u8]) -> Option<String> {
    let mut reader = ImageReader::new(std::io::Cursor::new(data))
        .with_guessed_format()
        .ok()?;
    let mut limits = Limits::default();
    limits.max_alloc = Some(64 * 1024 * 1024);
    reader.limits(limits);
    let pixels = reader.decode().ok()?.thumbnail(32, 32).to_rgb8();
    let count = pixels.pixels().count() as u64;
    if count == 0 {
        return None;
    }
    let (red, green, blue) = pixels
        .pixels()
        .fold((0_u64, 0_u64, 0_u64), |(r, g, b), pixel| {
            (
                r + pixel[0] as u64,
                g + pixel[1] as u64,
                b + pixel[2] as u64,
            )
        });
    Some(format!(
        "#{:02x}{:02x}{:02x}",
        red / count,
        green / count,
        blue / count
    ))
}

#[derive(Debug, Serialize)]
#[serde(rename_all = "camelCase")]
pub struct ScanReport {
    pub root: String,
    pub discovered: usize,
    pub indexed: usize,
    pub skipped: usize,
    pub warnings: Vec<String>,
}

pub struct ScanResult {
    pub tracks: Vec<ScannedTrack>,
    pub report: ScanReport,
}

#[derive(Debug, Error)]
pub enum LibraryError {
    #[error("The selected music folder does not exist or is not a directory: {}", .0.display())]
    InvalidRoot(PathBuf),
}

pub fn scan_folder(root: &Path, artwork: &ArtworkCache) -> Result<ScanResult, LibraryError> {
    scan_folder_with_cache(root, &HashMap::new(), artwork)
}

/// Scans a source without re-reading embedded tags for files whose canonical path,
/// size, and modification time still match the last successful source scan.
pub fn scan_folder_with_cache(
    root: &Path,
    cached: &HashMap<String, ScannedTrack>,
    artwork: &ArtworkCache,
) -> Result<ScanResult, LibraryError> {
    if !root.is_dir() {
        return Err(LibraryError::InvalidRoot(root.to_path_buf()));
    }
    let mut tracks = Vec::new();
    let mut warnings = Vec::new();
    let mut discovered: usize = 0;
    let mut paths = HashSet::new();

    for entry in WalkDir::new(root).follow_links(false).into_iter() {
        let entry = match entry {
            Ok(entry) => entry,
            Err(error) => {
                warnings.push(error.to_string());
                continue;
            }
        };
        if !entry.file_type().is_file() || !is_supported(entry.path()) {
            continue;
        }
        discovered += 1;
        let metadata = match std::fs::metadata(entry.path()) {
            Ok(metadata) => metadata,
            Err(error) => {
                warnings.push(format!("{}: {error}", entry.path().display()));
                continue;
            }
        };
        let path = match entry.path().canonicalize() {
            Ok(path) => path.display().to_string(),
            Err(error) => {
                warnings.push(format!("{}: {error}", entry.path().display()));
                continue;
            }
        };
        let modified_at = modified_at(&metadata);
        let cached_track = cached.get(&path).filter(|track| {
            modified_at.is_some()
                && track.file_size == metadata.len() as i64
                && track.modified_at == modified_at
                // A track without cached art may acquire a sidecar cover after
                // its audio bytes were indexed, so reread it on reconciliation.
                && track.artwork_path.is_some()
        });
        let result = match cached_track {
            Some(track) => Ok(track.clone()),
            None => read_track(entry.path(), path, metadata, artwork),
        };
        match result {
            Ok(track) if paths.insert(track.path.clone()) => tracks.push(track),
            Ok(_) => {}
            Err(error) => warnings.push(format!("{}: {error}", entry.path().display())),
        }
    }
    tracks.sort_by_key(|track| track.title.to_lowercase());
    let indexed = tracks.len();
    let skipped = discovered.saturating_sub(indexed);
    Ok(ScanResult {
        tracks,
        report: ScanReport {
            root: root.display().to_string(),
            discovered,
            indexed,
            skipped,
            warnings,
        },
    })
}

fn is_supported(path: &Path) -> bool {
    path.extension()
        .and_then(|extension| extension.to_str())
        .is_some_and(|extension| {
            SUPPORTED_EXTENSIONS.contains(&extension.to_ascii_lowercase().as_str())
        })
}

fn read_track(
    path: &Path,
    canonical_path: String,
    metadata: std::fs::Metadata,
    artwork: &ArtworkCache,
) -> Result<ScannedTrack, Box<dyn std::error::Error + Send + Sync>> {
    let tagged = Probe::open(path)?.read()?;
    let tag = tagged.primary_tag().or_else(|| tagged.first_tag());
    let fallback_title = path
        .file_stem()
        .and_then(|name| name.to_str())
        .unwrap_or("Unknown title")
        .to_owned();
    let title = tag
        .and_then(|tag| tag.title())
        .map(|value| value.into_owned())
        .filter(|value| !value.trim().is_empty())
        .unwrap_or(fallback_title);
    let artist = tag
        .and_then(|tag| tag.artist())
        .map(|value| value.into_owned())
        .filter(|value| !value.trim().is_empty());
    let album = tag
        .and_then(|tag| tag.album())
        .map(|value| value.into_owned())
        .filter(|value| !value.trim().is_empty());
    let artwork = artwork
        .store(&tagged)
        .or_else(|| artwork.store_sidecar(path));
    Ok(ScannedTrack {
        path: canonical_path,
        title,
        artist,
        album,
        duration_seconds: Some(tagged.properties().duration().as_secs() as i64),
        file_size: metadata.len() as i64,
        modified_at: modified_at(&metadata),
        artwork_path: artwork.as_ref().map(|artwork| artwork.path.clone()),
        artwork_accent: artwork.and_then(|artwork| artwork.accent),
    })
}

fn modified_at(metadata: &std::fs::Metadata) -> Option<i64> {
    metadata
        .modified()
        .ok()
        .and_then(|time| time.duration_since(std::time::UNIX_EPOCH).ok())
        .map(|duration| duration.as_nanos() as i64)
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::fs;

    #[test]
    fn recognizes_supported_extensions_case_insensitively() {
        assert!(is_supported(Path::new("record.FLAC")));
        assert!(is_supported(Path::new("record.opus")));
        assert!(!is_supported(Path::new("cover.jpg")));
    }

    #[test]
    fn scan_ignores_non_audio_files_without_modifying_them() {
        let directory = tempfile::tempdir().unwrap();
        let artwork = ArtworkCache::new(directory.path().join("artwork"));
        let image = directory.path().join("cover.jpg");
        fs::write(&image, b"unmodified").unwrap();
        let result = scan_folder(directory.path(), &artwork).unwrap();
        assert_eq!(result.report.discovered, 0);
        assert_eq!(fs::read(image).unwrap(), b"unmodified");
    }

    #[test]
    fn scan_indexes_a_real_supported_audio_container() {
        let directory = tempfile::tempdir().unwrap();
        let artwork = ArtworkCache::new(directory.path().join("artwork"));
        let wave = directory.path().join("quiet-intro.wav");
        // A valid, empty PCM WAV container. The scanner only reads it; it never writes it.
        let mut bytes = Vec::new();
        bytes.extend_from_slice(b"RIFF");
        bytes.extend_from_slice(&38_u32.to_le_bytes());
        bytes.extend_from_slice(b"WAVEfmt ");
        bytes.extend_from_slice(&16_u32.to_le_bytes());
        bytes.extend_from_slice(&1_u16.to_le_bytes());
        bytes.extend_from_slice(&1_u16.to_le_bytes());
        bytes.extend_from_slice(&44_100_u32.to_le_bytes());
        bytes.extend_from_slice(&88_200_u32.to_le_bytes());
        bytes.extend_from_slice(&2_u16.to_le_bytes());
        bytes.extend_from_slice(&16_u16.to_le_bytes());
        bytes.extend_from_slice(b"data");
        bytes.extend_from_slice(&2_u32.to_le_bytes());
        bytes.extend_from_slice(&0_i16.to_le_bytes());
        fs::write(&wave, &bytes).unwrap();

        let result = scan_folder(directory.path(), &artwork).unwrap();
        assert_eq!(result.report.indexed, 1);
        assert_eq!(result.tracks[0].title, "quiet-intro");
        assert_eq!(fs::read(wave).unwrap(), bytes);
    }

    #[test]
    fn incremental_scan_reuses_unchanged_track_metadata() {
        let directory = tempfile::tempdir().unwrap();
        let artwork = ArtworkCache::new(directory.path().join("artwork"));
        let wave = directory.path().join("quiet-intro.wav");
        let mut bytes = Vec::new();
        bytes.extend_from_slice(b"RIFF");
        bytes.extend_from_slice(&38_u32.to_le_bytes());
        bytes.extend_from_slice(b"WAVEfmt ");
        bytes.extend_from_slice(&16_u32.to_le_bytes());
        bytes.extend_from_slice(&1_u16.to_le_bytes());
        bytes.extend_from_slice(&1_u16.to_le_bytes());
        bytes.extend_from_slice(&44_100_u32.to_le_bytes());
        bytes.extend_from_slice(&88_200_u32.to_le_bytes());
        bytes.extend_from_slice(&2_u16.to_le_bytes());
        bytes.extend_from_slice(&16_u16.to_le_bytes());
        bytes.extend_from_slice(b"data");
        bytes.extend_from_slice(&2_u32.to_le_bytes());
        bytes.extend_from_slice(&0_i16.to_le_bytes());
        fs::write(&wave, &bytes).unwrap();
        let initial = scan_folder(directory.path(), &artwork)
            .unwrap()
            .tracks
            .remove(0);
        let mut cached = HashMap::new();
        let mut cached_track = initial.clone();
        cached_track.title = "Cached title".into();
        cached_track.artwork_path = Some("/cache/cover.jpg".into());
        cached.insert(cached_track.path.clone(), cached_track);

        let unchanged = scan_folder_with_cache(directory.path(), &cached, &artwork).unwrap();
        assert_eq!(unchanged.tracks[0].title, "Cached title");
        fs::write(&wave, [bytes, vec![0]].concat()).unwrap();
        let changed = scan_folder_with_cache(directory.path(), &cached, &artwork).unwrap();
        assert_eq!(changed.tracks[0].title, "quiet-intro");
    }

    #[test]
    fn artwork_cache_writes_only_app_owned_hashed_files() {
        let directory = tempfile::tempdir().unwrap();
        let artwork = ArtworkCache::new(directory.path().join("artwork"));
        let mut output = std::io::Cursor::new(Vec::new());
        image::DynamicImage::ImageRgb8(image::RgbImage::from_pixel(1, 1, image::Rgb([32, 64, 96])))
            .write_to(&mut output, image::ImageFormat::Png)
            .unwrap();
        let bytes = output.into_inner();
        let cached = artwork.store_bytes(&bytes, "png", 1024).unwrap();
        assert!(Path::new(&cached.path).starts_with(directory.path()));
        assert_eq!(fs::read(&cached.path).unwrap(), bytes);
        assert_eq!(cached.accent.as_deref(), Some("#204060"));
        assert_eq!(
            artwork.store_bytes(&bytes, "png", 1024).unwrap().path,
            cached.path
        );
        let audio = directory.path().join("song.flac");
        fs::write(&audio, b"media is never modified").unwrap();
        fs::write(directory.path().join("cover.png"), &bytes).unwrap();
        assert!(artwork.store_sidecar(&audio).is_some());
        assert!(artwork.store_bytes(&[0; 5], "jpg", 4).is_none());
    }
}
