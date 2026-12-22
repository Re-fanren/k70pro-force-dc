#!/system/bin/sh
MODDIR="${0%/*}"

if [ -f "$MODDIR/common.sh" ]; then
  . "$MODDIR/common.sh"
  load_config "$MODDIR"
else
  DC_DBV_THRESH=360
  set_dc_mode() {
    service call displayfeature 1 i32 20 i32 "$1" i32 255 null >/dev/null 2>&1
  }
fi

CUR="$(getprop persist.vendor.dc_backlight.enable)"
if [ "$CUR" = "true" ]; then
  set_dc_mode 0
  touch "$MODDIR/dc_off"
  echo "[k70pro_force_dc] DC 调光已关闭 (DC dimming OFF, persisted)"
else
  rm -f "$MODDIR/dc_off"
  set_dc_mode 1
  echo "[k70pro_force_dc] DC 调光已开启 (DC dimming ON, DBV floor=${DC_DBV_THRESH})"
fi
