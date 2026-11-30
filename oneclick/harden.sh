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

echo ""
echo "Done. Disabled packages persist across reboots (packages.xml),"
echo "but root itself is TEMPORARY - re-run the one-click exe after reboot."
