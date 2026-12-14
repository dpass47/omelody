use std::{
    collections::{HashMap, HashSet},
    path::PathBuf,
    sync::mpsc,
    thread,
    time::{Duration, Instant},
};

use notify::{Config, Event, EventKind, RecommendedWatcher, RecursiveMode, Watcher};
use tauri::{AppHandle, Emitter};

use crate::{
    library::{ArtworkCache, scan_folder_with_cache},
    storage::{Database, LibrarySource},
};

const DEBOUNCE: Duration = Duration::from_millis(900);

#[derive(Clone)]
pub struct LibraryWatchController {
    commands: mpsc::Sender<Command>,
}

enum Command {
    Sources(Vec<LibrarySource>),
    Event(notify::Result<Event>),
}

impl LibraryWatchController {
    pub fn start(database: Database, artwork: ArtworkCache, app: AppHandle) -> Self {
        let (sender, receiver) = mpsc::channel();
        let callback_sender = sender.clone();
        thread::Builder::new()
            .name("omelody-library-watch".into())
            .spawn(move || run(receiver, callback_sender, database, artwork, app))
            .expect("could not start the library watcher thread");
        Self { commands: sender }
    }

    pub fn update_sources(&self, sources: Vec<LibrarySource>) {
        let _ = self.commands.send(Command::Sources(sources));
    }
}

fn run(
    receiver: mpsc::Receiver<Command>,
    callback_sender: mpsc::Sender<Command>,
    database: Database,
    artwork: ArtworkCache,
    app: AppHandle,
) {
    let mut watcher = match RecommendedWatcher::new(
        move |event| {
            let _ = callback_sender.send(Command::Event(event));
        },
        Config::default(),
    ) {
        Ok(watcher) => watcher,
        Err(error) => {
            eprintln!("[omelody] filesystem watching unavailable: {error}");
            return;
        }
    };
    let mut sources: HashMap<i64, PathBuf> = HashMap::new();
    let mut pending = HashSet::new();
    let mut deadline = None;

    loop {
        let wait = deadline.map(|time: Instant| time.saturating_duration_since(Instant::now()));
        let command = match wait {
            Some(wait) => receiver.recv_timeout(wait),
            None => receiver
                .recv()
                .map_err(|_| mpsc::RecvTimeoutError::Disconnected),
        };
        match command {
            Ok(Command::Sources(updated)) => {
                for path in sources.values() {
                    let _ = watcher.unwatch(path);
                }
                sources = updated
                    .into_iter()
                    .map(|source| (source.id, PathBuf::from(source.path)))
                    .collect();
                for path in sources.values() {
                    if let Err(error) = watcher.watch(path, RecursiveMode::Recursive) {
                        eprintln!("[omelody] could not watch {}: {error}", path.display());
                    }
                }
            }
            Ok(Command::Event(Ok(event))) if should_rescan(&event.kind) => {
                for (id, root) in &sources {
                    if event.paths.is_empty()
                        || event
                            .paths
                            .iter()
                            .any(|path| path.starts_with(root) || root.starts_with(path))
                    {
                        pending.insert(*id);
                    }
                }
                if !pending.is_empty() {
                    deadline = Some(Instant::now() + DEBOUNCE);
                }
            }
            Ok(Command::Event(Err(error))) => {
                eprintln!("[omelody] filesystem watch error: {error}")
            }
            Ok(Command::Event(Ok(_))) => {}
            Err(mpsc::RecvTimeoutError::Timeout) => {
                let changed = std::mem::take(&mut pending);
                deadline = None;
                for source_id in changed {
                    reconcile_source(&database, &artwork, &app, source_id);
                }
            }
            Err(mpsc::RecvTimeoutError::Disconnected) => return,
        }
    }
}

fn should_rescan(kind: &EventKind) -> bool {
    matches!(
        kind,
        EventKind::Create(_)
            | EventKind::Modify(_)
            | EventKind::Remove(_)
            | EventKind::Any
            | EventKind::Other
    )
}

fn reconcile_source(database: &Database, artwork: &ArtworkCache, app: &AppHandle, source_id: i64) {
    let Ok(Some(source)) = database.source_by_id(source_id) else {
        return;
    };
    let path = PathBuf::from(&source.path);
    let cache = match database.source_scan_cache(source_id) {
        Ok(cache) => cache,
        Err(error) => {
            eprintln!("[omelody] automatic library cache lookup failed: {error}");
            return;
        }
    };
    match scan_folder_with_cache(&path, &cache, artwork) {
        Ok(scan) => match database.reconcile_source(&path, &scan.tracks) {
            Ok(_) => {
                let _ = app.emit("library-changed", source_id);
            }
            Err(error) => eprintln!("[omelody] automatic library reconciliation failed: {error}"),
        },
        Err(error) => eprintln!(
            "[omelody] automatic rescan failed for {}: {error}",
            path.display()
        ),
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use notify::event::{CreateKind, ModifyKind, RemoveKind};

    #[test]
    fn watches_library_content_events_but_not_access_events() {
        assert!(should_rescan(&EventKind::Create(CreateKind::File)));
        assert!(should_rescan(&EventKind::Modify(ModifyKind::Data(
            notify::event::DataChange::Any
        ))));
        assert!(should_rescan(&EventKind::Remove(RemoveKind::File)));
        assert!(!should_rescan(&EventKind::Access(
            notify::event::AccessKind::Read
        )));
    }
}
