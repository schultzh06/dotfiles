#!/usr/bin/env python3
"""fastfetch with an animated Arch logo (Rosé Pine Moon).

The logo is fastfetch's built-in Arch ASCII art, coloured per character.
`--write-logo` renders the resting frame
to arch.raw, which config.jsonc uses as a `file-raw` logo, so plain
`fastfetch` shows the same logo. Running this script prints fastfetch's
output and then redraws the logo in place: it builds itself top-down, a
gradient flows through it and a shimmer sweeps across, carrying on through
the key glyphs, ending back on the resting frame.

  fastfetch --pipe false | archfetch.py [--once]   (the `archfetch` alias)
      animate until q, Ctrl-C or Ctrl-D, or for one cycle with --once
      (any key skips it)
  archfetch.py --write-logo
      regenerate arch.raw after changing the shape/colours

fastfetch is piped in rather than run from here so its parent process is
the shell: it reports its parent as the Shell, and would say archfetch.py.
"""
import os
import re
import select
import shutil
import signal
import subprocess
import sys
import termios
import time
import tty

HERE = os.path.dirname(os.path.realpath(__file__))
RAW_LOGO = os.path.join(HERE, "arch.raw")

COLS, ROWS = 37, 19  # cells; must match logo width/height in config.jsonc
PAD_TOP = 1          # logo padding.top in config.jsonc
FPS = 30
DURATION = 3.6       # seconds; one full gradient cycle
BUILD = 0.8          # seconds of the build-in at the start

# Gradient stops, ping-ponged so the cycle has no seam.
# rose -> iris -> foam -> pine and back (Rosé Pine Moon)
PALETTE = ["#ea9a97", "#c4a7e7", "#9ccfd8", "#3e8fb0", "#9ccfd8", "#c4a7e7"]
SHINE = (224, 222, 244)  # text


def hex_rgb(h):
    return tuple(int(h[i:i + 2], 16) for i in (1, 3, 5))


STOPS = [hex_rgb(c) for c in PALETTE]


# fastfetch's built-in `arch` logo (`fastfetch -c none -s none -l arch`).
LOGO = r"""
                  -`
                 .o+`
                `ooo/
               `+oooo:
              `+oooooo:
              -+oooooo+:
            `/:-:++oooo+:
           `/++++/+++++++:
          `/++++++++++++++:
         `/+++ooooooooooooo/`
        ./ooosssso++osssssso+`
       .oossssso-````/ossssss+`
      -osssssso.      :ssssssso.
     :osssssss/        osssso+++.
    /ossssssss/        +ssssooo/-
  `/ossssso+/:-        -:/+osssso+-
 `+sso+:-`                 `.-/+oso:
`++:.                           `-/+/
.`                                 `/
"""


def rasterize():
    """The logo's rows, padded to COLS; any non-space character is drawn."""
    return [row.ljust(COLS) for row in LOGO.strip("\n").split("\n")]


def gradient(p):
    p %= 1.0
    f = p * len(STOPS)
    i = int(f)
    a, b, t = STOPS[i], STOPS[(i + 1) % len(STOPS)], f - i
    return tuple(round(a[k] + (b[k] - a[k]) * t) for k in range(3))


def mix(a, b, t):
    return tuple(round(a[k] + (b[k] - a[k]) * t) for k in range(3))


def hash01(x, y):
    n = (x * 374761393 + y * 668265263) & 0xFFFFFFFF
    n = ((n ^ (n >> 13)) * 1274126177) & 0xFFFFFFFF
    return (n & 0xFFFF) / 0xFFFF


def pixel(mask, x, y, t):
    """Colour of character (x, y) at time t (seconds), or None if empty."""
    if mask[y][x] == " ":
        return None
    if t < BUILD and (y / ROWS) * 0.65 + hash01(x, y) * 0.35 > t / BUILD:
        return None
    return colour(x, y, t)


def colour(x, y, t):
    """Gradient + shimmer at cell (x, y) relative to the logo's top-left;
    also used for the key glyphs to its right."""
    w, h = COLS, ROWS
    phase = (t / DURATION) % 1.0
    c = gradient(0.55 * y / h + 0.2 * x / w - phase)
    # Shimmer: a diagonal band sweeping left to right, off-logo at both ends.
    band = -0.4 + 1.8 * phase - (x / w + 0.45 * y / h - 0.2)
    if abs(band) < 0.12:
        c = mix(c, SHINE, 0.75 * (1 - abs(band) / 0.12) ** 2)
    return c


def render(mask, t):
    """The logo as ROWS lines of truecolour characters."""
    lines = []
    for y in range(ROWS):
        out, last = [], None
        for x in range(COLS):
            c = pixel(mask, x, y, t)
            code = "38;2;%d;%d;%d" % c if c else "0"
            if code != last:
                out.append("\x1b[%sm" % code)
                last = code
            out.append(mask[y][x] if c else " ")
        out.append("\x1b[0m")
        lines.append("".join(out))
    return lines


CSI = re.compile(r"\x1b\[[0-9;?]*[A-Za-z]")


def find_glyphs(out):
    """The key glyphs (Nerd Font icons: private-use code points) in
    fastfetch's output, as (line, column, char). Everything left of them is
    the logo and spaces, so the index in the stripped line is the column."""
    glyphs = []
    for i, line in enumerate(out.split("\n")):
        text = CSI.sub("", line)
        for col in range(COLS, len(text)):
            ch = text[col]
            if ch != " ":
                if 0xE000 <= ord(ch) <= 0xF8FF or ord(ch) >= 0xF0000:
                    glyphs.append((i, col, ch))
                break
    return glyphs


def render_glyphs(glyphs, n_lines, t):
    """Repaint each glyph in place, from the saved cursor below the output."""
    out = []
    for i, col, ch in glyphs:
        c = colour(col, i - PAD_TOP, t)
        out.append("\x1b8\x1b[%dA\r\x1b[%dC\x1b[38;2;%d;%d;%dm%s\x1b[0m" % ((n_lines - i, col) + c + (ch,)))
    return "".join(out)


def write_logo(mask):
    with open(RAW_LOGO, "w") as f:
        f.write("\n".join(render(mask, DURATION)) + "\n")


def key_pressed(fd):
    return select.select([fd], [], [], 0)[0] and os.read(fd, 64)


def animate(mask, glyphs, n_lines, loop):
    up = n_lines - PAD_TOP
    # stdin is fastfetch's output, so read keys from the terminal itself.
    try:
        fd = os.open("/dev/tty", os.O_RDONLY)
        saved = termios.tcgetattr(fd)
    except OSError:
        fd, saved = None, None
    w = sys.stdout.write
    try:
        if saved:
            tty.setcbreak(fd)
        w("\x1b[?25l")
        start = time.monotonic()
        while True:
            t = time.monotonic() - start
            if not loop and t >= DURATION:
                break
            frame = render(mask, t)
            # Save cursor, go to the logo's top-left, draw, restore.
            w("\x1b7\x1b[%dA\r" % up + "\x1b[1B\r".join(frame)
              + render_glyphs(glyphs, n_lines, t) + "\x1b8")
            sys.stdout.flush()
            keys = saved and key_pressed(fd)
            # Looping only stops on q or Ctrl-D (or Ctrl-C, via SIGINT).
            if keys and (not loop or any(k in keys for k in (b"q", b"Q", b"\x04"))):
                break
            time.sleep(1 / FPS)
    finally:
        w("\x1b7\x1b[%dA\r" % up + "\x1b[1B\r".join(render(mask, DURATION))
          + render_glyphs(glyphs, n_lines, DURATION) + "\x1b8\x1b[?25h")
        sys.stdout.flush()
        if saved:
            termios.tcsetattr(fd, termios.TCSADRAIN, saved)
        if fd is not None:
            os.close(fd)


def main():
    mask = rasterize()
    if "--write-logo" in sys.argv:
        write_logo(mask)
        return
    if not os.path.exists(RAW_LOGO):
        write_logo(mask)

    if sys.stdin.isatty():
        out = subprocess.run(["fastfetch", "--pipe", "false"], stdout=subprocess.PIPE, text=True).stdout
    else:
        out = sys.stdin.read()
    sys.stdout.write(out)
    sys.stdout.flush()
    n_lines = out.count("\n")
    # The logo must still be on screen to redraw it.
    if not sys.stdout.isatty() or n_lines >= shutil.get_terminal_size().lines:
        return
    # Ctrl-C is how a loop is meant to end, so it's a clean exit.
    signal.signal(signal.SIGINT, lambda *_: sys.exit(0))
    animate(mask, find_glyphs(out), n_lines, "--once" not in sys.argv)


if __name__ == "__main__":
    main()
