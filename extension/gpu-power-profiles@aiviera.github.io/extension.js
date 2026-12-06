// SPDX-License-Identifier: GPL-3.0-or-later
// D-Bus service for gpu-mode (runs as root, so it cannot see windows on Wayland):
//   GetStates()               -> JSON {"app-id": true} if all the app's windows are minimized
//   MinimizeOnStart(id, secs) -> minimize the windows of that app opened in the next secs

import Gio from 'gi://Gio';
import GLib from 'gi://GLib';
import Shell from 'gi://Shell';
import {Extension} from 'resource:///org/gnome/shell/extensions/extension.js';

const BUS_NAME = 'local.GpuPowerProfiles';
const OBJECT_PATH = '/local/GpuPowerProfiles';
const IFACE = `
<node>
  <interface name="${BUS_NAME}">
    <method name="GetStates">
      <arg type="s" direction="out" name="json"/>
    </method>
    <method name="MinimizeOnStart">
      <arg type="s" direction="in" name="appId"/>
      <arg type="u" direction="in" name="seconds"/>
    </method>
  </interface>
</node>`;

// Every id an app may be known by: Flatpak id, .desktop id, GTK app id, WM class.
function appIdsOf(win) {
    const app = Shell.WindowTracker.get_default().get_window_app(win);
    return [
        win.get_sandboxed_app_id?.(),
        app?.get_id()?.replace(/\.desktop$/, ''),
        win.get_gtk_application_id?.(),
        win.get_wm_class(),
    ].filter(Boolean).map(id => id.toLowerCase());
}

export default class GpuPowerProfilesExtension extends Extension {
    enable() {
        this._pending = new Map();   // app id -> deadline (monotonic µs)
        this._timeouts = new Set();
        this._service = Gio.DBusExportedObject.wrapJSObject(IFACE, this);
        this._service.export(Gio.DBus.session, OBJECT_PATH);
        this._nameId = Gio.bus_own_name(Gio.BusType.SESSION, BUS_NAME,
            Gio.BusNameOwnerFlags.NONE, null, null, null);
        this._windowCreatedId = global.display.connect('window-created',
            (_display, win) => this._onWindowCreated(win));
    }

    disable() {
        global.display.disconnect(this._windowCreatedId);
        this._timeouts.forEach(id => GLib.source_remove(id));
        this._timeouts = null;
        Gio.bus_unown_name(this._nameId);
        this._service.unexport();
        this._service = null;
        this._pending = null;
    }

    GetStates() {
        const states = {};
        for (const actor of global.get_window_actors()) {
            const win = actor.get_meta_window();
            if (win.skip_taskbar)
                continue;
            for (const id of appIdsOf(win))
                states[id] = (states[id] ?? true) && win.minimized;
        }
        return JSON.stringify(states);
    }

    MinimizeOnStart(appId, seconds) {
        this._pending.set(appId.toLowerCase(), GLib.get_monotonic_time() + seconds * 1e6);
    }

    _onWindowCreated(win) {
        if (this._pending.size === 0)
            return;
        // The app id is not always known yet when the window is created.
        const timeoutId = GLib.timeout_add(GLib.PRIORITY_DEFAULT, 400, () => {
            this._timeouts.delete(timeoutId);
            const now = GLib.get_monotonic_time();
            for (const [id, deadline] of this._pending) {
                if (deadline < now)
                    this._pending.delete(id);
                else if (appIdsOf(win).includes(id))
                    win.minimize();
            }
            return GLib.SOURCE_REMOVE;
        });
        this._timeouts.add(timeoutId);
    }
}
