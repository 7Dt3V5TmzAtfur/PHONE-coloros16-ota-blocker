#!/system/bin/sh
# OPPO PYC110 (A7 Pro Max 5G) — system hardening
# ColorOS 16.1 / Android 16 / kernel 6.12.58-android16-6
#
# 29 packages verified disabled on 2026-11-29 (see docs/01 and docs/04).
# Idempotent: safe to run any number of times.
#
# WARNING: never run `stop adbd` on this device. Doing so drops the USB
# connection permanently until the cable is replugged (verified twice).

echo "=========================================="
echo " OPPO PYC110 Hardening"
echo "=========================================="
echo "uid=$(id -u) selinux=$(getenforce) kernel=$(uname -r)"
echo ""

# ---------------------------------------------------------- 1. OTA
echo "=== [1/4] Disable OTA packages ==="
for p in com.oplus.ota \
         com.oplus.ota.detected \
         com.oplus.romupdate \
         com.oppo.ota \
         com.coloros.sau \
         com.oplus.sauhelper; do
  if pm disable-user --user 0 "$p" >/dev/null 2>&1; then
    echo "  OK   $p"
  else
    if pm list packages -d 2>/dev/null | grep -q "$p"; then
      echo "  OK   $p (already disabled)"
    else
      echo "  SKIP $p (not installed)"
    fi
  fi
done

# -------------------------------------------------- 2. ads / telemetry
echo ""
echo "=== [2/4] Disable ads & telemetry packages ==="
for p in com.opos.ads \
         com.heytap.pictorial \
         com.nearme.instant.platform \
         com.heytap.browser \
         com.heytap.market \
         com.heytap.themestore \
         com.heytap.cloud \
         com.heytap.openid \
         com.coloros.assistantscreen \
         com.nearme.gamecenter \
         com.oplus.dcs \
         com.oplus.logtrial \
         com.oplus.metis \
         com.oplus.obrain \
         com.oplus.pantanal.ums \
         com.oplus.qualityprotect \
         com.oplus.stdsp \
         com.oplus.thirdkit \
         com.oplus.trafficmonitor \
         com.oplus.customize.coreapp \
         com.android.adservices.api \
         com.android.ondevicepersonalization.services \
         com.qualcomm.qti.devicestatisticsservice; do
  if pm disable-user --user 0 "$p" >/dev/null 2>&1; then
    echo "  OK   $p"
  else
    if pm list packages -d 2>/dev/null | grep -q "$p"; then
      echo "  OK   $p (already disabled)"
    else
      echo "  SKIP $p (not installed)"
    fi
  fi
done

# ---------------------------------------- 2b. cloud monitoring (2026-12-01)
echo ""
echo "=== [2b/4] Disable cloud monitoring packages ==="
# OPPO's equivalents of Xiaomi Joyose / MSA / Huawei HMS telemetry.
# Evidence for each is recorded in docs/04 section "云监控组件".
#
#   ctautoregist  China Telecom SIM auto-registration. POSTs ICCID/IMSI to
#                 zzhc.vnet.cn and typdm.tydevice.com. Holds READ_SMS,
#                 SEND_SMS, READ_PRIVILEGED_PHONE_STATE, ACCESS_FINE_LOCATION.
#   drs           OPPO's unified tracking pipeline (DrsTrackProvider /
#                 DrsSdkTrackProvider / Ingest-Worker / BizTrackStats).
#   ndsf          Data statistics framework (81x statistics / 69x track).
#   owkservice    Statistics provider + Oplustrack recorder + NTP sync.
#   olc           Oplus Log Collect: config allows 3 GB/day of log collection,
#                 20 uploads/day, 800 MB per file. PERSISTENT flag means
#                 disable-user leaves a process shell - we also force-stop it.
for p in com.oppo.ctautoregist \
         com.oplus.framework.network.drs \
         com.oplus.ndsf \
         com.oplus.owkservice \
         com.oplus.olc; do
  if pm disable-user --user 0 "$p" >/dev/null 2>&1; then
    echo "  OK   $p"
  else
    if pm list packages -d 2>/dev/null | grep -q "$p"; then
      echo "  OK   $p (already disabled)"
    else
      echo "  SKIP $p (not installed)"
    fi
  fi
  # Second line of defence: block background network + stop the process.
  cmd appops set "$p" RUN_ANY_IN_BACKGROUND deny >/dev/null 2>&1
  am force-stop "$p" >/dev/null 2>&1
done

# Wipe the SIM identifiers CTAutoRegist already cached.
if [ -d /data/data/com.oppo.ctautoregist ]; then
  pm clear com.oppo.ctautoregist >/dev/null 2>&1 && \
    echo "  OK   cleared cached ICCID/IMSI"
fi

# ---------------------------------------- 2c. Qualcomm QDMA (2026-12-01)
echo ""
echo "=== [2c/4] Neutralize Qualcomm QDMA (com.qti.qcc) ==="
# com.qti.qcc = Qualcomm Device Management and Analytics. The APK contains
# 212 hits on "qdma", 44 on "Collectors", 19 on "QDMASTATSD" - this is the
# Qualcomm equivalent of Xiaomi Joyose (device management + performance
# telemetry).
#
# It is declared android:persistent="true", so ActivityManager keeps
# respawning it (*PERS* marker). pm disable-user, pm suspend and kill -9
# all fail to terminate it. BUT after enabled=3 it writes nothing:
#     find /data/vendor/qdma /data/vendor/qdmastats -type f | wc -l  -> 0
#     ss -tunap | grep <pid>                                        -> empty
#
# So: disable + suspend + appops deny, then add a UID-level iptables DROP
# as a second line of defence in case a cloud policy wakes it up later.
QCC_PKG=com.qti.qcc
if pm list packages 2>/dev/null | grep -q "^package:$QCC_PKG$"; then
  pm disable-user --user 0 "$QCC_PKG" >/dev/null 2>&1 && echo "  OK   $QCC_PKG disabled"
  cmd appops set "$QCC_PKG" RUN_ANY_IN_BACKGROUND deny >/dev/null 2>&1
  pm suspend --user 0 "$QCC_PKG" >/dev/null 2>&1 && echo "  OK   $QCC_PKG suspended"
  am force-stop "$QCC_PKG" >/dev/null 2>&1

  # UID-level network block. Uses the package's actual UID so it never
  # touches other processes.
  QCC_UID=$(pm list packages -U 2>/dev/null | grep "$QCC_PKG" | grep -oE 'uid:[0-9]+' | cut -d: -f2)
  if [ -n "$QCC_UID" ]; then
    # Remove an existing rule first so reruns stay idempotent.
    iptables -D OUTPUT -m owner --uid-owner "$QCC_UID" -j DROP 2>/dev/null
    if iptables -I OUTPUT -m owner --uid-owner "$QCC_UID" -j DROP 2>/dev/null; then
      echo "  OK   iptables DROP uid=$QCC_UID ($QCC_PKG)"
    else
      echo "  WARN could not add iptables rule for uid=$QCC_UID"
    fi
  fi
else
  echo "  SKIP $QCC_PKG (not installed)"
fi

# ----------------------------------------------- 3. root channel check
echo ""
echo "=== [3/4] Root channel check (su_compat must stay ENABLED) ==="
# 2026-12-01 CORRECTION: an earlier version of this script disabled su_compat
# to remove /system/bin/su. That was wrong on two counts:
#
#   1. /system/bin/su is NOT visible to apps. /system/bin is drwxr-x--x
#      root:shell, so app UIDs can only traverse, not list. The su file
#      itself is labelled ksu_file, which untrusted_app cannot read.
#      Double isolation - there is nothing to hide.
#
#   2. adb root does NOT work on this device. It is a production build
#      (ro.debuggable=0), so adbd refuses `adb root`. The only reason it
#      ever worked was that the Shark exploit had already promoted adbd.
#      After a reboot, /system/bin/su is the ONLY root channel.
#
# Therefore: never disable su_compat here. Only report its state.
if [ -e /system/bin/su ]; then
  echo "  OK   su_compat active (root channel available)"
else
  echo "  WARN /system/bin/su missing - no root channel!"
  echo "       Re-enable in KernelSU Manager > Settings > Classic SU command"
fi

# ------------------------------------------------------ 4. verify
echo ""
echo "=========================================="
echo " VERIFY"
echo "=========================================="
echo -n "root          : "
[ "$(id -u)" = "0" ] && echo "uid=0 OK" || echo "NOT ROOT"

echo -n "SELinux       : "
getenforce

echo -n "kernelsu.ko   : "
grep -q kernelsu /proc/modules 2>/dev/null && echo "Live OK" || echo "NOT LOADED"

echo -n "/system/bin/su: "
[ -e /system/bin/su ] && echo "PRESENT (root channel OK)" || echo "ABSENT - NO ROOT CHANNEL!"

echo -n "disabled pkgs : "
pm list packages -d 2>/dev/null | grep -cE "." | tr -d '\n'
echo " (expect 40+)"

echo -n "cloud monitor : "
CM=0
for p in com.oppo.ctautoregist com.oplus.framework.network.drs \
         com.oplus.ndsf com.oplus.owkservice com.oplus.olc; do
  pm list packages -d 2>/dev/null | grep -q "$p" && CM=$((CM+1))
done
echo "$CM/5 disabled"

echo -n "qualcomm qdma : "
if pm list packages -d 2>/dev/null | grep -q '^package:com.qti.qcc$'; then
  U=$(pm list packages -U 2>/dev/null | grep com.qti.qcc | grep -oE 'uid:[0-9]+' | cut -d: -f2)
  if iptables -S OUTPUT 2>/dev/null | grep -q "uid-owner $U"; then
    echo "disabled + net-blocked (uid=$U)"
  else
    echo "disabled (iptables rule missing)"
  fi
else
  echo "NOT disabled"
fi

echo ""
echo "Done. Disabled packages persist across reboots (packages.xml),"
echo "but root itself is TEMPORARY - re-run the one-click exe after reboot."
echo "The iptables DROP rule must be re-applied after each reboot."
