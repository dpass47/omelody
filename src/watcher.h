#pragma once

#include <QFileSystemWatcher>
#include <QHash>
#include <QObject>
#include <QSet>
#include <QTimer>
#include <QVector>

#include "models.h"

class LibraryWatcher : public QObject {
    Q_OBJECT

public:
    explicit LibraryWatcher(QObject *parent = nullptr);

    void setSources(const QVector<LibrarySource> &sources);

signals:
    void sourceChanged(qint64 sourceId);

private:
    void onDirectoryChanged(const QString &path);
    void flushPending();
    void watchRecursively(qint64 sourceId, const QString &rootPath);

    QFileSystemWatcher m_watcher;
    QHash<qint64, QString> m_sources;
    QSet<qint64> m_pending;
    QTimer m_debounce;
};
