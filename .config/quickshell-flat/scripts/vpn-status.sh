#!/usr/bin/env bash
# Polled by VpnState.qml. Emits one line:
#   <exitNodeHost|-> <exitNodeOnline 0|1> <killswitch on|off|unknown> <protonUp 0|1>
#
# "killswitch" means *any* outbound REJECT rule: the one tsx()/_tsx_fw in
# ~/.zshrc adds for the Tailscale exit node, or the one the Proton
# wg-quick config adds in its PostUp -- the probe can't tell them apart,
# so VpnState attributes it based on which tunnel is up. Reading iptables needs root, so instead this probes it
# unprivileged: a UDP send bound (SO_BINDTODEVICE) to the physical
# default-route interface. With the REJECT rule present the kernel fails
# the send synchronously with EPERM; without it the send succeeds. The
# target is TEST-NET-1 (192.0.2.1, never routed), so nothing meaningful
# leaves the machine even when the kill switch is off.
set -uo pipefail

exit_host="-"
exit_online=0
if json=$(tailscale status --json 2>/dev/null); then
    read -r exit_host exit_online < <(jq -r '
        if .ExitNodeStatus then
            .ExitNodeStatus.ID as $id
            | ([.Peer[] | select(.ID == $id) | .HostName][0] // "exit")
              + " " + (if .ExitNodeStatus.Online then "1" else "0" end)
        else "- 0" end' <<<"$json")
fi

iface=$(ip -4 route show table main default 2>/dev/null | awk '{for (i=1;i<NF;i++) if ($i=="dev") {print $(i+1); exit}}')
ks=unknown
if [ -n "$iface" ]; then
    ks=$(python3 - "$iface" <<'EOF'
import socket, sys
s = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
try:
    s.setsockopt(socket.SOL_SOCKET, socket.SO_BINDTODEVICE, sys.argv[1].encode())
    s.sendto(b"", ("192.0.2.1", 9))
    print("off")
except PermissionError:
    print("on")
except OSError:
    print("unknown")
EOF
)
fi

proton_up=0
ip link show dev proton >/dev/null 2>&1 && proton_up=1

echo "$exit_host $exit_online $ks $proton_up"
