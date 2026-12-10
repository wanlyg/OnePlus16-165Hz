#!/system/bin/sh
# late_start：等系统起来后补挂（若开机早期没挂上），并按开关写档位。

MODDIR=${0%/*}
. "$MODDIR/common/util.sh"
. "$MODDIR/config/config.sh"

mkdir -p /cache 2>/dev/null
log "---- service.sh start"

# 等 boot_completed，最多 120s（只等待，不改任何东西）
_i=0
while [ "$(getprop sys.boot_completed 2>/dev/null)" != "1" ] && [ "$_i" -lt 120 ]; do
  sleep 1
  _i=$((_i + 1))
done
log "boot_completed after ${_i}s"

# 1) 补挂：开机早期目标文件还没出现时，这里再试一次
need_retry=0
if [ "$PATCH_RATEID_120_TO_165" = "1" ] || [ "$PATCH_DEFAULT_AUTO_165" = "1" ]; then
  SRC=/my_product/etc/refresh_rate_config.xml
  is_mounted_to "$SRC" "$WORK/refresh_rate_config.xml" || need_retry=1
fi
if [ "$PATCH_ANIM_165" = "1" ]; then
  SRC2=/my_product/etc/sys_dynamic_frame_config.xml
  is_mounted_to "$SRC2" "$WORK/sys_dynamic_frame_config.xml" || need_retry=1
fi
if [ "$need_retry" = "1" ]; then
  log "some patch missing, retrying post-fs-data logic"
  sh "$MODDIR/post-fs-data.sh" >> "$LOG_FILE" 2>&1
  log "retry done (note: config is read at boot, a late mount only shows after reboot)"
fi

# 2) 可选：把设置里的刷新率档位钉到 165（7）
#    写之前先记录原值，卸载时按原值还原
if [ "$FORCE_SETTING_MODE_165" = "1" ]; then
  CUR=$(settings get secure "$SETTING_KEY" 2>/dev/null)
  save_orig_setting_mode "$CUR"
  case "$CUR" in
    7|8)
      log "setting mode already $CUR"
      ;;
    *)
      if settings put secure "$SETTING_KEY" 7 2>/dev/null; then
        log "setting mode $CUR -> 7 (orig saved)"
      else
        log "setting mode write failed (current=$CUR)"
      fi
      ;;
  esac
fi

# 3) 自检摘要（只读）
log "state: $(dumpsys display 2>/dev/null | grep -m1 'mActiveModeId=' | tr -d ' ')"
log "state: mounted=$(mount 2>/dev/null | grep -c 'oplus165hz/work')"
log "---- service.sh done"
