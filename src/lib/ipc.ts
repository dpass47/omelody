import { invoke } from '@tauri-apps/api/core';

export interface Track {
  id: number;
  path: string;
  title: string;
  artist: string | null;
  album: string | null;
  durationSeconds: number | null;
  artworkPath: string | null;
  artworkAccent: string | null;
}

export interface LibrarySummary {
  root: string | null;
  tracks: Track[];
  sources: LibrarySource[];
}
export interface LibrarySource { id: number; path: string; trackCount: number; lastScanAt: number | null }
export interface Album { title: string; artist: string; trackCount: number; totalDurationSeconds: number; artworkPath: string | null; artworkAccent: string | null }
export interface Artist { name: string; albumCount: number; trackCount: number }
export interface SearchResults { tracks: Track[]; albums: Album[]; artists: Artist[] }
export interface Playlist { id: number; name: string; trackCount: number }
export interface ArtworkFetchReport { considered: number; downloaded: number; unavailable: number; failed: number; limited: boolean }
export interface ThemeAccent { accent: string | null; foreground: string | null }

export interface ScanReport {
  root: string;
  discovered: number;
  indexed: number;
  skipped: number;
  warnings: string[];
}

export type PlaybackStatus = 'stopped' | 'playing' | 'paused' | 'buffering';
export type RepeatMode = 'off' | 'all' | 'one';

export interface QueueItem { id: number; track: Track }

export interface PlaybackState {
  status: PlaybackStatus;
  trackId: number | null;
  currentTrack: Track | null;
  positionSeconds: number;
  durationSeconds: number | null;
  volume: number;
  muted: boolean;
  shuffle: boolean;
  repeatMode: RepeatMode;
  queue: QueueItem[];
  message: string | null;
}
export interface AudioAnalysis { spectrum: number[]; waveform: number[]; rms: number; peak: number; bass: number; mid: number; treble: number; transient: number; leftRms: number; rightRms: number }

export const librarySummary = () => invoke<LibrarySummary>('library_summary');
export const libraryAlbums = () => invoke<Album[]>('library_albums');
export const libraryArtists = () => invoke<Artist[]>('library_artists');
export const searchLibrary = (query: string) => invoke<SearchResults>('search_library', { query });
export const playAlbum = (title: string, artist: string) => invoke<PlaybackState>('play_album', { title, artist });
export const playArtist = (name: string) => invoke<PlaybackState>('play_artist', { name });
export const favoriteTrackIds = () => invoke<number[]>('favorite_track_ids');
export const favoriteTracks = () => invoke<Track[]>('favorite_tracks');
export const toggleFavorite = (trackId: number) => invoke<boolean>('toggle_favorite', { trackId });
export const playlists = () => invoke<Playlist[]>('playlists');
export const createPlaylist = (name: string) => invoke<Playlist>('create_playlist', { name });
export const playlistTracks = (playlistId: number) => invoke<Track[]>('playlist_tracks', { playlistId });
export const addToPlaylist = (playlistId: number, trackId: number) => invoke<void>('add_to_playlist', { playlistId, trackId });
export const removeFromPlaylist = (playlistId: number, trackId: number) => invoke<void>('remove_from_playlist', { playlistId, trackId });
export const movePlaylistTrack = (playlistId: number, trackId: number, toIndex: number) => invoke<void>('move_playlist_track', { playlistId, trackId, toIndex });
export const playPlaylist = (playlistId: number) => invoke<PlaybackState>('play_playlist', { playlistId });
export const scanLibrary = (path: string) => invoke<ScanReport>('scan_library', { path });
export const librarySources = () => invoke<LibrarySource[]>('library_sources');
export const fetchMissingArtwork = () => invoke<ArtworkFetchReport>('fetch_missing_artwork');
export const themeAccent = () => invoke<ThemeAccent>('theme_accent');
export const rescanSource = (sourceId: number) => invoke<ScanReport>('rescan_source', { sourceId });
export const removeLibrarySource = (sourceId: number) => invoke<void>('remove_library_source', { sourceId });
export const playTrack = (trackId: number) => invoke<PlaybackState>('play_track', { trackId });
export const playLibraryTrack = (trackId: number) => invoke<PlaybackState>('play_library_track', { trackId });
export const playFavoriteTrack = (trackId: number) => invoke<PlaybackState>('play_favorite_track', { trackId });
export const pausePlayback = () => invoke<PlaybackState>('pause_playback');
export const resumePlayback = () => invoke<PlaybackState>('resume_playback');
export const playbackState = () => invoke<PlaybackState>('playback_state');
export const setAnalysisEnabled = (enabled: boolean) => invoke<PlaybackState>('set_analysis_enabled', { enabled });
export const stopPlayback = () => invoke<PlaybackState>('stop_playback');
export const seekPlayback = (positionSeconds: number) => invoke<PlaybackState>('seek_playback', { positionSeconds });
export const setVolume = (volume: number) => invoke<PlaybackState>('set_volume', { volume });
export const toggleMute = () => invoke<PlaybackState>('toggle_mute');
export const nextTrack = () => invoke<PlaybackState>('next_track');
export const previousTrack = () => invoke<PlaybackState>('previous_track');
export const enqueueTrack = (trackId: number, next = false) => invoke<PlaybackState>('enqueue_track', { trackId, next });
export const removeQueueItem = (queueItemId: number) => invoke<PlaybackState>('remove_queue_item', { queueItemId });
export const moveQueueItem = (queueItemId: number, toIndex: number) => invoke<PlaybackState>('move_queue_item', { queueItemId, toIndex });
export const clearQueue = () => invoke<PlaybackState>('clear_queue');
export const toggleShuffle = () => invoke<PlaybackState>('toggle_shuffle');
export const cycleRepeat = () => invoke<PlaybackState>('cycle_repeat');
