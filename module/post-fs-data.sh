#!/system/bin/sh
MODDIR="${0%/*}"
LOG="$MODDIR/last_boot.log"

echo "=== $(date) post-fs-data start ===" > "$LOG"

if [ ! -f "$MODDIR/common.sh" ]; then
  echo "post-fs-data: missing common.sh" >> "$LOG"
  exit 0
fi
. "$MODDIR/common.sh"

load_config "$MODDIR"

TARGET="$(find_target_xml)" || {
  echo "post-fs-data: target panel XML not found" >> "$LOG"
  exit 0
}

if grep -q " $TARGET " /proc/1/mountinfo 2>/dev/null; then
  echo "post-fs-data: $TARGET already mounted, skipping" >> "$LOG"
  exit 0
fi

if ! generate_patched_xml "$MODDIR" "$TARGET" 0; then
  echo "post-fs-data: generate_patched_xml failed for $TARGET" >> "$LOG"
  exit 0
fi

if [ "$AUTO_ENABLE" = "0" ] || [ -f "$MODDIR/dc_off" ]; then
  setprop persist.vendor.dc_backlight.enable false
  echo "post-fs-data: AUTO_ENABLE=$AUTO_ENABLE dc_off=$([ -f "$MODDIR/dc_off" ] && echo 1 || echo 0), forced prop false" >> "$LOG"
fi

chown 0:0 "$MODDIR/mi.xml" 2>/dev/null || true
chmod 0644 "$MODDIR/mi.xml" 2>/dev/null || true
chcon "$VENDOR_XML_CTX" "$MODDIR/mi.xml" 2>/dev/null || true

mount --bind "$MODDIR/mi.xml" "$TARGET" 2>>"$LOG"
MRET=$?
mount -o remount,bind,ro "$TARGET" 2>/dev/null || true
echo "post-fs-data: target=$TARGET thresh=$DC_DBV_THRESH min_pct=$PCC_MIN_PCT mount_ret=$MRET" >> "$LOG"

# On soft-reboot / late-load, class hal services keep running with stock XML in RAM.
# On cold boot, displayfeature_aidl-service has not started yet, so this is a no-op.
OLD_DF_PID="$(pidof vendor.xiaomi.hardware.displayfeature_aidl-service)"
if [ "$MRET" -eq 0 ] && [ -n "$OLD_DF_PID" ]; then
  stop vendor.displayfeatureaidl-hal 2>>"$LOG" || true
  sleep 1
  start vendor.displayfeatureaidl-hal 2>>"$LOG" || true
  NEW_DF_PID=""
  k=0
  while [ "$k" -lt 5 ]; do
    NEW_DF_PID="$(pidof vendor.xiaomi.hardware.displayfeature_aidl-service)"
    if [ -n "$NEW_DF_PID" ] && [ "$NEW_DF_PID" != "$OLD_DF_PID" ]; then
      break
    fi
    sleep 1
    k=$((k + 1))
  done
  echo "post-fs-data: reloaded hal old_pid=$OLD_DF_PID new_pid=${NEW_DF_PID:-none}" >> "$LOG"
fi
