#pragma once

#include <QObject>
#include <QSet>
#include <QString>
#include <QVector>

#include <functional>
#include <memory>

#include "models.h"

class QNetworkAccessManager;
class QNetworkReply;

struct LyricsFetchReport {
    int considered = 0;
    int syncedFound = 0;
    int plainFound = 0;
    int unavailable = 0;
    int failed = 0;
};

// Fetches timestamped LRC (and plain fallback) lyrics from LRCLIB (lrclib.net)
// and caches them locally in Omelody's data directory without modifying audio files.
class LyricsFetcher : public QObject {
    Q_OBJECT

public:
    explicit LyricsFetcher(QString cacheDir, QObject *parent = nullptr);
    ~LyricsFetcher() override;

    void setNetworkProvider(std::function<QNetworkAccessManager *()> provider);

    QString cacheDir() const { return m_cacheDir; }
    bool batchRunning() const { return m_batchRunning; }
    bool singleRunning() const { return m_singleTrackId > 0; }
    int progressCurrent() const { return m_progressCurrent; }
    int progressTotal() const { return m_progressTotal; }

    // Fetch lyrics for a single track (e.g. currently playing track).
    void fetchForTrack(const Track &track);
    void cancelSingle();

    // Concurrent batch fetch for tracks missing local/cached lyrics.
    void startBatch(const QVector<Track> &tracks, bool skipRecentlyUnavailable = false);
    void cancelBatch();

    // Testable pure helper: selects the best LRCLIB search candidate.
    static QString selectBestCandidate(const QVector<QVariantMap> &candidates, const Track &wanted,
                                       bool *outSynced = nullptr);

signals:
    void trackLyricsReady(qint64 trackId, bool found, bool synced);
    void singleStateChanged();
    void batchProgressChanged();
    void batchFinished(const LyricsFetchReport &report, bool canceled);

private:
    QNetworkAccessManager &network();
    void queryGetApi(const Track &track, bool isBatch);
    void querySearchApi(const Track &track, bool isBatch);
    void finishSingle(qint64 trackId, bool found, bool synced);
    void pumpBatch();
    void completeBatchOne();
    void finishBatch(bool wasCanceled);

    QString m_cacheDir;
    std::function<QNetworkAccessManager *()> m_networkProvider;
    std::unique_ptr<QNetworkAccessManager> m_ownedNetwork;

    // Single-track state
    qint64 m_singleTrackId = 0;
    QNetworkReply *m_singleReply = nullptr;

    // Concurrent batch state
    bool m_batchRunning = false;
    bool m_batchCancel = false;
    bool m_batchPreparing = false;
    quint64 m_batchGeneration = 0;
    QVector<Track> m_pending;
    int m_nextIndex = 0;
    int m_inFlight = 0;
    int m_progressCurrent = 0;
    int m_progressTotal = 0;
    LyricsFetchReport m_report;
    QSet<QNetworkReply *> m_batchReplies;
};
