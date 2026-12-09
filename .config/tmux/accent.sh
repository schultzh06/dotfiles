#!/usr/bin/env bash
# Sets tmux's accent from the flat profile's accent file (the one
# `wf-profile accent <name>` writes and quickshell-flat's Theme.qml watches).
# @accent is the color itself; @accent_tile / @accent_hover are the Arch
# tile's idle/hover fills (accent at 18% / 32% over mantle, like ArchMenu.qml).

declare -A mocha=(
    [rosewater]=f5e0dc [flamingo]=f2cdcd [pink]=f5c2e7 [mauve]=cba6f7
    [red]=f38ba8 [maroon]=eba0ac [peach]=fab387 [yellow]=f9e2af
    [green]=a6e3a1 [teal]=94e2d5 [sky]=89dceb [sapphire]=74c7ec
    [blue]=89b4fa [lavender]=b4befe
)

if [[ $XDG_CURRENT_DESKTOP == KDE ]]; then
    # KDE Plasma: Rosé Pine Moon, iris accent over its mantle (see rosepine.conf)
    hex=c4a7e7 mantle=1f1d30
else
    name=$(tr -d '[:space:]' < "$HOME/.config/wayfire/profiles/accent" 2>/dev/null)
    hex=${mocha[$name]:-${mocha[pink]}} mantle=181825
fi

# Blend the accent over mantle at pct/100.
tint() {
    local pct=$1 out="" i a b
    for i in 0 2 4; do
        a=$((16#${hex:i:2})) b=$((16#${mantle:i:2}))
        out+=$(printf '%02x' $(( b + (a - b) * pct / 100 )))
    done
    echo "#$out"
}

tmux set -g @accent "#$hex" \; \
     set -g @accent_tile "$(tint 18)" \; \
     set -g @accent_hover "$(tint 32)" \; \
     set -g pane-active-border-style "fg=#$hex" \; \
     set -g clock-mode-colour "#$hex" \; \
     set -g @thumbs-hint-bg-color "#$hex"
tmux refresh-client -S 2>/dev/null
exit 0
