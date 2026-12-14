mod analysis;
mod artwork;
mod audio;
mod library;
mod mpris;
mod storage;
mod theme;
mod watcher;

use std::fs;

use artwork::ArtworkFetchReport;
use audio::{Action, AudioController, PlaybackState};
use library::{ArtworkCache, ScanReport, scan_folder, scan_folder_with_cache};
use storage::{
    Album, Artist, Database, LibrarySource, LibrarySummary, Playlist, SearchResults, Track,
};
use tauri::{Manager, State};

struct AppState {
    database: Database,
    playback: AudioController,
    watcher: watcher::LibraryWatchController,
    artwork: ArtworkCache,
}

#[tauri::command]
fn library_summary(state: State<'_, AppState>) -> Result<LibrarySummary, String> {
    state.database.library_summary().map_err(error_message)
}

#[tauri::command]
fn library_albums(state: State<'_, AppState>) -> Result<Vec<Album>, String> {
    state.database.albums().map_err(error_message)
}
#[tauri::command]
fn library_artists(state: State<'_, AppState>) -> Result<Vec<Artist>, String> {
    state.database.artists().map_err(error_message)
}
#[tauri::command]
fn search_library(query: String, state: State<'_, AppState>) -> Result<SearchResults, String> {
    state.database.search(&query).map_err(error_message)
}
#[tauri::command]
fn favorite_track_ids(state: State<'_, AppState>) -> Result<Vec<i64>, String> {
    state.database.favorite_track_ids().map_err(error_message)
}
#[tauri::command]
fn favorite_tracks(state: State<'_, AppState>) -> Result<Vec<Track>, String> {
    state.database.favorite_tracks().map_err(error_message)
}
#[tauri::command]
fn toggle_favorite(track_id: i64, state: State<'_, AppState>) -> Result<bool, String> {
    state
        .database
        .toggle_favorite(track_id)
        .map_err(error_message)
}
#[tauri::command]
fn playlists(state: State<'_, AppState>) -> Result<Vec<Playlist>, String> {
    state.database.playlists().map_err(error_message)
}
#[tauri::command]
fn create_playlist(name: String, state: State<'_, AppState>) -> Result<Playlist, String> {
    if name.trim().is_empty() {
        return Err("A playlist needs a name.".to_owned());
    }
    state.database.create_playlist(&name).map_err(error_message)
}
#[tauri::command]
fn playlist_tracks(playlist_id: i64, state: State<'_, AppState>) -> Result<Vec<Track>, String> {
    state
        .database
        .playlist_tracks(playlist_id)
        .map_err(error_message)
}
#[tauri::command]
fn add_to_playlist(
    playlist_id: i64,
    track_id: i64,
    state: State<'_, AppState>,
) -> Result<(), String> {
    state
        .database
        .add_to_playlist(playlist_id, track_id)
        .map_err(error_message)
}
#[tauri::command]
fn remove_from_playlist(
    playlist_id: i64,
    track_id: i64,
    state: State<'_, AppState>,
) -> Result<(), String> {
    state
        .database
        .remove_from_playlist(playlist_id, track_id)
        .map_err(error_message)
}
#[tauri::command]
fn move_playlist_track(
    playlist_id: i64,
    track_id: i64,
    to_index: usize,
    state: State<'_, AppState>,
) -> Result<(), String> {
    state
        .database
        .move_playlist_track(playlist_id, track_id, to_index)
        .map_err(error_message)
}
#[tauri::command]
fn play_playlist(playlist_id: i64, state: State<'_, AppState>) -> Result<PlaybackState, String> {
    let tracks = state
        .database
        .playlist_tracks(playlist_id)
        .map_err(error_message)?;
    play_tracks(tracks, state)
}
#[tauri::command]
fn play_album(
    title: String,
    artist: String,
    state: State<'_, AppState>,
) -> Result<PlaybackState, String> {
    let tracks = state
        .database
        .album_tracks(&title, &artist)
        .map_err(error_message)?;
    play_tracks(tracks, state)
}
#[tauri::command]
fn play_artist(name: String, state: State<'_, AppState>) -> Result<PlaybackState, String> {
    let tracks = state.database.artist_tracks(&name).map_err(error_message)?;
    play_tracks(tracks, state)
}

#[tauri::command]
async fn scan_library(path: String, state: State<'_, AppState>) -> Result<ScanReport, String> {
    let path = std::path::PathBuf::from(path);
    let scan_path = path.clone();
    let artwork = state.artwork.clone();
    let scan = tauri::async_runtime::spawn_blocking(move || scan_folder(&scan_path, &artwork))
        .await
        .map_err(error_message)?
        .map_err(error_message)?;
    state
        .database
        .reconcile_source(&path, &scan.tracks)
        .map_err(error_message)?;
    state
        .watcher
        .update_sources(state.database.sources().map_err(error_message)?);
    Ok(scan.report)
}

#[tauri::command]
fn library_sources(state: State<'_, AppState>) -> Result<Vec<LibrarySource>, String> {
    state.database.sources().map_err(error_message)
}

#[tauri::command]
async fn fetch_missing_artwork(state: State<'_, AppState>) -> Result<ArtworkFetchReport, String> {
    artwork::fetch_missing_artwork(state.database.clone(), state.artwork.clone()).await
}

#[tauri::command]
fn theme_accent() -> theme::ThemeAccent {
    theme::active_accent()
}

#[tauri::command]
async fn rescan_source(source_id: i64, state: State<'_, AppState>) -> Result<ScanReport, String> {
    let source = state
        .database
        .source_by_id(source_id)
        .map_err(error_message)?
        .ok_or_else(|| "That library folder no longer exists in Omelody.".to_owned())?;
    let path = std::path::PathBuf::from(&source.path);
    let cache = state
        .database
        .source_scan_cache(source_id)
        .map_err(error_message)?;
    let scan_path = path.clone();
    let artwork = state.artwork.clone();
    let scan = tauri::async_runtime::spawn_blocking(move || {
        scan_folder_with_cache(&scan_path, &cache, &artwork)
    })
    .await
    .map_err(error_message)?
    .map_err(error_message)?;
    state
        .database
        .reconcile_source(&path, &scan.tracks)
        .map_err(error_message)?;
    Ok(scan.report)
}
#[tauri::command]
fn remove_library_source(source_id: i64, state: State<'_, AppState>) -> Result<(), String> {
    state
        .database
        .remove_source(source_id)
        .map_err(error_message)?;
    state
        .watcher
        .update_sources(state.database.sources().map_err(error_message)?);
    Ok(())
}

#[tauri::command]
fn play_track(track_id: i64, state: State<'_, AppState>) -> Result<PlaybackState, String> {
    let track = state
        .database
        .track_by_id(track_id)
        .map_err(error_message)?
        .ok_or_else(|| "That track is no longer in the local library.".to_owned())?;
    state
        .playback
        .command(Action::Play(track))
        .map_err(error_message)
}

fn play_collection(
    tracks: Vec<Track>,
    track_id: i64,
    state: State<'_, AppState>,
) -> Result<PlaybackState, String> {
    play_tracks(collection_starting_at(tracks, track_id)?, state)
}

fn play_tracks(tracks: Vec<Track>, state: State<'_, AppState>) -> Result<PlaybackState, String> {
    if tracks.is_empty() {
        return Err("There are no available tracks in this collection.".to_owned());
    }
    state
        .playback
        .command(Action::PlayCollection(tracks))
        .map_err(error_message)
}

fn collection_starting_at(mut tracks: Vec<Track>, track_id: i64) -> Result<Vec<Track>, String> {
    let index = tracks
        .iter()
        .position(|track| track.id == track_id)
        .ok_or_else(|| "That track is no longer in the local library.".to_owned())?;
    tracks.rotate_left(index);
    Ok(tracks)
}

#[tauri::command]
fn play_library_track(track_id: i64, state: State<'_, AppState>) -> Result<PlaybackState, String> {
    let tracks = state
        .database
        .library_summary()
        .map_err(error_message)?
        .tracks;
    play_collection(tracks, track_id, state)
}

#[tauri::command]
fn play_favorite_track(track_id: i64, state: State<'_, AppState>) -> Result<PlaybackState, String> {
    let tracks = state.database.favorite_tracks().map_err(error_message)?;
    play_collection(tracks, track_id, state)
}

#[tauri::command]
fn pause_playback(state: State<'_, AppState>) -> Result<PlaybackState, String> {
    state.playback.command(Action::Pause).map_err(error_message)
}

#[tauri::command]
fn resume_playback(state: State<'_, AppState>) -> Result<PlaybackState, String> {
    state
        .playback
        .command(Action::Resume)
        .map_err(error_message)
}

#[tauri::command]
fn playback_state(state: State<'_, AppState>) -> Result<PlaybackState, String> {
    state.playback.command(Action::State).map_err(error_message)
}

#[tauri::command]
fn set_analysis_enabled(
    enabled: bool,
    state: State<'_, AppState>,
) -> Result<PlaybackState, String> {
    state
        .playback
        .command(Action::SetAnalysisEnabled(enabled))
        .map_err(error_message)
}

#[tauri::command]
fn stop_playback(state: State<'_, AppState>) -> Result<PlaybackState, String> {
    state.playback.command(Action::Stop).map_err(error_message)
}
#[tauri::command]
fn seek_playback(
    position_seconds: f64,
    state: State<'_, AppState>,
) -> Result<PlaybackState, String> {
    state
        .playback
        .command(Action::Seek(position_seconds))
        .map_err(error_message)
}
#[tauri::command]
fn set_volume(volume: f64, state: State<'_, AppState>) -> Result<PlaybackState, String> {
    state
        .playback
        .command(Action::SetVolume(volume))
        .map_err(error_message)
}
#[tauri::command]
fn toggle_mute(state: State<'_, AppState>) -> Result<PlaybackState, String> {
    state
        .playback
        .command(Action::ToggleMute)
        .map_err(error_message)
}
#[tauri::command]
fn next_track(state: State<'_, AppState>) -> Result<PlaybackState, String> {
    state.playback.command(Action::Next).map_err(error_message)
}
#[tauri::command]
fn previous_track(state: State<'_, AppState>) -> Result<PlaybackState, String> {
    state
        .playback
        .command(Action::Previous)
        .map_err(error_message)
}
#[tauri::command]
fn enqueue_track(
    track_id: i64,
    next: bool,
    state: State<'_, AppState>,
) -> Result<PlaybackState, String> {
    let track = state
        .database
        .track_by_id(track_id)
        .map_err(error_message)?
        .ok_or_else(|| "That track is no longer in the local library.".to_owned())?;
    state
        .playback
        .command(Action::Enqueue { track, next })
        .map_err(error_message)
}
#[tauri::command]
fn remove_queue_item(
    queue_item_id: i64,
    state: State<'_, AppState>,
) -> Result<PlaybackState, String> {
    state
        .playback
        .command(Action::Remove(queue_item_id))
        .map_err(error_message)
}
#[tauri::command]
fn move_queue_item(
    queue_item_id: i64,
    to_index: usize,
    state: State<'_, AppState>,
) -> Result<PlaybackState, String> {
    state
        .playback
        .command(Action::Move {
            queue_item_id,
            to_index,
        })
        .map_err(error_message)
}
#[tauri::command]
fn clear_queue(state: State<'_, AppState>) -> Result<PlaybackState, String> {
    state.playback.command(Action::Clear).map_err(error_message)
}
#[tauri::command]
fn toggle_shuffle(state: State<'_, AppState>) -> Result<PlaybackState, String> {
    state
        .playback
        .command(Action::ToggleShuffle)
        .map_err(error_message)
}
#[tauri::command]
fn cycle_repeat(state: State<'_, AppState>) -> Result<PlaybackState, String> {
    state
        .playback
        .command(Action::CycleRepeat)
        .map_err(error_message)
}

fn error_message(error: impl std::fmt::Display) -> String {
    let message = error.to_string();
    eprintln!("[omelody] {message}");
    message
}

pub fn run() {
    tauri::Builder::default()
        .plugin(tauri_plugin_dialog::init())
        .setup(|app| {
            let data_dir = app.path().app_data_dir()?;
            fs::create_dir_all(&data_dir)?;
            let database = Database::open(data_dir.join("omelody.sqlite3"))?;
            let playback = AudioController::new(database.clone(), app.handle().clone())
                .map_err(std::io::Error::other)?;
            mpris::start(playback.clone());
            let artwork = ArtworkCache::new(data_dir.join("artwork"));
            let watcher = watcher::LibraryWatchController::start(
                database.clone(),
                artwork.clone(),
                app.handle().clone(),
            );
            watcher.update_sources(database.sources()?);
            app.manage(AppState {
                database,
                playback,
                watcher,
                artwork,
            });
            Ok(())
        })
        .invoke_handler(tauri::generate_handler![
            library_summary,
            library_albums,
            library_artists,
            search_library,
            favorite_track_ids,
            favorite_tracks,
            toggle_favorite,
            playlists,
            create_playlist,
            playlist_tracks,
            add_to_playlist,
            remove_from_playlist,
            move_playlist_track,
            play_playlist,
            play_album,
            play_artist,
            scan_library,
            library_sources,
            fetch_missing_artwork,
            theme_accent,
            rescan_source,
            remove_library_source,
            play_track,
            play_library_track,
            play_favorite_track,
            pause_playback,
            resume_playback,
            playback_state,
            set_analysis_enabled,
            stop_playback,
            seek_playback,
            set_volume,
            toggle_mute,
            next_track,
            previous_track,
            enqueue_track,
            remove_queue_item,
            move_queue_item,
            clear_queue,
            toggle_shuffle,
            cycle_repeat
        ])
        .run(tauri::generate_context!())
        .expect("error while running Omelody");
}

#[cfg(test)]
mod tests {
    use super::*;

    fn track(id: i64) -> Track {
        Track {
            id,
            path: format!("/music/{id}.flac"),
            title: id.to_string(),
            artist: None,
            album: None,
            duration_seconds: None,
            artwork_path: None,
            artwork_accent: None,
        }
    }

    #[test]
    fn collection_queue_starts_at_the_selected_track_and_wraps() {
        let tracks = collection_starting_at(vec![track(1), track(2), track(3)], 2).unwrap();
        assert_eq!(
            tracks.into_iter().map(|track| track.id).collect::<Vec<_>>(),
            [2, 3, 1]
        );
    }
}
