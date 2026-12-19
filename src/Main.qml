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

    property int page: 0
    readonly property int section: Math.max(page,1)
    readonly property var pages: [qsTr("Overview"), qsTr("Shares"), qsTr("Users"), qsTr("Groups"), qsTr("Network"), qsTr("Sessions"), qsTr("Activity"), qsTr("Settings")]
    readonly property var events: [qsTr("Demo started"), qsTr("Created"), qsTr("Updated"), qsTr("Removed"), qsTr("Disconnected"), qsTr("Server stopped"), qsTr("Server started")]
    readonly property color panel: Qt.tint(theme.background,Qt.alpha(theme.foreground,0.055))
    readonly property color line: Qt.alpha(theme.foreground,0.14)
    readonly property color muted: Qt.alpha(theme.foreground,0.72)
    readonly property color accent: theme.light ? Qt.darker(theme.accent,1.4) : theme.accent
    readonly property bool free: !editor.visible && !confirm.visible && !help.visible
    property int selected: -1
    function edit(i) {
        selected = i
        const entry = backend.pages[section][i]
        nameField.text = entry ? entry.name : ""
        details.text = entry ? entry.detail : ""
        flag.checked = entry ? entry.flag : section === 2
        error.text = ""
        editor.open()
    }
    Shortcut { sequence: "?"; enabled: !editor.visible && !confirm.visible; onActivated: help.opened ? help.close() : help.open() }
    Shortcut { sequence: "Q"; enabled: win.free; onActivated: Qt.quit() }
    Shortcut { sequence: "Ctrl+Z"; enabled: win.free; onActivated: backend.undo(false) }
    Shortcut { sequence: "Ctrl+Shift+Z"; enabled: win.free; onActivated: backend.undo(true) }
    Shortcut { sequence: "Ctrl+N"; enabled: win.free && win.page < 5; onActivated: win.edit(-1) }
    Shortcut { sequence: "Space"; enabled: win.free && win.page < 5; onActivated: win.edit(-1) }
    Shortcut { sequence: "Ctrl+E"; enabled: win.free && win.page < 5 && table.count>0; onActivated: win.edit(0) }
    Shortcut { sequence: "1"; enabled: win.free; onActivated: win.page = 0 }
    Shortcut { sequence: "2"; enabled: win.free; onActivated: win.page = 1 }
    Shortcut { sequence: "3"; enabled: win.free; onActivated: win.page = 2 }
    Shortcut { sequence: "4"; enabled: win.free; onActivated: win.page = 3 }
    Shortcut { sequence: "5"; enabled: win.free; onActivated: win.page = 4 }
    Shortcut { sequence: "6"; enabled: win.free; onActivated: win.page = 5 }
    Shortcut { sequence: "7"; enabled: win.free; onActivated: win.page = 6 }
    Shortcut { sequence: "8"; enabled: win.free; onActivated: win.page = 7 }
    component Txt: Label {
        font.pixelSize: 15
        color: theme.foreground
        textFormat: Text.PlainText
        elide: Text.ElideRight
        verticalAlignment: Text.AlignVCenter
    }
    component Action: Button {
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
                    Action { Layout.fillWidth: true; text: qsTr("Shortcuts") + "   ?"; onClicked: help.open() }
                }
            }
            ColumnLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                Layout.margins: 30
                spacing: 18
                RowLayout {
                    Txt { text: win.pages[win.page]; font.pixelSize: 27; font.bold: true; Layout.fillWidth: true }
                    Txt { text: qsTr("DEMO  /  In memory only"); color: win.accent; font.pixelSize: 13; font.weight: Font.DemiBold }
                }
                Rectangle {
                    visible: win.page===0 || win.page===7
                    Layout.fillWidth: true
                    Layout.preferredHeight: 94
                    color: win.panel
                    radius: theme.radius
                    RowLayout {
                        anchors.fill: parent
                        anchors.margins: 20
                        spacing: 16
                        Rectangle { implicitWidth: 10; implicitHeight: 10; radius: 5; color: backend.running ? (theme.colors.green || win.accent) : win.muted }
                        ColumnLayout {
                            Layout.fillWidth: true
                            Txt { text: backend.running ? qsTr("Server running") : qsTr("Server stopped"); font.pixelSize: 18; font.bold: true }
                            Txt { text: "omarchy.local   /   192.0.2.10"; color: win.muted; font.pixelSize: 14 }
                        }
                        Action { text: backend.running ? qsTr("Stop") : qsTr("Start"); onClicked: backend.toggleServer() }
                    }
                }
                RowLayout {
                    visible: win.page===0
                    spacing: 12
                    Repeater {
                        model: [1,2,5]
                        delegate: Button {
                            id: stat
                            required property int modelData
                            Layout.fillWidth: true
                            Layout.preferredWidth: 1
                            Layout.preferredHeight: 90
                            onClicked: win.page = modelData
                            background: Rectangle { color: stat.hovered || stat.visualFocus ? win.panel : "transparent"; border.color: win.line; radius: theme.radius }
                            contentItem: ColumnLayout {
                                spacing: 0
                                Txt { Layout.leftMargin: 8; text: backend.pages[stat.modelData].length; font.pixelSize: 26; font.bold: true; color: win.accent }
                                Txt { Layout.leftMargin: 8; text: win.pages[stat.modelData]; color: win.muted }
                            }
                        }
                    }
                }
                RowLayout {
                    visible: win.page<5
                    Txt { Layout.fillWidth: true; font.pixelSize: 18; font.bold: true; text: win.section===1 ? qsTr("Local shares") : win.section===4 ? qsTr("Remote shares") : "omarchy.local" }
                    Action { objectName: "add"; primary: true; text: "＋  " + qsTr("Add"); onClicked: win.edit(-1) }
                }
                ListView {
                    id: table
                    visible: win.page!==7
                    Layout.fillHeight: true
                    Layout.fillWidth: true
                    clip: true
                    model: backend.pages[win.section] || []
                    ScrollBar.vertical: ScrollBar {}
                    Txt { anchors.centerIn: parent; visible: !table.count; text: qsTr("No entries"); color: win.muted }
                    delegate: Item {
                        required property int index
                        required property var modelData
                        id: entry
                        width: table.width
                        height: 76
                        Rectangle { width: parent.width; height: 1; color: win.line }
                        RowLayout {
                            anchors.fill: parent
                            anchors.rightMargin: 8
                            spacing: 16
                            ColumnLayout {
                                Layout.fillWidth: true
                                Layout.minimumWidth: 0
                                Txt { Layout.fillWidth: true; text: entry.modelData.name; font.bold: true }
                                Txt { Layout.fillWidth: true; text: entry.modelData.detail; color: win.muted; font.pixelSize: 13 }
                            }
                            Txt {
                                color: win.muted
                                text: { switch(win.section) {
                                    case 1: return entry.modelData.flag ? qsTr("Read / write") : qsTr("Read only")
                                    case 2: return entry.modelData.flag ? qsTr("Enabled") : qsTr("Disabled")
                                    case 4: return entry.modelData.flag ? qsTr("Mounted") : qsTr("Unmounted")
                                    case 6: return win.events[entry.modelData.action] || ""
                                    default: return "" }
                                }
                            }
                            Action { visible: win.section<6; text: win.section===5 ? qsTr("Disconnect") : qsTr("Edit"); onClicked: { win.selected=entry.index; if(win.section===5) confirm.open(); else win.edit(entry.index) } }
                        }
                    }
                }
                Txt { visible: win.page===7; Layout.fillWidth: true; wrapMode: Text.Wrap; text: qsTr("Close the app to reset the demo. No system changes are made.") }
                Item { visible: win.page===7; Layout.fillHeight: true }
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
        id: editor
        objectName: "editor"
        onOpened: nameField.forceActiveFocus()
        Txt { text: win.pages[win.section]; font.pixelSize: 21; font.bold: true }
        TextField { id: nameField; Layout.fillWidth: true; placeholderText: qsTr("Name") }
        TextField { id: details; Layout.fillWidth: true; placeholderText: ["",qsTr("Folder (/srv/data)"),qsTr("Full name"),qsTr("Members (alex, sam)"),"smb://nas.local/media"][win.section] || "" }
        CheckBox { id: flag; visible: win.section!==3; text: win.section===1 ? qsTr("Read / write") : win.section===2 ? qsTr("Enabled") : qsTr("Mounted") }
        Txt { id: error; visible: text.length>0; Layout.fillWidth: true; wrapMode: Text.Wrap; color: win.accent }
        RowLayout {
            Action { objectName: "removeButton"; visible: win.selected>=0; text: qsTr("Remove"); onClicked: confirm.open() }
            Item { Layout.fillWidth: true }
            Action { text: qsTr("Cancel"); onClicked: editor.close() }
            Action {
                primary: true
                objectName: "saveButton"
                text: qsTr("Save")
                onClicked: {
                    const code = backend.save(win.section,win.selected,nameField.text,details.text,flag.checked)
                    if(!code) editor.close()
                    else error.text = ["",qsTr("Check both fields and the name."),qsTr("Enter an absolute path."),qsTr("Use smb://server/share."),qsTr("Name already taken.")][code]
                }
            }
        }
    }
    Sheet {
        id: confirm
        objectName: "confirm"
        Txt { Layout.fillWidth: true; wrapMode: Text.Wrap; text: (win.section===5 ? qsTr("Disconnect") : qsTr("Remove")) + " " + (backend.pages[win.section]?.[win.selected]?.name || "") + " ?" }
        RowLayout {
            Item { Layout.fillWidth: true }
            Action { text: qsTr("Cancel"); onClicked: confirm.close() }
            Action { primary: true; text: qsTr("Confirm"); onClicked: { confirm.close(); editor.close(); backend.remove(win.section,win.selected) } }
        }
    }
    Sheet {
        id: help
        objectName: "help"
        Txt { text: qsTr("Shortcuts"); font.bold: true; font.pixelSize: 20 }
        Repeater {
            model: [qsTr("Navigate"),qsTr("Add"),qsTr("Edit first row"),qsTr("Undo"),qsTr("Redo"),qsTr("Quit")]
            delegate: RowLayout {
                required property int index
                required property string modelData
                Txt { Layout.fillWidth: true; text: parent.modelData }
                Txt { color: win.accent; text: ["1 – 8","Ctrl+N / ␣","Ctrl+E","Ctrl+Z","Ctrl+Shift+Z","Q"][parent.index] }
            }
        }
        Action { Layout.alignment: Qt.AlignRight; text: qsTr("Close"); onClicked: help.close() }
    }
}
