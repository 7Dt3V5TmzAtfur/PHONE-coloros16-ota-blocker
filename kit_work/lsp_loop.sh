#!/bin/bash
# v5: LSPrivilege UI 自动重试 (App 配置持久, 每轮: 解锁->启动->执行->panic->重试)
SERIAL="3B668N00PLU00000"

for cycle in 1 2 3 4 5 6 7 8 9 10; do
  echo "===== CYCLE $cycle $(date +%H:%M:%S) ====="
  GOT=0
  for i in $(seq 1 40); do
    if adb -s $SERIAL get-state 2>/dev/null | grep -q device; then
      B=$(adb -s $SERIAL shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')
      [ "$B" = "1" ] && { GOT=1; echo "READY up=$(adb -s $SERIAL shell cat /proc/uptime 2>/dev/null | awk '{print int($1)}')s"; break; }
    fi
    sleep 5
  done
  [ $GOT -eq 0 ] && { echo "NO_DEVICE"; continue; }

  # 唤醒+解锁
  adb -s $SERIAL shell input keyevent 224 < /dev/null; sleep 1
  adb -s $SERIAL shell input swipe 540 2200 540 800 200 < /dev/null; sleep 1

  # 检查模块(上轮可能成功)
  ST=$(adb -s $SERIAL shell 'cat /sys/module/kernelsu/initstate 2>/dev/null' < /dev/null | tr -d '\r' | head -1)
  echo "MODULE=$ST"
  [ "$ST" = "live" ] && { echo "===== MODULE LIVE ====="; break; }

  # 启动 App + 关掉可能的对话框 + 执行
  adb -s $SERIAL shell 'am force-stop org.lsposed.lsprivilege' < /dev/null; sleep 1
  adb -s $SERIAL shell 'monkey -p org.lsposed.lsprivilege -c android.intent.category.LAUNCHER 1' < /dev/null >/dev/null 2>&1
  sleep 4
  adb -s $SERIAL shell input tap 629 2545 < /dev/null 2>/dev/null   # 可能的"关闭"对话框
  sleep 1
  adb -s $SERIAL shell input swipe 636 2000 636 800 400 < /dev/null  # 滚到底
  sleep 2
  adb -s $SERIAL shell input tap 629 2713 < /dev/null               # 执行
  echo "EXECUTE_TAPPED"

  # 等待: 轮询模块 60s (攻击运行中)
  HIT=0
  for i in $(seq 1 30); do
    ST=$(adb -s $SERIAL shell 'cat /sys/module/kernelsu/initstate 2>/dev/null' < /dev/null | tr -d '\r' | head -1)
    [ "$ST" = "live" ] && { HIT=1; echo "MODULE_LIVE t=$((i*2))s"; break; }
    adb -s $SERIAL get-state 2>/dev/null | grep -q device || { echo "DEVICE_GONE t=$((i*2))s (panic)"; break; }
    sleep 2
  done
  [ $HIT -eq 1 ] && { echo "===== ROOT COMPLETE ====="; break; }
  # panic 后等自动重启
  echo "WAITING_RECOVERY"
done
echo SCRIPT_DONE
