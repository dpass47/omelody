#include "../src/homerecommendations.h"

#include <sqlite3.h>

#include <QSet>
#include <QDateTime>
#include <QTimeZone>

#include <cassert>

int main() {
    sqlite3 *db = nullptr;
    assert(sqlite3_open(":memory:", &db) == SQLITE_OK);
    const char *schema =
        "CREATE TABLE tracks(id INTEGER PRIMARY KEY, play_count INTEGER NOT NULL, last_played_at INTEGER, artist TEXT);"
        "CREATE TABLE favorites(track_id INTEGER PRIMARY KEY, added_at INTEGER NOT NULL);"
        "CREATE INDEX idx_favorites_added_at ON favorites(added_at DESC, track_id DESC);"
        "CREATE TABLE play_history(track_id INTEGER, played_at INTEGER);"
        "INSERT INTO tracks VALUES(1,0,NULL,'A'),(2,1,7407999,'A'),(3,3,7408000,'B'),(4,2,9000000,'C');"
        "INSERT INTO favorites VALUES(1,1),(2,3),(3,3),(99,4);"
        "INSERT INTO play_history VALUES(2,7408000),(2,9999999),(3,10000000),"
        "(3,7407999),(4,10000001);";
    assert(sqlite3_exec(db, schema, nullptr, nullptr, nullptr) == SQLITE_OK);
    using namespace HomeRecommendations;
    const QVector<ArtistCandidate> candidates{{1, " A "}, {2, "a"}, {3, ""},
                                               {4, "B"}, {5, QString()}, {4, "C"}};
    assert((diverseArtistIds(candidates, 5) == QVector<qint64>{1, 4, 2, 3, 5}));
    assert((diverseArtistIds(candidates, 2) == QVector<qint64>{1, 4}));
    assert(diverseArtistIds(candidates, 0).isEmpty());
    assert((diverseArtistIds({{1, "A"}, {2, "a"}, {3, " A "}}, 3)
            == QVector<qint64>{1, 2, 3}));
    assert((diverseArtistIds({{1, ""}, {2, QString()}}, 2) == QVector<qint64>{1, 2}));
    QString error;
    constexpr qint64 now = 10000000;
    assert((trackIds(db, Shelf::Favorites, 10, now, &error) == QVector<qint64>{3, 2, 1}));
    assert(error.isEmpty());
    assert((trackIds(db, Shelf::ForgottenFavorites, 10, now, &error) == QVector<qint64>{2}));
    assert((trackIds(db, Shelf::HeavyRotation, 10, now, &error) == QVector<qint64>{2, 3}));
    const auto underplayed = trackIds(db, Shelf::Underplayed, 1000, now, &error);
    assert(error.isEmpty() && underplayed.size() <= 3);
    for (qint64 id : underplayed)
        assert(id == 1 || id == 2 || id == 4);
    assert(QSet<qint64>(underplayed.cbegin(), underplayed.cend()).size() == underplayed.size());
    // Exercise the actual SQL path, including NULL, not just the pure selector.
    assert(sqlite3_exec(db, "DELETE FROM tracks; INSERT INTO tracks VALUES"
                            "(1,0,NULL,' A '),(2,0,NULL,'a'),(3,0,NULL,'B'),"
                            "(4,0,NULL,NULL)", nullptr, nullptr, nullptr) == SQLITE_OK);
    bool sawAll = false;
    QSet<qint64> firstIds;
    for (int i = 0; i < 40; ++i) {
        const auto ids = trackIds(db, Shelf::Underplayed, 4, now, &error);
        assert(error.isEmpty() && !ids.isEmpty());
        assert(QSet<qint64>(ids.cbegin(), ids.cend()).size() == ids.size());
        firstIds.insert(ids.first());
        if (ids.size() == 4) {
            sawAll = true;
            assert(ids.indexOf(3) < 2);
            assert(ids.indexOf(4) >= 2);
            assert(ids.indexOf(1) < 2 || ids.indexOf(2) < 2);
        }
    }
    assert(sawAll && firstIds.size() > 1);
    assert(sqlite3_exec(db, "DELETE FROM tracks; INSERT INTO tracks VALUES"
                            "(1,0,NULL,'A'),(2,1,7407999,'A'),"
                            "(3,3,7408000,'B'),(4,2,9000000,'C')",
                        nullptr, nullptr, nullptr) == SQLITE_OK);
    const qint64 dayStart = now / 86400 * 86400;
    const auto mix = trackIds(db, Shelf::DailyMix, 4, dayStart, &error);
    assert(error.isEmpty() && mix.size() == 4);
    assert(mix == trackIds(db, Shelf::DailyMix, 4, dayStart + 86399, &error));
    assert(QSet<qint64>(mix.cbegin(), mix.cend()).size() == mix.size());
    assert(mix[0] == 1 && mix[3] == 2); // distinct known artists first
    assert(trackIds(db, Shelf::DailyMix, 4, dayStart + 86400, &error)
           == trackIds(db, Shelf::DailyMix, 4, dayStart + 86401, &error));
    assert(trackIds(db, Shelf::Favorites, 0, now, &error).isEmpty() && error.isEmpty());
    assert((trackIds(db, Shelf::Favorites, 1, now, &error) == QVector<qint64>{3}));

    // Copenhagen's spring DST day is 23 hours. Test both exclusive
    // boundaries, duplicate plays, missing tracks, current year and leap day.
    const QTimeZone zone("Europe/Copenhagen");
    if (zone.isValid()
        && zone.offsetFromUtc(QDateTime(QDate(2024, 3, 31), QTime(0, 0), zone))
               != zone.offsetFromUtc(QDateTime(QDate(2024, 3, 31), QTime(23, 0), zone))) {
    const auto stamp = [&](int y, int m, int d, int h, int min = 0) {
        return QDateTime(QDate(y, m, d), QTime(h, min), zone).toSecsSinceEpoch();
    };
    assert(sqlite3_exec(db, "DELETE FROM play_history; CREATE INDEX idx_history_time ON play_history(played_at);",
                        nullptr, nullptr, nullptr) == SQLITE_OK);
    sqlite3_stmt *insert = nullptr;
    assert(sqlite3_prepare_v2(db, "INSERT INTO play_history VALUES(?1,?2)", -1, &insert, nullptr) == SQLITE_OK);
    const auto add = [&](qint64 id, qint64 time) {
        assert(sqlite3_bind_int64(insert, 1, id) == SQLITE_OK);
        assert(sqlite3_bind_int64(insert, 2, time) == SQLITE_OK);
        assert(sqlite3_step(insert) == SQLITE_DONE);
        assert(sqlite3_reset(insert) == SQLITE_OK);
    };
    add(1, stamp(2024, 3, 30, 23, 59));
    add(2, stamp(2024, 3, 31, 0));
    add(3, stamp(2024, 3, 31, 23, 59));
    add(3, stamp(2024, 3, 31, 12));
    add(4, stamp(2024, 4, 1, 0));
    add(99, stamp(2024, 3, 31, 20));
    add(1, stamp(2025, 3, 31, 12));
    assert((trackIds(db, Shelf::OnThisDay, 10, stamp(2025, 3, 31, 13), &error, zone) == QVector<qint64>{3, 2}));
    assert(error.isEmpty());
    add(4, stamp(2020, 2, 29, 12));
    add(2, stamp(2021, 2, 28, 12));
    assert((trackIds(db, Shelf::OnThisDay, 10, stamp(2024, 2, 29, 12), &error, zone) == QVector<qint64>{4}));
    // The autumn transition day is 25 hours. The first event is still
    // October 26 in UTC, but October 27 locally.
    add(1, stamp(2024, 10, 27, 0, 0));
    add(2, stamp(2024, 10, 27, 23, 59));
    add(3, stamp(2024, 10, 28, 0, 0));
    add(4, stamp(1924, 10, 27, 12));
    assert((trackIds(db, Shelf::OnThisDay, 10, stamp(2025, 10, 27, 12), &error, zone) == QVector<qint64>{2, 1}));
    assert(error.isEmpty());
    sqlite3_finalize(insert);
    }
    const QTimeZone apia("Pacific/Apia");
    if (apia.isValid() && !QDate(2011, 12, 30).startOfDay(apia).isValid()
        && QDate(2011, 12, 29).startOfDay(apia).isValid()) {
        const auto day = [&](int y, int d, int h) {
            return QDateTime(QDate(y, 12, d), QTime(h, 0), apia).toSecsSinceEpoch();
        };
        assert(sqlite3_exec(db, "DELETE FROM play_history", nullptr, nullptr, nullptr) == SQLITE_OK);
        sqlite3_stmt *insertApia = nullptr;
        assert(sqlite3_prepare_v2(db, "INSERT INTO play_history VALUES(?1,?2)", -1, &insertApia, nullptr) == SQLITE_OK);
        for (const auto &entry : {std::pair<qint64, qint64>{1, day(2011, 29, 0)},
                                  {2, day(2011, 29, 23)}, {3, day(2011, 31, 0)}}) {
            assert(sqlite3_bind_int64(insertApia, 1, entry.first) == SQLITE_OK);
            assert(sqlite3_bind_int64(insertApia, 2, entry.second) == SQLITE_OK);
            assert(sqlite3_step(insertApia) == SQLITE_DONE);
            assert(sqlite3_reset(insertApia) == SQLITE_OK);
        }
        sqlite3_finalize(insertApia);
        assert((trackIds(db, Shelf::OnThisDay, 10, day(2012, 29, 12), &error, apia) == QVector<qint64>{2, 1}));
        assert(error.isEmpty());
    }
    assert(sqlite3_exec(db, "DROP TABLE play_history", nullptr, nullptr, nullptr) == SQLITE_OK);
    assert(trackIds(db, Shelf::OnThisDay, 10, now, &error).isEmpty() && !error.isEmpty());

    // Golden vectors independently computed with unsigned 64-bit SplitMix64,
    // successor lookups, and distinct-artist prioritization.
    assert(sqlite3_exec(db, "DELETE FROM tracks; INSERT INTO tracks VALUES"
                            "(1,0,NULL,'A'),(2,0,NULL,' a '),(3,0,NULL,'B'),"
                            "(4,0,NULL,'C'),(5,0,NULL,'D'),(6,0,NULL,'E'),"
                            "(7,0,NULL,'F'),(8,0,NULL,'G'),(9,0,NULL,'H'),"
                            "(10,0,NULL,'I'),(11,0,NULL,'J'),(12,0,NULL,'')",
                        nullptr, nullptr, nullptr) == SQLITE_OK);
    const QVector<qint64> beforePreviousMidnight{1, 9, 4, 11, 8, 7, 5, 3};
    const QVector<qint64> beforeEpoch{1, 8, 7, 3, 9, 5, 6, 11};
    const QVector<qint64> epochDay{1, 9, 3, 8, 4, 10, 7, 11};
    const QVector<qint64> nextDay{1, 9, 6, 11, 4, 8, 7, 3};
    assert(trackIds(db, Shelf::DailyMix, 8, -86401, &error) == beforePreviousMidnight && error.isEmpty());
    assert(trackIds(db, Shelf::DailyMix, 8, -86400, &error) == beforeEpoch && error.isEmpty());
    assert(trackIds(db, Shelf::DailyMix, 8, -1, &error) == beforeEpoch && error.isEmpty());
    assert(trackIds(db, Shelf::DailyMix, 8, 0, &error) == epochDay && error.isEmpty());
    assert(trackIds(db, Shelf::DailyMix, 8, 86399, &error) == epochDay && error.isEmpty());
    assert(trackIds(db, Shelf::DailyMix, 8, 86400, &error) == nextDay && error.isEmpty());

    assert(sqlite3_exec(db, "DELETE FROM tracks; INSERT INTO tracks VALUES"
                            "(-9000000000000000000,0,NULL,'A'),(1,20,NULL,'B'),"
                            "(9000000000000000000,1,NULL,'C')", nullptr, nullptr, nullptr) == SQLITE_OK);
    const auto sparse = trackIds(db, Shelf::Underplayed, 100, now, &error);
    assert(error.isEmpty() && sparse.size() <= 2);
    for (qint64 id : sparse)
        assert(id == -9000000000000000000LL || id == 9000000000000000000LL);
    assert(QSet<qint64>(sparse.cbegin(), sparse.cend()).size() == sparse.size());
    assert((trackIds(db, Shelf::DailyMix, 8, 0, &error)
            == QVector<qint64>{-9000000000000000000LL, 9000000000000000000LL, 1}));
    assert(error.isEmpty());
    // Exercise the full signed ID range, whose unsigned span wraps to zero.
    assert(sqlite3_exec(db, "DELETE FROM tracks; INSERT INTO tracks VALUES"
                            "(-9223372036854775807-1,0,NULL,'A'),(0,0,NULL,'A'),"
                            "(9223372036854775807,0,NULL,'A')",
                        nullptr, nullptr, nullptr) == SQLITE_OK);
    assert((trackIds(db, Shelf::DailyMix, 8, 0, &error)
            == QVector<qint64>{(-9223372036854775807LL - 1), 9223372036854775807LL, 0}));
    assert(error.isEmpty());
    assert(sqlite3_exec(db, "DELETE FROM tracks; INSERT INTO tracks VALUES(42,0,NULL,'')",
                        nullptr, nullptr, nullptr) == SQLITE_OK);
    assert((trackIds(db, Shelf::DailyMix, 8, 0, &error) == QVector<qint64>{42}));
    assert(error.isEmpty());
    assert((trackIds(db, Shelf::Underplayed, 8, now, &error) == QVector<qint64>{42}));
    assert(error.isEmpty());
    assert(sqlite3_exec(db, "DELETE FROM tracks", nullptr, nullptr, nullptr) == SQLITE_OK);
    assert(trackIds(db, Shelf::Underplayed, 10, now, &error).isEmpty() && error.isEmpty());
    assert(trackIds(db, Shelf::DailyMix, 10, now, &error).isEmpty() && error.isEmpty());
    assert(sqlite3_exec(db, "DROP TABLE tracks", nullptr, nullptr, nullptr) == SQLITE_OK);
    assert(trackIds(db, Shelf::Underplayed, 10, now, &error).isEmpty() && !error.isEmpty());
    assert(trackIds(db, Shelf::DailyMix, 10, now, &error).isEmpty() && !error.isEmpty());
    assert(sqlite3_exec(db, "DROP TABLE favorites", nullptr, nullptr, nullptr) == SQLITE_OK);
    assert(trackIds(db, Shelf::Favorites, 1, now, &error).isEmpty() && !error.isEmpty());
    sqlite3_close(db);
}
