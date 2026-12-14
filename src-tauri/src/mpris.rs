use std::{thread, time::Duration};

use async_std::task;
use futures_util::future::{Either, select};
use mpris_server::{LoopStatus, Metadata, PlaybackStatus as MprisStatus, Player, Time};

use crate::audio::{Action, AudioController, PlaybackState, PlaybackStatus, RepeatMode};

/// Starts a local MPRIS service. It mirrors playback-worker snapshots; all commands
/// are routed back through the same serialized controller used by Tauri commands.
pub fn start(controller: AudioController) {
    let _ = thread::Builder::new()
        .name("omelody-mpris".into())
        .spawn(move || task::block_on(run(controller)));
}

async fn run(controller: AudioController) {
    let player = match Player::builder("org.omelody.Omelody")
        .identity("Omelody")
        .can_play(true)
        .can_pause(true)
        .can_go_next(true)
        .can_go_previous(true)
        .can_seek(true)
        .can_control(true)
        .build()
        .await
    {
        Ok(player) => player,
        Err(error) => {
            eprintln!("[omelody] MPRIS unavailable: {error}");
            return;
        }
    };

    connect_callbacks(&player, controller.clone());
    let sync_loop = async {
        loop {
            if let Ok(state) = controller.command(Action::State)
                && let Err(error) = sync(&player, &state).await
            {
                eprintln!("[omelody] MPRIS update failed: {error}");
            }
            task::sleep(Duration::from_millis(500)).await;
        }
    };
    match select(Box::pin(player.run()), Box::pin(sync_loop)).await {
        Either::Left(_) | Either::Right(_) => {}
    }
}

fn connect_callbacks(player: &Player, controller: AudioController) {
    let next = controller.clone();
    player.connect_next(move |_| {
        let _ = next.command(Action::Next);
    });
    let previous = controller.clone();
    player.connect_previous(move |_| {
        let _ = previous.command(Action::Previous);
    });
    let pause = controller.clone();
    player.connect_pause(move |_| {
        let _ = pause.command(Action::Pause);
    });
    let stop = controller.clone();
    player.connect_stop(move |_| {
        let _ = stop.command(Action::Stop);
    });
    let play = controller.clone();
    player.connect_play(move |_| {
        let _ = play.command(Action::Resume);
    });
    let toggle = controller.clone();
    player.connect_play_pause(move |_| {
        let action = match toggle.command(Action::State) {
            Ok(state) if state.status == PlaybackStatus::Playing => Action::Pause,
            _ => Action::Resume,
        };
        let _ = toggle.command(action);
    });
    let seek = controller.clone();
    player.connect_seek(move |_, offset| {
        if let Ok(state) = seek.command(Action::State) {
            let _ = seek.command(Action::Seek(
                state.position_seconds + offset.as_micros() as f64 / 1_000_000.0,
            ));
        }
    });
    let position = controller.clone();
    player.connect_set_position(move |_, _, value| {
        let _ = position.command(Action::Seek(value.as_micros() as f64 / 1_000_000.0));
    });
    let volume = controller.clone();
    player.connect_set_volume(move |_, value| {
        let _ = volume.command(Action::SetVolume(value));
    });
    let shuffle = controller.clone();
    player.connect_set_shuffle(move |_, enabled| {
        let _ = shuffle.command(Action::SetShuffle(enabled));
    });
    let repeat = controller;
    player.connect_set_loop_status(move |_, status| {
        let mode = match status {
            LoopStatus::None => RepeatMode::Off,
            LoopStatus::Track => RepeatMode::One,
            LoopStatus::Playlist => RepeatMode::All,
        };
        let _ = repeat.command(Action::SetRepeat(mode));
    });
}

async fn sync(player: &Player, state: &PlaybackState) -> mpris_server::zbus::Result<()> {
    let status = match state.status {
        PlaybackStatus::Playing | PlaybackStatus::Buffering => MprisStatus::Playing,
        PlaybackStatus::Paused => MprisStatus::Paused,
        PlaybackStatus::Stopped => MprisStatus::Stopped,
    };
    player.set_playback_status(status).await?;
    player.set_volume(state.volume).await?;
    player.set_shuffle(state.shuffle).await?;
    player
        .set_loop_status(match state.repeat_mode {
            RepeatMode::Off => LoopStatus::None,
            RepeatMode::One => LoopStatus::Track,
            RepeatMode::All => LoopStatus::Playlist,
        })
        .await?;
    player.set_position(Time::from_micros(
        (state.position_seconds * 1_000_000.0) as i64,
    ));
    let metadata = match &state.current_track {
        Some(track) => {
            let mut builder = Metadata::builder()
                .title(&track.title)
                .artist([track.artist.as_deref().unwrap_or("Unknown artist")])
                .album(track.album.as_deref().unwrap_or("Unknown album"));
            if let Some(duration) = track.duration_seconds {
                builder = builder.length(Time::from_secs(duration));
            }
            if let Some(url) = track
                .artwork_path
                .as_deref()
                .and_then(|path| url::Url::from_file_path(path).ok())
            {
                builder = builder.art_url(url.as_str());
            }
            builder.build()
        }
        None => Metadata::new(),
    };
    player.set_metadata(metadata).await
}
