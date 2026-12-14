#include "portalfilepicker.h"

#include <QCoreApplication>
#include <QDBusConnection>
#include <QDBusInterface>
#include <QDBusMessage>
#include <QDBusObjectPath>
#include <QDBusPendingCallWatcher>
#include <QDBusPendingReply>
#include <QUrl>

PortalFilePicker::PortalFilePicker(QObject *parent) : FilePicker(parent) {}

PortalFilePicker::~PortalFilePicker() {
    disconnectActiveRequest();
}

void PortalFilePicker::disconnectActiveRequest() {
    if (m_activeRequestPath.isEmpty())
        return;
    QDBusConnection::sessionBus().disconnect(QStringLiteral("org.freedesktop.portal.Desktop"), m_activeRequestPath,
                                             QStringLiteral("org.freedesktop.portal.Request"),
                                             QStringLiteral("Response"), this,
                                             SLOT(onPortalResponse(uint, QVariantMap)));
    m_activeRequestPath.clear();
}

void PortalFilePicker::chooseDirectory(const QString &title) {
    disconnectActiveRequest();

    QDBusConnection bus = QDBusConnection::sessionBus();
    if (!bus.isConnected()) {
        emit failed(tr("Session D-Bus is unavailable for the folder picker."));
        return;
    }

    const QString token =
        QStringLiteral("omelody_%1_%2").arg(QCoreApplication::applicationPid()).arg(++m_counter);
    QString senderName = bus.baseService();
    senderName.remove(0, 1);
    senderName.replace('.', '_');
    const QString expectedPath =
        QStringLiteral("/org/freedesktop/portal/desktop/request/%1/%2").arg(senderName, token);

    m_activeRequestPath = expectedPath;
    bus.connect(QStringLiteral("org.freedesktop.portal.Desktop"), expectedPath,
                QStringLiteral("org.freedesktop.portal.Request"), QStringLiteral("Response"), this,
                SLOT(onPortalResponse(uint, QVariantMap)));

    QVariantMap options;
    options.insert(QStringLiteral("handle_token"), token);
    options.insert(QStringLiteral("directory"), true);
    options.insert(QStringLiteral("modal"), true);
    options.insert(QStringLiteral("multiple"), false);

    QDBusMessage call = QDBusMessage::createMethodCall(QStringLiteral("org.freedesktop.portal.Desktop"),
                                                       QStringLiteral("/org/freedesktop/portal/desktop"),
                                                       QStringLiteral("org.freedesktop.portal.FileChooser"),
                                                       QStringLiteral("OpenFile"));
    call << QString() << title << options;

    QDBusPendingCall pending = bus.asyncCall(call);
    auto *watcher = new QDBusPendingCallWatcher(pending, this);
    connect(watcher, &QDBusPendingCallWatcher::finished, this, [this, watcher, expectedPath] {
        watcher->deleteLater();
        QDBusPendingReply<QDBusObjectPath> reply = *watcher;
        if (reply.isError()) {
            disconnectActiveRequest();
            emit failed(tr("Could not open folder picker: %1").arg(reply.error().message()));
            return;
        }
        const QString returnedPath = reply.value().path();
        if (!returnedPath.isEmpty() && returnedPath != expectedPath) {
            disconnectActiveRequest();
            m_activeRequestPath = returnedPath;
            QDBusConnection::sessionBus().connect(QStringLiteral("org.freedesktop.portal.Desktop"), returnedPath,
                                                  QStringLiteral("org.freedesktop.portal.Request"),
                                                  QStringLiteral("Response"), this,
                                                  SLOT(onPortalResponse(uint, QVariantMap)));
        }
    });
}

void PortalFilePicker::onPortalResponse(uint response, const QVariantMap &results) {
    disconnectActiveRequest();
    if (response != 0) {
        emit canceled();
        return;
    }
    const QStringList uris = results.value(QStringLiteral("uris")).toStringList();
    if (uris.isEmpty()) {
        emit canceled();
        return;
    }
    const QString local = QUrl(uris.first()).toLocalFile();
    if (local.isEmpty()) {
        emit failed(tr("Selected folder could not be resolved to a local path."));
        return;
    }
    emit directoryChosen(local);
}
