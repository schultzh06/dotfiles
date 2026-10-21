#!/usr/bin/env bash
# Polled every ~2s by SysStats.qml. Emits three lines to stdout:
#   line 1: raw /proc/stat cpu fields, memory (used/total GB), cpu temp C
#   line 2: network status as "<kind> <name>" (kind: ethernet|wifi|offline)
#   line 3: network tooltip detail as "<ifname> <ipaddr>"
set -uo pipefail

read -r _ u n s i wa irq softirq steal _ < /proc/stat

mem=$(awk '
    /^MemTotal:/{t=$2}
    /^MemAvailable:/{a=$2}
    END{printf "%.3f %.3f", (t-a)/1048576, t/1048576}
' /proc/meminfo)

temp=0
for d in /sys/class/hwmon/hwmon*; do
    name="$(cat "$d/name" 2>/dev/null)"
    if [ "$name" = "k10temp" ] || [ "$name" = "coretemp" ]; then
        v=$(cat "$d/temp1_input" 2>/dev/null) && temp=$((v / 1000))
        break
    fi
done

# One nmcli call for kind/name/iface (ethernet wins over wifi). The wifi
# name is NM's connection profile name, which is the SSID unless renamed.
read -r net_kind ifname net_name < <(
    nmcli -t -f DEVICE,TYPE,STATE,CONNECTION dev status 2>/dev/null | awk -F: '
        $3 == "connected" && $2 == "ethernet" { e = "ethernet " $1 " " $4 }
        $3 == "connected" && $2 == "wifi" && !w { w = "wifi " $1 " " $4 }
        END { print (e ? e : (w ? w : "offline")) }'
)
ipaddr=""
[ -n "$ifname" ] && ipaddr=$(ip -4 -o addr show "$ifname" 2>/dev/null | awk '{print $4}' | cut -d/ -f1 | head -1)

printf '%s %s %s %s %s %s %s %s %s %s %s\n' "$u" "$n" "$s" "$i" "$wa" "$irq" "$softirq" "$steal" $mem "$temp"
printf '%s %s\n' "$net_kind" "${net_name:-}"
printf '%s %s\n' "${ifname:--}" "${ipaddr:--}"
