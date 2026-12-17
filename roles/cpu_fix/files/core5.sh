#!/bin/sh
case "$1" in
  pre)
    echo 1 > /sys/devices/system/cpu/cpu10/online
    echo 1 > /sys/devices/system/cpu/cpu11/online
    ;;
  post)
    echo 0 > /sys/devices/system/cpu/cpu10/online
    echo 0 > /sys/devices/system/cpu/cpu11/online
    ;;
esac
