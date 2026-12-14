#include "metadatamatcher.h"

#include <QFileInfo>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QNetworkReply>
#include <QNetworkRequest>
#include <QRegularExpression>
#include <QUrlQuery>

#include <cmath>

#include "artworkfetcher.h"

namespace {

constexpr int kConcurrency = 6;
constexpr int kMaxTracksPerRun = 400;
constexpr char kUserAgent[] = "Omelody/0.7.0 (https://github.com/omacom/omarchy)";

QString cleanTrackQueryTitle(const QString &title) {
    QString s = title.trimmed();
    // Strip leading track numbers like "01 - " or "03. "
    static const QRegularExpression leadNum(QStringLiteral(R"(^\s*\d{1,3}\s*[-._)]\s*)"));
    s.remove(leadNum);

    static const QRegularExpression junk(
        QStringLiteral(R"(\s*[\(\[]\s*(?:feat\.?|ft\.?|featuring|official\s+audio|official\s+video|official\s+music\s+video|lyrics?|lyric\s+video|audio|hd|hq|explicit|clean|remaster[^\)\]]*)[\)\]]\s*$)"),
        QRegularExpression::CaseInsensitiveOption);
    for (int i = 0; i < 3; ++i) {
        const QString before = s;
        s.remove(junk);
        s = s.trimmed();
        if (s == before)
            break;
    }
    return s.isEmpty() ? title.trimmed() : s;
}

int parseYearPrefix(const QString &dateStr) {
    if (dateStr.size() < 4)
        return 0;
    bool ok = false;
    const int y = dateStr.left(4).toInt(&ok);
    return (ok && y >= 1900 && y <= 2100) ? y : 0;
}

} // namespace

MetadataMatcher::MetadataMatcher(Database &database, ArtworkCache &cache, QObject *parent)
    : QObject(parent), m_database(database), m_cache(cache) {}

TrackMatchHint MetadataMatcher::extractSearchHint(const Track &track) {
    TrackMatchHint hint;
    const bool hasArtist = !track.artist.trimmed().isEmpty() && track.artist != QStringLiteral("Unknown artist");
    if (hasArtist) {
        hint.artist = ArtworkFetcher::primaryArtist(track.artist);
        hint.title = cleanTrackQueryTitle(track.title);
        return hint;
    }

    // Fallback: try parsing "Artist - Title" from either title or filename stem.
    QString raw = track.title.trimmed();
    if (raw.isEmpty() && !track.path.isEmpty())
        raw = QFileInfo(track.path).completeBaseName();

    static const QRegularExpression leadNum(QStringLiteral(R"(^\s*\d{1,3}\s*[-._)]\s*)"));
    raw.remove(leadNum);

    static const QRegularExpression dashSplit(QStringLiteral(R"(\s+[-–—]\s+)"));
    const QStringList parts = raw.split(dashSplit, Qt::SkipEmptyParts);
    if (parts.size() >= 2) {
        hint.artist = ArtworkFetcher::primaryArtist(parts[0].trimmed());
        hint.title = cleanTrackQueryTitle(parts.mid(1).join(QStringLiteral(" - ")));
    } else {
        hint.title = cleanTrackQueryTitle(raw);
    }
    return hint;
}

double MetadataMatcher::scoreCandidate(const Track &wanted, const TrackMatchHint &hint,
                                       const TrackMetadataCandidate &cand) {
    if (cand.title.trimmed().isEmpty() || cand.album.trimmed().isEmpty())
        return 0.0;

    // Enforce strict duration tolerance so remixes/live versions are never mis-linked.
    double durationBonus = 0.0;
    if (wanted.durationSeconds > 0 && cand.durationSeconds > 0) {
        const int diff = std::abs(wanted.durationSeconds - cand.durationSeconds);
        if (diff > 10)
            return 0.0;
        if (diff <= 3)
            durationBonus = 0.12;
        else if (diff <= 6)
            durationBonus = 0.05;
        else
            durationBonus = -0.06;
    }

    const QString cleanCandTitle = cleanTrackQueryTitle(cand.title);
    double baseScore = 0.0;
    if (!hint.artist.isEmpty()) {
        baseScore = ArtworkFetcher::matchScore(hint.title, hint.artist, cleanCandTitle, cand.artist);
    } else {
        // Without a known artist, require an exact normalized title match AND tight duration match.
        if (ArtworkFetcher::normalizedKey(hint.title) == ArtworkFetcher::normalizedKey(cleanCandTitle)
            && wanted.durationSeconds > 0 && cand.durationSeconds > 0
            && std::abs(wanted.durationSeconds - cand.durationSeconds) <= 4) {
            baseScore = 0.80;
        }
    }

    if (baseScore < 0.72)
        return 0.0;
    return baseScore + durationBonus;
}

void MetadataMatcher::startBatch() {
    if (m_running)
        return;
    startTracks(m_database.tracksNeedingAlbumMetadata());
}

void MetadataMatcher::matchSingleTrack(const Track &track) {
    if (m_running || track.id <= 0)
        return;
    startTracks({track});
}

void MetadataMatcher::startTracks(QVector<Track> tracks) {
    m_report = MetadataMatchReport{};
    m_pending.clear();
    const int count = qMin(static_cast<int>(tracks.size()), kMaxTracksPerRun);
    m_pending.reserve(count);
    for (int i = 0; i < count; ++i)
        m_pending.append(tracks[i]);

    m_nextIndex = 0;
    m_inFlight = 0;
    m_progressCurrent = 0;
    m_progressTotal = static_cast<int>(m_pending.size());
    m_cancelRequested = false;
    m_running = true;
    emit progressChanged();

    if (m_pending.isEmpty()) {
        finishRun(false);
        return;
    }
    pumpQueue();
}

void MetadataMatcher::cancel() {
    if (!m_running)
        return;
    m_cancelRequested = true;
    const QList<QNetworkReply *> replies = m_activeReplies.values();
    for (QNetworkReply *reply : replies)
        reply->abort();
    if (m_inFlight <= 0)
        finishRun(true);
}

void MetadataMatcher::pumpQueue() {
    if (m_cancelRequested) {
        if (m_inFlight <= 0)
            finishRun(true);
        return;
    }

    while (m_inFlight < kConcurrency && m_nextIndex < m_pending.size()) {
        const Track track = m_pending[m_nextIndex++];
        const TrackMatchHint hint = extractSearchHint(track);
        if (hint.title.isEmpty()) {
            ++m_report.unavailable;
            ++m_progressCurrent;
            continue;
        }
        ++m_report.considered;
        ++m_inFlight;
        queryDeezerTrack(track, hint);
    }

    emit progressChanged();
    if (m_inFlight == 0 && m_nextIndex >= m_pending.size())
        finishRun(false);
}

void MetadataMatcher::completeOne() {
    --m_inFlight;
    ++m_progressCurrent;
    emit progressChanged();
    if (m_cancelRequested) {
        if (m_inFlight <= 0)
            finishRun(true);
        return;
    }
    pumpQueue();
}

void MetadataMatcher::finishRun(bool wasCanceled) {
    if (!m_running)
        return;
    m_running = false;
    m_cancelRequested = false;
    m_activeReplies.clear();
    m_inFlight = 0;
    emit progressChanged();
    emit finished(m_report, wasCanceled);
}

void MetadataMatcher::queryDeezerTrack(const Track &track, const TrackMatchHint &hint) {
    const QString term = hint.artist.isEmpty() ? hint.title : (hint.artist + QLatin1Char(' ') + hint.title);

    QUrl url(QStringLiteral("https://api.deezer.com/search/track"));
    QUrlQuery query;
    query.addQueryItem(QStringLiteral("q"), term);
    query.addQueryItem(QStringLiteral("limit"), QStringLiteral("12"));
    url.setQuery(query);

    QNetworkRequest req(url);
    req.setTransferTimeout(9000);
    req.setHeader(QNetworkRequest::UserAgentHeader, QString::fromLatin1(kUserAgent));

    QNetworkReply *reply = m_network.get(req);
    m_activeReplies.insert(reply);
    connect(reply, &QNetworkReply::finished, this, [this, reply, track, hint] {
        m_activeReplies.remove(reply);
        reply->deleteLater();
        if (m_cancelRequested) {
            completeOne();
            return;
        }

        TrackMetadataCandidate best;
        double bestScore = 0.0;
        if (reply->error() == QNetworkReply::NoError) {
            const QJsonArray data =
                QJsonDocument::fromJson(reply->readAll()).object().value(QStringLiteral("data")).toArray();
            for (const QJsonValue &val : data) {
                const QJsonObject item = val.toObject();
                const QJsonObject artistObj = item.value(QStringLiteral("artist")).toObject();
                const QJsonObject albumObj = item.value(QStringLiteral("album")).toObject();

                TrackMetadataCandidate cand;
                cand.title = item.value(QStringLiteral("title")).toString();
                cand.artist = artistObj.value(QStringLiteral("name")).toString();
                cand.albumArtist = cand.artist;
                cand.album = albumObj.value(QStringLiteral("title")).toString();
                cand.durationSeconds = item.value(QStringLiteral("duration")).toInt(-1);
                cand.trackNumber = item.value(QStringLiteral("track_position")).toInt(0);
                cand.artworkUrl = albumObj.value(QStringLiteral("cover_xl")).toString();
                if (cand.artworkUrl.isEmpty())
                    cand.artworkUrl = albumObj.value(QStringLiteral("cover_big")).toString();

                const double score = scoreCandidate(track, hint, cand);
                if (score > bestScore) {
                    bestScore = score;
                    best = cand;
                }
            }
        }

        if (bestScore >= 0.78) {
            applyCandidate(track, best);
        } else {
            queryItunesTrack(track, hint);
        }
    });
}

void MetadataMatcher::queryItunesTrack(const Track &track, const TrackMatchHint &hint) {
    if (m_cancelRequested) {
        completeOne();
        return;
    }

    const QString term = hint.artist.isEmpty() ? hint.title : (hint.artist + QLatin1Char(' ') + hint.title);

    QUrl url(QStringLiteral("https://itunes.apple.com/search"));
    QUrlQuery query;
    query.addQueryItem(QStringLiteral("term"), term);
    query.addQueryItem(QStringLiteral("entity"), QStringLiteral("song"));
    query.addQueryItem(QStringLiteral("limit"), QStringLiteral("12"));
    url.setQuery(query);

    QNetworkRequest req(url);
    req.setTransferTimeout(9000);
    req.setHeader(QNetworkRequest::UserAgentHeader, QString::fromLatin1(kUserAgent));

    QNetworkReply *reply = m_network.get(req);
    m_activeReplies.insert(reply);
    connect(reply, &QNetworkReply::finished, this, [this, reply, track, hint] {
        m_activeReplies.remove(reply);
        reply->deleteLater();
        if (m_cancelRequested) {
            completeOne();
            return;
        }

        TrackMetadataCandidate best;
        double bestScore = 0.0;
        if (reply->error() == QNetworkReply::NoError) {
            const QJsonArray results =
                QJsonDocument::fromJson(reply->readAll()).object().value(QStringLiteral("results")).toArray();
            for (const QJsonValue &val : results) {
                const QJsonObject item = val.toObject();
                TrackMetadataCandidate cand;
                cand.title = item.value(QStringLiteral("trackName")).toString();
                cand.artist = item.value(QStringLiteral("artistName")).toString();
                cand.albumArtist = cand.artist;
                cand.album = item.value(QStringLiteral("collectionName")).toString();
                cand.year = parseYearPrefix(item.value(QStringLiteral("releaseDate")).toString());
                cand.trackNumber = item.value(QStringLiteral("trackNumber")).toInt(0);
                const int ms = item.value(QStringLiteral("trackTimeMillis")).toInt(0);
                cand.durationSeconds = ms > 0 ? (ms + 500) / 1000 : -1;
                cand.artworkUrl = item.value(QStringLiteral("artworkUrl100")).toString();
                cand.artworkUrl.replace(QStringLiteral("100x100bb"), QStringLiteral("600x600bb"));

                const double score = scoreCandidate(track, hint, cand);
                if (score > bestScore) {
                    bestScore = score;
                    best = cand;
                }
            }
        }

        if (bestScore >= 0.78) {
            applyCandidate(track, best);
        } else {
            ++m_report.unavailable;
            completeOne();
        }
    });
}

void MetadataMatcher::applyCandidate(const Track &track, const TrackMetadataCandidate &cand) {
    Track patched = track;
    if (patched.album.trimmed().isEmpty() || patched.album == QStringLiteral("Unknown album"))
        patched.album = cand.album.trimmed();
    if (patched.artist.trimmed().isEmpty() || patched.artist == QStringLiteral("Unknown artist"))
        patched.artist = cand.artist.trimmed();
    if (patched.albumArtist.trimmed().isEmpty() || patched.albumArtist == QStringLiteral("Unknown artist"))
        patched.albumArtist = cand.albumArtist.trimmed();
    if (patched.year <= 0 && cand.year > 0)
        patched.year = cand.year;
    if (patched.trackNumber <= 0 && cand.trackNumber > 0)
        patched.trackNumber = cand.trackNumber;

    // If the track already has artwork or no cover URL was returned, save metadata immediately.
    if (!patched.artworkPath.isEmpty() || cand.artworkUrl.isEmpty()) {
        if (m_database.applyMatchedTrackMetadata(track.id, patched))
            ++m_report.matched;
        else
            ++m_report.failed;
        completeOne();
        return;
    }

    QNetworkRequest req(QUrl(cand.artworkUrl));
    req.setTransferTimeout(10000);
    req.setHeader(QNetworkRequest::UserAgentHeader, QString::fromLatin1(kUserAgent));
    req.setAttribute(QNetworkRequest::RedirectPolicyAttribute, QNetworkRequest::NoLessSafeRedirectPolicy);

    QNetworkReply *reply = m_network.get(req);
    m_activeReplies.insert(reply);
    connect(reply, &QNetworkReply::finished, this, [this, reply, trackId = track.id, patched]() mutable {
        m_activeReplies.remove(reply);
        reply->deleteLater();
        if (m_cancelRequested) {
            completeOne();
            return;
        }

        if (reply->error() == QNetworkReply::NoError) {
            const QString contentType = reply->header(QNetworkRequest::ContentTypeHeader).toString();
            const ArtworkResult art = m_cache.storeRemote(reply->readAll(), contentType);
            if (!art.path.isEmpty()) {
                patched.artworkPath = art.path;
                patched.artworkAccent = art.accent;
            }
        }

        if (m_database.applyMatchedTrackMetadata(trackId, patched))
            ++m_report.matched;
        else
            ++m_report.failed;
        completeOne();
    });
}
