#!/usr/bin/env python3
"""USB mount notifications (no automounting).

Watches udisks2 for filesystems on newly plugged removable drives and sends
one notification per drive with Mount / Mount & open buttons. After a mount
the notification turns into "Mounted at ..." with Open (yazi-float) and
Eject (unmount everything on the drive + power it off).

Only reacts to devices that appear after it starts, and only to ones udisks
would offer to automount (HintAuto, not HintIgnore/HintSystem).

Started from wayfire.ini [autostart]; run by hand with
    python3 -I ~/.config/quickshell-flat/scripts/usb-notify.py
"""

import os
import subprocess
import sys

from gi.repository import Gio, GLib

UD = "org.freedesktop.UDisks2"
BLOCK = UD + ".Block"
FS = UD + ".Filesystem"
DRIVE = UD + ".Drive"
ICON = "drive-removable-media-usb"
GROUP_MS = 800        # collect a drive's partitions before notifying
PROMPT_TIMEOUT = 20000
DONE_TIMEOUT = 8000

YAZI = ["kitty", "--class", "yazi-float", "-o", "remember_window_size=no",
        "-o", "initial_window_width=105c", "-o", "initial_window_height=32c",
        "-e", "yazi"]


def log(*a):
    print("usb-notify:", *a, file=sys.stderr, flush=True)


def bytestr(v):
    """udisks byte arrays (aay / ay, NUL-terminated) -> str."""
    if v is None:
        return ""
    return bytes(v).rstrip(b"\0").decode(errors="replace")


def human(n):
    for unit in ("B", "KB", "MB", "GB", "TB"):
        if n < 1000 or unit == "TB":
            return f"{n:.0f} {unit}" if unit in ("B", "KB") else f"{n:.1f} {unit}"
        n /= 1000


class Watcher:
    def __init__(self):
        self.mgr = Gio.DBusObjectManagerClient.new_for_bus_sync(
            Gio.BusType.SYSTEM, Gio.DBusObjectManagerClientFlags.NONE,
            UD, "/org/freedesktop/UDisks2", None, None, None)
        self.session = Gio.bus_get_sync(Gio.BusType.SESSION, None)
        self.pending = {}   # drive path -> set of block paths
        self.notes = {}     # nid -> {"drive", "kind", "fs": [block paths]}
        self.by_drive = {}  # drive path -> nid

        self.mgr.connect("object-added", lambda m, o: self.maybe_add(o))
        self.mgr.connect("interface-added", lambda m, o, i: self.maybe_add(o))
        self.mgr.connect("object-removed", self.on_removed)
        self.mgr.connect("interface-proxy-properties-changed", self.on_props)
        for sig in ("ActionInvoked", "NotificationClosed"):
            self.session.signal_subscribe(
                None, "org.freedesktop.Notifications", sig,
                "/org/freedesktop/Notifications", None,
                Gio.DBusSignalFlags.NONE, self.on_notif_signal)

    # ---- udisks helpers ----

    def iface(self, path, name):
        obj = self.mgr.get_object(path)
        return obj.get_interface(name) if obj else None

    @staticmethod
    def prop(proxy, name, default=None):
        v = proxy.get_cached_property(name) if proxy else None
        return v.unpack() if v is not None else default

    def candidate(self, obj):
        """Block path + drive path if obj is an unmounted, mountable USB-ish fs."""
        block = obj.get_interface(BLOCK)
        fs = obj.get_interface(FS)
        if not block or not fs:
            return None
        p = self.prop
        if p(block, "HintIgnore") or p(block, "HintSystem") or not p(block, "HintAuto"):
            return None
        if p(fs, "MountPoints"):
            return None
        drive = p(block, "Drive", "/")
        if drive == "/":
            return None
        return obj.get_object_path(), drive

    def label(self, path):
        b = self.iface(path, BLOCK)
        name = self.prop(b, "IdLabel") or os.path.basename(bytestr(self.prop(b, "Device")))
        return name

    def size(self, path):
        return self.prop(self.iface(path, BLOCK), "Size", 0)

    def drive_name(self, drive):
        d = self.iface(drive, DRIVE)
        name = " ".join(x for x in (self.prop(d, "Vendor", ""), self.prop(d, "Model", "")) if x).strip()
        return name or "USB drive"

    def mountpoints(self, path):
        return [bytestr(m) for m in self.prop(self.iface(path, FS), "MountPoints", [])]

    def drive_blocks(self, drive):
        out = []
        for obj in self.mgr.get_objects():
            b = obj.get_interface(BLOCK)
            if b and self.prop(b, "Drive") == drive:
                out.append(obj.get_object_path())
        return out

    # ---- device events ----

    def maybe_add(self, obj):
        c = self.candidate(obj)
        if not c:
            return
        block, drive = c
        if drive in self.by_drive and self.notes[self.by_drive[drive]]["kind"] == "prompt":
            # Already prompting for this drive: rebuild it with the new partition.
            self.pending.setdefault(drive, set()).update(self.notes[self.by_drive[drive]]["fs"])
        first = drive not in self.pending
        self.pending.setdefault(drive, set()).add(block)
        if first:
            GLib.timeout_add(GROUP_MS, self.flush, drive)

    def flush(self, drive):
        blocks = [b for b in self.pending.pop(drive, ()) if self.mgr.get_object(b)
                  and not self.mountpoints(b)]
        if blocks:
            blocks.sort(key=self.size, reverse=True)
            self.prompt(drive, blocks)
        return False

    def on_removed(self, mgr, obj):
        path = obj.get_object_path()
        for nid, n in list(self.notes.items()):
            if n["drive"] == path or (n["kind"] == "prompt" and path in n["fs"]):
                self.close(nid)

    def on_props(self, mgr, obj, proxy, changed, invalidated):
        # Mounted some other way (file manager, udisksctl): drop the prompt.
        if proxy.get_interface_name() != FS or "MountPoints" not in changed.keys():
            return
        path = obj.get_object_path()
        for nid, n in list(self.notes.items()):
            if n["kind"] == "prompt" and path in n["fs"] and self.mountpoints(path):
                n["fs"].remove(path)
                if not n["fs"]:
                    self.close(nid)

    # ---- notifications ----

    def notify(self, summary, body, actions, timeout, replaces=0, urgency=1):
        try:
            res = self.session.call_sync(
                "org.freedesktop.Notifications", "/org/freedesktop/Notifications",
                "org.freedesktop.Notifications", "Notify",
                GLib.Variant("(susssasa{sv}i)", (
                    "USB", replaces, ICON, summary, body, actions,
                    {"urgency": GLib.Variant("y", urgency),
                     "desktop-entry": GLib.Variant("s", "usb-notify")},
                    timeout)),
                GLib.VariantType("(u)"), Gio.DBusCallFlags.NONE, 5000, None)
            return res.unpack()[0]
        except GLib.Error as e:
            log("Notify failed:", e.message)
            return 0

    def close(self, nid):
        n = self.notes.pop(nid, None)
        if n and self.by_drive.get(n["drive"]) == nid:
            del self.by_drive[n["drive"]]
        try:
            self.session.call_sync(
                "org.freedesktop.Notifications", "/org/freedesktop/Notifications",
                "org.freedesktop.Notifications", "CloseNotification",
                GLib.Variant("(u)", (nid,)), None, Gio.DBusCallFlags.NONE, 2000, None)
        except GLib.Error:
            pass

    def track(self, nid, drive, kind, fs):
        if not nid:
            return
        old = self.by_drive.get(drive)
        if old and old != nid:
            self.notes.pop(old, None)
        self.notes[nid] = {"drive": drive, "kind": kind, "fs": list(fs)}
        self.by_drive[drive] = nid

    def prompt(self, drive, blocks):
        replaces = self.by_drive.get(drive, 0)
        parts = [f"{self.label(b)} · {human(self.size(b))}" for b in blocks]
        body = "\n".join(parts)
        actions = ["default", "Mount"]
        if len(blocks) == 1:
            actions += ["mount:" + blocks[0], "Mount", "open:" + blocks[0], "Mount & open"]
        else:
            for b in blocks[:4]:
                actions += ["mount:" + b, "Mount " + self.label(b)]
        nid = self.notify(self.drive_name(drive) + " plugged in", body, actions,
                          PROMPT_TIMEOUT, replaces)
        self.track(nid, drive, "prompt", blocks)

    def mounted(self, drive, block, where):
        replaces = self.by_drive.get(drive, 0)
        nid = self.notify(f"Mounted {self.label(block)}", where,
                          ["default", "Open", "browse:" + where, "Open", "eject", "Eject"],
                          DONE_TIMEOUT, replaces)
        self.track(nid, drive, "mounted", [block])

    def error(self, drive, summary, msg):
        replaces = self.by_drive.get(drive, 0)
        # Strip the GDBus prefix: "GDBus.Error:org.freedesktop.UDisks2.Error.Failed: ..."
        msg = msg.split(": ", 1)[-1] if msg.startswith("GDBus.Error") else msg
        nid = self.notify(summary, msg, [], DONE_TIMEOUT, replaces, urgency=2)
        self.track(nid, drive, "error", [])

    def on_notif_signal(self, conn, sender, path, iface, signal, params):
        if signal == "NotificationClosed":
            nid = params.unpack()[0]
            n = self.notes.pop(nid, None)
            if n and self.by_drive.get(n["drive"]) == nid:
                del self.by_drive[n["drive"]]
            return
        nid, key = params.unpack()
        n = self.notes.get(nid)
        if not n:
            return
        if key == "default":
            key = ("mount:" + n["fs"][0]) if n["kind"] == "prompt" and n["fs"] else \
                  ("browse:" + self.mountpoints(n["fs"][0])[0]
                   if n["kind"] == "mounted" and n["fs"] and self.mountpoints(n["fs"][0]) else "")
        kind, _, arg = key.partition(":")
        if kind in ("mount", "open"):
            self.mount(n["drive"], arg, open_after=(kind == "open"))
        elif kind == "browse":
            self.browse(arg)
        elif kind == "eject":
            self.eject(n["drive"])

    # ---- actions ----

    def mount(self, drive, block, open_after=False):
        fs = self.iface(block, FS)
        if not fs:
            return
        have = self.mountpoints(block)
        if have:
            self.mounted(drive, block, have[0])
            if open_after:
                self.browse(have[0])
            return

        def done(proxy, res):
            try:
                where = proxy.call_finish(res).unpack()[0]
            except GLib.Error as e:
                self.error(drive, f"Couldn't mount {self.label(block)}", e.message)
                return
            self.mounted(drive, block, where)
            if open_after:
                self.browse(where)

        fs.call("Mount", GLib.Variant("(a{sv})", ({},)), Gio.DBusCallFlags.NONE,
                60000, None, done)

    def browse(self, where):
        try:
            subprocess.Popen(YAZI + [where], start_new_session=True,
                             stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL,
                             stderr=subprocess.DEVNULL)
        except OSError as e:
            log("couldn't start yazi:", e)

    def eject(self, drive):
        name = self.drive_name(drive)
        mounted = [b for b in self.drive_blocks(drive) if self.mountpoints(b)]

        def power_off():
            d = self.iface(drive, DRIVE)
            if d and self.prop(d, "CanPowerOff"):
                def off_done(proxy, res):
                    try:
                        proxy.call_finish(res)
                    except GLib.Error as e:
                        log("power off failed:", e.message)
                    self.notify(f"{name} ejected", "Safe to remove", [], DONE_TIMEOUT,
                                self.by_drive.get(drive, 0), urgency=0)
                d.call("PowerOff", GLib.Variant("(a{sv})", ({},)), Gio.DBusCallFlags.NONE,
                       30000, None, off_done)
            else:
                self.notify(f"{name} unmounted", "Safe to remove", [], DONE_TIMEOUT,
                            self.by_drive.get(drive, 0), urgency=0)

        def unmount_next():
            if not mounted:
                power_off()
                return
            b = mounted.pop()
            fs = self.iface(b, FS)

            def done(proxy, res):
                try:
                    proxy.call_finish(res)
                except GLib.Error as e:
                    self.error(drive, f"Couldn't unmount {self.label(b)}", e.message)
                    return
                unmount_next()

            fs.call("Unmount", GLib.Variant("(a{sv})", ({},)), Gio.DBusCallFlags.NONE,
                    60000, None, done)

        unmount_next()


def main():
    Watcher()
    log("watching udisks2")
    GLib.MainLoop().run()


if __name__ == "__main__":
    main()
