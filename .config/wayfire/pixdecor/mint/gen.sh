#!/bin/sh
# Mint-Y style titlebar buttons in Catppuccin Mocha, for pixdecor
# (button_layout = :minimize,maximize,close). Plain glyphs at rest; on hover
# a round surface1 highlight, red for close. Writes <name>.svg + 18px .png.
set -eu
cd "$(dirname "$0")"

GLYPH='#a6adc8'      # subtext0
HOVER_BG='#45475a'   # surface1
HOVER_FG='#cdd6f4'   # text
CLOSE_BG='#f38ba8'   # red
CLOSE_FG='#11111b'   # crust

# $1 = name, $2 = glyph paths, $3 = glyph color, $4 = circle fill (or none)
button() {
    circle=""
    [ "$4" != none ] && circle="<circle cx=\"12\" cy=\"12\" r=\"9\" fill=\"$4\"/>"
    cat > "$1.svg" <<EOF
<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24">$circle<g fill="none" stroke="$3" stroke-width="1.6" stroke-linecap="round" stroke-linejoin="round">$2</g></svg>
EOF
    rsvg-convert -w 18 -h 18 "$1.svg" -o "$1.png"
}

MIN='<path d="M8 12.5 H16"/>'
MAX='<rect x="8" y="8" width="8" height="8" rx="1"/>'
RESTORE='<rect x="7.5" y="10" width="6.5" height="6.5" rx="1"/><path d="M10 10 V8.5 a1 1 0 0 1 1 -1 H15.5 a1 1 0 0 1 1 1 V13 a1 1 0 0 1 -1 1 H14"/>'
CLOSE='<path d="M8.5 8.5 L15.5 15.5 M15.5 8.5 L8.5 15.5"/>'

button minimize       "$MIN"     "$GLYPH"    none
button minimize-hover "$MIN"     "$HOVER_FG" "$HOVER_BG"
button maximize       "$MAX"     "$GLYPH"    none
button maximize-hover "$MAX"     "$HOVER_FG" "$HOVER_BG"
button restore        "$RESTORE" "$GLYPH"    none
button restore-hover  "$RESTORE" "$HOVER_FG" "$HOVER_BG"
button close          "$CLOSE"   "$GLYPH"    none
button close-hover    "$CLOSE"   "$CLOSE_FG" "$CLOSE_BG"
