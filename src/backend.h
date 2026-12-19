#pragma once
#include <QObject>
#include <QVariantList>
#include <array>
#include "services.h"

class Backend : public QObject {
    Q_OBJECT
    Q_PROPERTY(Services* services READ services CONSTANT)
    Q_PROPERTY(bool running READ running NOTIFY changed)
    Q_PROPERTY(QVariantList pages READ pages NOTIFY changed)
public:
    explicit Backend(QString systemctl = "/usr/bin/systemctl");
    Services *services() { return &serviceManager; }
    bool running() const { return state.running; }
    QVariantList pages() const;
    Q_INVOKABLE int save(int page, int index, QString name, QString detail, bool flag);
    Q_INVOKABLE void remove(int page, int index);
    Q_INVOKABLE void toggleServer();
    Q_INVOKABLE void undo(bool redo = false);
signals:
    void changed();
private:
    Services serviceManager;
    struct State {
        bool running = true;
        std::array<QVariantList, 7> rows;
    } state;
    QList<State> past, future;
    void updateGroups(const QString &old, const QString &replacement);
    void record(int action, const QString &name);
    void disconnectRelated(int page, const QString &name);
};
