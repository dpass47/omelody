use std::{
    collections::HashSet,
    path::Path,
    sync::{
        Arc,
        atomic::{AtomicBool, Ordering},
        mpsc,
    },
    thread,
    time::{Duration, SystemTime, UNIX_EPOCH},
};

use gst::prelude::*;
use gstreamer as gst;
use serde::Serialize;
use tauri::{AppHandle, Emitter};
use url::Url;

use crate::analysis::{self, AudioAnalysis};
use crate::storage::{Database, QueueItem, QueueSettings, Track};

const PLAYBACK_EVENT: &str = "playback-state";

#[derive(Debug, Clone, Serialize, PartialEq, Eq)]
#[serde(rename_all = "lowercase")]
pub enum PlaybackStatus {
    Stopped,
    Playing,
    Paused,
    Buffering,
}

#[derive(Debug, Clone, Serialize, PartialEq, Eq)]
#[serde(rename_all = "lowercase")]
pub enum RepeatMode {
    Off,
    All,
    One,
}

impl RepeatMode {
    fn parse(value: &str) -> Self {
        match value {
            "all" => Self::All,
            "one" => Self::One,
            _ => Self::Off,
        }
    }
    fn as_str(&self) -> &'static str {
        match self {
            Self::Off => "off",
            Self::All => "all",
            Self::One => "one",
        }
    }
    pub fn next(&self) -> Self {
        match self {
            Self::Off => Self::All,
            Self::All => Self::One,
            Self::One => Self::Off,
        }
    }
}

#[derive(Debug, Clone, Serialize)]
#[serde(rename_all = "camelCase")]
pub struct PlaybackState {
    pub status: PlaybackStatus,
    pub track_id: Option<i64>,
    pub current_track: Option<Track>,
    pub position_seconds: f64,
    pub duration_seconds: Option<f64>,
    pub volume: f64,
    pub muted: bool,
    pub shuffle: bool,
    pub repeat_mode: RepeatMode,
    pub queue: Vec<QueueItem>,
    pub message: Option<String>,
}

#[derive(Clone)]
pub struct AudioController {
    sender: mpsc::Sender<Command>,
}

impl AudioController {
    pub fn new(database: Database, app: AppHandle) -> Result<Self, String> {
        let (sender, receiver) = mpsc::channel();
        thread::Builder::new()
            .name("omelody-playback".into())
            .spawn(move || worker(receiver, database, app))
            .map_err(|error| error.to_string())?;
        Ok(Self { sender })
    }
    pub fn command(&self, action: Action) -> Result<PlaybackState, String> {
        let (reply, response) = mpsc::channel();
        self.sender
            .send(Command { action, reply })
            .map_err(|_| "Playback worker is unavailable.".to_owned())?;
        response
            .recv_timeout(Duration::from_secs(3))
            .map_err(|_| "Playback worker did not respond.".to_owned())?
    }
}

pub enum Action {
    State,
    Play(Track),
    PlayCollection(Vec<Track>),
    Pause,
    Resume,
    Stop,
    Seek(f64),
    SetVolume(f64),
    ToggleMute,
    Next,
    Previous,
    Enqueue { track: Track, next: bool },
    Remove(i64),
    Move { queue_item_id: i64, to_index: usize },
    Clear,
    ToggleShuffle,
    CycleRepeat,
    SetShuffle(bool),
    SetRepeat(RepeatMode),
    SetAnalysisEnabled(bool),
}

struct Command {
    action: Action,
    reply: mpsc::Sender<Result<PlaybackState, String>>,
}

struct Worker {
    playbin: gst::Element,
    bus: gst::Bus,
    database: Database,
    app: AppHandle,
    queue: Vec<QueueItem>,
    current: Option<usize>,
    history: Vec<usize>,
    shuffle_seen: HashSet<i64>,
    shuffle_seed: u64,
    status: PlaybackStatus,
    volume: f64,
    muted: bool,
    shuffle: bool,
    repeat_mode: RepeatMode,
    position: f64,
    duration: Option<f64>,
    message: Option<String>,
    analysis_enabled: Arc<AtomicBool>,
    analysis_snapshot: AudioAnalysis,
    spectrum: gst::Element,
}

fn worker(receiver: mpsc::Receiver<Command>, database: Database, app: AppHandle) {
    let result = (|| -> Result<Worker, String> {
        gst::init().map_err(|error| format!("Could not initialize GStreamer: {error}"))?;
        let playbin = gst::ElementFactory::make("playbin3").build().map_err(|_| {
            "GStreamer playbin3 is not available. Install the GStreamer base plugins.".to_owned()
        })?;
        let analysis_enabled = Arc::new(AtomicBool::new(false));
        let (analysis_filter, spectrum) = analysis_filter()?;
        // `audio-filter` is inside playbin's decoded-audio path. GStreamer's
        // native spectrum element performs FFT work without copying PCM into
        // Rust or letting visualization work apply pressure to playback.
        playbin.set_property("audio-filter", analysis_filter);
        let bus = playbin
            .bus()
            .ok_or_else(|| "GStreamer did not provide a playback bus.".to_owned())?;
        let stored = database.load_queue().map_err(|error| error.to_string())?;
        playbin.set_property("volume", stored.settings.volume.clamp(0.0, 1.0));
        playbin.set_property("mute", stored.settings.muted);
        Ok(Worker {
            playbin,
            bus,
            database,
            app,
            queue: stored.items,
            current: stored.settings.current_index,
            history: Vec::new(),
            shuffle_seen: HashSet::new(),
            shuffle_seed: seed(),
            status: PlaybackStatus::Stopped,
            volume: stored.settings.volume,
            muted: stored.settings.muted,
            shuffle: stored.settings.shuffle,
            repeat_mode: RepeatMode::parse(&stored.settings.repeat_mode),
            position: 0.0,
            duration: None,
            message: None,
            analysis_enabled,
            analysis_snapshot: AudioAnalysis::silent(),
            spectrum,
        })
    })();
    match result {
        Ok(mut player) => player.run(receiver),
        Err(error) => {
            while let Ok(command) = receiver.recv() {
                let _ = command.reply.send(Err(error.clone()));
            }
        }
    }
}

impl Worker {
    fn run(&mut self, receiver: mpsc::Receiver<Command>) {
        self.emit();
        loop {
            while let Ok(command) = receiver.try_recv() {
                let result = self.apply(command.action);
                self.emit();
                let _ = command.reply.send(result);
            }
            if let Some(message) = self.bus.timed_pop_filtered(
                gst::ClockTime::from_mseconds(250),
                &[
                    gst::MessageType::Eos,
                    gst::MessageType::Error,
                    gst::MessageType::Buffering,
                    gst::MessageType::DurationChanged,
                    gst::MessageType::StateChanged,
                    gst::MessageType::Element,
                ],
            ) {
                self.handle_bus(message);
            }
            if self.status == PlaybackStatus::Playing {
                self.refresh_timing();
                self.emit();
            }
        }
    }

    fn apply(&mut self, action: Action) -> Result<PlaybackState, String> {
        self.message = None;
        match action {
            Action::State => {}
            Action::Play(track) => {
                self.play_track(track)?;
            }
            Action::PlayCollection(tracks) => self.play_collection(tracks)?,
            Action::Pause => self.pause()?,
            Action::Resume => self.resume()?,
            Action::Stop => self.stop()?,
            Action::Seek(position) => self.seek(position)?,
            Action::SetVolume(volume) => {
                self.volume = volume.clamp(0.0, 1.0);
                self.playbin.set_property("volume", self.volume);
                self.persist()?;
            }
            Action::ToggleMute => {
                self.muted = !self.muted;
                self.playbin.set_property("mute", self.muted);
                self.persist()?;
            }
            Action::Next => self.next(false)?,
            Action::Previous => self.previous()?,
            Action::Enqueue { track, next } => {
                self.enqueue(track, next);
                self.persist()?;
            }
            Action::Remove(id) => {
                self.remove(id)?;
            }
            Action::Move {
                queue_item_id,
                to_index,
            } => {
                self.move_item(queue_item_id, to_index)?;
            }
            Action::Clear => {
                self.stop()?;
                self.queue.clear();
                self.current = None;
                self.history.clear();
                self.persist()?;
            }
            Action::ToggleShuffle => {
                self.shuffle = !self.shuffle;
                self.shuffle_seen.clear();
                self.persist()?;
            }
            Action::CycleRepeat => {
                self.repeat_mode = self.repeat_mode.next();
                self.persist()?;
            }
            Action::SetShuffle(shuffle) => {
                self.shuffle = shuffle;
                self.shuffle_seen.clear();
                self.persist()?;
            }
            Action::SetRepeat(mode) => {
                self.repeat_mode = mode;
                self.persist()?;
            }
            Action::SetAnalysisEnabled(enabled) => {
                self.analysis_enabled.store(enabled, Ordering::Relaxed);
                self.spectrum.set_property("post-messages", enabled);
                if !enabled {
                    self.emit_analysis_silence();
                }
            }
        }
        Ok(self.snapshot())
    }

    fn play_track(&mut self, track: Track) -> Result<(), String> {
        let index = self
            .queue
            .iter()
            .position(|item| item.track.id == track.id)
            .unwrap_or_else(|| {
                let at = self.current.map_or(self.queue.len(), |index| index + 1);
                self.queue.insert(at, QueueItem { id: 0, track });
                at
            });
        self.current = Some(index);
        self.history.clear();
        self.persist()?;
        self.start_current()
    }
    fn play_collection(&mut self, tracks: Vec<Track>) -> Result<(), String> {
        let first_id = tracks
            .first()
            .map(|track| track.id)
            .ok_or_else(|| "There are no available tracks in this collection.".to_owned())?;
        self.queue = tracks
            .into_iter()
            .map(|track| QueueItem { id: 0, track })
            .collect();
        self.current = Some(0);
        self.history.clear();
        self.shuffle_seen.clear();
        self.persist()?;
        if self
            .queue
            .first()
            .is_some_and(|item| item.track.id == first_id)
        {
            self.start_current()
        } else {
            Err("Could not prepare the playback collection.".to_owned())
        }
    }
    fn enqueue(&mut self, track: Track, next: bool) {
        let index = if next {
            self.current.map_or(0, |current| current + 1)
        } else {
            self.queue.len()
        };
        self.queue.insert(index, QueueItem { id: 0, track });
        if let Some(current) = self.current
            && index <= current
        {
            self.current = Some(current + 1);
        }
    }
    fn pause(&mut self) -> Result<(), String> {
        if self.current.is_none() {
            return Err("No track has been selected yet.".into());
        }
        self.playbin
            .set_state(gst::State::Paused)
            .map_err(|error| error.to_string())?;
        self.status = PlaybackStatus::Paused;
        Ok(())
    }
    fn resume(&mut self) -> Result<(), String> {
        if self.current.is_none() {
            return Err("No track has been selected yet.".into());
        }
        if self.status == PlaybackStatus::Stopped {
            return self.start_current();
        }
        self.playbin
            .set_state(gst::State::Playing)
            .map_err(|error| error.to_string())?;
        self.status = PlaybackStatus::Playing;
        Ok(())
    }
    fn stop(&mut self) -> Result<(), String> {
        self.playbin
            .set_state(gst::State::Null)
            .map_err(|error| error.to_string())?;
        self.status = PlaybackStatus::Stopped;
        self.position = 0.0;
        self.emit_analysis_silence();
        Ok(())
    }
    fn seek(&mut self, position: f64) -> Result<(), String> {
        if self.current.is_none() {
            return Err("No track has been selected yet.".into());
        }
        let target = position.max(0.0).min(self.duration.unwrap_or(position));
        self.playbin
            .seek_simple(
                gst::SeekFlags::FLUSH | gst::SeekFlags::KEY_UNIT,
                gst::ClockTime::from_nseconds((target * 1_000_000_000.0) as u64),
            )
            .map_err(|_| "GStreamer could not seek in this track.".to_owned())?;
        self.position = target;
        Ok(())
    }
    fn next(&mut self, from_eos: bool) -> Result<(), String> {
        if self.queue.is_empty() {
            return self.stop();
        }
        if self.repeat_mode == RepeatMode::One && from_eos {
            return self.start_current();
        }
        let previous = self.current;
        let candidate = if self.shuffle {
            self.shuffled_next()
        } else {
            previous
                .map(|index| index + 1)
                .filter(|index| *index < self.queue.len())
                .or_else(|| {
                    if self.repeat_mode == RepeatMode::All {
                        Some(0)
                    } else {
                        None
                    }
                })
        };
        if let Some(index) = candidate {
            if let Some(old) = previous {
                self.history.push(old);
            }
            self.current = Some(index);
            self.persist()?;
            self.start_current()
        } else {
            self.stop()
        }
    }
    fn previous(&mut self) -> Result<(), String> {
        if self.position > 3.0 {
            return self.seek(0.0);
        }
        if let Some(index) = self
            .history
            .pop()
            .or_else(|| self.current.and_then(|current| current.checked_sub(1)))
        {
            self.current = Some(index);
            self.persist()?;
            self.start_current()
        } else {
            self.seek(0.0)
        }
    }
    fn shuffled_next(&mut self) -> Option<usize> {
        if self.queue.is_empty() {
            return None;
        }
        if let Some(current) = self.current {
            self.shuffle_seen.insert(self.queue[current].id);
        }
        if self.shuffle_seen.len() >= self.queue.len() {
            if self.repeat_mode == RepeatMode::Off {
                return None;
            }
            self.shuffle_seen.clear();
            if let Some(current) = self.current {
                self.shuffle_seen.insert(self.queue[current].id);
            }
        }
        let candidates = self
            .queue
            .iter()
            .enumerate()
            .filter(|(_, item)| !self.shuffle_seen.contains(&item.id))
            .map(|(index, _)| index)
            .collect::<Vec<_>>();
        if candidates.is_empty() {
            return None;
        }
        self.shuffle_seed ^= self.shuffle_seed << 13;
        self.shuffle_seed ^= self.shuffle_seed >> 7;
        self.shuffle_seed ^= self.shuffle_seed << 17;
        Some(candidates[(self.shuffle_seed as usize) % candidates.len()])
    }
    fn remove(&mut self, id: i64) -> Result<(), String> {
        let index = self
            .queue
            .iter()
            .position(|item| item.id == id)
            .ok_or_else(|| "Queue item no longer exists.".to_owned())?;
        let was_current = self.current == Some(index);
        self.queue.remove(index);
        if let Some(current) = self.current {
            self.current = if was_current {
                None
            } else if index < current {
                Some(current - 1)
            } else {
                Some(current)
            };
        }
        if was_current && !self.queue.is_empty() {
            self.current = Some(index.min(self.queue.len() - 1));
        }
        self.persist()?;
        if was_current {
            if self.current.is_some() {
                self.start_current()?;
            } else {
                self.stop()?;
            }
        }
        Ok(())
    }
    fn move_item(&mut self, id: i64, to: usize) -> Result<(), String> {
        let from = self
            .queue
            .iter()
            .position(|item| item.id == id)
            .ok_or_else(|| "Queue item no longer exists.".to_owned())?;
        let target = to.min(self.queue.len().saturating_sub(1));
        let item = self.queue.remove(from);
        self.queue.insert(target, item);
        if let Some(current) = self.current {
            self.current = Some(if current == from {
                target
            } else if from < current && target >= current {
                current - 1
            } else if from > current && target <= current {
                current + 1
            } else {
                current
            });
        }
        self.persist()
    }
    fn start_current(&mut self) -> Result<(), String> {
        let item = self
            .current
            .and_then(|index| self.queue.get(index))
            .ok_or_else(|| "No track has been selected yet.".to_owned())?;
        if !Path::new(&item.track.path).is_file() {
            self.message = Some(format!("{} is unavailable; skipping it.", item.track.title));
            return self.next(false);
        }
        let uri = Url::from_file_path(Path::new(&item.track.path)).map_err(|_| {
            "The selected file cannot be represented as a local file URI.".to_owned()
        })?;
        self.playbin
            .set_state(gst::State::Null)
            .map_err(|error| error.to_string())?;
        self.playbin.set_property("uri", uri.as_str());
        self.playbin
            .set_state(gst::State::Playing)
            .map_err(|error| error.to_string())?;
        self.status = PlaybackStatus::Playing;
        self.position = 0.0;
        self.duration = item.track.duration_seconds.map(|value| value as f64);
        self.emit_analysis_silence();
        Ok(())
    }
    fn refresh_timing(&mut self) {
        self.position = self
            .playbin
            .query_position::<gst::ClockTime>()
            .map(|time| time.nseconds() as f64 / 1_000_000_000.0)
            .unwrap_or(self.position);
        self.duration = self
            .playbin
            .query_duration::<gst::ClockTime>()
            .map(|time| time.nseconds() as f64 / 1_000_000_000.0)
            .or(self.duration);
    }
    fn handle_bus(&mut self, message: gst::Message) {
        match message.view() {
            gst::MessageView::Element(element) => {
                self.handle_spectrum(element);
                return;
            }
            gst::MessageView::Eos(..) => {
                if let Err(error) = self.next(true) {
                    self.message = Some(error);
                }
            }
            gst::MessageView::Error(error) => {
                self.message = Some(format!("Playback error: {}", error.error()));
                if let Err(next_error) = self.next(false) {
                    self.message = Some(next_error);
                }
            }
            gst::MessageView::Buffering(buffering) => {
                self.status = if buffering.percent() < 100 {
                    PlaybackStatus::Buffering
                } else {
                    PlaybackStatus::Playing
                };
            }
            gst::MessageView::DurationChanged(..) => self.refresh_timing(),
            _ => {}
        }
        self.emit();
    }
    fn handle_spectrum(&mut self, message: &gst::message::Element) {
        if !self.analysis_enabled.load(Ordering::Relaxed) {
            return;
        }
        let Some(structure) = message.structure() else {
            return;
        };
        if structure.name() != "spectrum" {
            return;
        }
        let Ok(values) = structure.get::<gst::Array>("magnitude") else {
            return;
        };
        let magnitudes: Vec<f32> = values
            .iter()
            .filter_map(|value| value.get::<f32>().ok())
            .collect();
        let Some(raw) = analysis::from_spectrum_db(&magnitudes, self.analysis_snapshot.rms) else {
            return;
        };
        analysis::smooth(&mut self.analysis_snapshot, raw);
        if let Err(error) = self.app.emit(
            analysis::AUDIO_ANALYSIS_EVENT,
            self.analysis_snapshot.clone(),
        ) {
            eprintln!("[omelody] could not emit audio analysis: {error}");
        }
    }
    fn persist(&mut self) -> Result<(), String> {
        let settings = QueueSettings {
            current_index: self.current,
            volume: self.volume,
            muted: self.muted,
            shuffle: self.shuffle,
            repeat_mode: self.repeat_mode.as_str().to_owned(),
        };
        self.database
            .save_queue(&mut self.queue, self.current, &settings)
            .map_err(|error| error.to_string())
    }
    fn snapshot(&self) -> PlaybackState {
        let current_track = self
            .current
            .and_then(|index| self.queue.get(index))
            .map(|item| item.track.clone());
        PlaybackState {
            status: self.status.clone(),
            track_id: current_track.as_ref().map(|track| track.id),
            current_track,
            position_seconds: self.position,
            duration_seconds: self.duration,
            volume: self.volume,
            muted: self.muted,
            shuffle: self.shuffle,
            repeat_mode: self.repeat_mode.clone(),
            queue: self.queue.clone(),
            message: self.message.clone(),
        }
    }
    fn emit(&self) {
        if let Err(error) = self.app.emit(PLAYBACK_EVENT, self.event_snapshot()) {
            eprintln!("[omelody] could not emit playback update: {error}");
        }
    }
    fn event_snapshot(&self) -> PlaybackState {
        // This runs four times per second during playback.  Do not construct
        // and discard a clone of the full collection queue merely to omit it
        // from the event payload: large libraries made that work enough to
        // starve the WebView and delayed unrelated visualizer events.
        let current_track = self
            .current
            .and_then(|index| self.queue.get(index))
            .map(|item| item.track.clone());
        PlaybackState {
            status: self.status.clone(),
            track_id: current_track.as_ref().map(|track| track.id),
            current_track,
            position_seconds: self.position,
            duration_seconds: self.duration,
            volume: self.volume,
            muted: self.muted,
            shuffle: self.shuffle,
            repeat_mode: self.repeat_mode.clone(),
            queue: Vec::new(),
            message: self.message.clone(),
        }
    }
    fn emit_analysis_silence(&mut self) {
        self.analysis_snapshot = AudioAnalysis::silent();
        if let Err(error) = self
            .app
            .emit(analysis::AUDIO_ANALYSIS_EVENT, AudioAnalysis::silent())
        {
            eprintln!("[omelody] could not reset audio analysis: {error}");
        }
    }
}

/// Construct `audioconvert ! audioresample ! caps ! spectrum` as a playbin
/// audio-filter. Spectrum posts its compact FFT values on playbin's bus while
/// passing audio through unchanged, so it cannot queue Rust-side PCM work.
fn analysis_filter() -> Result<(gst::Bin, gst::Element), String> {
    let bin = gst::Bin::new();
    let convert = gst::ElementFactory::make("audioconvert")
        .build()
        .map_err(|_| "GStreamer audioconvert is unavailable.".to_owned())?;
    let resample = gst::ElementFactory::make("audioresample")
        .build()
        .map_err(|_| "GStreamer audioresample is unavailable.".to_owned())?;
    let capsfilter = gst::ElementFactory::make("capsfilter")
        .build()
        .map_err(|_| "GStreamer capsfilter is unavailable.".to_owned())?;
    let spectrum = gst::ElementFactory::make("spectrum")
        .build()
        .map_err(|_| "GStreamer spectrum analyzer is unavailable.".to_owned())?;
    let caps = gst::Caps::builder("audio/x-raw")
        .field("format", "S16LE")
        .field("layout", "interleaved")
        .field("rate", 44_100_i32)
        .field("channels", 2_i32)
        .build();
    capsfilter.set_property("caps", &caps);
    spectrum.set_property("bands", 64_u32);
    spectrum.set_property("interval", 50_000_000_u64);
    spectrum.set_property("post-messages", false);
    spectrum.set_property("message-magnitude", true);
    spectrum.set_property("message-phase", false);
    spectrum.set_property("threshold", -72_i32);
    bin.add_many([&convert, &resample, &capsfilter, &spectrum])
        .map_err(|error| error.to_string())?;
    let sink_ghost = gst::GhostPad::builder_with_target(
        &convert
            .static_pad("sink")
            .ok_or_else(|| "GStreamer converter has no sink pad.".to_owned())?,
    )
    .map_err(|error| error.to_string())?
    .name("sink")
    .build();
    sink_ghost
        .set_active(true)
        .map_err(|error| error.to_string())?;
    bin.add_pad(&sink_ghost)
        .map_err(|error| error.to_string())?;
    gst::Element::link_many([&convert, &resample, &capsfilter, &spectrum])
        .map_err(|error| error.to_string())?;
    let ghost = gst::GhostPad::builder_with_target(
        &spectrum
            .static_pad("src")
            .ok_or_else(|| "GStreamer spectrum analyzer has no source pad.".to_owned())?,
    )
    .map_err(|error| error.to_string())?
    .name("src")
    .build();
    ghost.set_active(true).map_err(|error| error.to_string())?;
    bin.add_pad(&ghost).map_err(|error| error.to_string())?;
    Ok((bin, spectrum))
}

fn seed() -> u64 {
    SystemTime::now()
        .duration_since(UNIX_EPOCH)
        .map(|time| time.as_nanos() as u64)
        .unwrap_or(0x9e37_79b9)
}

impl Drop for Worker {
    fn drop(&mut self) {
        let _ = self.playbin.set_state(gst::State::Null);
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn native_spectrum_filter_posts_compact_band_messages() {
        gst::init().expect("GStreamer initializes for the native analyzer test");
        let pipeline = gst::Pipeline::new();
        let source = gst::ElementFactory::make("audiotestsrc")
            .property("num-buffers", 32_i32)
            .build()
            .expect("audiotestsrc is installed");
        let (filter, spectrum) = analysis_filter().expect("spectrum filter builds");
        spectrum.set_property("post-messages", true);
        let sink = gst::ElementFactory::make("fakesink")
            .build()
            .expect("fakesink is installed");
        pipeline
            .add_many([&source, filter.upcast_ref(), &sink])
            .expect("elements join test pipeline");
        gst::Element::link_many([&source, filter.upcast_ref(), &sink])
            .expect("test pipeline links");
        pipeline
            .set_state(gst::State::Playing)
            .expect("test pipeline starts");
        let bus = pipeline.bus().expect("test pipeline has a bus");
        let mut received = false;
        while let Some(message) = bus.timed_pop_filtered(
            gst::ClockTime::from_seconds(3),
            &[
                gst::MessageType::Element,
                gst::MessageType::Error,
                gst::MessageType::Eos,
            ],
        ) {
            match message.view() {
                gst::MessageView::Element(element)
                    if element
                        .structure()
                        .is_some_and(|structure| structure.name() == "spectrum") =>
                {
                    received = true;
                    break;
                }
                gst::MessageView::Error(error) => {
                    panic!("native spectrum pipeline failed: {}", error.error())
                }
                _ => {}
            }
        }
        pipeline
            .set_state(gst::State::Null)
            .expect("test pipeline stops");
        assert!(received, "native spectrum analyzer emitted no band message");
    }
}
