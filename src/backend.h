#pragma once
#include "services.h"
#include <QTemporaryFile>

class Backend : public QObject {
    Q_OBJECT
    Q_PROPERTY(Services* services READ services CONSTANT)
    Q_PROPERTY(bool watching MEMBER watching NOTIFY changed)
    Q_PROPERTY(bool busy READ busy NOTIFY changed)
    Q_PROPERTY(bool installed READ installed NOTIFY changed)
    Q_PROPERTY(bool ready READ ready NOTIFY changed)
    Q_PROPERTY(bool configured READ configured NOTIFY changed)
    Q_PROPERTY(bool failed MEMBER failed NOTIFY changed)
    Q_PROPERTY(QString report MEMBER report NOTIFY changed)
    Q_PROPERTY(QString storage READ storage NOTIFY changed)
    Q_PROPERTY(QVariantMap model MEMBER model NOTIFY changed)
    Q_PROPERTY(QVariantMap session MEMBER session NOTIFY changed)
    Q_PROPERTY(QStringList backups MEMBER backups NOTIFY changed)
public:
    explicit Backend(QString systemctl = "/usr/bin/systemctl");
    Services *services() { return &serviceManager; }
    bool busy() const { return bool(lock); }
    bool installed() const;
    bool ready() const;
    bool configured() const;
    QString storage() const;
    Q_INVOKABLE void run(QString op, QVariantMap request);
    Q_INVOKABLE void clear();
    Q_INVOKABLE void stopWatch();
    Q_INVOKABLE void refreshSession();
    Q_INVOKABLE void choose();
signals:
    void changed();
    void folderChosen(QString path);
    void completed();
private slots:
    void chosen(uint code, QVariantMap results);
private:
    void sessionRequest(const QString &op, const QString &uri);
    void finish(bool ok);
    void reject(QString error);
    void launch(QString program, QStringList arguments, QByteArray payload = {});
    Services serviceManager;
    QProcess process;
    QTemporaryFile installer;
    std::unique_ptr<QEventLoopLocker> lock;
    bool watching = false;
    bool failed = false;
    bool json = false;
    QString report;
    QVariantMap model, session;
    QStringList backups;
};
