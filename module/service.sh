#!/system/bin/sh
MODDIR="${0%/*}"
LOG="$MODDIR/last_boot.log"

if [ ! -f "$MODDIR/common.sh" ]; then
  echo "service: missing common.sh" >> "$LOG"
  exit 0
fi
. "$MODDIR/common.sh"

load_config "$MODDIR"

TARGET="$(find_target_xml)" || {
  echo "service: target panel XML not found" >> "$LOG"
  exit 0
}

i=0
while [ "$i" -lt 60 ]; do
  BC="$(getprop sys.boot_completed)"
  DFPID="$(pidof vendor.xiaomi.hardware.displayfeature_aidl-service)"
  if [ "$BC" = "1" ] && [ -n "$DFPID" ]; then
    if service check vendor.xiaomi.hardware.displayfeature_aidl.IDisplayFeature/default 2>/dev/null | grep -q "found"; then
      break
    fi
  fi
  sleep 1
  i=$((i + 1))
done

# Give MiBrightness::init() time to finish parsing the XML into memory
sleep 2

if grep -q " $TARGET " /proc/1/mountinfo 2>/dev/null || grep -q " $TARGET " /proc/self/mountinfo 2>/dev/null; then
  umount "$TARGET" 2>>"$LOG" || umount -l "$TARGET" 2>>"$LOG"
fi

if grep -q " $TARGET " /proc/1/mountinfo 2>/dev/null; then
  STILL=1
else
  STILL=0
fi
echo "service: waited=${i}s still_mounted=$STILL" >> "$LOG"

if [ "$AUTO_ENABLE" = "1" ] && [ ! -f "$MODDIR/dc_off" ]; then
  j=0
  while [ "$j" -lt 30 ]; do
    if service check displayfeature 2>/dev/null | grep -q "found"; then
      break
    fi
    sleep 1
    j=$((j + 1))
  done
  sleep 1
  set_dc_mode 1
  echo "service: df_wait=${j}s dc_en=$(getprop persist.vendor.dc_backlight.enable)" >> "$LOG"
else
  echo "service: keeping DC off (AUTO_ENABLE=$AUTO_ENABLE dc_off=$([ -f "$MODDIR/dc_off" ] && echo 1 || echo 0))" >> "$LOG"
fi
