#!/bin/sh
case "$1" in
  close) hyprctl keyword monitor "eDP-1, disable" ;;
  open)  hyprctl keyword monitor "eDP-1, preferred, 0x0, 1.67" ;;
esac
