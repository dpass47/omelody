#include "homerecommendations.h"

#include <QRandomGenerator>
#include <QSet>

#include <sqlite3.h>

#include <algorithm>
#include <limits>

namespace HomeRecommendations {

namespace {

QVector<qint64> dailyMixIds(sqlite3 *db, int limit, qint64 now, QString *error) {
    QVector<qint64> result;
    sqlite3_stmt *stmt = nullptr;
    int rc = sqlite3_prepare_v2(db,
        "SELECT (SELECT id FROM tracks ORDER BY id LIMIT 1), "
        "(SELECT id FROM tracks ORDER BY id DESC LIMIT 1)", -1, &stmt, nullptr);
    if (rc == SQLITE_OK)
        rc = sqlite3_step(stmt);
    if (rc != SQLITE_ROW) {
        if (error) *error = QString::fromUtf8(sqlite3_errmsg(db));
        sqlite3_finalize(stmt);
        return result;
    }
    if (sqlite3_column_type(stmt, 0) == SQLITE_NULL) {
        sqlite3_finalize(stmt);
        return result;
    }
    constexpr quint64 sign = quint64(1) << 63;
    const quint64 low = quint64(sqlite3_column_int64(stmt, 0)) ^ sign;
    const quint64 high = quint64(sqlite3_column_int64(stmt, 1)) ^ sign;
    sqlite3_finalize(stmt);
    stmt = nullptr;
    rc = sqlite3_prepare_v2(db, "SELECT id, artist FROM tracks WHERE id >= ?1 ORDER BY id LIMIT 1",
                            -1, &stmt, nullptr);
    // SplitMix64 has a specified, platform-independent sequence; floor division
    // also gives the correct UTC day for timestamps before the epoch.
    const qint64 day = now / 86400 - (now % 86400 < 0 ? 1 : 0);
    quint64 state = quint64(day) ^ UINT64_C(0x6a09e667f3bcc909);
    QSet<qint64> seen;
    QSet<QString> artists;
    QVector<qint64> repeats;
    for (int probe = 0; rc == SQLITE_OK && probe < limit * 8; ++probe) {
        state += UINT64_C(0x9e3779b97f4a7c15);
        quint64 random = state;
        random = (random ^ (random >> 30)) * UINT64_C(0xbf58476d1ce4e5b9);
        random = (random ^ (random >> 27)) * UINT64_C(0x94d049bb133111eb);
        random ^= random >> 31;
        const quint64 span = high - low + 1;
        // Always include the minimum as a candidate, including for one-track
        // libraries and very sparse ID ranges.
        const quint64 ordered = probe == 0 ? low : low + (span ? random % span : random);
        const qint64 id = ordered < sign ? std::numeric_limits<qint64>::min() + qint64(ordered)
                                         : qint64(ordered - sign);
        rc = sqlite3_bind_int64(stmt, 1, id);
        if (rc == SQLITE_OK) rc = sqlite3_step(stmt);
        if (rc == SQLITE_ROW) {
            const qint64 found = sqlite3_column_int64(stmt, 0);
            if (!seen.contains(found)) {
                seen.insert(found);
                const QString artist = QString::fromUtf8(reinterpret_cast<const char *>(sqlite3_column_text(stmt, 1))).trimmed().toCaseFolded();
                if (!artist.isEmpty() && !artists.contains(artist)) {
                    artists.insert(artist);
                    result.append(found);
                } else {
                    repeats.append(found);
                }
            }
            rc = sqlite3_reset(stmt);
        } else if (rc == SQLITE_DONE) {
            rc = sqlite3_reset(stmt);
        }
    }
    if (rc != SQLITE_OK) {
        if (error) *error = QString::fromUtf8(sqlite3_errmsg(db));
        result.clear();
    } else {
        for (qint64 id : repeats)
            result.append(id);
        result.resize(qMin(limit, int(result.size())));
    }
    sqlite3_finalize(stmt);
    return result;
}

QVector<qint64> underplayedIds(sqlite3 *db, int limit, QString *error) {
    QVector<qint64> result;
    sqlite3_stmt *stmt = nullptr;
    int rc = sqlite3_prepare_v2(db,
        "SELECT (SELECT id FROM tracks ORDER BY id ASC LIMIT 1), "
        "(SELECT id FROM tracks ORDER BY id DESC LIMIT 1)", -1, &stmt, nullptr);
    if (rc == SQLITE_OK)
        rc = sqlite3_step(stmt);
    if (rc != SQLITE_ROW) {
        if (error)
            *error = QString::fromUtf8(sqlite3_errmsg(db));
        sqlite3_finalize(stmt);
        return result;
    }
    if (sqlite3_column_type(stmt, 0) == SQLITE_NULL) {
        sqlite3_finalize(stmt);
        return result;
    }
    // Flip the sign bit to map the signed ID range monotonically onto uint64.
    constexpr quint64 sign = quint64(1) << 63;
    const quint64 low = quint64(sqlite3_column_int64(stmt, 0)) ^ sign;
    const quint64 high = quint64(sqlite3_column_int64(stmt, 1)) ^ sign;
    sqlite3_finalize(stmt);
    stmt = nullptr;
    rc = sqlite3_prepare_v2(db,
        "SELECT id, play_count FROM tracks WHERE id >= ?1 ORDER BY id LIMIT 1",
        -1, &stmt, nullptr);
    QSet<qint64> seen;
    // A fixed budget prevents sparse IDs or ineligible tracks from causing
    // unbounded retries. Probe exactly one indexed row, never a range scan.
    for (int probe = 0; rc == SQLITE_OK && probe < limit * 8 && result.size() < limit; ++probe) {
        const quint64 span = high - low + 1;
        const quint64 random = QRandomGenerator::global()->generate64();
        const quint64 ordered = low + (span ? random % span : random);
        // Convert back without implementation-defined unsigned-to-signed overflow.
        const qint64 id = ordered < sign
                              ? std::numeric_limits<qint64>::min() + qint64(ordered)
                              : qint64(ordered - sign);
        rc = sqlite3_bind_int64(stmt, 1, id);
        if (rc == SQLITE_OK)
            rc = sqlite3_step(stmt);
        if (rc == SQLITE_ROW) {
            const qint64 found = sqlite3_column_int64(stmt, 0);
            if (sqlite3_column_int64(stmt, 1) <= 2 && !seen.contains(found)) {
                seen.insert(found);
                result.append(found);
            }
            rc = sqlite3_reset(stmt);
        } else if (rc == SQLITE_DONE) {
            rc = sqlite3_reset(stmt);
        }
    }
    if (rc != SQLITE_OK) {
        if (error)
            *error = QString::fromUtf8(sqlite3_errmsg(db));
        result.clear();
    }
    sqlite3_finalize(stmt);
    return result;
}

}

QVector<qint64> trackIds(sqlite3 *db, Shelf shelf, int limit, qint64 nowSeconds, QString *error) {
    if (error)
        error->clear();
    QVector<qint64> result;
    limit = std::clamp(limit, 0, 100);
    if (!db) {
        if (error)
            *error = QStringLiteral("No database connection");
        return result;
    }
    if (!limit)
        return result;
    if (shelf == Shelf::Underplayed)
        return underplayedIds(db, limit, error);
    if (shelf == Shelf::DailyMix)
        return dailyMixIds(db, limit, nowSeconds, error);

    const char *sql = nullptr;
    switch (shelf) {
    case Shelf::Favorites:
        sql = "SELECT t.id FROM favorites f JOIN tracks t ON t.id=f.track_id "
              "ORDER BY f.added_at DESC, f.track_id DESC LIMIT ?1";
        break;
    case Shelf::ForgottenFavorites:
        sql = "SELECT t.id FROM tracks t JOIN favorites f ON f.track_id=t.id "
              "WHERE t.last_played_at IS NOT NULL AND t.last_played_at < ?2 "
              "ORDER BY t.last_played_at ASC, t.id ASC LIMIT ?1";
        break;
    case Shelf::HeavyRotation:
        sql = "SELECT t.id FROM play_history h JOIN tracks t ON t.id=h.track_id "
              "WHERE h.played_at >= ?2 AND h.played_at <= ?3 "
              "GROUP BY t.id ORDER BY COUNT(*) DESC, MAX(h.played_at) DESC, t.id ASC LIMIT ?1";
        break;
    case Shelf::Underplayed:
    case Shelf::DailyMix:
        break;
    }
    if (!sql) {
        if (error)
            *error = QStringLiteral("Unknown recommendation shelf");
        return result;
    }

    sqlite3_stmt *stmt = nullptr;
    int rc = sqlite3_prepare_v2(db, sql, -1, &stmt, nullptr);
    if (rc == SQLITE_OK)
        rc = sqlite3_bind_int(stmt, 1, limit);
    if (rc == SQLITE_OK && (shelf == Shelf::ForgottenFavorites || shelf == Shelf::HeavyRotation)) {
        constexpr qint64 window = 30 * 24 * 60 * 60;
        const qint64 cutoff = nowSeconds < std::numeric_limits<qint64>::min() + window
                                  ? std::numeric_limits<qint64>::min()
                                  : nowSeconds - window;
        rc = sqlite3_bind_int64(stmt, 2, cutoff);
    }
    if (rc == SQLITE_OK && shelf == Shelf::HeavyRotation)
        rc = sqlite3_bind_int64(stmt, 3, nowSeconds);
    if (rc == SQLITE_OK) {
        while ((rc = sqlite3_step(stmt)) == SQLITE_ROW)
            result.append(sqlite3_column_int64(stmt, 0));
    }
    if (rc != SQLITE_DONE) {
        if (error)
            *error = QString::fromUtf8(sqlite3_errmsg(db));
        result.clear();
    }
    sqlite3_finalize(stmt);
    return result;
}

}
