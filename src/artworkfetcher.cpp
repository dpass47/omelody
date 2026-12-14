#include "artworkfetcher.h"

#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QNetworkReply>
#include <QNetworkRequest>
#include <QUrlQuery>

#include "database.h"
#include "scanner.h"

namespace {

constexpr const char *kUserAgent = "Omelody/0.4 (https://github.com/omacom/omelody)";

QString escapeLucene(const QString &input) {
    QString out = input;
    out.replace('\\', QStringLiteral("\\\\"));
    out.replace('"', QStringLiteral("\\\""));
    return out;
}

} // namespace

ArtworkFetcher::ArtworkFetcher(Database &database, ArtworkCache &cache, QObject *parent)
    : QObject(parent), m_database(database), m_cache(cache) {
    m_rateTimer.setSingleShot(true);
    m_rateTimer.setInterval(250);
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
    m_progressCurrent = 0;
    m_progressTotal = static_cast<int>(m_pending.size());
    m_cancelRequested = false;
    m_running = true;
    emit progressChanged();
    processNext();
}

void ArtworkFetcher::cancel() {
    if (!m_running)
        return;
    m_cancelRequested = true;
    m_rateTimer.stop();
    if (m_activeReply)
        m_activeReply->abort();
    else
        finishRun(true);
}

void ArtworkFetcher::finishRun(bool wasCanceled) {
    m_running = false;
    m_cancelRequested = false;
    m_activeReply = nullptr;
    emit progressChanged();
    emit finished(m_report, wasCanceled);
}

void ArtworkFetcher::scheduleNext() {
    if (m_cancelRequested) {
        finishRun(true);
        return;
    }
    ++m_index;
    m_progressCurrent = qMin(m_index, m_progressTotal);
    emit progressChanged();
    if (m_index >= m_pending.size()) {
        finishRun(false);
        return;
    }
    m_rateTimer.start();
}

void ArtworkFetcher::processNext() {
    if (m_cancelRequested) {
        finishRun(true);
        return;
    }

    while (m_index < m_pending.size()) {
        const Album &album = m_pending[m_index];
        if (album.title == QStringLiteral("Unknown album") || album.artist == QStringLiteral("Unknown artist")) {
            ++m_report.unavailable;
            ++m_index;
            m_progressCurrent = qMin(m_index, m_progressTotal);
            continue;
        }
        break;
    }
    emit progressChanged();

    if (m_index >= m_pending.size()) {
        finishRun(false);
        return;
    }

    const Album album = m_pending[m_index];
    ++m_report.considered;
    queryMusicBrainz(album);
}

void ArtworkFetcher::queryMusicBrainz(const Album &album) {
    QUrl url(QStringLiteral("https://musicbrainz.org/ws/2/release/"));
    QUrlQuery query;
    query.addQueryItem(QStringLiteral("query"),
                       QStringLiteral("release:\"%1\" AND artist:\"%2\"")
                           .arg(escapeLucene(album.title), escapeLucene(album.artist)));
    query.addQueryItem(QStringLiteral("fmt"), QStringLiteral("json"));
    query.addQueryItem(QStringLiteral("limit"), QStringLiteral("5"));
    url.setQuery(query);

    QNetworkRequest req(url);
    req.setTransferTimeout(10000);
    req.setHeader(QNetworkRequest::UserAgentHeader, QString::fromLatin1(kUserAgent));
    req.setAttribute(QNetworkRequest::RedirectPolicyAttribute, QNetworkRequest::NoLessSafeRedirectPolicy);

    QNetworkReply *reply = m_network.get(req);
    m_activeReply = reply;
    connect(reply, &QNetworkReply::finished, this, [this, reply, album] {
        reply->deleteLater();
        if (m_activeReply == reply)
            m_activeReply = nullptr;
        if (m_cancelRequested) {
            finishRun(true);
            return;
        }

        QString mbid;
        if (reply->error() == QNetworkReply::NoError) {
            const QJsonObject root = QJsonDocument::fromJson(reply->readAll()).object();
            const QJsonArray releases = root.value(QStringLiteral("releases")).toArray();
            const QString titleKey = normalizedKey(album.title);
            const QString artistKey = normalizedKey(album.artist);

            for (const QJsonValue &val : releases) {
                const QJsonObject rel = val.toObject();
                if (normalizedKey(rel.value(QStringLiteral("title")).toString()) != titleKey)
                    continue;
                const QJsonArray credits = rel.value(QStringLiteral("artist-credit")).toArray();
                QString artistJoined;
                for (const QJsonValue &c : credits)
                    artistJoined += c.toObject().value(QStringLiteral("name")).toString();
                if (normalizedKey(artistJoined) == artistKey) {
                    mbid = rel.value(QStringLiteral("id")).toString();
                    if (!mbid.isEmpty())
                        break;
                }
            }
        }

        if (!mbid.isEmpty()) {
            const QUrl coverUrl(QStringLiteral("https://coverartarchive.org/release/%1/front-500").arg(mbid));
            downloadCover(album, coverUrl, true /* fallbackToItunes */);
        } else {
            queryItunes(album);
        }
    });
}

void ArtworkFetcher::queryItunes(const Album &album) {
    if (m_cancelRequested) {
        finishRun(true);
        return;
    }

    QUrl url(QStringLiteral("https://itunes.apple.com/search"));
    QUrlQuery query;
    query.addQueryItem(QStringLiteral("term"), album.artist + QLatin1Char(' ') + album.title);
    query.addQueryItem(QStringLiteral("entity"), QStringLiteral("album"));
    query.addQueryItem(QStringLiteral("limit"), QStringLiteral("10"));
    url.setQuery(query);

    QNetworkRequest req(url);
    req.setTransferTimeout(12000);
    req.setHeader(QNetworkRequest::UserAgentHeader, QString::fromLatin1(kUserAgent));

    QNetworkReply *reply = m_network.get(req);
    m_activeReply = reply;
    connect(reply, &QNetworkReply::finished, this, [this, reply, album] {
        reply->deleteLater();
        if (m_activeReply == reply)
            m_activeReply = nullptr;
        if (m_cancelRequested) {
            finishRun(true);
            return;
        }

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
        downloadCover(album, QUrl(matchedUrl), false);
    });
}

void ArtworkFetcher::downloadCover(const Album &album, const QUrl &imageUrl, bool fallbackToItunes) {
    if (m_cancelRequested) {
        finishRun(true);
        return;
    }

    QNetworkRequest req(imageUrl);
    req.setTransferTimeout(12000);
    req.setHeader(QNetworkRequest::UserAgentHeader, QString::fromLatin1(kUserAgent));
    req.setAttribute(QNetworkRequest::RedirectPolicyAttribute, QNetworkRequest::NoLessSafeRedirectPolicy);

    QNetworkReply *reply = m_network.get(req);
    m_activeReply = reply;
    connect(reply, &QNetworkReply::finished, this, [this, reply, album, fallbackToItunes] {
        reply->deleteLater();
        if (m_activeReply == reply)
            m_activeReply = nullptr;
        if (m_cancelRequested) {
            finishRun(true);
            return;
        }

        if (reply->error() != QNetworkReply::NoError) {
            if (fallbackToItunes) {
                queryItunes(album);
            } else {
                ++m_report.failed;
                scheduleNext();
            }
            return;
        }
        const QString contentType = reply->header(QNetworkRequest::ContentTypeHeader).toString();
        const ArtworkResult art = m_cache.storeRemote(reply->readAll(), contentType);
        if (art.path.isEmpty()) {
            if (fallbackToItunes) {
                queryItunes(album);
                return;
            }
            ++m_report.failed;
        } else if (m_database.setAlbumArtwork(album.title, album.artist, art.path, art.accent)) {
            ++m_report.downloaded;
        } else {
            ++m_report.failed;
        }
        scheduleNext();
    });
}
