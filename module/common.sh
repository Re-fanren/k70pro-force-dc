#!/system/bin/sh
# Shared helpers for k70pro_force_dc (pure POSIX /system/bin/sh)

DEFAULT_TARGET="/odm/etc/mdss_dsi_n11u_42_02_0a_dsc_cmd_mi.xml"
VENDOR_XML_CTX="u:object_r:vendor_configs_file:s0"

is_uint() {
  case "$1" in
    ''|*[!0-9]*) return 1 ;;
    *) return 0 ;;
  esac
}

load_config() {
  _moddir="$1"
  DC_DBV_THRESH=360
  PCC_MIN_PCT=15
  AUTO_ENABLE=1
  ALLOW_OTHER_DEVICE=0

  if [ -f "$_moddir/config.sh" ]; then
    . "$_moddir/config.sh"
  fi

  if ! is_uint "$DC_DBV_THRESH"; then
    DC_DBV_THRESH=360
  fi
  if [ "$DC_DBV_THRESH" -lt 100 ]; then
    DC_DBV_THRESH=100
  elif [ "$DC_DBV_THRESH" -gt 1000 ]; then
    DC_DBV_THRESH=1000
  fi

  if ! is_uint "$PCC_MIN_PCT"; then
    PCC_MIN_PCT=15
  fi
  if [ "$PCC_MIN_PCT" -lt 5 ]; then
    PCC_MIN_PCT=5
  elif [ "$PCC_MIN_PCT" -gt 50 ]; then
    PCC_MIN_PCT=50
  fi

  if [ "$AUTO_ENABLE" != "0" ]; then
    AUTO_ENABLE=1
  fi
  if [ "$ALLOW_OTHER_DEVICE" != "1" ]; then
    ALLOW_OTHER_DEVICE=0
  fi
}

find_target_xml() {
  if [ -f "$DEFAULT_TARGET" ]; then
    echo "$DEFAULT_TARGET"
    return 0
  fi

  if [ "$ALLOW_OTHER_DEVICE" = "1" ]; then
    _count=0
    _match=""
    for _f in /odm/etc/mdss_dsi_*_mi.xml; do
      if [ -f "$_f" ]; then
        _count=$((_count + 1))
        _match="$_f"
      fi
    done
    if [ "$_count" -eq 1 ]; then
      echo "$_match"
      return 0
    fi
  fi

  return 1
}

get_xml_val() {
  sed -n "s/.*<${2}>\([^<]*\)<\/${2}>.*/\1/p" "$1" | head -n 1
}

fmt_milli() {
  _v="$1"
  _int=$((_v / 1000))
  _frac=$((_v % 1000))
  if [ "$_frac" -lt 10 ]; then
    echo "${_int}.00${_frac}"
  elif [ "$_frac" -lt 100 ]; then
    echo "${_int}.0${_frac}"
  else
    echo "${_int}.${_frac}"
  fi
}

fmt_pct() {
  _p="$1"
  if [ "$_p" -lt 10 ]; then
    echo "0.0${_p}"
  else
    echo "0.${_p}"
  fi
}

calc_pcc_coeff() {
  _xml="$1"
  _panel_max="$(get_xml_val "$_xml" PanelMaxDbv)"
  _manual_max="$(get_xml_val "$_xml" ManualMaxBl)"
  _auto_max="$(get_xml_val "$_xml" autoMaxBl)"

  is_uint "$_panel_max" && [ "$_panel_max" -gt 0 ] || return 1
  is_uint "$_manual_max" && [ "$_manual_max" -gt 0 ] || return 1
  is_uint "$_auto_max" && [ "$_auto_max" -gt 0 ] || return 1

  _bl_at_thresh=$((DC_DBV_THRESH * _manual_max / _panel_max))
  [ "$_bl_at_thresh" -gt 0 ] || return 1

  _rem_pct=$((100 - PCC_MIN_PCT))
  _c2_milli=$(((_rem_pct * _auto_max * 10 + _bl_at_thresh / 2) / _bl_at_thresh))
  [ "$_c2_milli" -gt 0 ] || return 1

  _c2="$(fmt_milli "$_c2_milli")"
  _c3="$(fmt_pct "$PCC_MIN_PCT")"
  PCC_COEFF="${_c2} ${_c3} ${_c2} ${_c3}"
  BL_AT_THRESH="$_bl_at_thresh"
  PANEL_MAX_DBV="$_panel_max"
  MANUAL_MAX_BL="$_manual_max"
  AUTO_MAX_BL="$_auto_max"
  return 0
}

compute_stamp() {
  _xml="$1"
  _inc="$(getprop ro.build.version.incremental)"
  _size="$(wc -c < "$_xml" | tr -d ' \t\r\n')"
  echo "v2|${_inc}|${_xml}|${_size}|${DC_DBV_THRESH}|${PCC_MIN_PCT}"
}

generate_patched_xml() {
  _moddir="$1"
  _stock_xml="$2"
  _force="$3"
  _out_xml="$_moddir/mi.xml"
  _stamp_file="$_moddir/.xml_stamp"

  [ -f "$_stock_xml" ] || return 1

  _stamp="$(compute_stamp "$_stock_xml")"
  if [ "$_force" != "1" ] && [ -f "$_out_xml" ] && [ -f "$_stamp_file" ]; then
    _old_stamp="$(cat "$_stamp_file" 2>/dev/null)"
    if [ "$_old_stamp" = "$_stamp" ]; then
      calc_pcc_coeff "$_stock_xml" >/dev/null 2>&1 || true
      return 0
    fi
  fi

  grep -q '<miBrightness>' "$_stock_xml" || return 1
  grep -q '<DCType>' "$_stock_xml" || return 1
  grep -q '<DCDbvThresh>' "$_stock_xml" || return 1
  grep -q '<PccDCCoeff>' "$_stock_xml" || return 1

  calc_pcc_coeff "$_stock_xml" || return 1

  _tmp_xml="$_moddir/mi.xml.tmp"
  rm -f "$_tmp_xml"
  sed \
    -e '/<miBrightness>/,/<\/miBrightness>/s|<DcDimmingEnable>[^<]*</DcDimmingEnable>|<DcDimmingEnable>0</DcDimmingEnable>|' \
    -e '/<miBrightness>/,/<\/miBrightness>/s|<DCType>[^<]*</DCType>|<DCType>2</DCType>|' \
    -e "/<miBrightness>/,/<\/miBrightness>/s|<DCDbvThresh>[^<]*</DCDbvThresh>|<DCDbvThresh>${DC_DBV_THRESH}</DCDbvThresh>|" \
    -e "/<miBrightness>/,/<\/miBrightness>/s|<PccDCCoeff>[^<]*</PccDCCoeff>|<PccDCCoeff>${PCC_COEFF}</PccDCCoeff>|" \
    "$_stock_xml" > "$_tmp_xml" || { rm -f "$_tmp_xml"; return 1; }

  if [ ! -s "$_tmp_xml" ]; then
    rm -f "$_tmp_xml"
    return 1
  fi

  grep -q "<DcDimmingEnable>0</DcDimmingEnable>" "$_tmp_xml" || { rm -f "$_tmp_xml"; return 1; }
  grep -q "<DCType>2</DCType>" "$_tmp_xml" || { rm -f "$_tmp_xml"; return 1; }
  grep -q "<DCDbvThresh>${DC_DBV_THRESH}</DCDbvThresh>" "$_tmp_xml" || { rm -f "$_tmp_xml"; return 1; }
  grep -q "<PccDCCoeff>${PCC_COEFF}</PccDCCoeff>" "$_tmp_xml" || { rm -f "$_tmp_xml"; return 1; }

  mv -f "$_tmp_xml" "$_out_xml" || { rm -f "$_tmp_xml"; return 1; }
  chown 0:0 "$_out_xml" 2>/dev/null || true
  chmod 0644 "$_out_xml" 2>/dev/null || true
  chcon "$VENDOR_XML_CTX" "$_out_xml" 2>/dev/null || true
  echo "$_stamp" > "$_stamp_file"
  chmod 0644 "$_stamp_file" 2>/dev/null || true
  return 0
}

set_dc_mode() {
  _en="$1"
  service call displayfeature 1 i32 20 i32 "$_en" i32 255 null >/dev/null 2>&1
}
