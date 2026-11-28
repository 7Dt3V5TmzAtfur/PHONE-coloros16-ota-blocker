#!/bin/bash
# v4: Shark 链 CHASE_MS=60000 变体, 无 feeder, transport 自适应, 10 轮
IP="192.168.50.170"
SERIAL="3B668N00PLU00000"
KSUD="/data/app/~~4_Wdb_gMBvmjakbeKSyKqA==/com.qiuyu.ksu-VNXHc9noVrEi3JJsaWNz4A==/lib/arm64/libksud.so"
BIN="/data/app/~~Hml3O7bwcanaIZd1oS9TuQ==/com.shark.kty-7UJ4lE3yyvAXokV_xhrV0g==/lib/arm64/libk61258x.so"

pick_target() {
  if adb -s $IP:5555 get-state 2>/dev/null | grep -q device; then echo "$IP:5555"; return; fi
  if adb -s $SERIAL get-state 2>/dev/null | grep -q device; then echo "$SERIAL"; return; fi
  echo ""
}

for cycle in 1 2 3 4 5 6 7 8 9 10; do
  echo "===== CYCLE $cycle $(date +%H:%M:%S) ====="
  GOT=0
  for i in $(seq 1 40); do
    T=$(pick_target)
    if [ -n "$T" ]; then
      B=$(adb -s $T shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')
      [ "$B" = "1" ] && { GOT=1; echo "READY on $T up=$(adb -s $T shell cat /proc/uptime 2>/dev/null | awk '{print int($1)}')s"; break; }
    fi
    sleep 5
  done
  [ $GOT -eq 0 ] && { echo "NO_DEVICE"; continue; }

  T=$(pick_target)
  adb -s $T shell "( export PYB110_MANAGER=com.qiuyu.ksu PYB110_MANAGER_PKG=com.qiuyu.ksu PYB110_LATE_LOAD=1 PYB110_KMI=android16-6.12 PYB110_FILES_DIR=/data/local/tmp PYB110_DISABLE_ANTIROOT=1 PYB110_CHASE_MS=60000 TMPDIR=/data/local/tmp HOME=/data/local/tmp PYB110_KSUD=\"$KSUD\"; cd /data/local/tmp; timeout -k 5 150 $BIN > /data/local/tmp/shark_run.log 2>&1 < /dev/null; echo EXIT=\$? )" < /dev/null

  ST=""
  for TT in "$IP:5555" "$SERIAL"; do
    ST=$(adb -s $TT shell 'cat /sys/module/kernelsu/initstate 2>/dev/null' < /dev/null | tr -d '\r' | head -1)
    [ "$ST" = "live" ] && break
  done
  T2=$(pick_target)
  [ -n "$T2" ] && adb -s $T2 shell "grep -aE 'DONE|SU_ID_RC=|LATE_LOAD_RC=|MODULE_LOADED|ROOT_SHELL_OK|KSUD_MISSING|LATE_LOAD_SKIP|FAIL=' /data/local/tmp/shark_run.log 2>/dev/null | tail -8" < /dev/null
  echo "MODULE_STATE=$ST"
  if [ "$ST" = "live" ]; then
    echo "===== MODULE LIVE — ROOT COMPLETE ====="
    break
  fi
done
echo SCRIPT_DONE
