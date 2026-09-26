#!/usr/bin/env bash
# Polled every ~2s by SysStats.qml. Emits four lines to stdout:
#   line 1: raw /proc/stat cpu fields, memory (used/total GB), cpu temp C
#   line 2: network status as "<kind> <name>" (kind: ethernet|wifi|offline)
#   line 3: network tooltip detail as "<ifname> <ipaddr>"
#   line 4: amdBusy% nvUtil% nvVramUsedMiB nvVramTotalMiB nvTempC swapUsedGB swapTotalGB diskPercent
# Runtime is ~0.5s (not near-instant like the rest) because of the AMD
# busy-percent averaging loop below -- still comfortably inside the 2s
# SysStats.qml poll interval.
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

net_kind="offline"
net_name=""
if nmcli -t -f TYPE,STATE dev status 2>/dev/null | grep -q '^ethernet:connected$'; then
    net_kind="ethernet"
elif ssid=$(nmcli -t -f active,ssid dev wifi 2>/dev/null | awk -F: '$1=="yes"{print $2; exit}') && [ -n "$ssid" ]; then
    net_kind="wifi"
    net_name="$ssid"
fi

ifname=""
if [ "$net_kind" != "offline" ]; then
    ifname=$(nmcli -t -f DEVICE,TYPE,STATE dev status 2>/dev/null | awk -F: -v k="$net_kind" '$2==k && $3=="connected"{print $1; exit}')
fi
ipaddr=""
[ -n "$ifname" ] && ipaddr=$(ip -4 -o addr show "$ifname" 2>/dev/null | awk '{print $4}' | cut -d/ -f1 | head -1)

# AMD iGPU: find whichever /sys/class/drm/card*/device is bound to the
# amdgpu driver (don't hardcode a card number -- it shifts across boots).
# gpu_busy_percent is an instantaneous single-cycle sample, not an average
# over any window (unlike NVIDIA's utilization.gpu, which the driver
# computes as a proper rolling percentage) -- one read per poll is mostly 0
# with occasional 100 spikes whenever it happens to land mid-frame, which
# reads as the graph flickering between 0 and 100 rather than showing real
# load. Sampling ~25 times over ~0.5s and averaging turns that into an
# actual duty-cycle estimate.
gpu_amd=-1
amd_dev=""
for d in /sys/class/drm/card*/device; do
    drv="$(basename "$(readlink -f "$d/driver" 2>/dev/null)" 2>/dev/null)"
    if [ "$drv" = "amdgpu" ] && [ -f "$d/gpu_busy_percent" ]; then
        amd_dev="$d"
        break
    fi
done
if [ -n "$amd_dev" ]; then
    gpu_amd=$(
        for _ in $(seq 1 25); do
            cat "$amd_dev/gpu_busy_percent" 2>/dev/null
            sleep 0.02
        done | awk '{sum+=$1; n++} END{if (n>0) printf "%d", sum/n; else print -1}'
    )
fi

# NVIDIA dGPU: no gpu_busy_percent in sysfs for the proprietary driver, so
# this one has to go through nvidia-smi -- but only when the GPU is already
# awake. Polling nvidia-smi every 2s unconditionally forces this laptop's
# runtime-power-managed dGPU to wake from its suspended (RTD3) state on
# every single poll; on this driver/firmware combo (GSP-based open kernel
# module) that wake path has a real bug where the GSP coprocessor can fail
# to respond in time, wedging the whole GPU into an ERR!/"requires reset"
# state (Xid 119 -> 154 in dmesg -- confirmed this actually happened here
# from exactly this kind of polling). A suspended GPU is already ~0% busy
# by definition, so there's nothing to gain from waking it just to ask.
gpu_nv_util=-1
gpu_nv_vram_used=0
gpu_nv_vram_total=0
gpu_nv_temp=0
nv_runtime_status=""
for d in /sys/class/drm/card*/device; do
    drv="$(basename "$(readlink -f "$d/driver" 2>/dev/null)" 2>/dev/null)"
    if [ "$drv" = "nvidia" ] && [ -f "$d/power/runtime_status" ]; then
        nv_runtime_status="$(cat "$d/power/runtime_status" 2>/dev/null)"
        break
    fi
done
if [ "$nv_runtime_status" = "suspended" ]; then
    gpu_nv_util=0
elif command -v nvidia-smi >/dev/null 2>&1; then
    nv="$(nvidia-smi --query-gpu=utilization.gpu,memory.used,memory.total,temperature.gpu --format=csv,noheader,nounits 2>/dev/null | head -1)"
    if [ -n "$nv" ]; then
        IFS=',' read -r gpu_nv_util gpu_nv_vram_used gpu_nv_vram_total gpu_nv_temp <<< "$nv"
        gpu_nv_util="${gpu_nv_util// /}"
        gpu_nv_vram_used="${gpu_nv_vram_used// /}"
        gpu_nv_vram_total="${gpu_nv_vram_total// /}"
        gpu_nv_temp="${gpu_nv_temp// /}"
    fi
fi

swap=$(awk '
    /^SwapTotal:/{t=$2}
    /^SwapFree:/{f=$2}
    END{printf "%.3f %.3f", (t-f)/1048576, t/1048576}
' /proc/meminfo)

disk_pct="$(df --output=pcent / 2>/dev/null | tail -1 | tr -dc '0-9')"
[ -z "$disk_pct" ] && disk_pct=0

printf '%s %s %s %s %s %s %s %s %s %s %s\n' "$u" "$n" "$s" "$i" "$wa" "$irq" "$softirq" "$steal" $mem "$temp"
printf '%s %s\n' "$net_kind" "$net_name"
printf '%s %s\n' "${ifname:--}" "${ipaddr:--}"
printf '%s %s %s %s %s %s %s %s\n' "$gpu_amd" "$gpu_nv_util" "$gpu_nv_vram_used" "$gpu_nv_vram_total" "$gpu_nv_temp" $swap "$disk_pct"
