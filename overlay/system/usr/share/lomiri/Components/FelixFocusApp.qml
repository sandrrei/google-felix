import QtQuick 2.15
import QMenuModel 1.0 as QMenuModel
import QtMir.Application 0.1

// felix: brings an application that is already open to the front when a service asks
// for it (action "focus" of felix-audio-state, state "<ms since 1970>:<app id>").
// lomiri-url-dispatcher cannot: Lomiri ignores the start of an application it already has.
// Used after answering a call of an Android app. Never on a locked phone.
Item {
    id: root
    property var shell: null
    property var greeter: null
    readonly property var wanted: group.focusAction ? group.focusAction.state : undefined

    onWantedChanged: {
        if (typeof wanted !== "string" || !shell) return;
        var i = wanted.indexOf(":");
        // an old request must not act again when the shell starts or the panel changes
        if (i < 1 || Math.abs(Date.now() - parseInt(wanted.substring(0, i))) > 3000) return;
        var appId = wanted.substring(i + 1);
        if ((greeter && greeter.locked) || !ApplicationManager.findApplication(appId)) return;
        console.info("felix-shell: to the front: " + appId);
        shell.startApp(appId);
    }

    QMenuModel.QDBusActionGroup {
        id: group
        busType: QMenuModel.DBus.SessionBus
        busName: "org.felix.AudioState"
        objectPath: "/org/felix/AudioState"
        property variant focusAction: action("focus")
    }
    Component.onCompleted: group.start()
}
