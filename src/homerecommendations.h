#pragma once

#include <QString>
#include <QVector>
#include <QtGlobal>
#include <QTimeZone>

struct sqlite3;

namespace HomeRecommendations {

enum class Shelf { Favorites, ForgottenFavorites, HeavyRotation, Underplayed, DailyMix, OnThisDay };

struct ArtistCandidate {
    qint64 id;
    QString artist;
};

// Preserve candidate order within each group; unknown artists are fallback.
QVector<qint64> diverseArtistIds(const QVector<ArtistCandidate> &candidates, int limit);

// nowSeconds is a Unix timestamp. Limits are clamped to [0, 100].
// On SQL failure, returns an empty vector and sets error (if supplied).
QVector<qint64> trackIds(sqlite3 *db, Shelf shelf, int limit, qint64 nowSeconds,
                         QString *error = nullptr, const QTimeZone &zone = QTimeZone());

}
