#!/usr/bin/env python3
"""Bridge between Wayfire's IPC socket and the Wayfire.qml singleton.

Wayfire's IPC is length-prefixed binary JSON, which Quickshell's Process/
SplitParser can't speak directly. This keeps two connections open (one
watching events, one for queries/commands) and translates to newline JSON:

  stdout: one {"outputs": [...], "views": [...], "focusedOutput": name}
          snapshot per state change
  stdin:  {"focus": <view id>}                -- focus, un-minimizing and
                                                switching workspace first
          {"method": "...", "data": {...}}    -- any raw IPC call

View geometry from Wayfire is relative to its output's *current*
workspace, so a view's own workspace is derived from where its center
falls (e.g. x = -1920 on a 1920-wide output is one workspace left).
"""
import glob
import json
import os
import select
import socket
import struct
import sys
import time

THROTTLE = 0.05  # max ~20 snapshots/s, e.g. while dragging a window


def socket_path():
    path = os.environ.get("WAYFIRE_SOCKET")
    if path:
        return path
    runtime = os.environ.get("XDG_RUNTIME_DIR", "/run/user/%d" % os.getuid())
    display = os.environ.get("WAYLAND_DISPLAY", "wayland-1")
    found = glob.glob(os.path.join(runtime, "wayfire-%s-*.socket" % display))
    if not found:
        sys.exit("wayfire-bridge: no IPC socket (is the ipc plugin enabled?)")
    return found[0]


def connect():
    s = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
    s.connect(socket_path())
    return s


def send(s, method, data=None):
    body = json.dumps({"method": method, "data": data or {}}).encode()
    s.sendall(struct.pack("<I", len(body)) + body)


def recv_exact(s, n):
    buf = b""
    while len(buf) < n:
        chunk = s.recv(n - len(buf))
        if not chunk:
            sys.exit("wayfire-bridge: socket closed")
        buf += chunk
    return buf


def recv(s):
    (n,) = struct.unpack("<I", recv_exact(s, 4))
    return json.loads(recv_exact(s, n))


def call(s, method, data=None):
    send(s, method, data)
    return recv(s)


def snapshot(cmd):
    outputs = {}
    for o in call(cmd, "window-rules/list-outputs"):
        g, ws = o["geometry"], o["workspace"]
        outputs[o["id"]] = {
            "id": o["id"], "name": o["name"],
            "x": g["x"], "y": g["y"], "width": g["width"], "height": g["height"],
            "wsX": ws["x"], "wsY": ws["y"],
            "gridWidth": ws["grid_width"], "gridHeight": ws["grid_height"],
        }

    views = []
    for v in call(cmd, "window-rules/list-views"):
        if v.get("role") != "toplevel" or not v.get("mapped"):
            continue
        out = outputs.get(v.get("output-id"))
        if not out:
            continue
        g = v["geometry"]
        if v.get("sticky"):
            wx, wy = out["wsX"], out["wsY"]
        else:
            cx, cy = g["x"] + g["width"] / 2, g["y"] + g["height"] / 2
            wx = out["wsX"] + int(cx // out["width"])
            wy = out["wsY"] + int(cy // out["height"])
            wx = min(max(wx, 0), out["gridWidth"] - 1)
            wy = min(max(wy, 0), out["gridHeight"] - 1)
        views.append({
            "id": v["id"], "appId": v.get("app-id") or "", "title": v.get("title") or "",
            "output": out["name"], "outputId": out["id"],
            "x": g["x"], "y": g["y"], "width": g["width"], "height": g["height"],
            "wsX": wx, "wsY": wy,
            "activated": bool(v.get("activated")), "minimized": bool(v.get("minimized")),
            "fullscreen": bool(v.get("fullscreen")),
            "sticky": bool(v.get("sticky")), "onTop": bool(v.get("always-on-top")),
            "focusTs": v.get("last-focus-timestamp") or 0,
        })
    views.sort(key=lambda v: v["id"])
    focused = call(cmd, "window-rules/get-focused-output").get("info") or {}
    return {"outputs": sorted(outputs.values(), key=lambda o: o["x"]), "views": views,
            "focusedOutput": focused.get("name", "")}


def focus(cmd, view_id):
    info = call(cmd, "window-rules/view-info", {"id": view_id}).get("info")
    if not info:
        return
    if info.get("minimized"):
        call(cmd, "wm-actions/set-minimized", {"view_id": view_id, "state": False})
    snap = snapshot(cmd)
    view = next((v for v in snap["views"] if v["id"] == view_id), None)
    out = next((o for o in snap["outputs"] if view and o["id"] == view["outputId"]), None)
    if view and out and (view["wsX"], view["wsY"]) != (out["wsX"], out["wsY"]):
        call(cmd, "vswitch/set-workspace",
             {"x": view["wsX"], "y": view["wsY"], "output-id": out["id"]})
    call(cmd, "window-rules/focus-view", {"id": view_id})


def main():
    events = connect()
    if call(events, "window-rules/events/watch").get("result") != "ok":
        sys.exit("wayfire-bridge: events/watch failed (is ipc-rules enabled?)")
    cmd = connect()

    last_json, last_emit, dirty = None, 0.0, True
    stdin_buf = b""
    while True:
        timeout = None
        if dirty:
            timeout = max(0.0, THROTTLE - (time.monotonic() - last_emit))
        ready, _, _ = select.select([events, sys.stdin], [], [], timeout)

        if events in ready:
            recv(events)
            dirty = True
        if sys.stdin in ready:
            chunk = os.read(sys.stdin.fileno(), 65536)
            if not chunk:
                return  # Quickshell went away
            stdin_buf += chunk
            while b"\n" in stdin_buf:
                line, stdin_buf = stdin_buf.split(b"\n", 1)
                try:
                    req = json.loads(line)
                    if "focus" in req:
                        focus(cmd, int(req["focus"]))
                    else:
                        reply = call(cmd, req["method"], req.get("data"))
                        if reply.get("result") not in (None, "ok"):
                            print("wayfire-bridge: %s -> %s" % (req["method"], reply),
                                  file=sys.stderr, flush=True)
                except (ValueError, KeyError) as e:
                    print("wayfire-bridge: bad request %r: %s" % (line, e),
                          file=sys.stderr, flush=True)
                dirty = True

        if dirty and time.monotonic() - last_emit >= THROTTLE:
            state = json.dumps(snapshot(cmd), separators=(",", ":"))
            last_emit, dirty = time.monotonic(), False
            if state != last_json:
                last_json = state
                print(state, flush=True)


if __name__ == "__main__":
    try:
        main()
    except (BrokenPipeError, KeyboardInterrupt):
        pass
