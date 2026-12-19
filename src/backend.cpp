#include "backend.h"
#include <QTime>
#include <QRegularExpression>

namespace {
QVariantMap row(const QString &name, const QString &detail, bool flag = true) {
    return {{"name", name}, {"detail", detail}, {"flag", flag}};
}
}
Backend::Backend(QString systemctl) : serviceManager(std::move(systemctl)) {
    state.rows[1] = {row("Studio", "/srv/studio"), row("Photos", "/srv/photos", false),
                     row("Archives", "/srv/archives", false)};
    state.rows[2] = {row("alex", "Alex Martin"), row("sam", "Sam Roy"), row("nico", "Nico Lee", false)};
    state.rows[3] = {row("studio", "alex, sam"), row("media", "sam")};
    state.rows[4] = {row("NAS", "smb://nas.local/media"), row("Laptop", "smb://laptop.local/docs", false)};
    state.rows[5] = {row("alex", "Studio"), row("sam", "Photos")};
    record(0, "omarchy.local");
    past.clear();
}
QVariantList Backend::pages() const {
    QVariantList result;
    for (const auto &list : state.rows)
        result.append(QVariant(list));
    return result;
}
void Backend::record(int action, const QString &name) {
    past.append(state);
    if (past.size() > 100) past.removeFirst();
    future.clear();
    auto event = row(name, QTime::currentTime().toString("HH:mm:ss"));
    event["action"] = action;
    state.rows[6].prepend(event);
    if (state.rows[6].size() > 200) state.rows[6].removeLast();
}
void Backend::undo(bool redo) {
    auto &from = redo ? future : past;
    if (from.isEmpty()) return;
    (redo ? past : future).append(state);
    state = from.takeLast();
    emit changed();
}
void Backend::disconnectRelated(int page, const QString &name) {
    if (page != 1 && page != 2) return;
    state.rows[5].removeIf([&](const QVariant &session) {
        return session.toMap().value(page == 1 ? "detail" : "name").toString() == name;
    });
}
int Backend::save(int page, int index, QString name, QString detail, bool flag) {
    name = name.trimmed();
    detail = detail.trimmed();
    if (page < 1 || page > 4 || index < -1 || index >= state.rows[page].size()
        || name.isEmpty() || (page != 3 && detail.isEmpty()) || name.contains('/') || name.contains(',')) return 1;
    if (page == 1 && !detail.startsWith('/')) return 2;
    static const QRegularExpression remote("^smb://[^/@\\s]+/[^/\\s]+");
    if (page == 4 && !remote.match(detail).hasMatch()) return 3;
    auto &list = state.rows[page];
    for (int i = 0; i < list.size(); ++i)
        if (i != index && !name.compare(list[i].toMap()["name"].toString(), Qt::CaseInsensitive)) return 4;
    record(index < 0 ? 1 : 2, name);
    if (index < 0) {
        list.append(row(name, detail, flag));
    } else {
        const auto old = list[index].toMap()["name"].toString();
        if (old != name || (page == 2 && !flag)) disconnectRelated(page, old);
        if (page == 2 && old != name) updateGroups(old, name);
        list[index] = row(name, detail, flag);
    }
    emit changed();
    return 0;
}
void Backend::updateGroups(const QString &old, const QString &replacement) {
    for (auto &group : state.rows[3]) {
        auto data = group.toMap();
        QStringList members;
        for (const auto &part : data["detail"].toString().split(',')) {
            auto member = part.trimmed();
            if (member == old) member = replacement;
            if (!member.isEmpty()) members.append(member);
        }
        data["detail"] = members.join(", ");
        group = data;
    }
}
void Backend::remove(int page, int index) {
    if (page < 1 || page > 5 || index < 0 || index >= state.rows[page].size()) return;
    const auto name = state.rows[page][index].toMap()["name"].toString();
    record(page == 5 ? 4 : 3, name);
    disconnectRelated(page, name);
    if (page == 2) updateGroups(name, {});
    state.rows[page].removeAt(index);
    emit changed();
}
void Backend::toggleServer() {
    record(state.running ? 5 : 6, "omarchy.local");
    state.running = !state.running;
    if (!state.running) state.rows[5].clear();
    emit changed();
}
