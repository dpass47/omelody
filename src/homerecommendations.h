#pragma once

#include <QString>
#include <QVector>
#include <QtGlobal>

struct sqlite3;

namespace HomeRecommendations {

enum class Shelf { Favorites, ForgottenFavorites, HeavyRotation, Underplayed, DailyMix };

// nowSeconds is a Unix timestamp. Limits are clamped to [0, 100].
// On SQL failure, returns an empty vector and sets error (if supplied).
QVector<qint64> trackIds(sqlite3 *db, Shelf shelf, int limit, qint64 nowSeconds,
                         QString *error = nullptr);

}
