#pragma once

#include "filepicker.h"

#include <QDBusVariant>
#include <QVariantMap>

// Opens native folder pickers over xdg-desktop-portal (org.freedesktop.portal.FileChooser),
// avoiding QFileDialog / QtQuick.Dialogs fallbacks on Wayland.
class PortalFilePicker : public FilePicker {
    Q_OBJECT

public:
    explicit PortalFilePicker(QObject *parent = nullptr);
    ~PortalFilePicker() override;

    void chooseDirectory(const QString &title) override;

private slots:
    void onPortalResponse(uint response, const QVariantMap &results);

private:
    void disconnectActiveRequest();

    QString m_activeRequestPath;
    int m_counter = 0;
};
