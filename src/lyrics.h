#pragma once

#include <QAbstractListModel>
#include <QString>
#include <QVector>

struct LyricLine {
    double timeSeconds = -1.0; // < 0 for unsynced plain lyrics
    QString text;
};

struct LoadedLyrics {
    QVector<LyricLine> lines;
    bool synced = false;
    QString source; // "sidecar", "embedded", or "lrclib"
};

class LyricsParser {
public:
    static LoadedLyrics parseText(const QString &rawText, const QString &sourceLabel = {});
    static LoadedLyrics loadForAudioFile(const QString &audioPath, const QString &cacheDir = {});
    static LoadedLyrics loadFastLocalOrCached(const QString &audioPath, const QString &cacheDir = {});
    static LoadedLyrics loadSlowEmbeddedOrFallback(const QString &audioPath);
    static QString cacheFilePath(const QString &cacheDir, const QString &audioPath);
    static bool saveCachedLyrics(const QString &cacheDir, const QString &audioPath, const QString &rawText);
    static bool hasLocalOrCachedLyrics(const QString &audioPath, const QString &cacheDir);
    static void markLyricsUnavailable(const QString &cacheDir, const QString &audioPath);
    static bool wasRecentlyUnavailable(const QString &cacheDir, const QString &audioPath, int maxAgeDays = 14);
};

class LyricsModel : public QAbstractListModel {
    Q_OBJECT
    Q_PROPERTY(int count READ rowCount NOTIFY changed)
    Q_PROPERTY(bool synced READ synced NOTIFY changed)
    Q_PROPERTY(bool hasLyrics READ hasLyrics NOTIFY changed)
    Q_PROPERTY(QString source READ source NOTIFY changed)
    Q_PROPERTY(int activeIndex READ activeIndex NOTIFY activeIndexChanged)
    Q_PROPERTY(QString previousLine READ previousLine NOTIFY activeIndexChanged)
    Q_PROPERTY(QString activeLine READ activeLine NOTIFY activeIndexChanged)
    Q_PROPERTY(QString nextLine READ nextLine NOTIFY activeIndexChanged)

public:
    enum Roles {
        TimeSecondsRole = Qt::UserRole + 1,
        TextRole,
        ActiveRole,
    };

    explicit LyricsModel(QObject *parent = nullptr);

    int rowCount(const QModelIndex &parent = QModelIndex()) const override;
    QVariant data(const QModelIndex &index, int role = Qt::DisplayRole) const override;
    QHash<int, QByteArray> roleNames() const override;

    bool synced() const { return m_synced; }
    bool hasLyrics() const { return !m_lines.isEmpty(); }
    QString source() const { return m_source; }
    int activeIndex() const { return m_activeIndex; }
    QString previousLine() const;
    QString activeLine() const;
    QString nextLine() const;

    void setLyrics(const LoadedLyrics &lyrics);
    void clear();
    void updatePosition(double positionSeconds);

signals:
    void changed();
    void activeIndexChanged();

private:
    QVector<LyricLine> m_lines;
    bool m_synced = false;
    QString m_source;
    int m_activeIndex = -1;
};
