#!/usr/bin/env bash
# Fuzzy-search every tmux key binding (prefix ?, in a popup) -- the tmux
# counterpart of <leader>fk in nvim. Shows the binding's note when it has
# one, otherwise its command. Mouse bindings are left out. Enter runs the
# selected binding (by replaying its key press once the popup has closed);
# Esc just closes.

blue=$'\e[38;2;137;180;250m' green=$'\e[38;2;166;227;161m' dim=$'\e[38;2;127;132;156m' reset=$'\e[0m'

client=$(tmux display -p '#{client_name}')
pane=$(tmux display -p '#{pane_id}')

# Each row is "table<TAB>key<TAB>shown line"; only the shown line is visible.
sel=$(
    for table in prefix root copy-mode-vi; do
        tmux list-keys -N -a -T "$table" -P '' | grep -vE '^ *[^ ]*(Mouse|Wheel|Click)' |
            while read -r key desc; do
                # vim-tmux-navigator's root bindings are long if-shell commands.
                if [[ $desc == *vim*select-pane\ -[LDUR]* ]]; then
                    case ${desc: -2:1} in L) dir=left ;; D) dir=below ;; U) dir=above ;; R) dir=right ;; esac
                    desc="Move to the pane or vim split $dir (vim-tmux-navigator)"
                fi
                case $table in
                    prefix) shown="C-b $key" ;;
                    *) shown=$key ;;
                esac
                printf '%s\t%s\t%s%-13s%s %s%-14s%s %s\n' "$table" "$key" \
                    "$blue" "$table" "$reset" "$green" "$shown" "$reset" "$desc"
            done
    done | fzf --ansi --no-multi --tiebreak=begin --delimiter=$'\t' --with-nth=3 --prompt='Keys> ' \
        --header="${dim}table         key            action   ·   enter runs it${reset}" \
        --layout=reverse --border=none \
        --color='bg:-1,bg+:#313244,fg:#cdd6f4,fg+:#cdd6f4,hl:#f38ba8,hl+:#f38ba8' \
        --color='prompt:#cba6f7,pointer:#f5c2e7,marker:#f5c2e7,info:#7f849c,header:#7f849c,spinner:#f5e0dc'
) || exit 0

table=${sel%%$'\t'*}
key=${sel#*$'\t'}
key=${key%%$'\t'*}
[[ $key == ';' ]] && key='\;' # a bare ; would end the tmux command

case $table in
    prefix) keys=(C-b "$key") ;;
    *) keys=("$key") ;;
esac
replay=$(printf '%q ' tmux send-keys -K -c "$client" "${keys[@]}")
[[ $table == copy-mode-vi ]] && replay="$(printf '%q ' tmux copy-mode -t "$pane"); $replay"

# Run it from the server after a short delay, once this popup is gone, so the
# key lands on the pane (and e.g. prefix ? can reopen this picker).
tmux run-shell -b -d 0.1 "$replay"
exit 0
