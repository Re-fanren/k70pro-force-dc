#!/system/bin/sh
setprop persist.vendor.dc_backlight.enable false >/dev/null 2>&1 || true
settings put system dc_back_light 0 >/dev/null 2>&1 || true
