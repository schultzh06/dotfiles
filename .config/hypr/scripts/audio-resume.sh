#!/usr/bin/env bash
# Run from hypridle's after_sleep_cmd. After a hibernate resume the sound
# cards get re-created, WirePlumber fails to reopen them (hw:N "No such file
# or directory") and leaves both card profiles "off" -> only "Dummy Output".
# The bluez node for an already-connected speaker goes missing with it.
# Only acts when audio is actually broken.

sleep 4

broken=0
pactl list cards | grep -q 'Active Profile: off' && broken=1
pactl list sinks short | grep -q . || broken=1

if (( broken )); then
    systemctl --user restart wireplumber
    sleep 4
fi

# Connected Bluetooth audio sinks with no PipeWire sink: reconnect them.
for mac in $(bluetoothctl devices Connected | awk '{print $2}'); do
    bluetoothctl info "$mac" | grep -q 'Audio Sink' || continue
    pactl list sinks short | grep -q "bluez_output.${mac//:/_}" && continue
    bluetoothctl disconnect "$mac" >/dev/null
    sleep 2
    bluetoothctl connect "$mac" >/dev/null
done
