#!/usr/bin/env python3
"""mocha-greet: a small greetd greeter styled after hyprlock.

Clock and password in the centre; user bottom-left, power buttons
bottom-centre, session picker bottom-right. Talks to greetd over $GREETD_SOCK.

    greeter.py --demo --window        preview without greetd (password: "pass")
"""

import argparse
import configparser
import glob
import json
import math
import os
import pwd
import re
import shlex
import socket
import struct
import subprocess
import threading
import time

import gi

gi.require_version("Gtk", "4.0")
gi.require_version("Gdk", "4.0")
from gi.repository import Gdk, Gio, GLib, Gtk  # noqa: E402

DATA_DIR = "/usr/local/share/mocha-greet"
STATE_FILE = "/var/lib/mocha-greet/state.json"
SESSION_DIRS = ["/usr/share/wayland-sessions"]
DEFAULT_SESSION = "Wayfire (uwsm-managed)"  # until a login has been remembered

TIME_FORMAT = "%H:%M"
DATE_FORMAT = "%A, %B %d"
POWEROFF_GLYPH = "󰐥"
REBOOT_GLYPH = "󰜉"

# hyprlock-style password dots (colour comes from .dots in style.css)
DOT_SIZE = 12
DOT_GAP = 4
DOT_FADE_SECONDS = 0.15

# GTK on Wayland ignores gtk-cursor-theme-name and falls back to its built-in
# Adwaita cursors unless the compositor draws them (cage can't), so the greeter
# loads this theme's Xcursor files itself; see theme_cursor().
CURSOR_DIR = "/usr/share/icons/Bibata-Modern-Ice/cursors"

GTK_SETTINGS = {
    "gtk-theme-name": "catppuccin-mocha-pink-standard+default",
    "gtk-icon-theme-name": "Papirus-Dark",
    "gtk-cursor-theme-size": 24,
    "gtk-font-name": "Inter 12",
}


# --- greetd IPC --------------------------------------------------------------


class Greetd:
    """greetd's protocol: native-endian u32 length followed by a JSON body."""

    def __init__(self, path):
        self.sock = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
        self.sock.connect(path)

    def request(self, msg):
        body = json.dumps(msg).encode()
        self.sock.sendall(struct.pack("=I", len(body)) + body)
        (length,) = struct.unpack("=I", self._recv(4))
        return json.loads(self._recv(length))

    def _recv(self, n):
        buf = b""
        while len(buf) < n:
            chunk = self.sock.recv(n - len(buf))
            if not chunk:
                raise ConnectionError("greetd closed the connection")
            buf += chunk
        return buf


class DemoGreetd:
    """Fake greetd for previewing: the password is "pass"."""

    def request(self, msg):
        kind = msg["type"]
        if kind == "create_session":
            return {
                "type": "auth_message",
                "auth_message_type": "secret",
                "auth_message": "Password: ",
            }
        if kind == "post_auth_message_response":
            if msg["response"] == "pass":
                return {"type": "success"}
            time.sleep(1)  # PAM-style delay so the "checking" state is visible
            return {
                "type": "error",
                "error_type": "auth_error",
                "description": "Authentication failure",
            }
        if kind == "start_session":
            print("demo: would start", msg["cmd"], "with env", msg["env"])
        return {"type": "success"}


# --- users, sessions, state --------------------------------------------------


def login_users():
    """Regular accounts only: never offer root or system users."""
    users = [
        p
        for p in pwd.getpwall()
        if 1000 <= p.pw_uid < 60000 and not p.pw_shell.endswith(("nologin", "false"))
    ]
    return sorted((p.pw_name for p in users), key=str.lower)


def wayland_sessions():
    sessions = []
    for path in sorted(f for d in SESSION_DIRS for f in glob.glob(f"{d}/*.desktop")):
        parser = configparser.ConfigParser(interpolation=None, strict=False)
        parser.optionxform = str
        try:
            parser.read(path)
            entry = parser["Desktop Entry"]
        except (configparser.Error, KeyError):
            continue
        if entry.get("Hidden") == "true" or entry.get("NoDisplay") == "true":
            continue
        name, exec_ = entry.get("Name"), entry.get("Exec")
        if not name or not exec_:
            continue
        # Drop desktop-entry field codes (%f, %U, ...), then split like a shell would
        cmd = shlex.split(re.sub(r"%[a-zA-Z]", "", exec_))
        sessions.append({"name": name, "cmd": cmd})
    return sorted(sessions, key=lambda s: s["name"].lower())


def load_state(path):
    try:
        with open(path) as f:
            return json.load(f)
    except (OSError, ValueError):
        return {}


def save_state(path, state):
    try:
        with open(path, "w") as f:
            json.dump(state, f)
    except OSError as err:
        print(f"couldn't save state to {path}: {err}")


# --- cursors -----------------------------------------------------------------


def load_xcursor(path):
    """First frame of each size in an Xcursor file: {size: (texture, w, h, xhot, yhot)}."""
    with open(path, "rb") as f:
        data = f.read()
    magic, _, _, ntoc = struct.unpack_from("<4sIII", data, 0)
    if magic != b"Xcur":
        raise ValueError(f"{path}: not an Xcursor file")
    images = {}
    for i in range(ntoc):
        kind, size, pos = struct.unpack_from("<III", data, 16 + 12 * i)
        if kind != 0xFFFD0002 or size in images:  # images only; skip animation frames
            continue
        _, _, _, _, w, h, xhot, yhot, _ = struct.unpack_from("<9I", data, pos)
        pixels = GLib.Bytes.new(data[pos + 36 : pos + 36 + w * h * 4])
        texture = Gdk.MemoryTexture.new(
            w, h, Gdk.MemoryFormat.B8G8R8A8_PREMULTIPLIED, pixels, w * 4
        )
        images[size] = (texture, w, h, xhot, yhot)
    return images


_cursors = {}


def theme_cursor(name):
    """A cursor from CURSOR_DIR, picking the image size that suits the output scale."""
    if name not in _cursors:
        try:
            images = load_xcursor(os.path.join(CURSOR_DIR, name))
        except (OSError, ValueError, struct.error):
            _cursors[name] = Gdk.Cursor.new_from_name(name, None)
            return _cursors[name]

        def get_texture(_cursor, cursor_size, scale, *_):
            want = cursor_size * scale
            size = min(images, key=lambda s: (abs(s - want), -s))
            texture, w, h, xhot, yhot = images[size]
            ratio = cursor_size / size  # GTK wants logical size and hotspot
            return (
                texture,
                round(w * ratio),
                round(h * ratio),
                round(xhot * ratio),
                round(yhot * ratio),
            )

        _cursors[name] = Gdk.Cursor.new_from_callback(get_texture)
    return _cursors[name]


def swap_cursor(widget, *_):
    cursor = widget.get_cursor()
    if cursor and cursor.get_name():  # theme cursors are unnamed, so this settles
        widget.set_cursor(theme_cursor(cursor.get_name()))


def apply_theme_cursors(widget):
    """Keep every named cursor in a widget tree on the theme's version. Some widgets
    (GtkText sets "text" on each motion) re-set theirs, hence notify::cursor."""
    swap_cursor(widget)
    widget.connect("notify::cursor", swap_cursor)
    child = widget.get_first_child()
    while child:
        apply_theme_cursors(child)
        child = child.get_next_sibling()


# --- UI ----------------------------------------------------------------------


class Dots(Gtk.DrawingArea):
    """Password dots drawn over the entry; each one fades in/out like hyprlock's."""

    def __init__(self):
        super().__init__(can_target=False, css_classes=["dots"])
        self.alphas = []  # one per dot, including ones still fading out
        self.count = 0
        self.ticking = False
        self.last_frame = None
        self.set_draw_func(self.draw)

    def set_count(self, count):
        self.count = count
        while len(self.alphas) < count:
            self.alphas.append(0.0)
        if not self.ticking:
            self.ticking = True
            self.last_frame = None
            self.add_tick_callback(self.tick)

    def tick(self, _widget, clock):
        now = clock.get_frame_time() / 1e6
        step = (now - self.last_frame) / DOT_FADE_SECONDS if self.last_frame else 0
        self.last_frame = now
        settled = True
        for i, alpha in enumerate(self.alphas):
            target = 1.0 if i < self.count else 0.0
            if alpha < target:
                self.alphas[i] = min(alpha + step, target)
            elif alpha > target:
                self.alphas[i] = max(alpha - step, target)
            settled = settled and self.alphas[i] == target
        while len(self.alphas) > self.count and self.alphas[-1] == 0.0:
            self.alphas.pop()
        self.queue_draw()
        if settled:
            self.ticking = False
            return GLib.SOURCE_REMOVE
        return GLib.SOURCE_CONTINUE

    def draw(self, _area, cr, width, height):
        color = self.get_color()
        pitch = DOT_SIZE + DOT_GAP
        # Too many to fit: show the newest ones, like hyprlock
        visible = self.alphas[-max(1, int((width - 2 * DOT_GAP) // pitch)) :]
        # Width weighted by alpha, so the row re-centres smoothly as dots fade
        x = (width - sum(visible) * pitch + DOT_GAP) / 2
        for alpha in visible:
            cr.set_source_rgba(color.red, color.green, color.blue, color.alpha * alpha)
            cr.arc(x + DOT_SIZE / 2, height / 2, DOT_SIZE / 2, 0, 2 * math.pi)
            cr.fill()
            x += alpha * pitch


class Greeter(Gtk.Application):
    def __init__(self, args):
        super().__init__(
            application_id="dev.haydenschultz.MochaGreet",
            flags=Gio.ApplicationFlags.NON_UNIQUE,
        )
        self.args = args
        self.data = args.data
        self.state_path = None if args.demo else args.state
        self.state = load_state(args.state)
        self.users = login_users()
        self.sessions = wayland_sessions()
        self.attempts = 0
        self.greetd = DemoGreetd() if args.demo else Greetd(os.environ["GREETD_SOCK"])
        # Drop any session a previous greeter instance left behind
        self.greetd.request({"type": "cancel_session"})

    def do_activate(self):
        settings = Gtk.Settings.get_default()
        settings.set_property(
            "gtk-interface-color-scheme", Gtk.InterfaceColorScheme.DARK
        )
        for key, value in GTK_SETTINGS.items():
            settings.set_property(key, value)
        css = Gtk.CssProvider()
        css.load_from_path(os.path.join(self.data, "style.css"))
        Gtk.StyleContext.add_provider_for_display(
            Gdk.Display.get_default(), css, Gtk.STYLE_PROVIDER_PRIORITY_USER
        )

        win = Gtk.ApplicationWindow(application=self, title="mocha-greet")
        overlay = Gtk.Overlay()
        win.set_child(overlay)

        background = Gtk.Picture.new_for_filename(
            os.path.join(self.data, "wallpaper.jpg")
        )
        background.set_content_fit(Gtk.ContentFit.COVER)
        background.set_can_shrink(True)
        overlay.set_child(background)

        overlay.add_overlay(self.build_centre())
        overlay.add_overlay(self.build_bottom_bar())

        keys = Gtk.EventControllerKey()
        keys.connect("key-pressed", self.on_key)
        win.add_controller(keys)

        win.set_cursor(theme_cursor("default"))
        apply_theme_cursors(win)

        if self.args.window:
            win.set_default_size(1280, 800)
        else:
            win.fullscreen()
        win.present()
        self.entry.grab_focus()

        self.tick()
        GLib.timeout_add_seconds(1, self.tick)

    def build_centre(self):
        box = Gtk.Box(
            orientation=Gtk.Orientation.VERTICAL,
            halign=Gtk.Align.CENTER,
            valign=Gtk.Align.CENTER,
        )
        box.add_css_class("centre")

        self.time_label = Gtk.Label(css_classes=["clock"])
        self.date_label = Gtk.Label(css_classes=["date"])

        self.entry = Gtk.PasswordEntry(
            show_peek_icon=False, placeholder_text="Password..."
        )
        self.entry.set_property("xalign", 0.5)  # hyprlock dots_center
        self.entry.set_size_request(300, -1)
        self.entry.connect("activate", self.on_submit)
        self.entry.connect("changed", self.on_changed)

        # The entry's own bullets are hidden in style.css; Dots draws them instead
        self.dots = Dots()
        field = Gtk.Overlay(halign=Gtk.Align.CENTER)
        field.set_child(self.entry)
        field.add_overlay(self.dots)

        self.message = Gtk.Label(css_classes=["message"], wrap=True, max_width_chars=40)

        for widget in (self.time_label, self.date_label, field, self.message):
            box.append(widget)
        return box

    def build_bottom_bar(self):
        bar = Gtk.CenterBox(valign=Gtk.Align.END)
        bar.add_css_class("bottom")

        # Bottom-left: who's logging in
        user_box = Gtk.Box(spacing=10, valign=Gtk.Align.CENTER)
        user_box.add_css_class("user")
        mini = Gtk.Image.new_from_file(os.path.join(self.data, "avatar.png"))
        mini.set_pixel_size(36)
        user_box.append(mini)
        default_user = self.state.get("last_user")
        if default_user not in self.users:
            default_user = self.users[0] if self.users else ""
        if len(self.users) > 1:
            self.user_picker = Gtk.DropDown.new_from_strings(self.users)
            self.user_picker.set_selected(self.users.index(default_user))
            user_box.append(self.user_picker)
        else:
            self.user_picker = None
            user_box.append(Gtk.Label(label=default_user, css_classes=["username"]))
        self.default_user = default_user
        bar.set_start_widget(user_box)

        # Bottom-centre: power
        power = Gtk.Box(spacing=16, valign=Gtk.Align.CENTER)
        power.add_css_class("power")
        for glyph, tip, cmd in (
            (REBOOT_GLYPH, "Reboot", ["systemctl", "reboot"]),
            (POWEROFF_GLYPH, "Power off", ["systemctl", "poweroff"]),
        ):
            button = Gtk.Button(label=glyph, tooltip_text=tip)
            button.connect("clicked", lambda _b, c=cmd: self.run_power(c))
            power.append(button)
        bar.set_center_widget(power)

        # Bottom-right: session
        names = [s["name"] for s in self.sessions]
        self.session_picker = Gtk.DropDown.new_from_strings(names)
        self.session_picker.add_css_class("session")
        self.session_picker.set_valign(Gtk.Align.CENTER)
        last = self.state.get("last_session", DEFAULT_SESSION)
        if last in names:
            self.session_picker.set_selected(names.index(last))
        bar.set_end_widget(self.session_picker)
        return bar

    def tick(self):
        now = time.localtime()
        self.time_label.set_label(time.strftime(TIME_FORMAT, now))
        self.date_label.set_label(time.strftime(DATE_FORMAT, now))
        return GLib.SOURCE_CONTINUE

    def on_changed(self, entry):
        self.dots.set_count(len(entry.get_text()))
        if entry.get_text():
            entry.remove_css_class("failed")

    def on_key(self, _ctrl, keyval, _code, _state):
        if keyval == Gdk.KEY_Escape:
            self.entry.set_text("")
            self.show_message("")
            return True
        return False

    def selected_user(self):
        if self.user_picker:
            return self.users[self.user_picker.get_selected()]
        return self.default_user

    def show_message(self, text, error=False):
        self.message.set_label(text)
        if error:
            self.message.add_css_class("error")
        else:
            self.message.remove_css_class("error")

    # --- login ---------------------------------------------------------------

    def on_submit(self, _entry):
        if not self.sessions:
            self.show_message("No sessions found", error=True)
            return
        user = self.selected_user()
        session = self.sessions[self.session_picker.get_selected()]
        password = self.entry.get_text()
        self.entry.set_sensitive(False)
        self.entry.add_css_class("checking")
        self.show_message("")
        threading.Thread(
            target=self.login, args=(user, password, session), daemon=True
        ).start()

    def login(self, user, password, session):
        """Runs off the UI thread: PAM can take seconds on a wrong password."""
        try:
            resp = self.greetd.request({"type": "create_session", "username": user})
            answered = False
            while resp["type"] == "auth_message":
                kind, text = resp["auth_message_type"], resp["auth_message"]
                if kind == "secret" and not answered:
                    reply, answered = password, True
                elif kind in ("info", "error"):
                    GLib.idle_add(self.show_message, text.strip(), kind == "error")
                    reply = None
                else:
                    # A second prompt (OTP etc.) needs UI this greeter doesn't have
                    self.greetd.request({"type": "cancel_session"})
                    GLib.idle_add(
                        self.login_failed, f"Unsupported prompt: {text.strip()}"
                    )
                    return
                resp = self.greetd.request(
                    {"type": "post_auth_message_response", "response": reply}
                )

            if resp["type"] == "error":
                self.greetd.request({"type": "cancel_session"})
                GLib.idle_add(self.login_failed, resp["description"])
                return

            resp = self.greetd.request(
                {
                    "type": "start_session",
                    "cmd": session["cmd"],
                    "env": ["XDG_SESSION_TYPE=wayland"],
                }
            )
            if resp["type"] == "error":
                self.greetd.request({"type": "cancel_session"})
                GLib.idle_add(self.login_failed, resp["description"])
                return
        except (OSError, ValueError, KeyError) as err:
            GLib.idle_add(self.login_failed, f"greetd: {err}")
            return

        if self.state_path:
            save_state(
                self.state_path, {"last_user": user, "last_session": session["name"]}
            )
        # greetd launches the session once the greeter exits
        GLib.idle_add(self.quit)

    def login_failed(self, description):
        self.attempts += 1
        self.entry.remove_css_class("checking")
        self.entry.set_text("")
        self.entry.add_css_class("failed")  # after clearing: on_changed would drop it
        self.entry.set_sensitive(True)
        self.entry.grab_focus()
        self.show_message(f"{description} ({self.attempts})", error=True)

    def run_power(self, cmd):
        if self.args.demo:
            print("demo: would run", cmd)
            return
        subprocess.Popen(cmd)


def main():
    parser = argparse.ArgumentParser(
        description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter
    )
    parser.add_argument(
        "--data",
        default=DATA_DIR,
        help="directory with style.css, avatar.png, wallpaper.jpg",
    )
    parser.add_argument("--state", default=STATE_FILE, help="last user/session file")
    parser.add_argument(
        "--demo", action="store_true", help="fake greetd (password: pass)"
    )
    parser.add_argument("--window", action="store_true", help="don't go fullscreen")
    args = parser.parse_args()
    Greeter(args).run(None)


if __name__ == "__main__":
    main()
