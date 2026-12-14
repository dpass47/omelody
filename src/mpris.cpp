#include "mpris.h"

#include <QCoreApplication>
#include <QDBusConnection>
#include <QDBusMessage>
#include <QGuiApplication>
#include <QUrl>
#include <QWindow>

#include "backend.h"

namespace {
constexpr const char *kMprisPath = "/org/mpris/MediaPlayer2";
constexpr const char *kMprisService = "org.mpris.MediaPlayer2.omelody";
}

MprisService::MprisService(Backend *backend, QObject *parent) : QObject(parent), m_backend(backend) {
    new MprisRootAdaptor(this, backend);
    new MprisPlayerAdaptor(this, backend);
}

MprisService::~MprisService() {
    if (m_registered) {
        QDBusConnection bus = QDBusConnection::sessionBus();
        bus.unregisterObject(QString::fromLatin1(kMprisPath));
        bus.unregisterService(QString::fromLatin1(kMprisService));
    }
}

bool MprisService::registerOnSessionBus() {
    if (m_registered)
        return true;
    QDBusConnection bus = QDBusConnection::sessionBus();
    if (!bus.isConnected())
        return false;
    if (!bus.registerService(QString::fromLatin1(kMprisService)))
        return false;
    if (!bus.registerObject(QString::fromLatin1(kMprisPath), this)) {
        bus.unregisterService(QString::fromLatin1(kMprisService));
        return false;
    }
    m_registered = true;
    return true;
}

void MprisService::notifyPropertiesChanged(const QVariantMap &changedProperties) {
    if (!m_registered || changedProperties.isEmpty())
        return;
    QDBusMessage signal = QDBusMessage::createSignal(QString::fromLatin1(kMprisPath),
                                                     QStringLiteral("org.freedesktop.DBus.Properties"),
                                                     QStringLiteral("PropertiesChanged"));
    signal << QStringLiteral("org.mpris.MediaPlayer2.Player") << changedProperties << QStringList{};
    QDBusConnection::sessionBus().send(signal);
}

void MprisService::notifySeeked(qint64 positionMicros) {
    if (!m_registered)
        return;
    QDBusMessage signal = QDBusMessage::createSignal(QString::fromLatin1(kMprisPath),
                                                     QStringLiteral("org.mpris.MediaPlayer2.Player"),
                                                     QStringLiteral("Seeked"));
    signal << static_cast<qlonglong>(positionMicros);
    QDBusConnection::sessionBus().send(signal);
}

MprisRootAdaptor::MprisRootAdaptor(MprisService *parent, Backend *backend)
    : QDBusAbstractAdaptor(parent), m_backend(backend) {}

QStringList MprisRootAdaptor::supportedMimeTypes() const {
    return {
        QStringLiteral("audio/flac"), QStringLiteral("audio/mpeg"),  QStringLiteral("audio/ogg"),
        QStringLiteral("audio/opus"), QStringLiteral("audio/wav"),   QStringLiteral("audio/mp4"),
        QStringLiteral("audio/aac"),  QStringLiteral("audio/x-aiff"),
    };
}

void MprisRootAdaptor::Raise() {
    for (QWindow *w : QGuiApplication::topLevelWindows()) {
        w->show();
        w->raise();
        w->requestActivate();
    }
}

void MprisRootAdaptor::Quit() {
    QCoreApplication::quit();
}

MprisPlayerAdaptor::MprisPlayerAdaptor(MprisService *parent, Backend *backend)
    : QDBusAbstractAdaptor(parent), m_backend(backend) {}

QString MprisPlayerAdaptor::playbackStatus() const {
    const QString s = m_backend->playbackStatus();
    if (s == QStringLiteral("playing") || s == QStringLiteral("buffering"))
        return QStringLiteral("Playing");
    if (s == QStringLiteral("paused"))
        return QStringLiteral("Paused");
    return QStringLiteral("Stopped");
}

QString MprisPlayerAdaptor::loopStatus() const {
    const QString mode = m_backend->repeatMode();
    if (mode == QStringLiteral("one"))
        return QStringLiteral("Track");
    if (mode == QStringLiteral("all"))
        return QStringLiteral("Playlist");
    return QStringLiteral("None");
}

void MprisPlayerAdaptor::setLoopStatus(const QString &status) {
    if (status == QStringLiteral("Track"))
        m_backend->setRepeatMode(QStringLiteral("one"));
    else if (status == QStringLiteral("Playlist"))
        m_backend->setRepeatMode(QStringLiteral("all"));
    else
        m_backend->setRepeatMode(QStringLiteral("off"));
}

bool MprisPlayerAdaptor::shuffle() const {
    return m_backend->shuffle();
}

void MprisPlayerAdaptor::setShuffle(bool enabled) {
    m_backend->setShuffle(enabled);
}

QVariantMap MprisPlayerAdaptor::metadata() const {
    return m_backend->mprisMetadata();
}

double MprisPlayerAdaptor::volume() const {
    return m_backend->muted() ? 0.0 : m_backend->volume();
}

void MprisPlayerAdaptor::setVolume(double v) {
    m_backend->setVolume(v);
}

qlonglong MprisPlayerAdaptor::position() const {
    return static_cast<qlonglong>(m_backend->positionSeconds() * 1000000.0);
}

void MprisPlayerAdaptor::Next() {
    m_backend->nextTrack();
}

void MprisPlayerAdaptor::Previous() {
    m_backend->previousTrack();
}

void MprisPlayerAdaptor::Pause() {
    m_backend->pausePlayback();
}

void MprisPlayerAdaptor::PlayPause() {
    m_backend->togglePlayback();
}

void MprisPlayerAdaptor::Stop() {
    m_backend->stopPlayback();
}

void MprisPlayerAdaptor::Play() {
    m_backend->resumePlayback();
}

void MprisPlayerAdaptor::Seek(qlonglong offsetMicros) {
    const double target = m_backend->positionSeconds() + static_cast<double>(offsetMicros) / 1000000.0;
    m_backend->seekPlayback(qMax(0.0, target));
}

void MprisPlayerAdaptor::SetPosition(const QDBusObjectPath &, qlonglong positionMicros) {
    m_backend->seekPlayback(qMax(0.0, static_cast<double>(positionMicros) / 1000000.0));
}

void MprisPlayerAdaptor::OpenUri(const QString &) {}
