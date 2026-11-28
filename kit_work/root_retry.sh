#!/bin/bash
# PYC110 临时 root 自动化 v3: 管道直连 exploit stdin + transport 自适应
IP="192.168.50.170"
SERIAL="3B668N00PLU00000"
KSUD="/data/app/~~4_Wdb_gMBvmjakbeKSyKqA==/com.qiuyu.ksu-VNXHc9noVrEi3JJsaWNz4A==/lib/arm64/libksud.so"
BIN="/data/app/~~Hml3O7bwcanaIZd1oS9TuQ==/com.shark.kty-7UJ4lE3yyvAXokV_xhrV0g==/lib/arm64/libk61258x.so"
CMDLINE="$KSUD late-load --kmi android16-6.12 --allow-shell --package-name com.qiuyu.ksu"

pick_target() {
  if adb -s $IP:5555 get-state 2>/dev/null | grep -q device; then echo "$IP:5555"; return; fi
  if adb -s $SERIAL get-state 2>/dev/null | grep -q device; then echo "$SERIAL"; return; fi
  echo ""
}

for cycle in 1 2 3 4 5 6 7 8; do
  echo "===== CYCLE $cycle $(date +%H:%M:%S) ====="

  for i in $(seq 1 36); do
    adb -s $SERIAL get-state 2>/dev/null | grep -q device && break
    sleep 5
  done
  adb -s $SERIAL get-state 2>/dev/null | grep -q device || { echo "NO_USB_WINDOW"; continue; }

  BOOTED=0
  for i in $(seq 1 30); do
    B=$(adb -s $SERIAL shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')
    [ "$B" = "1" ] && { BOOTED=1; break; }
    sleep 4
  done
  [ $BOOTED -eq 0 ] && { echo "NO_BOOT"; continue; }
  echo "USB_BOOT_READY"

  adb -s $SERIAL tcpip 5555 >/dev/null 2>&1
  sleep 3
  adb connect $IP:5555 >/dev/null 2>&1
  for i in $(seq 1 10); do
    adb -s $IP:5555 get-state 2>/dev/null | grep -q device && break
    sleep 3
  done

  T=$(pick_target)
  [ -n "$T" ] && adb -s $T shell "grep -aE 'LATE_LOAD_RC|LATE_LOAD_CMD|LATE_LOAD_SKIP|SU_ID_RC|DONE' /data/local/tmp/shark_run3.log 2>/dev/null | tail -4" < /dev/null

  T=$(pick_target)
  [ -z "$T" ] && { echo "NO_TRANSPORT"; continue; }
  echo "RUNNING_ON=$T"
  adb -s $T shell "( sleep 6; echo \"$CMDLINE\"; sleep 6; echo \"$CMDLINE\"; sleep 8; echo \"$CMDLINE\"; sleep 90 ) | ( export PYB110_MANAGER=com.qiuyu.ksu PYB110_MANAGER_PKG=com.qiuyu.ksu PYB110_LATE_LOAD=1 PYB110_KMI=android16-6.12 PYB110_FILES_DIR=/data/local/tmp PYB110_DISABLE_ANTIROOT=1 TMPDIR=/data/local/tmp HOME=/data/local/tmp PYB110_KSUD=\"$KSUD\"; timeout -k 5 120 $BIN > /data/local/tmp/shark_run3.log 2>&1; echo EXIT=\$? )" < /dev/null

  ST=""
  T=$(pick_target)
  if [ -n "$T" ]; then
    ST=$(adb -s $T shell 'cat /sys/module/kernelsu/initstate 2>/dev/null' < /dev/null | tr -d '\r' | head -1)
    adb -s $T shell "grep -aE 'DONE|SU_ID_RC=|LATE_LOAD_RC=|MODULE_LOADED|ROOT_SHELL_OK|KSUD_MISSING|LATE_LOAD_SKIP|FAIL=' /data/local/tmp/shark_run3.log 2>/dev/null | tail -10" < /dev/null
  fi
  echo "MODULE_STATE=$ST"
  if [ "$ST" = "live" ]; then
    echo "===== MODULE LIVE — ROOT COMPLETE ====="
    break
  fi
  echo "===== CYCLE $cycle END ====="
done
echo SCRIPT_DONE
