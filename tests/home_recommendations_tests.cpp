#include "../src/homerecommendations.h"

#include <sqlite3.h>

#include <QSet>

#include <cassert>

int main() {
    sqlite3 *db = nullptr;
    assert(sqlite3_open(":memory:", &db) == SQLITE_OK);
    const char *schema =
        "CREATE TABLE tracks(id INTEGER PRIMARY KEY, play_count INTEGER NOT NULL, last_played_at INTEGER);"
        "CREATE TABLE favorites(track_id INTEGER PRIMARY KEY, added_at INTEGER NOT NULL);"
        "CREATE INDEX idx_favorites_added_at ON favorites(added_at DESC, track_id DESC);"
        "CREATE TABLE play_history(track_id INTEGER, played_at INTEGER);"
        "INSERT INTO tracks VALUES(1,0,NULL),(2,1,7407999),(3,3,7408000),(4,2,9000000);"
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
    assert(trackIds(db, Shelf::Favorites, 0, now, &error).isEmpty() && error.isEmpty());
    assert((trackIds(db, Shelf::Favorites, 1, now, &error) == QVector<qint64>{3}));
    assert(sqlite3_exec(db, "DELETE FROM tracks; INSERT INTO tracks VALUES"
                            "(-9000000000000000000,0,NULL),(1,20,NULL),"
                            "(9000000000000000000,1,NULL)", nullptr, nullptr, nullptr) == SQLITE_OK);
    const auto sparse = trackIds(db, Shelf::Underplayed, 100, now, &error);
    assert(error.isEmpty() && sparse.size() <= 2);
    for (qint64 id : sparse)
        assert(id == -9000000000000000000LL || id == 9000000000000000000LL);
    assert(QSet<qint64>(sparse.cbegin(), sparse.cend()).size() == sparse.size());
    assert(sqlite3_exec(db, "DELETE FROM tracks", nullptr, nullptr, nullptr) == SQLITE_OK);
    assert(trackIds(db, Shelf::Underplayed, 10, now, &error).isEmpty() && error.isEmpty());
    assert(sqlite3_exec(db, "DROP TABLE favorites", nullptr, nullptr, nullptr) == SQLITE_OK);
    assert(trackIds(db, Shelf::Favorites, 1, now, &error).isEmpty() && !error.isEmpty());
    sqlite3_close(db);
}
