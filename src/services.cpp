#include "services.h"
#include <QTimer>

namespace {
const QStringList names = {"smb.service", "nmb.service", "winbind.service",
                           "wsdd.service", "wsdd2.service", "avahi-daemon.service"};
}
Services::Services(QString program) : executable(std::move(program)) {
    process.setStandardInputFile(QProcess::nullDevice());
    connect(&process, &QProcess::finished, this, [this](int code, QProcess::ExitStatus status) {
        complete(code == 0 && status == QProcess::NormalExit);
    });
    connect(&process, &QProcess::errorOccurred, this, [this](QProcess::ProcessError error) {
        if (error == QProcess::FailedToStart) complete(false);
    });
}
void Services::refresh() {
    if (busy()) return;
    message.clear();
    success = false;
    query();
}
void Services::query() {
    run(QStringList{"--system", "--no-pager", "show", "--property=Id,LoadState,ActiveState,SubState,UnitFileState"} + names, true);
}
void Services::manage(const QString &id, const QString &verb) {
    if (busy() || !names.contains(id)) return;
    for (const auto &value : rows) {
        const auto row = value.toMap();
        if (row["Id"] != id || !row["allowed"].toStringList().contains(verb)) continue;
        message.clear();
        success = false;
        run({"--system", "--no-pager", verb, id}, false);
        return;
    }
}
void Services::run(const QStringList &args, bool reading) {
    if (!lock) lock = std::make_unique<QEventLoopLocker>();
    readingState = reading;
    emit changed();
    process.start(executable, args);
}
void Services::complete(bool ok) {
    const QString output = QString::fromUtf8(process.readAllStandardOutput());
    const QString errors = QString::fromUtf8(process.readAllStandardError()).trimmed();
    if (!ok) {
        if (!message.isEmpty()) message += "\n";
        message += errors.isEmpty() ? process.errorString() : errors;
    }
    if (!readingState) {
        success = ok;
        QTimer::singleShot(0, this, &Services::query);
        return;
    }
    if (!ok || !parse(output)) {
        rows.clear();
        if (message.isEmpty()) message = "systemctl show: invalid response";
    }
    lock.reset();
    emit changed();
}
bool Services::parse(const QString &output) {
    QMap<QString,QVariantMap> records;
    for (const auto &block : output.trimmed().split("\n\n")) {
        QVariantMap fields;
        for (const auto &line : block.split('\n')) {
            const int pos = line.indexOf('=');
            if (pos > 0) fields.insert(line.left(pos),line.mid(pos+1));
        }
        records.insert(fields.value("Id").toString(),fields);
    }
    QVariantList result;
    for (const auto &id : names) {
        auto row = records.value(id);
        const auto load = row["LoadState"].toString();
        const auto active = row["ActiveState"].toString();
        const auto boot = row["UnitFileState"].toString();
        if (load.isEmpty() || active.isEmpty()) return false;
        QStringList allowed;
        if (load == "loaded") {
            if (active == "active") allowed << "stop" << "restart";
            if (active == "inactive" || active == "failed") allowed << "start";
            if (boot == "enabled") allowed << "disable";
            if (boot == "disabled" || boot == "enabled-runtime") allowed << "enable";
        }
        row["allowed"] = allowed;
        result.append(row);
    }
    rows = result;
    return true;
}
