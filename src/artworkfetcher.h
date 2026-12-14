#pragma once

#include <QNetworkAccessManager>
#include <QObject>
#include <QPointer>
#include <QTimer>
#include <QVector>

#include "models.h"

class ArtworkCache;
class Database;
class QNetworkReply;

// Explicit, user-triggered remote artwork lookup. Queries MusicBrainz Cover Art
// Archive first and falls back to Apple's public iTunes Search API. Normal scans,
// watches, and playback stay 100% offline.
class ArtworkFetcher : public QObject {
    Q_OBJECT

public:
    explicit ArtworkFetcher(Database &database, ArtworkCache &cache, QObject *parent = nullptr);

    bool running() const { return m_running; }
    int progressCurrent() const { return m_progressCurrent; }
    int progressTotal() const { return m_progressTotal; }
    void start();
    void cancel();

    static QString normalizedKey(const QString &value);

signals:
    void progressChanged();
    void finished(const ArtworkFetchReport &report, bool canceled);

private:
    void processNext();
    void queryMusicBrainz(const Album &album);
    void queryItunes(const Album &album);
    void downloadCover(const Album &album, const QUrl &imageUrl, bool fallbackToItunes);
    void scheduleNext();
    void finishRun(bool wasCanceled);

    static constexpr int kMaxLookupsPerRun = 100;

    Database &m_database;
    ArtworkCache &m_cache;
    QNetworkAccessManager m_network;
    QPointer<QNetworkReply> m_activeReply;
    QTimer m_rateTimer;
    QVector<Album> m_pending;
    int m_index = 0;
    int m_progressCurrent = 0;
    int m_progressTotal = 0;
    bool m_running = false;
    bool m_cancelRequested = false;
    ArtworkFetchReport m_report;
};
