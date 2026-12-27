# Copyright 2025 Alessandro Astone
# SPDX-License-Identifier: GPL-3.0-or-later
import logging
import os
import subprocess
import threading
import time
import tools.config
from tools.interfaces import INotifications
from gi.repository import GLib
import dbus

stopping = False
bus_signals = []

# felix: an incoming call of an Android app (category "call.incoming", sent by our
# Waydroid image) stays on top with its buttons, like a phone call.
CALL_SECONDS = 75    # safety: taken off after this if Android never closes it

def call_actions(actions):
    """Buttons of a call, the one that answers first, and whether we know which is which."""
    buttons = [a for a in actions if a.id != "default" and a.label]
    answer = [a for a in buttons if a.id.startswith("call-answer")]
    others = [a for a in buttons if not a.id.startswith("call-answer")]
    return answer + others, len(answer) == 1 and len(others) == 1

def call_hints(hints, known):
    # "resident" (whatever its value) and urgency 2 would keep it there for ever
    hints.pop("resident", None)
    hints["urgency"] = dbus.types.Byte(1)
    hints["x-lomiri-snap-decisions"] = "true"
    hints["x-lomiri-snap-decisions-timeout"] = dbus.types.Int32(CALL_SECONDS * 1000)
    if known:
        hints["x-lomiri-private-affirmative-tint"] = "true"
        hints["x-lomiri-private-rejection-tint"] = "true"

UNLOCK_SECONDS = 600    # how long an answered call waits for the unlock to show its app

def locked():
    """True while the lock screen is up (False too when Lomiri does not answer)."""
    try:
        greeter = dbus.SessionBus().get_object("com.lomiri.LomiriGreeter", "/com/lomiri/LomiriGreeter")
        return bool(greeter.Get("com.lomiri.LomiriGreeter", "IsActive",
                                dbus_interface="org.freedesktop.DBus.Properties", timeout=3))
    except dbus.DBusException as e:
        logging.warning(f"Lock state unknown: {e}")
        return False

def show_answered(package_name, ended=lambda: False):
    """The call is answered in Android already. Bringing its app up on a locked phone
    asks for the code: then the app waits until the phone is unlocked."""
    time.sleep(1)    # Android opens the call screen
    end = time.monotonic() + UNLOCK_SECONDS
    while locked():
        if stopping or ended() or time.monotonic() > end:
            return
        time.sleep(1)
    show_app(package_name)

# While this file is fresh an Android app is in a call: felix-waydroid-power then
# leaves Android awake when the display goes off.
CALL_FLAG = os.path.join(os.environ.get("XDG_RUNTIME_DIR", "/tmp"), "felix-android-call")

class OngoingCall:
    """A call in progress of an Android app. While the phone is locked it is shown on top
    of the lock screen, with a slider: to the left hangs up, to the right opens the app
    (asks for the code). A slider, because a cheek must not hang up."""
    def __init__(self, proxy, host_id, app_name, package_name, summary, actions):
        self.proxy, self.id = proxy, host_id
        self.app_name, self.package_name, self.summary = app_name, package_name, summary
        self.hang_up = next((a for a in actions if a.id.startswith("call-hangup")), None)
        self.shown = 0          # id of the notification in Lomiri
        self.not_before = 0.0
        self.ended = False
        threading.Thread(target=self.run, daemon=True).start()

    def show(self):
        hints = {"desktop-entry": f"waydroid.{self.package_name}", "category": "call.ongoing",
                 "urgency": dbus.types.Byte(1), "suppress-sound": dbus.types.Boolean(True),
                 "x-lomiri-snap-decisions": "true", "x-lomiri-snap-decisions-swipe": "true",
                 "x-lomiri-snap-decisions-timeout": dbus.types.Int32(6 * 3600 * 1000)}
        self.shown = int(self.proxy.Notify(self.app_name, 0, "", self.summary,
            f"\u2190 {self.hang_up.label}    |    {self.app_name} \u2192",
            ["felix-open", self.app_name, self.hang_up.id, self.hang_up.label], hints, -1))

    def hide(self):
        shown, self.shown = self.shown, 0
        if shown:
            try:
                self.proxy.CloseNotification(shown)
            except dbus.DBusException:
                pass            # gone already

    def run(self):
        while not self.ended and not stopping:
            try:
                with open(CALL_FLAG, "w"):
                    pass
                is_locked = locked()
                if not is_locked:
                    self.hide()
                elif not self.shown and self.hang_up and time.monotonic() >= self.not_before:
                    self.show()
            except (OSError, dbus.DBusException) as e:
                logging.warning(f"Call notice: {e}")
            time.sleep(1)
        self.hide()
        try:
            os.unlink(CALL_FLAG)
        except OSError:
            pass

    def pressed(self, action_id):
        """True if Android has to get this action."""
        self.shown = 0          # Lomiri takes it off by itself
        if action_id == "felix-open":
            self.not_before = time.monotonic() + 30    # room to type the code
            # in a thread: it asks this same process, whose loop would be waiting here
            threading.Thread(target=show_app, args=(self.package_name,), daemon=True).start()
            return False
        self.not_before = time.monotonic() + 5
        return True

def full_ui():
    """True while Waydroid's full window is open (not one window per application)."""
    try:
        return subprocess.run(["waydroid", "prop", "get", "waydroid.active_apps"], capture_output=True,
                              text=True, timeout=5).stdout.strip() == "Waydroid"
    except (OSError, subprocess.SubprocessError):
        return False

def focus_app(app_id):
    """Asks Lomiri to bring an open application to the front (felix-audio-state)."""
    try:
        dbus.SessionBus().get_object("org.felix.AudioState", "/org/felix/AudioState").Activate(
            "focus", dbus.Array([app_id], signature="v"), dbus.Dictionary({}, signature="sv"),
            dbus_interface="org.gtk.Actions", timeout=3)
        return True
    except dbus.DBusException as e:
        logging.warning(f"Focus of {app_id}: {e}")
        return False

def show_app(package_name):
    """Brings the app's Waydroid window to the front. With Waydroid's full window open the
    app is inside it: opened by its own name Lomiri waited for a window that never came."""
    full = full_ui()
    if full and focus_app("Waydroid"):
        return      # starting it again would not bring it to the front
    desktop = "Waydroid" if full else f"waydroid.{package_name}"
    try:
        subprocess.Popen(["lomiri-url-dispatcher", f"application:///{desktop}.desktop"],
                         stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    except OSError as e:
        logging.warning(f"Failed to bring {package_name} to the front: {e}")
    if not full:
        time.sleep(1)
        focus_app(desktop)    # its window was open already, behind others

def start(args, session):

    def onListenerDeath(listener):
        listeners.remove(listener)

    def registerListener(listener):
        listener.addDeathHandler(onListenerDeath)
        listeners.append(listener)

    def notify(replaces_id, app_name, package_name, summary, body, actions, image_data, category, suppress_sound, expire_timeout, resident, transient, urgency):
        # By reading the spec, I believe app_icon should be pointing to the desktop entry Icon=
        # but when we set it plasmashell uses it in place of image-data.
        # Ignore app_icon and use desktop-entry to show the app icon.
        # app_icon = f"file://{waydroid_data}/icons/{package_name}.png"
        app_icon = ""
        if category == "call.ongoing":
            old = ongoing[0]
            if old and old.id == replaces_id and not old.ended:
                return old.id
            if old:
                old.ended = True
            counter[0] += 1
            ongoing[0] = OngoingCall(dbus_proxy, 0x70000000 + counter[0], app_name, package_name, summary, actions)
            return ongoing[0].id
        actions_flat = [s for action in actions for s in (action.id, action.label)]
        hints = {
            "desktop-entry": f"waydroid.{package_name}",
            "resident": dbus.types.Boolean(resident),
            "transient": dbus.types.Boolean(transient),
            "urgency": dbus.types.Byte(urgency),
            "suppress-sound": dbus.types.Boolean(suppress_sound),
        }
        if category:
            hints["category"] = category
        if category == "call.incoming":
            buttons, known = call_actions(actions)
            if len(buttons) >= 2:    # Lomiri refuses it with fewer
                actions_flat = [s for action in buttons for s in (action.id, action.label)]
                call_hints(hints, known)
        if image_data:
            hints["image-data"] = dbus.types.Struct([
                image_data.width,
                image_data.height,
                image_data.rowstride,
                image_data.has_alpha,
                8,
                4 if image_data.has_alpha else 3,
                dbus.types.Array(image_data.data, signature = "y")
            ])
        try:
            new_id = dbus_proxy.Notify(app_name, replaces_id, app_icon, summary, body, actions_flat, hints, expire_timeout)
            if category == "call.incoming":
                calls.clear()        # one at a time
                calls[int(new_id)] = package_name
            return new_id
        except dbus.DBusException as e:
            logging.warning(f"Failed to post notification: {e}")
            return INotifications.ID_NONE

    def closeNotification(notification_id):
        if ongoing[0] and ongoing[0].id == notification_id:
            ongoing[0].ended = True
            return
        try:
            dbus_proxy.CloseNotification(notification_id)
        except dbus.DBusException as e:
            logging.warning(f"Failed to close notification: {e}")

    def onActivationToken(notification_id, token):
        pending_tokens[int(notification_id)] = str(token)

    def onActionInvoked(notification_id, action_id):
        token = pending_tokens.pop(int(notification_id), "")
        call = ongoing[0]
        if call and call.shown and call.shown == int(notification_id):
            if not call.pressed(str(action_id)):
                return
            notification_id = call.id
        for listener in listeners:
            listener.onActionInvoked(int(notification_id), str(action_id), str(token))
        package_name = calls.pop(int(notification_id), None)
        if package_name and str(action_id).startswith("call-answer"):
            before = ongoing[0]
            def ended():    # the answered call has come and gone
                return ongoing[0] is not before and ongoing[0].ended
            threading.Thread(target=show_answered, args=(package_name, ended), daemon=True).start()

    def service_thread():
        while not stopping:
            INotifications.add_service(args, registerListener, notify, closeNotification)

    try:
        dbus_proxy = dbus.Interface(dbus.SessionBus().get_object("org.freedesktop.Notifications", "/org/freedesktop/Notifications"),
                                    "org.freedesktop.Notifications")
    except dbus.DBusException as e:
        logging.info("Skipping notification manager service because we could not connect to the notifications server: %s", str(e))
        return

    listeners = []
    pending_tokens = dict()
    calls = dict()    # notification id -> package of a ringing call
    ongoing = [None]  # the OngoingCall
    counter = [0]
    bus_signals.append(dbus_proxy.connect_to_signal("ActivationToken", onActivationToken))
    bus_signals.append(dbus_proxy.connect_to_signal("ActionInvoked", onActionInvoked))

    global stopping
    stopping = False
    args.notification_manager = threading.Thread(target=service_thread)
    args.notification_manager.start()

def stop(args):
    global stopping
    stopping = True
    for signal in bus_signals:
        signal.remove()
    try:
        if args.notificationLoop:
            args.notificationLoop.quit()
    except AttributeError:
        logging.debug("NotificationManager service is not even started")
