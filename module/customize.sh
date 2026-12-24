#!/system/bin/sh
# Dynamic installer script for KernelSU / APatch / Magisk

OLD_MOD="/data/adb/modules/k70pro_force_dc"

# Preserve user config and dc_off state across upgrades
if [ -f "$OLD_MOD/config.sh" ]; then
  cp -f "$OLD_MOD/config.sh" "$MODPATH/config.sh"
  ui_print "- Preserved existing config.sh"
fi
if [ -f "$OLD_MOD/dc_off" ]; then
  cp -f "$OLD_MOD/dc_off" "$MODPATH/dc_off"
  ui_print "- Preserved dc_off state"
fi

if [ ! -f "$MODPATH/common.sh" ]; then
  abort "! Missing common.sh in package"
fi
. "$MODPATH/common.sh"

load_config "$MODPATH"

DEV_A="$(getprop ro.product.device)"
DEV_B="$(getprop ro.product.vendor.device)"
if [ "$ALLOW_OTHER_DEVICE" != "1" ]; then
  if [ "$DEV_A" != "manet" ] && [ "$DEV_B" != "manet" ]; then
    abort "! Unsupported device: ${DEV_A:-unknown} (expected: manet). Set ALLOW_OTHER_DEVICE=1 in config.sh only if you verified compatibility."
  fi
fi

if [ ! -f "/odm/lib64/libmiBrightness.so" ]; then
  abort "! /odm/lib64/libmiBrightness.so not found on this ROM"
fi

TARGET="$(find_target_xml)" || abort "! Target panel XML not found under /odm/etc"
ui_print "- Target XML: $TARGET"
ui_print "- Config: DCDbvThresh=$DC_DBV_THRESH, PCC_MIN_PCT=${PCC_MIN_PCT}%, AUTO_ENABLE=$AUTO_ENABLE"

generate_patched_xml "$MODPATH" "$TARGET" 1 || abort "! Failed to patch panel XML dynamically"
ui_print "- Patched mi.xml: DCType=2, DCDbvThresh=$DC_DBV_THRESH, PccDCCoeff=\"$PCC_COEFF\""
ui_print "  (PanelMaxDbv=$PANEL_MAX_DBV, ManualMaxBl=$MANUAL_MAX_BL, autoMaxBl=$AUTO_MAX_BL, bl@thresh=$BL_AT_THRESH)"

chown 0:0 "$MODPATH/module.prop" "$MODPATH/config.sh" "$MODPATH/common.sh" \
  "$MODPATH/customize.sh" "$MODPATH/post-fs-data.sh" "$MODPATH/late-load.sh" "$MODPATH/service.sh" \
  "$MODPATH/action.sh" "$MODPATH/uninstall.sh" "$MODPATH/mi.xml" 2>/dev/null || true
chmod 0644 "$MODPATH/module.prop" "$MODPATH/config.sh" "$MODPATH/mi.xml" 2>/dev/null || true
chmod 0755 "$MODPATH/common.sh" "$MODPATH/customize.sh" "$MODPATH/post-fs-data.sh" "$MODPATH/late-load.sh" \
  "$MODPATH/service.sh" "$MODPATH/action.sh" "$MODPATH/uninstall.sh" 2>/dev/null || true
chcon "$VENDOR_XML_CTX" "$MODPATH/mi.xml" 2>/dev/null || true

ui_print "- Zero-persistent-mount mode ready. Reboot to activate."
