#!/system/bin/sh
# 开机最早阶段：生成并 bind mount 刷新率配置补丁。
# 只改配置表里的数值，不碰 system_server；任何校验失败都放弃挂载、保持原厂。

MODDIR=${0%/*}
. "$MODDIR/common/util.sh"
. "$MODDIR/config/config.sh"

mkdir -p /cache 2>/dev/null
VER=$(sed -n 's/^version=//p' "$MODDIR/module.prop" 2>/dev/null)
log "==== post-fs-data start ($VER)"
note_firmware

SRC_RATE=/my_product/etc/refresh_rate_config.xml
SRC_ANIM=/my_product/etc/sys_dynamic_frame_config.xml
SRC_VRR=/my_product/etc/oplus_vrr_config.json

if ensure_workdir; then

  # ---------- 1) refresh_rate_config.xml：120 档 + 兜底档 -> 165 ----------
  if [ "$PATCH_RATEID_120_TO_165" = "1" ] || [ "$PATCH_DEFAULT_AUTO_165" = "1" ]; then
    if wait_file "$SRC_RATE" 5; then
      SED_ARGS=""
      # 兜底档位（未收录应用，包括新安装的）：auto→165 / 120→165
      if [ "$PATCH_DEFAULT_AUTO_165" = "1" ]; then
        SED_ARGS="$SED_ARGS -e s/defaultRateId=\"[0-9]-[0-9]-[0-9]-[0-9]-[0-9]\"/defaultRateId=\"7-1-2-7-7\"/"
        SED_ARGS="$SED_ARGS -e s/defaultRateId=\"[0-9]-[0-9]-[0-9]-[0-9]\"/defaultRateId=\"7-1-2-7\"/"
      fi
      if [ "$PATCH_RATEID_120_TO_165" = "1" ]; then
        # 4 列（…-120）：第 4 列 3 -> 7
        SED_ARGS="$SED_ARGS -e s/rateId=\"([0-9])-([0-9])-([0-9])-3\"/rateId=\"\1-\2-\3-7\"/"
        # 5 列：第 4 列 3 -> 7（120 档 / 高刷档的应用值）
        SED_ARGS="$SED_ARGS -e s/rateId=\"([0-9])-([0-9])-([0-9])-3-([0-9])\"/rateId=\"\1-\2-\3-7-\4\"/"
        # 5 列：第 5 列 3 -> 7
        SED_ARGS="$SED_ARGS -e s/rateId=\"([0-9])-([0-9])-([0-9])-([0-9])-3\"/rateId=\"\1-\2-\3-\4-7\"/"
      fi
      if [ -n "$SED_ARGS" ]; then
        # shellcheck disable=SC2086
        sed -E $SED_ARGS "$SRC_RATE" > "$WORK/refresh_rate_config.xml" 2>/dev/null
      fi
      # 记录原厂文件版本与条目数：OTA 换表时这两个值会变，日志里一眼能看出来
      RV=$(sed -n 's/.*<refresh_rate_config version="\([^"]*\)".*/\1/p' "$SRC_RATE" 2>/dev/null | head -1)
      RC=$(grep -c 'rateId="' "$SRC_RATE" 2>/dev/null)
      log "refresh_rate_config: version=${RV:-unknown} rateId-entries=$RC"
      if [ ! -s "$WORK/refresh_rate_config.xml" ]; then
        log "refresh_rate_config: patch not produced, keeping stock"
        rm -f "$WORK/refresh_rate_config.xml"
      elif cmp -s "$WORK/refresh_rate_config.xml" "$SRC_RATE" 2>/dev/null; then
        # 一个都没匹配到：说明新版固件换了属性名/列数/引号风格，需要更新模块
        log "refresh_rate_config: no value matched (format changed?), keeping stock"
        rm -f "$WORK/refresh_rate_config.xml"
      elif ! xml_basic_ok "$WORK/refresh_rate_config.xml" "$SRC_RATE"; then
        log "refresh_rate_config: basic check failed, keeping stock"
        rm -f "$WORK/refresh_rate_config.xml"
      elif ! xml_structure_same "$WORK/refresh_rate_config.xml" "$SRC_RATE" rate; then
        log "refresh_rate_config: structure check failed, keeping stock"
        rm -f "$WORK/refresh_rate_config.xml"
      else
        if mount_patch "$WORK/refresh_rate_config.xml" "$SRC_RATE"; then
          N7=$(grep -c 'rateId="[^"]*-7"' "$WORK/refresh_rate_config.xml" 2>/dev/null)
          N3=$(grep -c 'rateId="[^"]*-3"' "$WORK/refresh_rate_config.xml" 2>/dev/null)
          log "refresh_rate_config: mounted, rateId-165=$N7 rateId-120=$N3"
        fi
      fi
    else
      log "refresh_rate_config: $SRC_RATE not present, skip (service.sh will retry)"
    fi
  fi

  # ---------- 2) sys_dynamic_frame_config.xml：动画目标帧率 120 -> 165 ----------
  if [ "$PATCH_ANIM_165" = "1" ]; then
    if wait_file "$SRC_ANIM" 5; then
      sed -E 's/targetFramerate="120"/targetFramerate="165"/g' "$SRC_ANIM" > "$WORK/sys_dynamic_frame_config.xml" 2>/dev/null
      if [ ! -s "$WORK/sys_dynamic_frame_config.xml" ] || ! grep -q '<filter-conf>' "$WORK/sys_dynamic_frame_config.xml"; then
        log "sys_dynamic_frame_config: patch invalid, keeping stock"
      elif [ "$(grep -c 'targetFramerate="165"' "$WORK/sys_dynamic_frame_config.xml")" -le 0 ]; then
        log "sys_dynamic_frame_config: no targetFramerate replaced, skip"
      elif ! xml_basic_ok "$WORK/sys_dynamic_frame_config.xml" "$SRC_ANIM"; then
        log "sys_dynamic_frame_config: basic check failed, keeping stock"
      elif ! xml_structure_same "$WORK/sys_dynamic_frame_config.xml" "$SRC_ANIM" anim; then
        log "sys_dynamic_frame_config: structure check failed, keeping stock"
      else
        mount_patch "$WORK/sys_dynamic_frame_config.xml" "$SRC_ANIM"
      fi
    else
      log "sys_dynamic_frame_config: $SRC_ANIM not present, skip"
    fi
  fi

  # ---------- 3) oplus_vrr_config.json：165 档 FRTC 分级（可选） ----------
  if [ "$PATCH_VRR_LEVEL165" = "1" ]; then
    if wait_file "$SRC_VRR" 5; then
      sed -E 's/"level_list_for_165"[[:space:]]*:[[:space:]]*"[^"]*"/"level_list_for_165": "1-2-3-7"/' "$SRC_VRR" > "$WORK/oplus_vrr_config.json" 2>/dev/null
      if [ ! -s "$WORK/oplus_vrr_config.json" ] || ! grep -q 'level_list_for_165' "$WORK/oplus_vrr_config.json"; then
        log "oplus_vrr_config: patch invalid, keeping stock"
      elif ! xml_structure_same "$WORK/oplus_vrr_config.json" "$SRC_VRR" vrr; then
        log "oplus_vrr_config: structure check failed, keeping stock"
      else
        mount_patch "$WORK/oplus_vrr_config.json" "$SRC_VRR"
      fi
    fi
  fi

fi

# 挂载结果自检（真实生效的唯一证据）
log "mount state: $(mount 2>/dev/null | grep -c 'oplus165hz/work') patch(es) bind-mounted"
log "==== post-fs-data done"
