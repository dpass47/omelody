#include "notifier.h"

#include <QDBusConnection>
#include <QDBusMessage>
#include <QDBusPendingCallWatcher>
#include <QDBusPendingReply>
#include <QGuiApplication>
#include <QVariantMap>

DesktopNotifier::DesktopNotifier(bool allowDbus, QObject *parent) : QObject(parent), m_allowDbus(allowDbus) {}

void DesktopNotifier::notifyTrack(const QString &title, const QString &artist, const QString &album,
                                  const QString &artworkPath) {
    if (!m_allowDbus || title.isEmpty())
        return;

    // Never spam notifications while the user is actively looking at Omelody.
    if (QGuiApplication::applicationState() == Qt::ApplicationActive)
        return;

    QDBusConnection bus = QDBusConnection::sessionBus();
    if (!bus.isConnected())
        return;

    QString body = artist;
    if (!album.isEmpty())
        body = body.isEmpty() ? album : (body + QStringLiteral(" — ") + album);
    body = body.toHtmlEscaped();

    QVariantMap hints;
    hints.insert(QStringLiteral("desktop-entry"), QStringLiteral("omelody"));
    hints.insert(QStringLiteral("category"), QStringLiteral("x-gnome.music"));
    hints.insert(QStringLiteral("transient"), true);
    if (!artworkPath.isEmpty())
        hints.insert(QStringLiteral("image-path"), artworkPath);

    QDBusMessage call = QDBusMessage::createMethodCall(QStringLiteral("org.freedesktop.Notifications"),
                                                       QStringLiteral("/org/freedesktop/Notifications"),
                                                       QStringLiteral("org.freedesktop.Notifications"),
                                                       QStringLiteral("Notify"));
    call << QStringLiteral("Omelody") << m_lastNotificationId << QStringLiteral("omelody") << title << body
         << QStringList{} << hints << 4000;

    QDBusPendingCall pending = bus.asyncCall(call);
    auto *watcher = new QDBusPendingCallWatcher(pending, this);
    connect(watcher, &QDBusPendingCallWatcher::finished, this, [this, watcher] {
        watcher->deleteLater();
        QDBusPendingReply<quint32> reply = *watcher;
        if (!reply.isError())
            m_lastNotificationId = reply.value();
    });
}
