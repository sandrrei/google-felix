/*
 * Copyright (C) 2015, 2016 Canonical Ltd.
 *
 * This program is free software; you can redistribute it and/or modify
 * it under the terms of the GNU General Public License as published by
 * the Free Software Foundation; version 3.
 *
 * This program is distributed in the hope that it will be useful,
 * but WITHOUT ANY WARRANTY; without even the implied warranty of
 * MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
 * GNU General Public License for more details.
 *
 * You should have received a copy of the GNU General Public License
 * along with this program.  If not, see <http://www.gnu.org/licenses/>.
 */

import QtQuick 2.15
import Lomiri.Components 1.3
import Powerd 0.1

// Why the state machine is done that way:
// We cannot use regular PropertyChanges{} inside the State elements as steps in the
// transition animations must take place in a well defined order.
// Which means that we also cannot jump to a new state in the middle of a transition
// as that would make hell brake loose.
StateGroup {
    id: root

    // to be set from the outside
    property Item orientedShell
    property Item shell
    property Item shellCover
    property Item shellSnapshot

    property int rotationDuration: 450
    property int rotationEasing: Easing.InOutCubic
    // Those values are good for debugging/development
    //property int rotationDuration: 3000
    //property int rotationEasing: Easing.Linear

    state: "0"
    states: [
        State { name: "0" },
        State { name: "90" },
        State { name: "180" },
        State { name: "270" }
    ]

    property QtObject d: QtObject {
        id: d

        property bool startingUp: true
        property var finishStartUpTimer: Timer {
            interval: 500
            // felix: start-up ends 500 ms after the shell is ready (supported
            // orientations known), so the first orientation is applied without
            // an animation even when loading the shell takes longer
            onTriggered: { if (root.orientedShell.supportedOrientations === 0) restart(); else d.startingUp = false; }
        }
        Component.onCompleted: {
            finishStartUpTimer.start();
            // felix: apply the orientation the screen is born with now, and
            // show the shell once it is applied
            d.tryUpdateState();
            d.revealTimer.start();
        }

        // felix (qtmir QTMIR_FOLD_KEEP_SCREEN): on a fold/unfold the same screen
        // moves to the other panel, so the window changes size and the
        // orientation changes too. Apply the new orientation at once, without
        // the rotation animation, as on a new screen.
        // OrientedShell.felixPanelSwitch is true for 1 s after the size change.
        readonly property bool panelSwitch: root.orientedShell.felixPanelSwitch
        onPanelSwitchChanged: {
            if (panelSwitch) {
                d.tryUpdateState();
            } else if (root.state !== d.requestedOrientationAngle.toString()) {
                // felix: the switch ended with the shell still at another
                // angle: apply the requested one now, without animation
                console.log("felix: rotation after panel switch: state", root.state,
                            "requested", d.requestedOrientationAngle, "transitioning", d.transitioning);
                d.forceUpdate = true;
                d.tryUpdateState();
                d.forceUpdate = false;
            } else if (!d.transitioning && root.shell.orientationAngle !== d.requestedOrientationAngle) {
                // felix: safety net: state right but the shell drawn at another angle
                console.log("felix: rotation after panel switch: shell angle", root.shell.orientationAngle,
                            "requested", d.requestedOrientationAngle, "- fixing");
                d.applyAngle(d.requestedOrientationAngle);
            }
        }
        property bool forceUpdate: false
        // felix: same as UpdateShellTransformations + updateFocusedAppOrientation
        function applyAngle(rotationAngle) {
            var shell = root.shell;
            var orientedShell = root.orientedShell;
            shell.orientationAngle = rotationAngle;
            shell.transformRotationAngle = rotationAngle;
            if (rotationAngle === 90 || rotationAngle === 270) {
                shell.width = Qt.binding(function() { return orientedShell.height; });
                shell.height = Qt.binding(function() { return orientedShell.width; });
            } else {
                shell.width = Qt.binding(function() { return orientedShell.width; });
                shell.height = Qt.binding(function() { return orientedShell.height; });
            }
            shell.x = Qt.binding(function() { return (orientedShell.width - shell.width) / 2; });
            shell.y = Qt.binding(function() { return (orientedShell.height - shell.height) / 2; });
            shell.transformOriginX = Qt.binding(function() { return shell.width / 2; });
            shell.transformOriginY = Qt.binding(function() { return shell.height / 2; });
            shell.updateFocusedAppOrientation();
        }

        property bool transitioning: false
        onTransitioningChanged: {
            d.tryUpdateState();
        }

        readonly property int requestedOrientationAngle: root.orientedShell.acceptedOrientationAngle

        // Avoiding a direct call to tryUpdateState() as the state change might trigger an immediate
        // change to Shell.orientationAngle which, in its turn, causes a reevaluation of
        // requestedOrientationAngle (ie., OrientedShell.acceptedOrientationAngle). A reentrant evaluation
        // of a binding is detected by QML as a binding loop and QML will deny the reevalutation, which
        // will leave us in a bogus state.
        //
        // To avoid this mess we update the state in the next event loop iteration, ensuring a clean
        // call stack.
        onRequestedOrientationAngleChanged: {
            // felix: always through the timer, also during a panel switch:
            // called directly, the transition started with the old value of
            // its rotationAngle binding (ImmediateRotationAction), so the
            // shell turned to the previous panel's angle (one switch behind).
            stateUpdateTimer.start();
        }
        property Timer revealTimer: Timer {
            interval: 50
            onTriggered: root.orientedShell.felixReady = true
        }
        property Timer stateUpdateTimer: Timer {
            id: stateUpdateTimer
            interval: 1
            onTriggered: { d.tryUpdateState(); }
        }

        function tryUpdateState() {
            if ((d.transitioning && !d.forceUpdate)
                    || (!d.startingUp && !d.panelSwitch && !d.forceUpdate
                        && !root.orientedShell.orientationChangesEnabled)) {
                return;
            }

            var requestedState = d.requestedOrientationAngle.toString();
            if (requestedState === root.state) {
                return;
            }

            d.resolveAnimationType();

            var angleDiff = Math.abs(root.shell.orientationAngle - d.requestedOrientationAngle);
            var isNinetyRotationAnimation = angleDiff == 90 || angleDiff == 270;
            var needsShellSnapshot = d.animationType == d.fullAnimation && isNinetyRotationAnimation;

            if (needsShellSnapshot && !shellSnapshotReady) {
                root.shellSnapshot.take();
                // try again once we have a shell snapshot ready for use. Snapshot taking is async.
                return;
            }

            if (!needsShellSnapshot && shellSnapshotReady) {
                root.shellSnapshot.discard();
            }

            root.state = requestedState;
        }

        property bool shellSnapshotReady: root.shellSnapshot && root.shellSnapshot.ready
        onShellSnapshotReadyChanged: tryUpdateState();

        property Connections shellConnections: Connections {
            target: root.orientedShell
            function onOrientationChangesEnabledChanged() {
                d.tryUpdateState();
            }
        }

        readonly property int fullAnimation: 0
        readonly property int indicatorsBarAnimation: 1
        readonly property int noAnimation: 2

        property int animationType

        // animationType update *must* take place *before* the state update.
        // If animationType and state were updated through bindings, as with normal qml code,
        // there would be no guarantee in the order of the binding updates, which could then
        // cause the wrong transitions to be chosen for the state changes.
        function resolveAnimationType() {
            if (d.startingUp || d.panelSwitch || d.forceUpdate) {
                // felix: also on a panel switch (see panelSwitch)
                // During start up, initial property values are still settling while we're still
                // to render the very first frame
                d.animationType = d.noAnimation;
            } else if (Powerd.status === Powerd.Off) {
                // There's no point in animating if the user can't see it (display is off).
                d.animationType = d.noAnimation;
            } else {
                if (!root.shell.mainApp) {
                    // shouldn't happen but, anyway
                    d.animationType = d.fullAnimation;
                    return;
                }

                if (root.shell.mainApp.rotatesWindowContents) {
                    // The application will animate its own GUI, so we don't have to do anything ourselves.
                    d.animationType = d.noAnimation;
                } else if (root.shell.mainAppWindowOrientationAngle == d.requestedOrientationAngle) {
                    // The app window is already on its final orientation angle.
                    // So we just animate the indicators bar
                    // TODO: what if the app is fullscreen?
                    d.animationType = d.indicatorsBarAnimation;
                } else {
                    d.animationType = d.fullAnimation;
                }
            }
        }

        // When an application switch takes place, d.requestedOrientationAngle and
        // root.shell.mainAppWindowOrientationAngle get updated separately, at different moments.
        // So, when one of those properties change, we shouldn't make a decision straight away
        // as the other might be stale and about to be changed. So let's give it a bit of time for
        // them to get properly updated.
        // This approach is indeed a bit hacky.
        property bool appWindowOrientationAngleNeedsUpdateUnstable:
            root.shell.orientationAngle === d.requestedOrientationAngle
            && root.shell.mainApp
            && root.shell.mainAppWindowOrientationAngle !== root.shell.orientationAngle
            && !d.transitioning
        onAppWindowOrientationAngleNeedsUpdateUnstableChanged: {
            stableTimer.restart();
        }
        property Timer stableTimer: Timer {
            interval: 200
            onTriggered: {
                if (d.appWindowOrientationAngleNeedsUpdateUnstable) {
                    shell.updateFocusedAppOrientationAnimated();
                }
            }
        }
    }

    transitions: [
        Transition {
            from: "90"; to: "0"
            enabled: d.animationType == d.fullAnimation
            NinetyRotationAnimation { fromAngle: 90; toAngle: 0
                                      info: d; shell: root.shell }
        },
        Transition {
            from: "0"; to: "90"
            enabled: d.animationType == d.fullAnimation
            NinetyRotationAnimation { fromAngle: 0; toAngle: 90
                                      info: d; shell: root.shell }
        },
        Transition {
            from: "0"; to: "270"
            enabled: d.animationType == d.fullAnimation
            NinetyRotationAnimation { fromAngle: 0; toAngle: 270
                                      info: d; shell: root.shell }
        },
        Transition {
            from: "270"; to: "0"
            enabled: d.animationType == d.fullAnimation
            NinetyRotationAnimation { fromAngle: 270; toAngle: 0
                                      info: d; shell: root.shell }
        },
        Transition {
            from: "90"; to: "180"
            enabled: d.animationType == d.fullAnimation
            NinetyRotationAnimation { fromAngle: 90; toAngle: 180
                                      info: d; shell: root.shell }
        },
        Transition {
            from: "180"; to: "90"
            enabled: d.animationType == d.fullAnimation
            NinetyRotationAnimation { fromAngle: 180; toAngle: 90
                                      info: d; shell: root.shell }
        },
        Transition {
            from: "180"; to: "270"
            enabled: d.animationType == d.fullAnimation
            NinetyRotationAnimation { fromAngle: 180; toAngle: 270
                                      info: d; shell: root.shell }
        },
        Transition {
            from: "270"; to: "180"
            enabled: d.animationType == d.fullAnimation
            NinetyRotationAnimation { fromAngle: 270; toAngle: 180
                                      info: d; shell: root.shell }
        },
        Transition {
            from: "0"; to: "180"
            enabled: d.animationType == d.fullAnimation
            HalfLoopRotationAnimation { fromAngle: 0; toAngle: 180
                                        info: d; shell: root.shell }
        },
        Transition {
            from: "180"; to: "0"
            enabled: d.animationType == d.fullAnimation
            HalfLoopRotationAnimation { fromAngle: 180; toAngle: 0
                                        info: d; shell: root.shell }
        },
        Transition {
            from: "90"; to: "270"
            enabled: d.animationType == d.fullAnimation
            HalfLoopRotationAnimation { fromAngle: 90; toAngle: 270
                                        info: d; shell: root.shell }
        },
        Transition {
            from: "270"; to: "90"
            enabled: d.animationType == d.fullAnimation
            HalfLoopRotationAnimation { fromAngle: 270; toAngle: 90
                                        info: d; shell: root.shell }
        },
        Transition {
            objectName: "immediateTransition"
            enabled: d.animationType == d.noAnimation
            ImmediateRotationAction { info: d; shell: root.shell }
        },
        Transition {
            enabled: d.animationType == d.indicatorsBarAnimation
            SequentialAnimation {
                ScriptAction { script: {
                    d.transitioning = true;
                } }
                NumberAnimation {
                    duration: LomiriAnimation.FastDuration; easing: LomiriAnimation.StandardEasing
                    target: root.shell; property: "panelAreaShowProgress"
                    from: 1.0; to: 0.0
                }
                ImmediateRotationAction { info: d; shell: root.shell }
                NumberAnimation {
                    duration: LomiriAnimation.FastDuration; easing: LomiriAnimation.StandardEasing
                    target: root.shell; property: "panelAreaShowProgress"
                    from: 0.0; to: 1.0
                }
                ScriptAction { script: {
                    d.transitioning = false;
                }}
            }
        }
    ]

}
