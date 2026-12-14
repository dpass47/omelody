#include "watcher.h"

#include <QDir>
#include <QDirIterator>
#include <QFileInfo>

LibraryWatcher::LibraryWatcher(QObject *parent) : QObject(parent) {
    m_debounce.setSingleShot(true);
    m_debounce.setInterval(900);
    connect(&m_watcher, &QFileSystemWatcher::directoryChanged, this, &LibraryWatcher::onDirectoryChanged);
    connect(&m_debounce, &QTimer::timeout, this, &LibraryWatcher::flushPending);
}

void LibraryWatcher::setSources(const QVector<LibrarySource> &sources) {
    const QStringList currentDirs = m_watcher.directories();
    if (!currentDirs.isEmpty())
        m_watcher.removePaths(currentDirs);
    m_sources.clear();
    m_pending.clear();
    m_debounce.stop();

    for (const LibrarySource &source : sources) {
        if (!QFileInfo(source.path).isDir())
            continue;
        m_sources.insert(source.id, source.path);
        watchRecursively(source.id, source.path);
    }
}

void LibraryWatcher::watchRecursively(qint64, const QString &rootPath) {
    QStringList dirs;
    dirs << rootPath;
    QDirIterator it(rootPath, QDir::Dirs | QDir::NoDotAndDotDot | QDir::Readable, QDirIterator::Subdirectories);
    int limit = 2000;
    while (it.hasNext() && limit-- > 0)
        dirs << it.next();
    m_watcher.addPaths(dirs);
}

void LibraryWatcher::onDirectoryChanged(const QString &path) {
    for (auto it = m_sources.constBegin(); it != m_sources.constEnd(); ++it) {
        if (path == it.value() || path.startsWith(it.value() + QLatin1Char('/'))
            || it.value().startsWith(path + QLatin1Char('/'))) {
            m_pending.insert(it.key());
        }
    }
    // Re-add any newly created subdirectories under watched roots.
    if (QFileInfo(path).isDir()) {
        QDir dir(path);
        for (const QFileInfo &sub : dir.entryInfoList(QDir::Dirs | QDir::NoDotAndDotDot | QDir::Readable))
            m_watcher.addPath(sub.absoluteFilePath());
    }
    if (!m_pending.isEmpty())
        m_debounce.start();
}

void LibraryWatcher::flushPending() {
    const QSet<qint64> changed = std::move(m_pending);
    m_pending.clear();
    for (qint64 sourceId : changed)
        emit sourceChanged(sourceId);
}
