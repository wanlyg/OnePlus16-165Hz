#!/system/bin/sh
# 卸载收尾：按原值还原刷新率档位、清理补丁副本与状态文件。
# bind mount 会随重启消失，这里不需要手动 umount（也不该动别人的挂载）。

MODDIR=${0%/*}
. "$MODDIR/common/util.sh"

if ! moddir_ok; then
  echo "uninstall: module dir invalid, nothing done" >&2
  exit 0
fi

. "$MODDIR/config/config.sh" 2>/dev/null

# 只有我们改过档位才还原（有原值记录才动）
restore_orig_setting_mode

# 清理自己生成的东西（路径已被 moddir_ok / 前缀检查约束）
case "$WORK" in
  /data/adb/modules/*/work) rm -rf "$WORK" 2>/dev/null ;;
  *) log "uninstall: unexpected work dir '$WORK', not removed" ;;
esac
rm -rf "$STATE_DIR" 2>/dev/null

log "uninstalled"
