#pragma once

#include "filepicker.h"

#include <QVariantMap>

// Opens native folder and file dialogs over xdg-desktop-portal (org.freedesktop.portal.FileChooser),
// avoiding QFileDialog / QtQuick.Dialogs fallbacks on Wayland.
class PortalFilePicker : public FilePicker {
    Q_OBJECT

public:
    explicit PortalFilePicker(QObject *parent = nullptr);
    ~PortalFilePicker() override;

    void chooseDirectory(const QString &title) override;
    void chooseOpenFile(const QString &purpose, const QString &title) override;
    void chooseSaveFile(const QString &purpose, const QString &title, const QString &suggestedName) override;

private slots:
    void onPortalResponse(uint response, const QVariantMap &results);

private:
    void startPortalCall(const QString &method, const QString &title, QVariantMap options, const QString &purpose);
    void disconnectActiveRequest();

    QString m_activeRequestPath;
    QString m_activePurpose;
    int m_counter = 0;
};
