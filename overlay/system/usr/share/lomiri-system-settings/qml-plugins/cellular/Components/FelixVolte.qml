/*
 * felix: switch for calls over 4G (VoLTE), loaded by SingleSim.qml.
 *
 * Not the "4G calling" switch of Ubuntu Touch: that one shows "on" while VoLTE is
 * off, which it is until the user switches it on. It only writes "on" into
 * volte-settings.conf. felix-volte (root, started by felix-volte-settings.path
 * when that file changes) does the work and keeps the file in step.
 */
import QtQuick 2.4
import Qt.labs.settings 1.0
import SystemSettings.ListItems 1.0 as SettingsListItems
import Lomiri.Components 1.3

Column {
    objectName: "felixVolte"

    Settings {
        id: choice
        fileName: "/home/phablet/.config/felix/volte-settings.conf"
        property bool on: false
    }

    SettingsListItems.Standard {
        text: "4G calling, VoLTE (experimental)"
        Switch {
            objectName: "felixVolteSwitch"
            property bool serverChecked: choice.on
            onServerCheckedChanged: checked = serverChecked
            Component.onCompleted: checked = serverChecked
            onTriggered: choice.on = checked
        }
    }
}
