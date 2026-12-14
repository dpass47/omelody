#pragma once

#include <QObject>
#include <QString>

class FilePicker : public QObject {
    Q_OBJECT

public:
    explicit FilePicker(QObject *parent = nullptr) : QObject(parent) {}
    ~FilePicker() override = default;

    virtual void chooseDirectory(const QString &title) = 0;

signals:
    void directoryChosen(const QString &path);
    void canceled();
    void failed(const QString &error);
};
