#pragma once

#include <QHash>
#include <QMutex>
#include <QString>
#include <QVector>

#include "models.h"

struct ArtworkResult {
    QString path;
    QString accent;
};

class ArtworkCache {
public:
    explicit ArtworkCache(QString directory);

    QString directory() const { return m_directory; }

    ArtworkResult storeBytes(const QByteArray &data, const QString &extensionHint = {});
    ArtworkResult storeRemote(const QByteArray &data, const QString &contentType);
    ArtworkResult storeSidecar(const QString &directoryPath);
    ArtworkResult storeLocalFile(const QString &filePath);
    int pruneUnused(const QSet<QString> &referencedPaths);

    static QString computeAccent(const QImage &image);

private:
    QString m_directory;
    mutable QMutex m_mutex;
    QHash<QString, QString> m_accentCache;
};

struct ScanOutcome {
    QVector<Track> tracks;
    ScanReport report;
    bool ok = false;
    QString error;
};

class LibraryScanner {
public:
    static bool isSupportedExtension(const QString &filePath);

    static ScanOutcome scanFolder(const QString &rootPath, ArtworkCache &artwork,
                                  const QHash<QString, Track> &cached = {});

    // Explicit opt-in metadata writer: ONLY called when the user saves in the
    // Tag Editor dialog. Scans and playback remain strictly read-only.
    static bool writeTrackTags(const QString &filePath, Track &track, QString *error = nullptr);
};
