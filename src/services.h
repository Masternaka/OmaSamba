#pragma once
#include <QProcess>
#include <QVariantList>
#include <QEventLoopLocker>
#include <memory>

class Services : public QObject {
    Q_OBJECT
    Q_PROPERTY(QVariantList units READ units NOTIFY changed)
    Q_PROPERTY(bool busy READ busy NOTIFY changed)
    Q_PROPERTY(QString error READ error NOTIFY changed)
    Q_PROPERTY(bool applied READ applied NOTIFY changed)
public:
    explicit Services(QString program = "/usr/bin/systemctl");
    QVariantList units() const { return rows; }
    bool busy() const { return bool(lock); }
    QString error() const { return message; }
    bool applied() const { return success; }
    Q_INVOKABLE void refresh();
    Q_INVOKABLE void manage(const QString &id, const QString &verb);
signals:
    void changed();
private:
    void query();
    void run(const QStringList &args, bool reading);
    void complete(bool ok);
    bool parse(const QString &output);
    QString executable, message;
    QVariantList rows;
    QProcess process;
    std::unique_ptr<QEventLoopLocker> lock;
    bool readingState = false;
    bool success = false;
};
