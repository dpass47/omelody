#include "artworkfetcher.h"

#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QNetworkReply>
#include <QNetworkRequest>
#include <QUrlQuery>

#include "database.h"
#include "scanner.h"

ArtworkFetcher::ArtworkFetcher(Database &database, ArtworkCache &cache, QObject *parent)
    : QObject(parent), m_database(database), m_cache(cache) {
    m_rateTimer.setSingleShot(true);
    m_rateTimer.setInterval(150);
    connect(&m_rateTimer, &QTimer::timeout, this, &ArtworkFetcher::processNext);
}

QString ArtworkFetcher::normalizedKey(const QString &value) {
    QString out;
    out.reserve(value.size());
    for (const QChar c : value) {
        if (c.isLetterOrNumber())
            out.append(c.toLower());
    }
    return out;
}

void ArtworkFetcher::start() {
    if (m_running)
        return;

    const QVector<Album> missing = m_database.albumsMissingArtwork();
    m_report = ArtworkFetchReport{};
    m_report.limited = missing.size() > kMaxLookupsPerRun;

    m_pending.clear();
    const int count = qMin(static_cast<int>(missing.size()), kMaxLookupsPerRun);
    m_pending.reserve(count);
    for (int i = 0; i < count; ++i)
        m_pending.append(missing[i]);

    m_index = 0;
    m_running = true;
    processNext();
}

void ArtworkFetcher::scheduleNext() {
    ++m_index;
    if (m_index >= m_pending.size()) {
        m_running = false;
        emit finished(m_report);
        return;
    }
    m_rateTimer.start();
}

void ArtworkFetcher::processNext() {
    while (m_index < m_pending.size()) {
        const Album &album = m_pending[m_index];
        if (album.title == QStringLiteral("Unknown album") || album.artist == QStringLiteral("Unknown artist")) {
            ++m_report.unavailable;
            ++m_index;
            continue;
        }
        break;
    }

    if (m_index >= m_pending.size()) {
        m_running = false;
        emit finished(m_report);
        return;
    }

    const Album album = m_pending[m_index];
    ++m_report.considered;

    QUrl url(QStringLiteral("https://itunes.apple.com/search"));
    QUrlQuery query;
    query.addQueryItem(QStringLiteral("term"), album.artist + QLatin1Char(' ') + album.title);
    query.addQueryItem(QStringLiteral("entity"), QStringLiteral("album"));
    query.addQueryItem(QStringLiteral("limit"), QStringLiteral("10"));
    url.setQuery(query);

    QNetworkRequest req(url);
    req.setTransferTimeout(12000);
    req.setHeader(QNetworkRequest::UserAgentHeader, QStringLiteral("Omelody/0.1 local artwork fetcher"));

    QNetworkReply *reply = m_network.get(req);
    connect(reply, &QNetworkReply::finished, this, [this, reply, album] {
        reply->deleteLater();
        if (reply->error() != QNetworkReply::NoError) {
            ++m_report.failed;
            scheduleNext();
            return;
        }
        const QJsonObject root = QJsonDocument::fromJson(reply->readAll()).object();
        const QJsonArray results = root.value(QStringLiteral("results")).toArray();
        const QString titleKey = normalizedKey(album.title);
        const QString artistKey = normalizedKey(album.artist);

        QString matchedUrl;
        for (const QJsonValue &val : results) {
            const QJsonObject item = val.toObject();
            if (normalizedKey(item.value(QStringLiteral("collectionName")).toString()) == titleKey
                && normalizedKey(item.value(QStringLiteral("artistName")).toString()) == artistKey) {
                matchedUrl = item.value(QStringLiteral("artworkUrl100")).toString();
                if (!matchedUrl.isEmpty())
                    break;
            }
        }
        if (matchedUrl.isEmpty()) {
            ++m_report.unavailable;
            scheduleNext();
            return;
        }
        matchedUrl.replace(QStringLiteral("100x100bb"), QStringLiteral("600x600bb"));
        downloadCover(album, QUrl(matchedUrl));
    });
}

void ArtworkFetcher::downloadCover(const Album &album, const QUrl &imageUrl) {
    QNetworkRequest req(imageUrl);
    req.setTransferTimeout(12000);
    req.setHeader(QNetworkRequest::UserAgentHeader, QStringLiteral("Omelody/0.1 local artwork fetcher"));

    QNetworkReply *reply = m_network.get(req);
    connect(reply, &QNetworkReply::finished, this, [this, reply, album] {
        reply->deleteLater();
        if (reply->error() != QNetworkReply::NoError) {
            ++m_report.failed;
            scheduleNext();
            return;
        }
        const QString contentType = reply->header(QNetworkRequest::ContentTypeHeader).toString();
        const ArtworkResult art = m_cache.storeRemote(reply->readAll(), contentType);
        if (art.path.isEmpty()) {
            ++m_report.failed;
        } else if (m_database.setAlbumArtwork(album.title, album.artist, art.path, art.accent)) {
            ++m_report.downloaded;
        } else {
            ++m_report.failed;
        }
        scheduleNext();
    });
}
