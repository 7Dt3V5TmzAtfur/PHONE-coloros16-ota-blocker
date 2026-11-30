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

# ----------------------------------------------- 3. root hiding
echo ""
echo "=== [3/4] Root hiding (disable su_compat) ==="
# su_compat creates /system/bin/su as a bind mount of /data/adb/ksud.
# That file is world-readable and is the single cheapest root detection
# signal an app can check. adb root (adb_root feature) does NOT depend on
# it, so disabling su_compat keeps every workflow intact while removing
# the leak.
if [ -x /data/adb/ksud ]; then
  /data/adb/ksud feature set su_compat 0 >/dev/null 2>&1 \
    && echo "  OK   su_compat disabled" \
    || echo "  WARN could not disable su_compat"
  if [ -e /system/bin/su ]; then
    echo "  WARN /system/bin/su still present (reboot to clear)"
  else
    echo "  OK   /system/bin/su gone"
  fi
else
  echo "  SKIP ksud not found"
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
[ -e /system/bin/su ] && echo "PRESENT (detectable)" || echo "absent OK"

echo -n "disabled pkgs : "
pm list packages -d 2>/dev/null | grep -cE "." | tr -d '\n'
echo " (expect 20+)"

echo ""
echo "Done. Disabled packages persist across reboots (packages.xml),"
echo "but root itself is TEMPORARY - re-run the one-click exe after reboot."
