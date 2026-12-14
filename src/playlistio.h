#pragma once

#include <QString>
#include <QVector>

#include "models.h"

class Database;

struct M3uImportReport {
    qint64 playlistId = 0;
    QString playlistName;
    int imported = 0;
    int missing = 0;
    bool ok = false;
    QString error;
};

class PlaylistIO {
public:
    static bool exportM3u8(const QString &filePath, const QVector<Track> &tracks, QString *error = nullptr);
    static M3uImportReport importM3u8(const QString &filePath, Database &database);
};
