import QtQuick
import QtQuick.Controls
import QtQuick.Controls.Material
import QtQuick.Layouts

ApplicationWindow {
    id: win
    width: 960
    height: 740
    minimumWidth: 820
    minimumHeight: 610
    visible: true
    title: "OmaSamba"
    color: theme.background

    Material.theme: theme.light ? Material.Light : Material.Dark
    Material.accent: theme.accent
    Material.background: theme.background
    Material.foreground: theme.foreground

    readonly property bool rightToLeft: Qt.application.layoutDirection === Qt.RightToLeft

    Component.onCompleted: win.svc.refresh()
    property int page: 0
    readonly property var pages: [qsTr("Overview"), qsTr("Shares"), qsTr("Users"), qsTr("Groups"), qsTr("Network"), qsTr("Sessions"), qsTr("Activity"), qsTr("Settings"),qsTr("Services")]
    readonly property color panel: Qt.tint(theme.background,Qt.alpha(theme.foreground,0.055))
    readonly property color line: Qt.alpha(theme.foreground,0.14)
    readonly property color muted: Qt.alpha(theme.foreground,0.72)
    readonly property color accent: theme.light ? Qt.darker(theme.accent,1.4) : theme.accent
    property bool aclMode: false
    property string pending: ""
    property string caption: ""
    property var original: null
    readonly property bool typing: activeFocusControl instanceof TextField || activeFocusControl instanceof TextArea
    readonly property bool free: !invalid.visible && !typing && !serviceConfirm.visible && !confirm.visible && !help.visible && !backend.busy
    readonly property var shares: backend.model.shares || []
    function ask(op, label) {
        let valid=true
        if (op==="add" || op==="edit")
            valid=shareName.text.trim() && folder.text.startsWith("/") && (readers.text.trim() || writers.text.trim())
        if (["create","password","enable","disable","delete","join","leave"].includes(op))
            valid=login.text.trim()
        if (op==="create" || op==="password") valid=valid && secret.text.length>=12
        if (["group","join","leave"].includes(op)) valid=valid && groupName.text.startsWith("smb-")
        if (op==="disconnect") valid=ip.text.trim()
        if (op==="allow" || op==="revoke") valid=firewall.text.trim()
        if (op==="acl-edit") valid=folder.text.startsWith("/") && principal.text.trim()
        if (op==="acl-undo") valid=folder.text.startsWith("/")
        if (["login-add","login-drop","unmount"].includes(op)) valid=uri.text.startsWith("smb://")
        if (op==="init" || op==="workgroup") valid=workgroup.text.trim()
        if (!valid) { invalid.open(); return }
        pending=op
        caption=label
        confirm.open()
    }
    function submit(op) {
        const req = {}
        if(["add","edit","remove"].includes(op)) {
            req.name=shareName.text
            req.path=folder.text
            req.read=readers.text
            req.write=writers.text
            req.hidden=hiddenShare.checked
            req.network=subnet.text
            req.original=original
        }
        if(op==="permissions" || op.startsWith("acl-")) req.path=folder.text
        if(op==="acl-edit") {
            req.principal=principal.text
            req.mode=["r-x","rwx","remove"][aclModeBox.currentIndex]
        }
        if(["create","password","enable","disable","delete","join","leave"].includes(op)) req.user=login.text
        if(["create","password"].includes(op)) req.password=secret.text
        if(["group","join","leave"].includes(op)) req.group=groupName.text
        if(["open","unmount","mount","login-add","login-drop"].includes(op)) req.uri=uri.text
        if(["init","workgroup"].includes(op)) req.workgroup=workgroup.text
        if(["allow","revoke"].includes(op)) req.network=firewall.text
        if(op==="restore") req.backup=archive.currentText
        if(op==="disconnect") req.ip=ip.text
        backend.run(op,req)
        secret.clear()
    }
    function selectShare(row) {
        original=row
        shareName.text=row?.name || ""
        folder.text=row?.path || ""
        readers.text=row?.read || ""
        writers.text=row?.write || ""
        subnet.text=row?.network || ""
        hiddenShare.checked=!!row?.hidden
    }
    onClosing: backend.stopWatch()
    Shortcut { sequence: "Ctrl+L"; enabled: win.free; onActivated: { win.page=1; win.aclMode=true } }
    Shortcut { sequence: "Ctrl+Shift+S"; enabled: win.free && win.page===1 && !win.aclMode; onActivated: win.ask(win.original?"edit":"add",qsTr("Save")) }
    onPageChanged: {
        backend.stopWatch()
        backend.clear()
        secret.clear()
        win.contentItem.forceActiveFocus()
        const scroll = form.contentItem as Flickable
        if (scroll) scroll.contentY=0
        if(win.page===4 || win.page===6) backend.refreshSession()
    }
    Connections {
        target: backend
        function onFolderChosen(path) { folder.text=path }
        function onCompleted() {
            if (["add","edit","remove","restore","inspect"].includes(win.pending)) {
                selectShare(null)
                picker.currentIndex=0
            }
            if(backend.model.workgroup) workgroup.text=backend.model.workgroup
            if(win.pending==="install") win.svc.refresh()
        }
    }
    Shortcut { sequence: "?"; enabled: win.free; onActivated: help.open() }
    Shortcut { sequence: "F1"; enabled: !serviceConfirm.visible && !confirm.visible; onActivated: help.open() }
    Shortcut { sequence: "Ctrl+Q"; enabled: !backend.busy; onActivated: Qt.quit() }
    Shortcut { sequence: "Escape"; enabled: win.typing && !confirm.visible && !help.visible; onActivated: win.contentItem.forceActiveFocus() }
    component Field: TextField {
        Layout.fillWidth: true
        selectByMouse: true
        maximumLength: 512
    }
    component Cmd: OmaButton {
        required property string op
        objectName: "cmd-" + op
        property bool direct: false
        enabled: !backend.busy
        opacity: enabled ? 1 : 0.55
        onClicked: {
            if (direct) { win.pending=op; win.submit(op) }
            else win.ask(op,text)
        }
    }
    component Note: Txt {
        Layout.fillWidth: true
        wrapMode: Text.Wrap
        color: win.muted
    }
    component Actions: Flow {
        Layout.fillWidth: true
        spacing: 8
    }
    Sheet {
        id: invalid
        objectName: "invalid"
        Note { text: qsTr("Check the required fields before continuing.") }
        OmaButton { text: qsTr("Close"); onClicked: invalid.close() }
    }
    Sheet {
        id: confirm
        objectName: "confirm"
        Note { text: win.caption; color: win.accent; font.bold: true; font.pixelSize: 19 }
        Note {
            text: {
                switch(win.pending) {
                    case "install": return "pacman -S --needed samba"
                    case "helper": return "/usr/local/libexec/omasamba-admin"
                    case "init": case "workgroup": return "/etc/samba/smb.conf  ·  "+workgroup.text
                    case "restore": return archive.currentText
                    case "backup": return "/etc/samba/smb.conf"
                    case "add": case "edit": return shareName.text+"  ·  "+folder.text+"\n"+qsTr("Read only")+"  "+readers.text+"\n"+qsTr("Read / write")+"  "+writers.text+"\n"+subnet.text
                    case "remove": return win.original?.name || ""
                    case "group": case "join": case "leave": return groupName.text+"  "+login.text
                    case "disconnect": return ip.text
                    case "allow": case "revoke": return "UFW   TCP/445   "+firewall.text
                    case "alerts-on": case "alerts-off": return "omasamba-alerts.service"
                    case "acl-edit": return folder.text+"\n"+principal.text+"   ·   "+aclModeBox.currentText
                    case "acl-undo": return folder.text
                    case "login-add": case "login-drop": case "unmount": return uri.text
                    default: return login.text
                }
            }
        }
        Note { text: qsTr("This action changes this computer. Check the details before continuing.") }
        RowLayout {
            Item { Layout.fillWidth: true }
            OmaButton { text: qsTr("Cancel"); onClicked: confirm.close() }
            OmaButton { primary: true; text: qsTr("Confirm"); onClicked: { confirm.close(); win.submit(win.pending) } }
        }
    }
    Shortcut { sequence: "1"; enabled: win.free; onActivated: win.page = 0 }
    Shortcut { sequence: "2"; enabled: win.free; onActivated: win.page = 1 }
    Shortcut { sequence: "3"; enabled: win.free; onActivated: win.page = 2 }
    Shortcut { sequence: "4"; enabled: win.free; onActivated: win.page = 3 }
    Shortcut { sequence: "5"; enabled: win.free; onActivated: win.page = 4 }
    Shortcut { sequence: "6"; enabled: win.free; onActivated: win.page = 5 }
    Shortcut { sequence: "7"; enabled: win.free; onActivated: win.page = 6 }
    Shortcut { sequence: "8"; enabled: win.free; onActivated: win.page = 7 }
    readonly property var svc: backend.services
    property string unit: ""
    property string verb: ""
    readonly property var verbs: ({"start": qsTr("Start"), "stop": qsTr("Stop"), "restart": qsTr("Restart"), "enable": qsTr("Enable at boot"), "disable": qsTr("Disable at boot")})
    readonly property var roles: [qsTr("SMB file sharing · Required"), qsTr("NetBIOS discovery"), qsTr("Domain accounts"), qsTr("Windows discovery"), qsTr("Windows discovery"), qsTr("Local discovery (mDNS)")]
    function status(row) {
        if (row.LoadState === "not-found") return qsTr("Not installed")
        if (row.LoadState === "masked") return qsTr("Masked")
        if (row.LoadState !== "loaded") return row.LoadState
        switch (row.ActiveState) {
            case "active": return qsTr("Running")
            case "inactive": return qsTr("Stopped")
            case "failed": return qsTr("Failed")
            default: return row.ActiveState
        }
    }
    Shortcut { sequence: "9"; enabled: win.free; onActivated: win.page=8 }
    Shortcut { sequence: "F5"; enabled: win.free && (win.page===8 || win.page===0); onActivated: win.svc.refresh() }
    onActiveChanged: if (active && (page===8 || page===0) && free && svc) svc.refresh()
    Sheet {
        id: serviceConfirm
        objectName: "serviceConfirm"
        Txt { text: win.unit; font.bold: true; font.pixelSize: 20 }
        Txt {
            Layout.fillWidth: true
            wrapMode: Text.Wrap
            text: win.verb==="enable" || win.verb==="disable"
                ? qsTr("Change automatic startup on this computer? The current session is unaffected.")
                : qsTr("Apply to this computer? This can expose network services or interrupt connections.")
        }
        RowLayout {
            Item { Layout.fillWidth: true }
            OmaButton { text: qsTr("Cancel"); onClicked: serviceConfirm.close() }
            OmaButton { primary: true; text: win.verbs[win.verb] || ""; onClicked: { serviceConfirm.close(); win.svc.manage(win.unit, win.verb) } }
        }
    }
    component ServiceView: ColumnLayout {
        spacing: 12
        Component.onCompleted: win.svc.refresh()
        RowLayout {
            Txt { Layout.fillWidth: true; wrapMode: Text.Wrap; text: qsTr("Only smb.service is required for standalone file sharing.") }
            OmaButton { text: win.svc.busy ? "…" : qsTr("Refresh") + "  F5"; enabled: !win.svc.busy; onClicked: win.svc.refresh() }
        }
        Txt {
            Layout.fillWidth: true
            visible: text.length>0
            maximumLineCount: 3
            wrapMode: Text.Wrap
            color: win.accent
            text: win.svc.error || (win.svc.applied ? qsTr("Change applied") : win.svc.units[0]?.LoadState==="not-found" ? qsTr("Server missing. Package to install") + "  ·  samba" : "")
        }
        ListView {
            Layout.fillHeight: true
            Layout.fillWidth: true
            clip: true
            model: win.svc.units
            ScrollBar.vertical: ScrollBar {}
            delegate: ColumnLayout {
                id: serviceRow
                required property int index
                required property var modelData
                width: ListView.view.width
                spacing: 8
                Rectangle { Layout.fillWidth: true; implicitHeight: 1; color: win.line }
                RowLayout {
                    Layout.fillWidth: true
                    Layout.topMargin: 5
                    Layout.bottomMargin: 5
                    Layout.rightMargin: 12
                    ColumnLayout {
                        Layout.fillWidth: true
                        Txt { text: serviceRow.modelData.Id; font.bold: true }
                        Txt { text: win.roles[serviceRow.index]; color: win.muted; font.pixelSize: 13 }
                    }
                    Item { Layout.fillWidth: true }
                    ColumnLayout {
                        Txt { Layout.alignment: Qt.AlignRight; text: win.status(serviceRow.modelData); color: serviceRow.modelData.ActiveState==="active" ? (theme.colors.green || win.accent) : serviceRow.index===0 || serviceRow.modelData.ActiveState==="failed" ? win.accent : win.muted }
                        Txt {
                            Layout.alignment: Qt.AlignRight
                            visible: !!serviceRow.modelData.UnitFileState
                            font.pixelSize: 13
                            color: win.muted
                            text: qsTr("At boot") + " · " + (serviceRow.modelData.UnitFileState==="enabled" ? qsTr("Enabled") : serviceRow.modelData.UnitFileState==="disabled" ? qsTr("Disabled") : serviceRow.modelData.UnitFileState)
                        }
                    }
                }
                Flow {
                    Layout.fillWidth: true
                    Layout.bottomMargin: 6
                    visible: serviceRow.modelData.allowed.length>0
                    spacing: 6
                    Repeater {
                        model: serviceRow.modelData.allowed
                        delegate: OmaButton {
                            required property string modelData
                            objectName: serviceRow.modelData.Id + "-" + modelData
                            text: win.verbs[modelData]
                            enabled: !win.svc.busy
                            onClicked: { win.unit=serviceRow.modelData.Id; win.verb=modelData; serviceConfirm.open() }
                        }
                    }
                }
            }
        }
    }
    component Txt: Label {
        font.pixelSize: 15
        color: theme.foreground
        textFormat: Text.PlainText
        elide: Text.ElideRight
        verticalAlignment: Text.AlignVCenter
    }
    component OmaButton: Button {
        id: actionButton
        property bool primary: false
        horizontalPadding: 16
        implicitHeight: 40
        background: Rectangle {
            color: actionButton.primary ? theme.accent : actionButton.hovered ? win.line : win.panel
            radius: Math.min(5,theme.radius)
            border.color: actionButton.visualFocus ? theme.foreground : actionButton.primary ? "transparent" : win.line
        }
        contentItem: Txt {
            text: actionButton.text
            font.weight: Font.DemiBold
            color: actionButton.primary ? theme.accentForeground : theme.foreground
            horizontalAlignment: Text.AlignHCenter
        }
    }
    Item {
        anchors.fill: parent
        LayoutMirroring.enabled: win.rightToLeft
        LayoutMirroring.childrenInherit: true
        RowLayout {
            anchors.fill: parent
            spacing: 0
            Rectangle {
                Layout.preferredWidth: 218
                Layout.fillHeight: true
                color: win.panel
                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 16
                    spacing: 5
                    RowLayout {
                        Layout.leftMargin: 10
                        Layout.topMargin: 14
                        Layout.bottomMargin: 32
                        spacing: 12
                        Image { source: "qrc:/omasamba.svg"; sourceSize: Qt.size(36,36) }
                        Txt { text: "OmaSamba"; font.pixelSize: 21; font.bold: true }
                    }
                    Repeater {
                        model: win.pages
                        delegate: Button {
                            id: navigation
                            required property int index
                            required property string modelData
                            Layout.fillWidth: true
                            Layout.preferredHeight: 44
                            enabled: !backend.busy || backend.watching
                            onClicked: win.page = index
                            background: Rectangle {
                                radius: Math.min(5,theme.radius)
                                color: win.page === navigation.index ? Qt.alpha(theme.accent,0.15) : navigation.hovered || navigation.visualFocus ? win.line : "transparent"
                            }
                            contentItem: RowLayout {
                                spacing: 15
                                Txt { text: "0"+(navigation.index+1); color: win.page===navigation.index ? win.accent : win.muted; font.pixelSize: 12; font.family: "monospace" }
                                Txt { Layout.fillWidth: true; text: navigation.modelData; color: win.page===navigation.index ? win.accent : theme.foreground; font.weight: Font.Medium }
                            }
                        }
                    }
                    Item { Layout.fillHeight: true }
                    OmaButton { Layout.fillWidth: true; text: qsTr("Shortcuts") + "   ?"; onClicked: help.open() }
                }
            }
            ColumnLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                Layout.margins: 30
                spacing: 18
                RowLayout {
                    Txt { text: win.pages[win.page]; font.pixelSize: 27; font.bold: true; Layout.fillWidth: true }
                    Txt { text: qsTr("LIVE  /  This computer"); color: win.accent; font.pixelSize: 13; font.weight: Font.DemiBold }
                }
                Loader {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    visible: active
                    active: win.page===8
                    sourceComponent: ServiceView {}
                }
                ScrollView {
                    id: form
                    visible: win.page!==8
                    Layout.fillHeight: true
                    Layout.fillWidth: true
                    contentWidth: availableWidth
                    clip: true
                    ColumnLayout {
                        width: form.availableWidth-14
                        spacing: 14
                        enabled: !backend.busy
                        Rectangle {
                            Layout.fillWidth: true
                            implicitHeight: 82
                            visible: win.page===0
                            color: win.panel
                            radius: theme.radius
                            RowLayout {
                                anchors.fill: parent
                                anchors.margins: 15
                                ColumnLayout {
                                    Layout.fillWidth: true
                                    Txt { text: "smb.service   ·   "+(win.svc.units.length ? win.status(win.svc.units[0]) : "—"); font.bold: true; color: win.accent }
                                    Txt { text: qsTr("Free space")+"   /   "+backend.storage; color: win.muted }
                                }
                                OmaButton { text: qsTr("Services")+"   →"; onClicked: win.page=8 }
                            }
                        }
                        ColumnLayout {
                            visible: win.page===0
                            Layout.fillWidth: true
                            spacing: 12
                            Note { text: qsTr("Standalone server setup"); font.bold: true; font.pixelSize: 19; color: theme.foreground }
                            Repeater {
                                model: [qsTr("Samba package"),qsTr("Admin helper"),"/etc/samba/smb.conf"]
                                delegate: RowLayout {
                                    id: step
                                    required property int index
                                    required property string modelData
                                    readonly property bool done: [backend.installed,backend.ready,backend.configured][index]
                                    Layout.fillWidth: true
                                    Txt { text: "0"+(step.index+1); color: win.accent; font.family: "monospace" }
                                    Txt { Layout.fillWidth: true; text: step.modelData }
                                    Txt { visible: step.done; text: qsTr("Present"); color: win.accent }
                                    Cmd {
                                        visible: !step.done && step.index<2
                                        op: step.index===0?"install":"helper"
                                        text: step.index===0 ? qsTr("Install Samba") : qsTr("Install helper")
                                        primary: step.index===0 || backend.installed
                                    }
                                    OmaButton { visible: step.index===2 && !step.done; text: qsTr("Configure"); onClicked: win.page=7 }
                                }
                            }
                            Note { text: qsTr("Setup does not start the service or open the firewall.") }
                            Actions {
                                Cmd { text: qsTr("Diagnostics"); op: "diagnose"; direct: true }
                                Cmd { text: qsTr("Validate configuration"); op: "inspect"; direct: true }
                            }
                        }
                        Note { visible: !backend.ready && win.page!==0 && win.page!==4 && win.page!==6 && !(win.page===1 && win.aclMode); color: win.accent; text: qsTr("Install the admin helper first.") }
                        ColumnLayout {
                            Layout.fillWidth: true
                            visible: win.page===1
                            RowLayout {
                                Cmd { text: qsTr("Load shares"); op:"inspect"; direct:true }
                                ComboBox {
                                    id: picker
                                    Layout.fillWidth: true
                                    model: [qsTr("New share")].concat(Array.from(win.shares,x=>x.name))
                                    onActivated: win.selectShare(currentIndex===0 ? null : win.shares[currentIndex-1])
                                }
                            }
                            RowLayout {
                                OmaButton { text: qsTr("Shares"); primary: !win.aclMode; onClicked: win.aclMode=false }
                                OmaButton { text: "ACL Linux"; primary: win.aclMode; onClicked: win.aclMode=true }
                            }
                            Field { visible: !win.aclMode; id: shareName; placeholderText: qsTr("Name") }
                            RowLayout {
                                Field { id: folder; objectName:"aclFolder"; placeholderText: qsTr("Folder (/srv/data)") }
                                OmaButton { text: qsTr("Browse"); onClicked: backend.choose() }
                            }
                            RowLayout {
                                visible: win.aclMode
                                Field { id: principal; placeholderText: qsTr("Account or @group") }
                                ComboBox {
                                    id: aclModeBox
                                    Layout.preferredWidth: 205
                                    model: [qsTr("Read only"),qsTr("Read / write"),qsTr("Remove ACL entry")]
                                }
                            }
                            Note {
                                visible: win.aclMode
                                text: qsTr("Only the selected directory changes. Its contents and Samba rules stay unchanged.")
                            }
                            Actions {
                                visible: win.aclMode
                                Cmd { op:"acl-show"; direct:true; text:qsTr("View ACL") }
                                Cmd { op:"acl-edit"; primary:true; text:qsTr("Apply ACL") }
                                Cmd { op:"acl-undo"; text:qsTr("Undo last ACL edit") }
                            }
                            ColumnLayout {
                                Layout.fillWidth: true
                                visible: !win.aclMode
                                Note { text: qsTr("Enter existing accounts or @GROUP, separated by commas. Linux permissions still apply.") }
                                RowLayout {
                                    Field { id: readers; placeholderText: qsTr("Read only") }
                                    Field { id: writers; placeholderText: qsTr("Read / write") }
                                }
                                RowLayout {
                                    Field { id: subnet; placeholderText: qsTr("Private subnet (optional)") }
                                    CheckBox { id: hiddenShare; text: qsTr("Hidden") }
                                }
                                Actions {
                                    Cmd { primary:true; text: qsTr("Save"); op: win.original?"edit":"add" }
                                    Cmd { text: qsTr("Check permissions"); op:"permissions"; direct:true }
                                    Cmd { visible: !!win.original; text: qsTr("Remove"); op:"remove" }
                                }
                            }
                        }
                        Note { visible: win.page===2; text: qsTr("Use an existing Linux login and a password of at least 12 characters.") }
                        Field { visible: win.page===2 || win.page===3; id: login; placeholderText: qsTr("Linux login") }
                        Field { visible: win.page===2; id: secret; echoMode: TextInput.Password; placeholderText: qsTr("Samba password") }
                        Actions {
                            visible: win.page===2
                            Cmd { text: qsTr("Users"); op:"users"; direct:true }
                            Cmd { text: qsTr("Add account"); op:"create"; primary:true }
                            Cmd { text: qsTr("Change password"); op:"password" }
                            Cmd { text: qsTr("Enable"); op:"enable" }
                            Cmd { text: qsTr("Disable"); op:"disable" }
                            Cmd { text: qsTr("Remove"); op:"delete" }
                        }
                        Field { id: groupName; visible: win.page===3; placeholderText: "smb-studio" }
                        Actions {
                            visible: win.page===3
                            Cmd { text: qsTr("Groups"); op:"groups"; direct:true }
                            Cmd { text: qsTr("Create group"); op:"group" }
                            Cmd { text: qsTr("Add member"); op:"join" }
                            Cmd { text: qsTr("Remove member"); op:"leave" }
                        }
                        Field { visible: win.page===4; id: uri; objectName:"remote"; placeholderText:"smb://nas.local/media" }
                        Actions {
                            visible: win.page===4
                            Cmd { text: qsTr("Open"); primary:true; op:"open"; direct:true }
                            Cmd { text: qsTr("Mount"); op:"mount"; direct:true }
                            Cmd { text: qsTr("Mounts"); op:"mounts"; direct:true }
                            Cmd { text: qsTr("Unmount"); op:"unmount" }
                        }
                        ColumnLayout {
                            visible: win.page===4
                            Layout.fillWidth: true
                            spacing: 12
                            Rectangle { Layout.fillWidth:true; implicitHeight:1; color:win.line }
                            RowLayout {
                                Txt { Layout.fillWidth:true; font.bold:true; text:qsTr("Mount at login") }
                                Cmd { op:"session-status"; direct:true; text:qsTr("Refresh") }
                            }
                            Note { text:qsTr("Mount once to save credentials in the desktop keyring. Only the address is saved here.") }
                            Actions {
                                Cmd { text:qsTr("Add at login"); op:"login-add" }
                                Cmd { text:qsTr("Remove from login"); op:"login-drop" }
                            }
                            Note { visible: backend.session.login!==undefined; text:qsTr("At login")+"   ·   "+(backend.session.login==="enabled"?qsTr("Enabled"):backend.session.login==="unknown"?"—":qsTr("Disabled")) }
                            Repeater {
                                model: backend.session.profiles || []
                                delegate: OmaButton {
                                    required property string modelData
                                    Layout.fillWidth: true
                                    text: modelData
                                    onClicked: uri.text=modelData
                                }
                            }
                        }
                        RowLayout {
                            visible: win.page===5
                            Cmd { text: qsTr("Sessions and locks"); op:"sessions"; direct:true; primary:true }
                            Field { id: ip; placeholderText: "192.168.1.42" }
                            Cmd { text: qsTr("Disconnect IP"); op:"disconnect" }
                        }
                        Actions {
                            visible: win.page===6
                            Cmd { text: qsTr("Last 150 events"); op:"logs"; direct:true; primary:true }
                        }
                        Cmd {
                            visible: win.page===5 || win.page===6
                            text: qsTr("Monitor for 10 minutes")
                            op: win.page===5 ? "watch-sessions" : "watch-logs"
                            direct: true
                        }
                        ColumnLayout {
                            visible: win.page===6 && !backend.watching
                            Layout.fillWidth: true
                            spacing: 10
                            Rectangle { Layout.fillWidth:true; implicitHeight:1; color:win.line }
                            Txt { font.bold:true; text:qsTr("Background alerts") }
                            Note { text:qsTr("Notify when SMB stops, fails or recovers, or a login mount disconnects.") }
                            Note { visible: backend.session.alerts!==undefined; text: (backend.session.alerts==="active"?qsTr("Running"):backend.session.alerts==="failed"?qsTr("Failed"):backend.session.alerts==="unknown"?"—":qsTr("Stopped"))+"   ·   "+qsTr("At login")+"   "+(backend.session.enabled==="enabled"?qsTr("Enabled"):backend.session.enabled==="unknown"?"—":qsTr("Disabled")) }
                            Actions {
                                Cmd { op:"alerts-on"; text:qsTr("Enable alerts") }
                                Cmd { op:"alerts-off"; text:qsTr("Disable alerts") }
                                Cmd { op:"session-status"; direct:true; text:qsTr("Refresh") }
                            }
                        }
                        ColumnLayout {
                            Layout.fillWidth:true
                            visible: win.page===7
                            Field { id: workgroup; text:"WORKGROUP"; placeholderText: qsTr("Workgroup") }
                            Actions {
                                Cmd { text: backend.configured ? qsTr("Update workgroup") : qsTr("Initialize server"); op: backend.configured?"workgroup":"init"; primary:true }
                                Cmd { text: qsTr("Validate configuration"); op:"inspect"; direct:true }
                            }
                            RowLayout {
                                Cmd { text: qsTr("Back up"); op:"backup" }
                                ComboBox { id: archive; Layout.fillWidth:true; model: backend.backups }
                                Cmd { text: qsTr("Restore"); op:"restore"; enabled: archive.currentIndex>=0 }
                            }
                            Note { text:"UFW   /   TCP 445" }
                            Field { id: firewall; placeholderText:"192.168.1.0/24" }
                            Actions {
                                Cmd { text: qsTr("Allow subnet"); op:"allow" }
                                Cmd { text: qsTr("Remove rule"); op:"revoke" }
                            }
                        }
                    }
                }
                OmaButton {
                    visible: backend.watching
                    text: qsTr("Stop monitoring")
                    onClicked: backend.stopWatch()
                }
                Txt {
                    visible: !backend.watching && win.page!==8 && (backend.busy || backend.report.length>0)
                    text: backend.busy ? qsTr("Working…") : backend.failed ? qsTr("Error") : qsTr("Result")
                    color: win.accent
                }
                ScrollView {
                    visible: win.page!==8 && backend.report.length>0
                    Layout.fillWidth:true
                    Layout.preferredHeight: win.page===5 || (win.page===6 && backend.watching) ? win.height*0.43 : win.height*0.24
                    TextArea {
                        text: backend.report
                        readOnly:true
                        selectByMouse:true
                        font.family:"monospace"
                        font.pixelSize:13
                        textFormat:TextEdit.PlainText
                        wrapMode:TextEdit.Wrap
                        background: Rectangle { color:win.panel }
                    }
                }
            }
        }
    }
    component Sheet: Popup {
        anchors.centerIn: parent
        width: 490
        padding: 26
        Overlay.modal: Rectangle { color: "#88000000" }
        modal: true
        focus: true
        closePolicy: Popup.CloseOnEscape
        background: Rectangle { color: theme.background; border.color: win.line; radius: theme.radius }
        contentItem: ColumnLayout {
            LayoutMirroring.enabled: win.rightToLeft
            LayoutMirroring.childrenInherit: true
            spacing: 16
        }
    }
    Sheet {
        id: help
        objectName: "help"
        Txt { text: qsTr("Shortcuts"); font.bold: true; font.pixelSize: 20 }
        Repeater {
            model: [qsTr("Navigate"),qsTr("Refresh"),qsTr("Shortcuts"),"ACL Linux",qsTr("Save"),qsTr("Quit")]
            delegate: RowLayout {
                required property int index
                required property string modelData
                Txt { Layout.fillWidth: true; text: parent.modelData }
                Txt { color: win.accent; text: ["1 – 9","F5","F1","Ctrl+L","Ctrl+Shift+S","Ctrl+Q"][parent.index] }
            }
        }
        OmaButton { Layout.alignment: Qt.AlignRight; text: qsTr("Close"); onClicked: help.close() }
    }
}
