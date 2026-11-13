#!/usr/bin/env bash
# Catppuccin Mocha status line for Claude Code, styled after the
# quickshell-flat panel: flat surface0 blocks with a gap between them,
# an accent edge, muted glyphs and the live wf-profile accent.
input=$(cat)

j() { jq -r "$1 // empty" <<<"$input"; }
model=$(j '.model.display_name')
dir=$(j '.workspace.current_dir')
[[ -z $dir ]] && dir=$(j '.cwd')
# 5-hour plan usage; falls back to context-window % when rate limits are
# absent (API-key sessions, or before the first response).
ctx=$(j '.rate_limits.five_hour.used_percentage')
[[ -z $ctx ]] && ctx=$(j '.context_window.used_percentage')

branch=""
if [[ -n $dir ]] && git -C "$dir" rev-parse --is-inside-work-tree &>/dev/null; then
  branch=$(git -C "$dir" branch --show-current 2>/dev/null)
  [[ -n $(git -C "$dir" status --porcelain 2>/dev/null | head -1) ]] && branch+="*"
fi
dir=${dir/#$HOME/\~}
# Fish-style: shorten every parent to its first letter (keeping a leading
# dot), e.g. ~/.config/quickshell-flat/modules -> ~/.c/q/modules.
if [[ $dir == */* && $dir != / ]]; then
  IFS=/ read -ra parts <<<"$dir"
  short=""
  for ((i = 0; i < ${#parts[@]} - 1; i++)); do
    p=${parts[i]}
    [[ $p == .* ]] && p=${p:0:2} || p=${p:0:1}
    short+="$p/"
  done
  dir=$short${parts[-1]}
fi

# Mocha palette (r;g;b)
declare -A P=(
  [rosewater]="245;224;220" [flamingo]="242;205;205" [pink]="245;194;231"
  [mauve]="203;166;247" [red]="243;139;168" [maroon]="235;160;172"
  [peach]="250;179;135" [yellow]="249;226;175" [green]="166;227;161"
  [teal]="148;226;213" [sky]="137;220;235" [sapphire]="116;199;236"
  [blue]="137;180;250" [lavender]="180;190;254"
)
surface0="49;50;68"
subtext0="166;173;200"
subtext1="186;194;222"
text="205;214;244"

# Same accent file Theme.qml watches (`wf-profile accent <name>`).
accent_name=$(tr -d '[:space:]' <"$HOME/.config/wayfire/profiles/accent" 2>/dev/null)
accent=${P[$accent_name]:-${P[pink]}}

EDGE=$'▎'   # ▎ accent edge, stands in for the panel's underline
out=""
block() { # glyph glyph-color value [value-color]
  [[ -n $out ]] && out+=" "
  out+="\e[48;2;${surface0}m\e[38;2;${accent}m$EDGE"
  out+="\e[38;2;$2m$1 \e[38;2;${4:-$subtext1}m$3 \e[0m"
}

[[ -n $model ]]  && block $'\U000f06a9' "$accent" "$model" "$text"
[[ -n $dir ]]    && block $'' "$subtext0" "$dir"
[[ -n $branch ]] && block $'' "$subtext0" "$branch"
if [[ -n $ctx ]]; then
  pct=$(printf '%.0f' "$ctx")
  c=$subtext0
  (( pct >= 70 )) && c=${P[peach]}
  (( pct >= 85 )) && c=${P[red]}
  block $'\U000f035b' "$c" "$pct%"
fi

printf '%b' "$out"
