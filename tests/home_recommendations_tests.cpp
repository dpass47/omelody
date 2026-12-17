#include "../src/homerecommendations.h"

#include <sqlite3.h>

#include <QSet>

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
    assert(sqlite3_exec(db, "DELETE FROM tracks", nullptr, nullptr, nullptr) == SQLITE_OK);
    assert(trackIds(db, Shelf::Underplayed, 10, now, &error).isEmpty() && error.isEmpty());
    assert(trackIds(db, Shelf::DailyMix, 10, now, &error).isEmpty() && error.isEmpty());
    assert(sqlite3_exec(db, "DROP TABLE tracks", nullptr, nullptr, nullptr) == SQLITE_OK);
    assert(trackIds(db, Shelf::DailyMix, 10, now, &error).isEmpty() && !error.isEmpty());
    assert(sqlite3_exec(db, "DROP TABLE favorites", nullptr, nullptr, nullptr) == SQLITE_OK);
    assert(trackIds(db, Shelf::Favorites, 1, now, &error).isEmpty() && !error.isEmpty());
    sqlite3_close(db);
}
