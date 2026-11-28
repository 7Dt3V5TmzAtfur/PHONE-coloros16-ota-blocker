#!/bin/bash
# 快速抓取: 设备出现的瞬间抢 bootreason/logcat重启线索/uptime
OUT=C:/Users/x/Downloads/phone/kit_work/bootloop_capture.txt
> "$OUT"
for i in $(seq 1 60); do
  if adb get-state 2>/dev/null | grep -q device; then
    B=$(adb shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')
    U=$(adb shell cat /proc/uptime 2>/dev/null | awk '{print int($1)}')
    R=$(adb shell getprop ro.boot.bootreason 2>/dev/null | tr -d '\r')
    echo "t=$i BOOT=$B UP=${U}s REASON=$R $(date +%H:%M:%S)" >> "$OUT"
    if [ "$B" = "1" ]; then
      adb shell 'logcat -d -b system 2>/dev/null | grep -aiE "ShutdownThread|rebootRequested|poweroff|SysReboot|reboot," | tail -8' < /dev/null >> "$OUT" 2>/dev/null
      echo "----dmesg----" >> "$OUT"
      adb shell 'dmesg 2>/dev/null | tail -12' < /dev/null >> "$OUT" 2>/dev/null
      echo "----klog----" >> "$OUT"
      adb shell 'logcat -d -b kernel 2>/dev/null | tail -12' < /dev/null >> "$OUT" 2>/dev/null
      break
    fi
  fi
  sleep 2
done
echo CAPTURE_END >> "$OUT"
cat "$OUT"
