#include "backend.h"
#include <QJsonDocument>
#include <QStorageInfo>
#include <QUrl>
#include <QtDBus>

namespace {
const QString helper = "/usr/local/libexec/omasamba-admin";
const QString portal = "org.freedesktop.portal.Desktop";
const QString response = "org.freedesktop.portal.Request";
QByteArray content(const QString &name) {
    QFile file(name);
    return file.open(QIODevice::ReadOnly) ? file.readAll() : QByteArray();
}
}

Backend::Backend(QString systemctl) : serviceManager(std::move(systemctl)) {
    connect(&process,&QProcess::readyReadStandardOutput,this,[this]{
        if (!watching) return;
        while(process.canReadLine()) {
            const auto data=QJsonDocument::fromJson(process.readLine()).toVariant().toMap();
            if(data.contains("report")) {
                report=data["report"].toString();
                emit changed();
            }
        }
    });
    connect(&process,&QProcess::finished,this,[this](int code,QProcess::ExitStatus status){
        finish(!code && status==QProcess::NormalExit);
    });
    connect(&process,&QProcess::errorOccurred,this,[this](QProcess::ProcessError e){
        if(e==QProcess::FailedToStart) finish(false);
    });
}
bool Backend::installed() const { return QFileInfo("/usr/bin/smbd").isExecutable(); }
bool Backend::configured() const { return QFileInfo::exists("/etc/samba/smb.conf"); }
bool Backend::ready() const {
    const QFileInfo file(helper);
    return file.isFile() && !file.isSymLink() && file.ownerId()==0 && file.isExecutable()
        && !(file.permissions() & (QFile::WriteGroup|QFile::WriteOther))
        && content(helper)==content(":/admin.py");
}
QString Backend::storage() const {
    return QLocale().formattedDataSize(QStorageInfo::root().bytesAvailable());
}
void Backend::clear() {
    if(busy()) return;
    report.clear();
    failed=false;
    emit changed();
}
void Backend::reject(QString error) {
    failed=true;
    report=error;
    emit changed();
}
void Backend::stopWatch() {
    if(watching) process.closeWriteChannel();
}
void Backend::finish(bool ok) {
    const bool streamed=watching;
    watching=false;
    const auto out=process.readAllStandardOutput();
    const auto err=process.readAllStandardError().trimmed();
    failed=!ok;
    if(!ok) {
        report=err.isEmpty() ? (out.isEmpty()?process.errorString():QString::fromUtf8(out)) : QString::fromUtf8(err);
    } else if(streamed) {
        if(report.isEmpty()) report=tr("Done");
    } else if(json) {
        const auto data=QJsonDocument::fromJson(out).toVariant().toMap();
        if(!data.contains("report")) {
            failed=true;
            report=tr("Invalid response");
        } else {
            report=data["report"].toString();
            if(data.contains("profiles")) session=data;
            if(data.contains("model")) {
                model=data["model"].toMap();
                backups=data["backups"].toStringList();
            }
        }
    } else report=QString::fromUtf8(out);
    if(!failed && report.isEmpty()) report=tr("Done");
    lock.reset();
    emit changed();
    if(!failed) emit completed();
}
void Backend::launch(QString program, QStringList arguments, QByteArray payload) {
    lock=std::make_unique<QEventLoopLocker>();
    emit changed();
    process.start(program,arguments);
    if(!payload.isEmpty()) process.write(payload);
    if(!watching) process.closeWriteChannel();
}
void Backend::run(QString op, QVariantMap request) {
    if(busy()) return;
    clear();
    json=false;
    if(op.startsWith("acl-")) {
        request["op"]=op;
        return launch("/usr/bin/python3",{"-I","-c",QString::fromUtf8(content(":/access.py"))},
                      QJsonDocument::fromVariant(request).toJson());
    }
    if(op=="session-status" || op=="alerts-on" || op=="alerts-off")
        return sessionRequest(op,{});
    if(op=="groups") return launch("/usr/bin/getent",{"group"});
    if(op=="mounts") return launch("/usr/bin/gio",{"mount","-l"});
    if(op=="open" || op=="unmount" || op=="mount" || op=="login-add" || op=="login-drop") {
        const auto uri=QUrl(request["uri"].toString(),QUrl::StrictMode);
        if(!uri.isValid() || uri.scheme()!="smb" || uri.host().isEmpty() ||
           !uri.userInfo().isEmpty() || uri.path().size()<2 || uri.hasQuery() || uri.hasFragment())
            return reject(tr("Use smb://server/share."));
        const auto url=uri.toString(QUrl::FullyEncoded);
        if(op.startsWith("login-")) return sessionRequest(op,url);
        if(op=="mount") return launch("/usr/bin/python3",{"-I","-c",QString::fromUtf8(content(":/mount.py")),url});
        return launch("/usr/bin/gio",op=="open" ? QStringList{"open",url} : QStringList{"mount","-u",url});
    }
    QStringList args;
    QByteArray payload;
    if(op=="install") {
        args={"/usr/bin/pacman","-S","--needed","--noconfirm","samba"};
    } else if(op=="helper") {
        if(installer.isOpen()) installer.remove();
        const auto bytes=content(":/admin.py");
        if(bytes.isEmpty() || !installer.open() || installer.write(bytes)!=bytes.size() || !installer.flush())
            return reject(tr("Cannot prepare helper"));
        args={"/usr/bin/install","-DT","-m","0755",installer.fileName(),helper};
    } else {
        if(!ready()) return reject(tr("Install the admin helper first."));
        args={helper,op};
        request["op"]=op;
        payload=QJsonDocument::fromVariant(request).toJson(QJsonDocument::Compact);
        if(payload.size()>65536) return reject(tr("Request too large"));
        payload.append('\n');
        watching=op=="watch-sessions" || op=="watch-logs";
        json=true;
    }
    QProcess::startDetached("/usr/share/omarchy/bin/omarchy-shell",{"-q","omarchy.polkit","expect",
        args.join(' '),"OmaSamba · "+op});
    args.prepend("--disable-internal-agent");
    launch("/usr/bin/pkexec",args,payload);
}

void Backend::sessionRequest(const QString &op, const QString &uri) {
    json=true;
    const QVariantMap request{{"op",op},{"uri",uri}};
    launch("/usr/bin/python3",{"-I","-c",QString::fromUtf8(content(":/session.py"))},
           QJsonDocument::fromVariant(request).toJson());
}

void Backend::choose() {
    auto bus=QDBusConnection::sessionBus();
    auto msg=QDBusMessage::createMethodCall(portal,"/org/freedesktop/portal/desktop",
        "org.freedesktop.portal.FileChooser","OpenFile");
    msg << QString() << tr("Choose a folder") << QVariantMap{{"directory",true}};
    auto *watcher=new QDBusPendingCallWatcher(bus.asyncCall(msg),this);
    connect(watcher,&QDBusPendingCallWatcher::finished,this,[this,bus](QDBusPendingCallWatcher *call) mutable {
        QDBusPendingReply<QDBusObjectPath> reply=*call;
        call->deleteLater();
        if(reply.isError()) return reject(reply.error().message());
        if(!bus.connect(portal,reply.value().path(),response,"Response",this,SLOT(chosen(uint,QVariantMap))))
            reject(bus.lastError().message());
    });
}
void Backend::chosen(uint code,QVariantMap results) {
    if(code) return;
    const auto uris=results.value("uris").toStringList();
    if(!uris.isEmpty()) emit folderChosen(QUrl(uris.first()).toLocalFile());
}

void Backend::refreshSession() {
    auto *probe = new QProcess(this);
    connect(probe,&QProcess::finished,this,[this,probe](int status){
        const auto data=QJsonDocument::fromJson(probe->readAllStandardOutput()).toVariant().toMap();
        if(!busy() && status==0 && data.contains("profiles")) {
            session=data;
            emit changed();
        }
        probe->deleteLater();
    });
    connect(probe,&QProcess::errorOccurred,probe,[probe](QProcess::ProcessError err){
        if(err==QProcess::FailedToStart) probe->deleteLater();
    });
    probe->start("/usr/bin/python3",{"-I","-c",QString::fromUtf8(content(":/session.py"))});
    probe->write("{\"op\":\"session-status\"}");
    probe->closeWriteChannel();
}
