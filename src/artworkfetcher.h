#pragma once

#include <QNetworkAccessManager>
#include <QObject>
#include <QTimer>
#include <QVector>

#include "models.h"

class ArtworkCache;
class Database;

// Explicit, user-triggered remote artwork lookup against Apple's public iTunes
// Search API. Normal scans, watches, and playback stay 100% offline.
class ArtworkFetcher : public QObject {
    Q_OBJECT

public:
    explicit ArtworkFetcher(Database &database, ArtworkCache &cache, QObject *parent = nullptr);

    bool running() const { return m_running; }
    void start();

    static QString normalizedKey(const QString &value);

signals:
    void finished(const ArtworkFetchReport &report);

private:
    void processNext();
    void downloadCover(const Album &album, const QUrl &imageUrl);
    void scheduleNext();

    static constexpr int kMaxLookupsPerRun = 100;

    Database &m_database;
    ArtworkCache &m_cache;
    QNetworkAccessManager m_network;
    QTimer m_rateTimer;
    QVector<Album> m_pending;
    int m_index = 0;
    bool m_running = false;
    ArtworkFetchReport m_report;
};
