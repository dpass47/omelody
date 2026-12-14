use std::{
    collections::HashMap,
    path::{Path, PathBuf},
};

use rusqlite::{Connection, OptionalExtension, params};
use serde::Serialize;
use thiserror::Error;

use crate::library::ScannedTrack;

#[derive(Clone)]
pub struct Database {
    path: PathBuf,
}

#[derive(Debug, Clone, Serialize)]
#[serde(rename_all = "camelCase")]
pub struct Track {
    pub id: i64,
    pub path: String,
    pub title: String,
    pub artist: Option<String>,
    pub album: Option<String>,
    pub duration_seconds: Option<i64>,
    pub artwork_path: Option<String>,
    pub artwork_accent: Option<String>,
}

#[derive(Debug, Serialize)]
#[serde(rename_all = "camelCase")]
pub struct LibrarySummary {
    pub root: Option<String>,
    pub tracks: Vec<Track>,
    pub sources: Vec<LibrarySource>,
}

#[derive(Debug, Clone, Serialize)]
#[serde(rename_all = "camelCase")]
pub struct LibrarySource {
    pub id: i64,
    pub path: String,
    pub track_count: i64,
    pub last_scan_at: Option<i64>,
}

#[derive(Debug, Clone, Serialize)]
#[serde(rename_all = "camelCase")]
pub struct Album {
    pub title: String,
    pub artist: String,
    pub track_count: i64,
    pub total_duration_seconds: i64,
    pub artwork_path: Option<String>,
    pub artwork_accent: Option<String>,
}

#[derive(Debug, Clone, Serialize)]
#[serde(rename_all = "camelCase")]
pub struct Artist {
    pub name: String,
    pub album_count: i64,
    pub track_count: i64,
}

#[derive(Debug, Serialize)]
#[serde(rename_all = "camelCase")]
pub struct SearchResults {
    pub tracks: Vec<Track>,
    pub albums: Vec<Album>,
    pub artists: Vec<Artist>,
}

#[derive(Debug, Clone, Serialize)]
#[serde(rename_all = "camelCase")]
pub struct Playlist {
    pub id: i64,
    pub name: String,
    pub track_count: i64,
}

#[derive(Debug, Clone, Serialize)]
#[serde(rename_all = "camelCase")]
pub struct QueueItem {
    pub id: i64,
    pub track: Track,
}

#[derive(Debug, Clone)]
pub struct QueueSettings {
    pub current_index: Option<usize>,
    pub volume: f64,
    pub muted: bool,
    pub shuffle: bool,
    pub repeat_mode: String,
}

#[derive(Debug, Clone)]
pub struct StoredQueue {
    pub items: Vec<QueueItem>,
    pub settings: QueueSettings,
}

#[derive(Debug, Error)]
pub enum StorageError {
    #[error("Database error: {0}")]
    Sqlite(#[from] rusqlite::Error),
}

impl Database {
    pub fn open(path: PathBuf) -> Result<Self, StorageError> {
        let database = Self { path };
        let connection = database.connection()?;
        connection.execute_batch(
            "PRAGMA foreign_keys = ON;
             CREATE TABLE IF NOT EXISTS schema_migrations (version INTEGER PRIMARY KEY, applied_at INTEGER NOT NULL DEFAULT (unixepoch()));
             CREATE TABLE IF NOT EXISTS library_roots (id INTEGER PRIMARY KEY CHECK(id = 1), path TEXT NOT NULL, added_at INTEGER NOT NULL DEFAULT (unixepoch()), scanned_at INTEGER);
             CREATE TABLE IF NOT EXISTS tracks (id INTEGER PRIMARY KEY, path TEXT NOT NULL UNIQUE, title TEXT NOT NULL, artist TEXT, album TEXT, duration_seconds INTEGER, file_size INTEGER NOT NULL, modified_at INTEGER, indexed_at INTEGER NOT NULL DEFAULT (unixepoch()));
             INSERT OR IGNORE INTO schema_migrations(version) VALUES (1);"
        )?;
        let migrated = connection.query_row(
            "SELECT COALESCE(MAX(version), 0) FROM schema_migrations",
            [],
            |row| row.get::<_, i64>(0),
        )?;
        if migrated < 2 {
            connection.execute_batch(
                "CREATE TABLE queue_items (id INTEGER PRIMARY KEY, track_id INTEGER NOT NULL, position INTEGER NOT NULL UNIQUE);
                 CREATE TABLE playback_settings (id INTEGER PRIMARY KEY CHECK(id = 1), current_queue_item_id INTEGER, volume REAL NOT NULL DEFAULT 1.0, muted INTEGER NOT NULL DEFAULT 0, shuffle INTEGER NOT NULL DEFAULT 0, repeat_mode TEXT NOT NULL DEFAULT 'off');
                 INSERT INTO playback_settings(id) VALUES (1);
                 INSERT INTO schema_migrations(version) VALUES (2);"
            )?;
        }
        let migrated = connection.query_row(
            "SELECT COALESCE(MAX(version), 0) FROM schema_migrations",
            [],
            |row| row.get::<_, i64>(0),
        )?;
        if migrated < 3 {
            connection.execute_batch("CREATE INDEX tracks_title_index ON tracks(title COLLATE NOCASE); CREATE INDEX tracks_artist_index ON tracks(artist COLLATE NOCASE); CREATE INDEX tracks_album_index ON tracks(album COLLATE NOCASE); INSERT INTO schema_migrations(version) VALUES (3);")?;
        }
        let migrated = connection.query_row(
            "SELECT COALESCE(MAX(version), 0) FROM schema_migrations",
            [],
            |row| row.get::<_, i64>(0),
        )?;
        if migrated < 4 {
            connection.execute_batch("CREATE TABLE library_sources (id INTEGER PRIMARY KEY, path TEXT NOT NULL UNIQUE, added_at INTEGER NOT NULL DEFAULT (unixepoch()), last_scan_at INTEGER); CREATE TABLE source_tracks (source_id INTEGER NOT NULL REFERENCES library_sources(id) ON DELETE CASCADE, track_id INTEGER NOT NULL REFERENCES tracks(id) ON DELETE CASCADE, PRIMARY KEY(source_id, track_id)); INSERT OR IGNORE INTO library_sources(path, last_scan_at) SELECT path, scanned_at FROM library_roots; INSERT OR IGNORE INTO source_tracks(source_id, track_id) SELECT s.id, t.id FROM library_sources s JOIN tracks t ON 1=1 WHERE s.path = (SELECT path FROM library_roots WHERE id=1); INSERT INTO schema_migrations(version) VALUES (4);")?;
        }
        let migrated = connection.query_row(
            "SELECT COALESCE(MAX(version), 0) FROM schema_migrations",
            [],
            |row| row.get::<_, i64>(0),
        )?;
        if migrated < 5 {
            connection.execute_batch("CREATE TABLE favorites (track_id INTEGER PRIMARY KEY REFERENCES tracks(id) ON DELETE CASCADE, added_at INTEGER NOT NULL DEFAULT (unixepoch())); CREATE TABLE playlists (id INTEGER PRIMARY KEY, name TEXT NOT NULL COLLATE NOCASE UNIQUE, created_at INTEGER NOT NULL DEFAULT (unixepoch())); CREATE TABLE playlist_tracks (playlist_id INTEGER NOT NULL REFERENCES playlists(id) ON DELETE CASCADE, track_id INTEGER NOT NULL REFERENCES tracks(id) ON DELETE CASCADE, position INTEGER NOT NULL, PRIMARY KEY(playlist_id, track_id)); INSERT INTO schema_migrations(version) VALUES (5);")?;
        }
        let migrated = connection.query_row(
            "SELECT COALESCE(MAX(version), 0) FROM schema_migrations",
            [],
            |row| row.get::<_, i64>(0),
        )?;
        if migrated < 6 {
            connection.execute_batch("ALTER TABLE tracks ADD COLUMN artwork_path TEXT; UPDATE tracks SET modified_at=NULL; INSERT INTO schema_migrations(version) VALUES (6);")?;
        }
        let migrated = connection.query_row(
            "SELECT COALESCE(MAX(version), 0) FROM schema_migrations",
            [],
            |row| row.get::<_, i64>(0),
        )?;
        if migrated < 7 {
            connection.execute_batch("ALTER TABLE tracks ADD COLUMN artwork_accent TEXT; INSERT INTO schema_migrations(version) VALUES (7);")?;
        }
        Ok(database)
    }

    #[cfg(test)]
    pub fn replace_library(
        &self,
        root: &Path,
        tracks: &[ScannedTrack],
    ) -> Result<(), StorageError> {
        let mut connection = self.connection()?;
        let transaction = connection.transaction()?;
        transaction.execute("INSERT INTO library_roots(id, path, scanned_at) VALUES(1, ?1, unixepoch()) ON CONFLICT(id) DO UPDATE SET path = excluded.path, scanned_at = excluded.scanned_at", [root.display().to_string()])?;
        let mut paths = Vec::with_capacity(tracks.len());
        for track in tracks {
            paths.push(track.path.as_str());
            transaction.execute(
                "INSERT INTO tracks(path, title, artist, album, duration_seconds, file_size, modified_at, artwork_path, artwork_accent) VALUES (?1, ?2, ?3, ?4, ?5, ?6, ?7, ?8, ?9)
                 ON CONFLICT(path) DO UPDATE SET title=excluded.title, artist=excluded.artist, album=excluded.album, duration_seconds=excluded.duration_seconds, file_size=excluded.file_size, modified_at=excluded.modified_at, artwork_path=excluded.artwork_path, artwork_accent=excluded.artwork_accent, indexed_at=unixepoch()",
                 params![track.path, track.title, track.artist, track.album, track.duration_seconds, track.file_size, track.modified_at, track.artwork_path, track.artwork_accent],
            )?;
        }
        if paths.is_empty() {
            transaction.execute("DELETE FROM tracks", [])?;
        } else {
            let placeholders = std::iter::repeat_n("?", paths.len())
                .collect::<Vec<_>>()
                .join(",");
            transaction.execute(
                &format!("DELETE FROM tracks WHERE path NOT IN ({placeholders})"),
                rusqlite::params_from_iter(paths),
            )?;
        }
        transaction.commit()?;
        Ok(())
    }

    pub fn reconcile_source(
        &self,
        root: &Path,
        tracks: &[ScannedTrack],
    ) -> Result<LibrarySource, StorageError> {
        let canonical = root
            .canonicalize()
            .unwrap_or_else(|_| root.to_path_buf())
            .display()
            .to_string();
        let mut connection = self.connection()?;
        let transaction = connection.transaction()?;
        transaction.execute("INSERT INTO library_sources(path, last_scan_at) VALUES (?1, unixepoch()) ON CONFLICT(path) DO UPDATE SET last_scan_at=unixepoch()", [&canonical])?;
        let source_id: i64 = transaction.query_row(
            "SELECT id FROM library_sources WHERE path=?1",
            [&canonical],
            |row| row.get(0),
        )?;
        transaction.execute("DELETE FROM source_tracks WHERE source_id=?1", [source_id])?;
        for track in tracks {
            transaction.execute("INSERT INTO tracks(path, title, artist, album, duration_seconds, file_size, modified_at, artwork_path, artwork_accent) VALUES (?1, ?2, ?3, ?4, ?5, ?6, ?7, ?8, ?9) ON CONFLICT(path) DO UPDATE SET title=excluded.title, artist=excluded.artist, album=excluded.album, duration_seconds=excluded.duration_seconds, file_size=excluded.file_size, modified_at=excluded.modified_at, artwork_path=excluded.artwork_path, artwork_accent=excluded.artwork_accent, indexed_at=unixepoch()", params![track.path, track.title, track.artist, track.album, track.duration_seconds, track.file_size, track.modified_at, track.artwork_path, track.artwork_accent])?;
            let track_id: i64 = transaction.query_row(
                "SELECT id FROM tracks WHERE path=?1",
                [&track.path],
                |row| row.get(0),
            )?;
            transaction.execute(
                "INSERT OR IGNORE INTO source_tracks(source_id, track_id) VALUES (?1, ?2)",
                params![source_id, track_id],
            )?;
        }
        transaction.execute("DELETE FROM tracks WHERE NOT EXISTS (SELECT 1 FROM source_tracks WHERE source_tracks.track_id=tracks.id)", [])?;
        let source = transaction.query_row("SELECT s.id, s.path, COUNT(st.track_id), s.last_scan_at FROM library_sources s LEFT JOIN source_tracks st ON st.source_id=s.id WHERE s.id=?1 GROUP BY s.id", [source_id], row_to_source)?;
        transaction.commit()?;
        Ok(source)
    }

    pub fn sources(&self) -> Result<Vec<LibrarySource>, StorageError> {
        let connection = self.connection()?;
        let mut statement = connection.prepare("SELECT s.id, s.path, COUNT(st.track_id), s.last_scan_at FROM library_sources s LEFT JOIN source_tracks st ON st.source_id=s.id GROUP BY s.id ORDER BY s.added_at, s.id")?;
        Ok(statement
            .query_map([], row_to_source)?
            .collect::<Result<Vec<_>, _>>()?)
    }

    pub fn source_by_id(&self, id: i64) -> Result<Option<LibrarySource>, StorageError> {
        let connection = self.connection()?;
        connection.query_row("SELECT s.id, s.path, COUNT(st.track_id), s.last_scan_at FROM library_sources s LEFT JOIN source_tracks st ON st.source_id=s.id WHERE s.id=?1 GROUP BY s.id", [id], row_to_source).optional().map_err(StorageError::from)
    }

    pub fn source_scan_cache(
        &self,
        source_id: i64,
    ) -> Result<HashMap<String, ScannedTrack>, StorageError> {
        let connection = self.connection()?;
        let mut statement = connection.prepare(
            "SELECT t.path, t.title, t.artist, t.album, t.duration_seconds, t.file_size, t.modified_at, t.artwork_path, t.artwork_accent FROM source_tracks st JOIN tracks t ON t.id=st.track_id WHERE st.source_id=?1",
        )?;
        Ok(statement
            .query_map([source_id], |row| {
                Ok(ScannedTrack {
                    path: row.get(0)?,
                    title: row.get(1)?,
                    artist: row.get(2)?,
                    album: row.get(3)?,
                    duration_seconds: row.get(4)?,
                    file_size: row.get(5)?,
                    modified_at: row.get(6)?,
                    artwork_path: row.get(7)?,
                    artwork_accent: row.get(8)?,
                })
            })?
            .collect::<Result<Vec<_>, _>>()?
            .into_iter()
            .map(|track| (track.path.clone(), track))
            .collect())
    }

    pub fn remove_source(&self, id: i64) -> Result<(), StorageError> {
        let mut connection = self.connection()?;
        let transaction = connection.transaction()?;
        transaction.execute("DELETE FROM source_tracks WHERE source_id=?1", [id])?;
        transaction.execute("DELETE FROM library_sources WHERE id=?1", [id])?;
        transaction.execute("DELETE FROM tracks WHERE NOT EXISTS (SELECT 1 FROM source_tracks WHERE source_tracks.track_id=tracks.id)", [])?;
        transaction.commit()?;
        Ok(())
    }

    pub fn library_summary(&self) -> Result<LibrarySummary, StorageError> {
        let connection = self.connection()?;
        let root = connection
            .query_row("SELECT path FROM library_roots WHERE id = 1", [], |row| {
                row.get(0)
            })
            .optional()?;
        let mut statement = connection.prepare("SELECT id, path, title, artist, album, duration_seconds, artwork_path, artwork_accent FROM tracks ORDER BY lower(title), id")?;
        let tracks = statement
            .query_map([], row_to_track)?
            .collect::<Result<Vec<_>, _>>()?;
        Ok(LibrarySummary {
            root,
            tracks,
            sources: self.sources()?,
        })
    }

    pub fn track_by_id(&self, id: i64) -> Result<Option<Track>, StorageError> {
        let connection = self.connection()?;
        connection
            .query_row(
                "SELECT id, path, title, artist, album, duration_seconds, artwork_path, artwork_accent FROM tracks WHERE id = ?1",
                [id],
                row_to_track,
            )
            .optional()
            .map_err(StorageError::from)
    }

    pub fn albums(&self) -> Result<Vec<Album>, StorageError> {
        let connection = self.connection()?;
        let mut statement = connection.prepare("SELECT COALESCE(NULLIF(album, ''), 'Unknown album'), COALESCE(NULLIF(artist, ''), 'Unknown artist'), COUNT(*), COALESCE(SUM(duration_seconds), 0), MIN(artwork_path), MIN(artwork_accent) FROM tracks GROUP BY COALESCE(NULLIF(album, ''), 'Unknown album'), COALESCE(NULLIF(artist, ''), 'Unknown artist') ORDER BY lower(COALESCE(NULLIF(album, ''), 'Unknown album'))")?;
        Ok(statement
            .query_map([], row_to_album)?
            .collect::<Result<Vec<_>, _>>()?)
    }

    pub fn albums_missing_artwork(&self) -> Result<Vec<Album>, StorageError> {
        let connection = self.connection()?;
        let mut statement = connection.prepare("SELECT COALESCE(NULLIF(album, ''), 'Unknown album'), COALESCE(NULLIF(artist, ''), 'Unknown artist'), COUNT(*), COALESCE(SUM(duration_seconds), 0), MIN(artwork_path), MIN(artwork_accent) FROM tracks GROUP BY COALESCE(NULLIF(album, ''), 'Unknown album'), COALESCE(NULLIF(artist, ''), 'Unknown artist') HAVING MIN(artwork_path) IS NULL ORDER BY lower(COALESCE(NULLIF(album, ''), 'Unknown album'))")?;
        Ok(statement
            .query_map([], row_to_album)?
            .collect::<Result<Vec<_>, _>>()?)
    }

    pub fn set_album_artwork(
        &self,
        title: &str,
        artist: &str,
        artwork_path: &str,
        artwork_accent: Option<&str>,
    ) -> Result<(), StorageError> {
        let connection = self.connection()?;
        connection.execute(
            "UPDATE tracks SET artwork_path=?1, artwork_accent=?2 WHERE COALESCE(NULLIF(album, ''), 'Unknown album')=?3 AND COALESCE(NULLIF(artist, ''), 'Unknown artist')=?4",
            params![artwork_path, artwork_accent, title, artist],
        )?;
        Ok(())
    }

    pub fn artists(&self) -> Result<Vec<Artist>, StorageError> {
        let connection = self.connection()?;
        let mut statement = connection.prepare("SELECT COALESCE(NULLIF(artist, ''), 'Unknown artist'), COUNT(DISTINCT COALESCE(NULLIF(album, ''), 'Unknown album')), COUNT(*) FROM tracks GROUP BY COALESCE(NULLIF(artist, ''), 'Unknown artist') ORDER BY lower(COALESCE(NULLIF(artist, ''), 'Unknown artist'))")?;
        Ok(statement
            .query_map([], row_to_artist)?
            .collect::<Result<Vec<_>, _>>()?)
    }

    pub fn album_tracks(&self, title: &str, artist: &str) -> Result<Vec<Track>, StorageError> {
        let connection = self.connection()?;
        let mut statement = connection.prepare("SELECT id, path, title, artist, album, duration_seconds, artwork_path, artwork_accent FROM tracks WHERE COALESCE(NULLIF(album, ''), 'Unknown album') = ?1 AND COALESCE(NULLIF(artist, ''), 'Unknown artist') = ?2 ORDER BY id")?;
        Ok(statement
            .query_map(params![title, artist], row_to_track)?
            .collect::<Result<Vec<_>, _>>()?)
    }

    pub fn artist_tracks(&self, artist: &str) -> Result<Vec<Track>, StorageError> {
        let connection = self.connection()?;
        let mut statement = connection.prepare("SELECT id, path, title, artist, album, duration_seconds, artwork_path, artwork_accent FROM tracks WHERE COALESCE(NULLIF(artist, ''), 'Unknown artist') = ?1 ORDER BY lower(COALESCE(album, '')), lower(title), id")?;
        Ok(statement
            .query_map([artist], row_to_track)?
            .collect::<Result<Vec<_>, _>>()?)
    }

    pub fn search(&self, query: &str) -> Result<SearchResults, StorageError> {
        let needle = format!("%{}%", query.trim());
        if query.trim().is_empty() {
            return Ok(SearchResults {
                tracks: Vec::new(),
                albums: Vec::new(),
                artists: Vec::new(),
            });
        }
        let connection = self.connection()?;
        let mut tracks = connection.prepare("SELECT id, path, title, artist, album, duration_seconds, artwork_path, artwork_accent FROM tracks WHERE title LIKE ?1 COLLATE NOCASE OR artist LIKE ?1 COLLATE NOCASE OR album LIKE ?1 COLLATE NOCASE ORDER BY lower(title) LIMIT 50")?;
        let tracks = tracks
            .query_map([&needle], row_to_track)?
            .collect::<Result<Vec<_>, _>>()?;
        let mut albums = connection.prepare("SELECT COALESCE(NULLIF(album, ''), 'Unknown album'), COALESCE(NULLIF(artist, ''), 'Unknown artist'), COUNT(*), COALESCE(SUM(duration_seconds), 0), MIN(artwork_path), MIN(artwork_accent) FROM tracks WHERE album LIKE ?1 COLLATE NOCASE OR artist LIKE ?1 COLLATE NOCASE GROUP BY COALESCE(NULLIF(album, ''), 'Unknown album'), COALESCE(NULLIF(artist, ''), 'Unknown artist') ORDER BY lower(COALESCE(NULLIF(album, ''), 'Unknown album')) LIMIT 20")?;
        let albums = albums
            .query_map([&needle], row_to_album)?
            .collect::<Result<Vec<_>, _>>()?;
        let mut artists = connection.prepare("SELECT COALESCE(NULLIF(artist, ''), 'Unknown artist'), COUNT(DISTINCT COALESCE(NULLIF(album, ''), 'Unknown album')), COUNT(*) FROM tracks WHERE artist LIKE ?1 COLLATE NOCASE GROUP BY COALESCE(NULLIF(artist, ''), 'Unknown artist') ORDER BY lower(COALESCE(NULLIF(artist, ''), 'Unknown artist')) LIMIT 20")?;
        let artists = artists
            .query_map([&needle], row_to_artist)?
            .collect::<Result<Vec<_>, _>>()?;
        Ok(SearchResults {
            tracks,
            albums,
            artists,
        })
    }

    pub fn favorite_track_ids(&self) -> Result<Vec<i64>, StorageError> {
        let connection = self.connection()?;
        Ok(connection
            .prepare("SELECT track_id FROM favorites ORDER BY added_at DESC")?
            .query_map([], |row| row.get(0))?
            .collect::<Result<Vec<_>, _>>()?)
    }

    pub fn favorite_tracks(&self) -> Result<Vec<Track>, StorageError> {
        let connection = self.connection()?;
        let mut statement = connection.prepare("SELECT t.id, t.path, t.title, t.artist, t.album, t.duration_seconds, t.artwork_path, t.artwork_accent FROM favorites f JOIN tracks t ON t.id=f.track_id ORDER BY f.added_at DESC")?;
        Ok(statement
            .query_map([], row_to_track)?
            .collect::<Result<Vec<_>, _>>()?)
    }

    pub fn toggle_favorite(&self, track_id: i64) -> Result<bool, StorageError> {
        let connection = self.connection()?;
        let exists = connection.query_row(
            "SELECT EXISTS(SELECT 1 FROM favorites WHERE track_id=?1)",
            [track_id],
            |row| row.get::<_, bool>(0),
        )?;
        if exists {
            connection.execute("DELETE FROM favorites WHERE track_id=?1", [track_id])?;
        } else {
            connection.execute("INSERT INTO favorites(track_id) VALUES (?1)", [track_id])?;
        }
        Ok(!exists)
    }

    pub fn playlists(&self) -> Result<Vec<Playlist>, StorageError> {
        let connection = self.connection()?;
        let mut statement = connection.prepare("SELECT p.id, p.name, COUNT(pt.track_id) FROM playlists p LEFT JOIN playlist_tracks pt ON pt.playlist_id=p.id GROUP BY p.id ORDER BY lower(p.name)")?;
        Ok(statement
            .query_map([], |row| {
                Ok(Playlist {
                    id: row.get(0)?,
                    name: row.get(1)?,
                    track_count: row.get(2)?,
                })
            })?
            .collect::<Result<Vec<_>, _>>()?)
    }

    pub fn create_playlist(&self, name: &str) -> Result<Playlist, StorageError> {
        let connection = self.connection()?;
        connection.execute("INSERT INTO playlists(name) VALUES (?1)", [name.trim()])?;
        Ok(Playlist {
            id: connection.last_insert_rowid(),
            name: name.trim().to_owned(),
            track_count: 0,
        })
    }

    pub fn playlist_tracks(&self, playlist_id: i64) -> Result<Vec<Track>, StorageError> {
        let connection = self.connection()?;
        let mut statement = connection.prepare("SELECT t.id, t.path, t.title, t.artist, t.album, t.duration_seconds, t.artwork_path, t.artwork_accent FROM playlist_tracks pt JOIN tracks t ON t.id=pt.track_id WHERE pt.playlist_id=?1 ORDER BY pt.position")?;
        Ok(statement
            .query_map([playlist_id], row_to_track)?
            .collect::<Result<Vec<_>, _>>()?)
    }

    pub fn add_to_playlist(&self, playlist_id: i64, track_id: i64) -> Result<(), StorageError> {
        let connection = self.connection()?;
        let position: i64 = connection.query_row(
            "SELECT COALESCE(MAX(position) + 1, 0) FROM playlist_tracks WHERE playlist_id=?1",
            [playlist_id],
            |row| row.get(0),
        )?;
        connection.execute("INSERT OR IGNORE INTO playlist_tracks(playlist_id, track_id, position) VALUES (?1, ?2, ?3)", params![playlist_id, track_id, position])?;
        Ok(())
    }

    pub fn remove_from_playlist(
        &self,
        playlist_id: i64,
        track_id: i64,
    ) -> Result<(), StorageError> {
        let connection = self.connection()?;
        connection.execute(
            "DELETE FROM playlist_tracks WHERE playlist_id=?1 AND track_id=?2",
            params![playlist_id, track_id],
        )?;
        Ok(())
    }

    pub fn move_playlist_track(
        &self,
        playlist_id: i64,
        track_id: i64,
        to_index: usize,
    ) -> Result<(), StorageError> {
        let mut connection = self.connection()?;
        let transaction = connection.transaction()?;
        let mut ids = transaction
            .prepare("SELECT track_id FROM playlist_tracks WHERE playlist_id=?1 ORDER BY position")?
            .query_map([playlist_id], |row| row.get::<_, i64>(0))?
            .collect::<Result<Vec<_>, _>>()?;
        let from = ids
            .iter()
            .position(|id| *id == track_id)
            .ok_or(rusqlite::Error::QueryReturnedNoRows)?;
        let track_id = ids.remove(from);
        ids.insert(to_index.min(ids.len()), track_id);
        transaction.execute(
            "UPDATE playlist_tracks SET position=position+1000000 WHERE playlist_id=?1",
            [playlist_id],
        )?;
        for (position, id) in ids.iter().enumerate() {
            transaction.execute(
                "UPDATE playlist_tracks SET position=?1 WHERE playlist_id=?2 AND track_id=?3",
                params![position as i64, playlist_id, id],
            )?;
        }
        transaction.commit()?;
        Ok(())
    }

    pub fn load_queue(&self) -> Result<StoredQueue, StorageError> {
        let connection = self.connection()?;
        let settings = connection.query_row(
            "SELECT current_queue_item_id, volume, muted, shuffle, repeat_mode FROM playback_settings WHERE id = 1",
            [],
            |row| Ok((row.get::<_, Option<i64>>(0)?, row.get(1)?, row.get::<_, i64>(2)? != 0, row.get::<_, i64>(3)? != 0, row.get(4)?)),
        )?;
        let mut statement = connection.prepare("SELECT q.id, t.id, t.path, t.title, t.artist, t.album, t.duration_seconds, t.artwork_path, t.artwork_accent FROM queue_items q JOIN tracks t ON t.id=q.track_id ORDER BY q.position")?;
        let items = statement
            .query_map([], |row| {
                Ok(QueueItem {
                    id: row.get(0)?,
                    track: Track {
                        id: row.get(1)?,
                        path: row.get(2)?,
                        title: row.get(3)?,
                        artist: row.get(4)?,
                        album: row.get(5)?,
                        duration_seconds: row.get(6)?,
                        artwork_path: row.get(7)?,
                        artwork_accent: row.get(8)?,
                    },
                })
            })?
            .collect::<Result<Vec<_>, _>>()?;
        let current_index = settings
            .0
            .and_then(|id| items.iter().position(|item| item.id == id));
        Ok(StoredQueue {
            items,
            settings: QueueSettings {
                current_index,
                volume: settings.1,
                muted: settings.2,
                shuffle: settings.3,
                repeat_mode: settings.4,
            },
        })
    }

    pub fn save_queue(
        &self,
        items: &mut [QueueItem],
        current_index: Option<usize>,
        settings: &QueueSettings,
    ) -> Result<(), StorageError> {
        let mut connection = self.connection()?;
        let transaction = connection.transaction()?;
        transaction.execute("DELETE FROM queue_items", [])?;
        for (position, item) in items.iter_mut().enumerate() {
            transaction.execute(
                "INSERT INTO queue_items(track_id, position) VALUES (?1, ?2)",
                params![item.track.id, position as i64],
            )?;
            item.id = transaction.last_insert_rowid();
        }
        let current_id = current_index
            .and_then(|index| items.get(index))
            .map(|item| item.id);
        transaction.execute("UPDATE playback_settings SET current_queue_item_id=?1, volume=?2, muted=?3, shuffle=?4, repeat_mode=?5 WHERE id=1", params![current_id, settings.volume, settings.muted as i64, settings.shuffle as i64, settings.repeat_mode])?;
        transaction.commit()?;
        Ok(())
    }

    fn connection(&self) -> Result<Connection, StorageError> {
        let connection = Connection::open(&self.path)?;
        connection.execute_batch("PRAGMA foreign_keys = ON;")?;
        Ok(connection)
    }
}

fn row_to_track(row: &rusqlite::Row<'_>) -> rusqlite::Result<Track> {
    Ok(Track {
        id: row.get(0)?,
        path: row.get(1)?,
        title: row.get(2)?,
        artist: row.get(3)?,
        album: row.get(4)?,
        duration_seconds: row.get(5)?,
        artwork_path: row.get(6)?,
        artwork_accent: row.get(7)?,
    })
}

fn row_to_source(row: &rusqlite::Row<'_>) -> rusqlite::Result<LibrarySource> {
    Ok(LibrarySource {
        id: row.get(0)?,
        path: row.get(1)?,
        track_count: row.get(2)?,
        last_scan_at: row.get(3)?,
    })
}

fn row_to_album(row: &rusqlite::Row<'_>) -> rusqlite::Result<Album> {
    Ok(Album {
        title: row.get(0)?,
        artist: row.get(1)?,
        track_count: row.get(2)?,
        total_duration_seconds: row.get(3)?,
        artwork_path: row.get(4)?,
        artwork_accent: row.get(5)?,
    })
}
fn row_to_artist(row: &rusqlite::Row<'_>) -> rusqlite::Result<Artist> {
    Ok(Artist {
        name: row.get(0)?,
        album_count: row.get(1)?,
        track_count: row.get(2)?,
    })
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn persists_a_root_and_tracks() {
        let directory = tempfile::tempdir().unwrap();
        let database = Database::open(directory.path().join("test.sqlite3")).unwrap();
        let track = ScannedTrack {
            path: "/music/one.flac".into(),
            title: "One".into(),
            artist: Some("Artist".into()),
            album: None,
            duration_seconds: Some(42),
            file_size: 12,
            modified_at: None,
            artwork_path: Some("/cache/cover.jpg".into()),
            artwork_accent: Some("#102030".into()),
        };
        database
            .replace_library(Path::new("/music"), &[track])
            .unwrap();
        let summary = database.library_summary().unwrap();
        assert_eq!(summary.root.as_deref(), Some("/music"));
        assert_eq!(summary.tracks[0].title, "One");
        assert_eq!(
            summary.tracks[0].artwork_path.as_deref(),
            Some("/cache/cover.jpg")
        );
    }

    #[test]
    fn persists_queue_order_current_item_and_settings() {
        let directory = tempfile::tempdir().unwrap();
        let database = Database::open(directory.path().join("queue.sqlite3")).unwrap();
        let source = |name: &str| ScannedTrack {
            path: format!("/music/{name}.flac"),
            title: name.into(),
            artist: None,
            album: None,
            duration_seconds: Some(12),
            file_size: 1,
            modified_at: None,
            artwork_path: None,
            artwork_accent: None,
        };
        database
            .replace_library(Path::new("/music"), &[source("one"), source("two")])
            .unwrap();
        let tracks = database.library_summary().unwrap().tracks;
        let mut items = vec![
            QueueItem {
                id: 0,
                track: tracks[1].clone(),
            },
            QueueItem {
                id: 0,
                track: tracks[0].clone(),
            },
        ];
        let settings = QueueSettings {
            current_index: Some(1),
            volume: 0.42,
            muted: true,
            shuffle: true,
            repeat_mode: "all".into(),
        };
        database.save_queue(&mut items, Some(1), &settings).unwrap();
        let restored = database.load_queue().unwrap();
        assert_eq!(
            restored
                .items
                .iter()
                .map(|item| item.track.title.as_str())
                .collect::<Vec<_>>(),
            vec!["two", "one"]
        );
        assert_eq!(restored.settings.current_index, Some(1));
        assert_eq!(restored.settings.volume, 0.42);
        assert!(restored.settings.muted && restored.settings.shuffle);
        assert_eq!(restored.settings.repeat_mode, "all");
    }

    #[test]
    fn rescanning_preserves_track_identity_for_queue_references() {
        let directory = tempfile::tempdir().unwrap();
        let database = Database::open(directory.path().join("ids.sqlite3")).unwrap();
        let track = ScannedTrack {
            path: "/music/stable.flac".into(),
            title: "First title".into(),
            artist: None,
            album: None,
            duration_seconds: None,
            file_size: 1,
            modified_at: None,
            artwork_path: None,
            artwork_accent: None,
        };
        database
            .replace_library(Path::new("/music"), std::slice::from_ref(&track))
            .unwrap();
        let original_id = database.library_summary().unwrap().tracks[0].id;
        let mut updated = track.clone();
        updated.title = "Updated title".into();
        database
            .replace_library(Path::new("/music"), &[updated])
            .unwrap();
        let restored = database.library_summary().unwrap().tracks[0].clone();
        assert_eq!(restored.id, original_id);
        assert_eq!(restored.title, "Updated title");
    }

    #[test]
    fn groups_albums_artists_and_searches_metadata() {
        let directory = tempfile::tempdir().unwrap();
        let database = Database::open(directory.path().join("browse.sqlite3")).unwrap();
        let make = |path: &str, title: &str, artist: &str, album: &str| ScannedTrack {
            path: path.into(),
            title: title.into(),
            artist: Some(artist.into()),
            album: Some(album.into()),
            duration_seconds: Some(60),
            file_size: 1,
            modified_at: None,
            artwork_path: None,
            artwork_accent: None,
        };
        database
            .replace_library(
                Path::new("/music"),
                &[
                    make("/music/a.flac", "Sunrise", "Aster", "Dawn"),
                    make("/music/b.flac", "Morning", "Aster", "Dawn"),
                    make("/music/c.flac", "Night", "Beryl", "Dusk"),
                ],
            )
            .unwrap();
        let albums = database.albums().unwrap();
        assert_eq!(albums.len(), 2);
        assert_eq!(
            albums
                .iter()
                .find(|album| album.title == "Dawn")
                .unwrap()
                .track_count,
            2
        );
        assert_eq!(database.artists().unwrap().len(), 2);
        let results = database.search("aster").unwrap();
        assert_eq!(results.tracks.len(), 2);
        assert_eq!(results.albums[0].title, "Dawn");
        assert_eq!(results.artists[0].name, "Aster");
    }

    #[test]
    fn reconciles_multiple_overlapping_sources_without_duplicate_tracks() {
        let directory = tempfile::tempdir().unwrap();
        let first = directory.path().join("first");
        let second = directory.path().join("second");
        std::fs::create_dir_all(&first).unwrap();
        std::fs::create_dir_all(&second).unwrap();
        let shared = ScannedTrack {
            path: "/music/shared.flac".into(),
            title: "Shared".into(),
            artist: None,
            album: None,
            duration_seconds: None,
            file_size: 1,
            modified_at: None,
            artwork_path: None,
            artwork_accent: None,
        };
        let unique = ScannedTrack {
            path: "/music/unique.flac".into(),
            title: "Unique".into(),
            artist: None,
            album: None,
            duration_seconds: None,
            file_size: 1,
            modified_at: None,
            artwork_path: None,
            artwork_accent: None,
        };
        let database = Database::open(directory.path().join("sources.sqlite3")).unwrap();
        let one = database
            .reconcile_source(&first, &[shared.clone(), unique])
            .unwrap();
        let two = database.reconcile_source(&second, &[shared]).unwrap();
        assert_eq!(database.library_summary().unwrap().tracks.len(), 2);
        database.remove_source(one.id).unwrap();
        assert_eq!(database.library_summary().unwrap().tracks.len(), 1);
        assert_eq!(database.sources().unwrap()[0].id, two.id);
    }

    #[test]
    fn persists_favorites_and_editable_playlists() {
        let directory = tempfile::tempdir().unwrap();
        let database = Database::open(directory.path().join("playlist.sqlite3")).unwrap();
        let track = ScannedTrack {
            path: "/music/favorite.flac".into(),
            title: "Favorite".into(),
            artist: None,
            album: None,
            duration_seconds: None,
            file_size: 1,
            modified_at: None,
            artwork_path: None,
            artwork_accent: None,
        };
        let second = ScannedTrack {
            path: "/music/second.flac".into(),
            title: "Second".into(),
            artist: None,
            album: None,
            duration_seconds: None,
            file_size: 1,
            modified_at: None,
            artwork_path: None,
            artwork_accent: None,
        };
        database
            .replace_library(Path::new("/music"), &[track, second])
            .unwrap();
        let library_tracks = database.library_summary().unwrap().tracks;
        let id = library_tracks
            .iter()
            .find(|track| track.title == "Favorite")
            .unwrap()
            .id;
        let second_id = library_tracks
            .iter()
            .find(|track| track.title == "Second")
            .unwrap()
            .id;
        assert!(database.toggle_favorite(id).unwrap());
        assert_eq!(database.favorite_tracks().unwrap()[0].id, id);
        assert!(!database.toggle_favorite(id).unwrap());
        let playlist = database.create_playlist("Road trip").unwrap();
        database.add_to_playlist(playlist.id, id).unwrap();
        database.add_to_playlist(playlist.id, id).unwrap();
        database.add_to_playlist(playlist.id, second_id).unwrap();
        assert_eq!(database.playlists().unwrap()[0].track_count, 2);
        database
            .move_playlist_track(playlist.id, second_id, 0)
            .unwrap();
        assert_eq!(
            database.playlist_tracks(playlist.id).unwrap()[0].id,
            second_id
        );
        database.remove_from_playlist(playlist.id, id).unwrap();
        database
            .remove_from_playlist(playlist.id, second_id)
            .unwrap();
        assert!(database.playlist_tracks(playlist.id).unwrap().is_empty());
    }
}
