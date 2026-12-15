#include "portalfilepicker.h"

#include <QCoreApplication>
#include <QDBusConnection>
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
    QVariantMap options;
    options.insert(QStringLiteral("directory"), true);
    options.insert(QStringLiteral("modal"), true);
    options.insert(QStringLiteral("multiple"), false);
    startPortalCall(QStringLiteral("OpenFile"), title, options, QString());
}

void PortalFilePicker::chooseOpenFile(const QString &purpose, const QString &title) {
    QVariantMap options;
    options.insert(QStringLiteral("directory"), false);
    options.insert(QStringLiteral("modal"), true);
    options.insert(QStringLiteral("multiple"), false);
    startPortalCall(QStringLiteral("OpenFile"), title, options, purpose);
}

void PortalFilePicker::chooseSaveFile(const QString &purpose, const QString &title, const QString &suggestedName) {
    QVariantMap options;
    options.insert(QStringLiteral("modal"), true);
    if (!suggestedName.isEmpty())
        options.insert(QStringLiteral("current_name"), suggestedName);
    startPortalCall(QStringLiteral("SaveFile"), title, options, purpose);
}

void PortalFilePicker::startPortalCall(const QString &method, const QString &title, QVariantMap options,
                                       const QString &purpose) {
    disconnectActiveRequest();

    QDBusConnection bus = QDBusConnection::sessionBus();
    if (!bus.isConnected()) {
        emit failed(tr("Session D-Bus is unavailable for the folder picker."));
        return;
    }

    const int requestGen = ++m_counter;
    const QString token =
        QStringLiteral("omelody_%1_%2").arg(QCoreApplication::applicationPid()).arg(requestGen);
    QString senderName = bus.baseService();
    if (senderName.startsWith(':'))
        senderName.remove(0, 1);
    senderName.replace('.', '_');
    const QString expectedPath =
        QStringLiteral("/org/freedesktop/portal/desktop/request/%1/%2").arg(senderName, token);

    m_activePurpose = purpose;
    m_activeRequestPath = expectedPath;
    bus.connect(QStringLiteral("org.freedesktop.portal.Desktop"), expectedPath,
                QStringLiteral("org.freedesktop.portal.Request"), QStringLiteral("Response"), this,
                SLOT(onPortalResponse(uint, QVariantMap)));

    options.insert(QStringLiteral("handle_token"), token);

    QDBusMessage call = QDBusMessage::createMethodCall(QStringLiteral("org.freedesktop.portal.Desktop"),
                                                       QStringLiteral("/org/freedesktop/portal/desktop"),
                                                       QStringLiteral("org.freedesktop.portal.FileChooser"), method);
    call << QString() << title << options;

    QDBusPendingCall pending = bus.asyncCall(call);
    auto *watcher = new QDBusPendingCallWatcher(pending, this);
    connect(watcher, &QDBusPendingCallWatcher::finished, this, [this, watcher, expectedPath, requestGen] {
        watcher->deleteLater();
        if (requestGen != m_counter)
            return;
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
    const QString purpose = m_activePurpose;
    m_activePurpose.clear();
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
    if (purpose.isEmpty())
        emit directoryChosen(local);
    else
        emit fileChosen(purpose, local);
}
