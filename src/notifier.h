#pragma once

#include <QObject>
#include <QString>

// Sends native track-change desktop notifications over org.freedesktop.Notifications,
// replacing the previous Omelody notification and suppressing notifications while focused.
class DesktopNotifier : public QObject {
    Q_OBJECT

public:
    explicit DesktopNotifier(bool allowDbus = true, QObject *parent = nullptr);

    void notifyTrack(const QString &title, const QString &artist, const QString &album,
                     const QString &artworkPath);

private:
    bool m_allowDbus = true;
    quint32 m_lastNotificationId = 0;
};
