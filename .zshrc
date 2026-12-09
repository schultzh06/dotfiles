# If not running interactively, don't do anything
[[ $- != *i* ]] && return

# ---- vi mode ----
bindkey -v
export KEYTIMEOUT=25   # ms*10 to wait for multi-char sequences; lower = snappier Esc
export EDITOR=nvim VISUAL=nvim   # sudoedit / sudo -e, git, crontab -e, etc.

# reduce mode-switch lag/flicker in the prompt (optional but common with vi-mode)
# (Starship handles its own vi indicator if you enable it)

# Home / End / Ctrl-Left / Ctrl-Right. Bind every common encoding: kitty sends
# ^[[H / ^[[F (^[OH / ^[OF in keypad mode), tmux (tmux-256color) sends ^[[1~ /
# ^[[4~. In vi mode an unbound sequence is worse than a no-op: its ESC drops to
# vicmd and the rest runs as vi commands (e.g. `~` flips case).
for _km in viins vicmd; do
  for _seq in '^[[H' '^[OH' '^[[1~' '^[[7~'; do bindkey -M $_km $_seq beginning-of-line; done
  for _seq in '^[[F' '^[OF' '^[[4~' '^[[8~'; do bindkey -M $_km $_seq end-of-line; done
  for _seq in '^[[1;5C' '^[[5C' '^[O5C' '^[Oc'; do bindkey -M $_km $_seq forward-word; done
  for _seq in '^[[1;5D' '^[[5D' '^[O5D' '^[Od'; do bindkey -M $_km $_seq backward-word; done
  bindkey -M $_km '^[[3~' delete-char
done
unset _km _seq

# Standard editing keys in insert mode (these aren't vi defaults)
bindkey -M viins '^A' beginning-of-line
bindkey -M viins '^E' end-of-line
bindkey -M viins '^U' backward-kill-line      # kill to start of line (bash-style)
bindkey -M viins '^K' kill-line               # kill to end of line
bindkey -M viins '^W' backward-kill-word
bindkey -M viins '^Y' yank
bindkey -M viins '^R' history-incremental-search-backward

# Backspace/Delete
bindkey -M viins '^?' backward-delete-char
bindkey -M viins '^[[3~' delete-char

# ---- history ----
HISTFILE=~/.histfile
HISTSIZE=10000
SAVEHIST=10000
setopt HIST_IGNORE_DUPS HIST_IGNORE_SPACE SHARE_HISTORY APPEND_HISTORY

# ---- completion ----
autoload -Uz compinit && compinit
zstyle ':completion:*' menu select
zstyle ':completion:*' matcher-list 'm:{a-z}={A-Za-z}'

# ---- aliases ----
alias grep='grep --color=auto'
alias ls='eza --group-directories-first --icons=auto'
alias ll='eza -lah --group-directories-first --icons=auto --git'
alias lt='eza --tree --level=2 --icons=auto'
alias cat='bat --paging=never'
alias dotfiles='git --git-dir=$HOME/.dotfiles/ --work-tree=$HOME'
alias archfetch='fastfetch --pipe false | python3 -I ~/.config/fastfetch/archfetch.py'
alias windows='sudo /usr/local/bin/reboot-windows'  # BootNext straight into Windows (see /etc/sudoers.d/reboot-windows)

# ---- custom ----

# bt browser function with bluetoothctl
bt() {
  local mac
  case "$1" in
    scan)
      echo "scanning 10s..."
      bluetoothctl --timeout 10 scan on >/dev/null 2>&1
      mac=$(bluetoothctl devices | fzf --with-nth 3.. --prompt="pair> " | cut -d' ' -f2)
      [ -n "$mac" ] && bluetoothctl pair "$mac" && bluetoothctl trust "$mac" \
        && bluetoothctl connect "$mac"
      ;;
    off|d|disconnect)
      mac=$(bluetoothctl devices Connected | fzf --with-nth 3.. --prompt="disconnect> " | cut -d' ' -f2)
      [ -n "$mac" ] && bluetoothctl disconnect "$mac"
      ;;
    rm|forget)
      mac=$(bluetoothctl devices | fzf --with-nth 3.. --prompt="remove> " | cut -d' ' -f2)
      [ -n "$mac" ] && bluetoothctl remove "$mac"
      ;;
    *)
      mac=$(bluetoothctl devices | fzf --with-nth 3.. --prompt="connect> " | cut -d' ' -f2)
      [ -n "$mac" ] && bluetoothctl connect "$mac"
      ;;
  esac
}

# kill switch rules for the exit node: add|del
_tsx_fw() {
  local rule cmd
  local -a r
  local -a rules=(
    "iptables  OUTPUT ! -o tailscale0 -m mark ! --mark 0x80000/0xff0000 -m addrtype ! --dst-type LOCAL -j REJECT"
    "ip6tables OUTPUT ! -o tailscale0 -m mark ! --mark 0x80000/0xff0000 -m addrtype ! --dst-type LOCAL -j REJECT"
    "iptables  OUTPUT -p udp --dport 67 -j ACCEPT"   # DHCP renewals
    "ip6tables OUTPUT -d fe80::/10 -j ACCEPT"        # IPv6 link-local (neighbor discovery)
    "ip6tables OUTPUT -d ff02::/16 -j ACCEPT"        # IPv6 link-scope multicast (RS/RA, DHCPv6)
  )
  for rule in $rules; do
    r=( ${=rule} )               # split the string into words
    cmd=$r[1]; r=( $r[2,-1] )
    if [[ $1 == add ]]; then
      sudo $cmd -C $r 2>/dev/null || sudo $cmd -I $r
    else
      while sudo $cmd -D $r 2>/dev/null; do :; done
    fi
  done
}

tsx() {
  ip link show proton &>/dev/null && { echo "proton is up; run: sudo wg-quick down proton"; return 1; }
  local node=ts-exit
  if tailscale status --json | jq -e '.ExitNodeStatus' >/dev/null 2>&1; then
    tailscale set --exit-node= && _tsx_fw del && echo "exit node: off"
  else
    _tsx_fw add
    if tailscale set --exit-node="$node"; then
      echo "exit node: $node (kill switch on)"
    else
      _tsx_fw del; echo "failed to set exit node; kill switch removed"; return 1
    fi
  fi
  printf 'public IP: '; curl -s --max-time 5 https://ifconfig.me; echo
}

# ---- node ----
export NVM_DIR="$HOME/.nvm"
[ -s "$NVM_DIR/nvm.sh" ] && source "$NVM_DIR/nvm.sh"

export PNPM_HOME="$HOME/.local/share/pnpm"
case ":$PATH:" in
  *":$PNPM_HOME/bin:"*) ;;
  *) export PATH="$PNPM_HOME/bin:$PATH" ;;
esac

# ---- tools ----
eval "$(zoxide init zsh --cmd cd)"

[ -f /usr/share/fzf/key-bindings.zsh ] && source /usr/share/fzf/key-bindings.zsh
[ -f /usr/share/fzf/completion.zsh ] && source /usr/share/fzf/completion.zsh

source /usr/share/zsh/plugins/zsh-autosuggestions/zsh-autosuggestions.zsh

# ---- prompt ----
[[ $TERM == linux ]] && export STARSHIP_CONFIG=~/.config/starship-tty.toml
eval "$(starship init zsh)"

# prompt style: flat (default) = quickshell-flat-style pills
# (starship-flat.toml, generated by wf-profile so it follows the accent), at
# any width; STARSHIP_STYLE=classic = the powerline configs, compact when the
# terminal is narrow
: ${STARSHIP_STYLE:=flat}
STARSHIP_WIDE_MIN_COLS=100
_starship_pick_config() {
  if [[ $TERM == linux ]]; then
    export STARSHIP_CONFIG="$HOME/.config/starship-tty.toml"
  elif [[ $STARSHIP_STYLE == flat && $XDG_CURRENT_DESKTOP == KDE && -r $HOME/.config/starship-rosepine.toml ]]; then
    export STARSHIP_CONFIG="$HOME/.config/starship-rosepine.toml"   # Rosé Pine under Plasma
  elif [[ $STARSHIP_STYLE == flat && -r $HOME/.config/starship-flat.toml ]]; then
    export STARSHIP_CONFIG="$HOME/.config/starship-flat.toml"
  elif (( COLUMNS < STARSHIP_WIDE_MIN_COLS )); then
    export STARSHIP_CONFIG="$HOME/.config/starship-compact.toml"
  else
    export STARSHIP_CONFIG="$HOME/.config/starship.toml"
  fi
}
autoload -Uz add-zsh-hook
add-zsh-hook precmd _starship_pick_config
TRAPWINCH() {
  _starship_pick_config
  zle && zle reset-prompt
}

# pnpm
export PNPM_HOME='/home/schultzh/.local/share/pnpm'
case ":$PATH:" in
  *":$PNPM_HOME/bin:"*) ;;
  *) export PATH="$PNPM_HOME/bin:$PATH" ;;
esac
# pnpm end

# go

export GOPATH="$HOME/go"
case ":$PATH:" in
    *":$GOPATH/bin:"*) ;;
    *) export PATH="$PATH:$GOPATH/bin" ;;
esac

# go end

# Tux + cow fortune on every new kitty window/tab (not inside tmux or nested shells),
# and again after `clear`
export COWPATH=$HOME/.local/share/cowsay/cows
greet() {
  # The bubble's text is colored after cowsay draws it (escape codes in the
  # input would throw off its width): palette color 6 = rose in Rosé Pine Moon.
  fortune art ascii-art computers definitions disclaimer drugs fortunes linux miscellaneous news humorists paradoxum songs-poems |
    cowsay -f tuxcow |
    awk 'NR == 1 || done { print; next }
         /^ -+$/         { done = 1; print; next }
         { n = length($0); printf "%s\033[35m%s\033[39m%s\n", substr($0, 1, 2), substr($0, 3, n - 4), substr($0, n - 1) }'
}
clear() { command clear "$@" && greet }
if [[ -o interactive && -n $KITTY_WINDOW_ID && -z $TMUX && $SHLVL -le 1 ]]; then
  greet
fi

# syntax highlighting must be LAST
source /usr/share/zsh/plugins/zsh-syntax-highlighting/zsh-syntax-highlighting.zsh
export PATH="$HOME/.local/bin:$PATH"
export PATH="$HOME/.local/bin:$PATH"

export PATH="$HOME/.luarocks/bin:$PATH"

setopt interactivecomments
