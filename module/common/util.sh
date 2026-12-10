#!/system/bin/sh
# 公共函数。被 post-fs-data.sh / service.sh / customize.sh source。
# 设计原则：任何一步失败都只记录日志并放弃改动，绝不留下半成品。

MODDIR=${MODDIR:-${0%/*}}
WORK="$MODDIR/work"
STATE_DIR="$MODDIR/state"
ORIG_MODE_FILE="$STATE_DIR/setting_mode.orig"
SETTING_KEY=oplus_customize_screen_refresh_rate
LOG_FILE=${LOG_FILE:-/cache/oplus165hz.log}

log() {
  printf '%s [%s] %s\n' "$(date '+%Y-%m-%d %H:%M:%S' 2>/dev/null)" "$$" "$*" >> "$LOG_FILE" 2>/dev/null
}

# MODDIR 必须是真实模块目录，否则把工作目录/删除目标指向未知位置
moddir_ok() {
  case "$MODDIR" in
    /data/adb/modules/*) ;;
    *) log "FATAL: MODDIR not a module path: '$MODDIR'"; return 1 ;;
  esac
  [ -f "$MODDIR/module.prop" ] || { log "FATAL: $MODDIR/module.prop missing"; return 1; }
  return 0
}

# 等某个文件出现（只在开机早期做短暂等待，避免拖慢启动）
wait_file() {
  _f=$1
  _t=${2:-5}
  _i=0
  while [ ! -f "$_f" ] && [ "$_i" -lt "$_t" ]; do
    sleep 1
    _i=$((_i + 1))
  done
  [ -f "$_f" ]
}

ensure_workdir() {
  moddir_ok || return 1
  case "$WORK" in
    /data/adb/modules/*/work) ;;
    *) log "FATAL: refusing work dir '$WORK'"; return 1 ;;
  esac
  [ -d "$WORK" ] || mkdir -p "$WORK" 2>/dev/null
  [ -d "$WORK" ]
}

# 复制参考文件的 SELinux 上下文（bind mount 后 system_server 要能读）
copy_context() {
  _ref=$1
  _tgt=$2
  command -v chcon >/dev/null 2>&1 || { log "WARN: chcon missing"; return 1; }
  if chcon --reference "$_ref" "$_tgt" 2>/dev/null; then
    return 0
  fi
  # toybox chcon 不支持 --reference 时，从 ls -Z 取上下文
  _ctx=$(ls -Zd "$_ref" 2>/dev/null | awk '{print $1}')
  case "$_ctx" in
    u:object_r:*)
      if chcon "$_ctx" "$_tgt" 2>/dev/null; then
        return 0
      fi
      ;;
  esac
  log "WARN: could not copy SELinux context from $_ref"
  return 1
}

# 当前 $_dst 上挂的是不是我们自己的补丁（只允许卸载自己挂的东西）
mounted_by_us() {
  _dst=$1
  mount 2>/dev/null | grep -F " $_dst " | grep -qF "$WORK/"
}

# 把 work 里的补丁文件 bind 到系统路径
# $1 = 补丁副本, $2 = 系统原文件
mount_patch() {
  _src=$1
  _dst=$2
  [ -f "$_src" ] || { log "MOUNT SKIP: missing patch $_src"; return 1; }
  [ -f "$_dst" ] || { log "MOUNT SKIP: missing target $_dst"; return 1; }

  chown 0:0 "$_src" 2>/dev/null
  chmod 0644 "$_src" 2>/dev/null
  copy_context "$_dst" "$_src"

  # 只卸载我们自己的旧挂载；别人挂的一律不碰
  if mounted_by_us "$_dst"; then
    umount "$_dst" 2>/dev/null
  elif mount 2>/dev/null | grep -qF " $_dst "; then
    log "MOUNT ABORT: $_dst is mounted by something else, not touching it"
    return 1
  fi

  if mount --bind "$_src" "$_dst" 2>/dev/null; then
    log "MOUNT OK: $_src -> $_dst"
    return 0
  fi
  log "MOUNT FAIL: $_src -> $_dst"
  return 1
}

# $1 = 系统路径, $2 = 期望的补丁源
is_mounted_to() {
  _dst=$1
  _src=$2
  mount 2>/dev/null | grep -F " $_dst " | grep -qF "$_src"
}

# 结构不变量：把被改的「值」归一化后，新文件必须与原文件逐字节相同。
# 这比“行数/条目数对得上”强得多 —— 能证明补丁没有破坏 XML 结构。
xml_structure_same() {
  _new=$1
  _old=$2
  _kind=${3:-rate}
  command -v md5sum >/dev/null 2>&1 || { log "WARN: md5sum missing, skip structure check"; return 0; }
  case "$_kind" in
    rate)
      _h_new=$(sed -E 's/rateId="[^"]*"/rateId="#"/g; s/defaultRateId="[^"]*"/defaultRateId="#"/g' "$_new" 2>/dev/null | md5sum)
      _h_old=$(sed -E 's/rateId="[^"]*"/rateId="#"/g; s/defaultRateId="[^"]*"/defaultRateId="#"/g' "$_old" 2>/dev/null | md5sum)
      ;;
    anim)
      _h_new=$(sed -E 's/targetFramerate="[^"]*"/targetFramerate="#"/g' "$_new" 2>/dev/null | md5sum)
      _h_old=$(sed -E 's/targetFramerate="[^"]*"/targetFramerate="#"/g' "$_old" 2>/dev/null | md5sum)
      ;;
    vrr)
      _h_new=$(sed -E 's/"level_list_for_165"[[:space:]]*:[[:space:]]*"[^"]*"/"level_list_for_165":"#"/g' "$_new" 2>/dev/null | md5sum)
      _h_old=$(sed -E 's/"level_list_for_165"[[:space:]]*:[[:space:]]*"[^"]*"/"level_list_for_165":"#"/g' "$_old" 2>/dev/null | md5sum)
      ;;
    *) return 0 ;;
  esac
  if [ "$_h_new" = "$_h_old" ]; then
    return 0
  fi
  log "VALIDATE FAIL: $_kind structure changed beyond intended attributes"
  return 1
}

# 基本完整性：非空、根标签在、条目数没有减少
xml_basic_ok() {
  _new=$1
  _old=$2
  [ -s "$_new" ] || { log "VALIDATE FAIL: empty $_new"; return 1; }
  if ! grep -q '<refresh_rate_config\|<filter-conf' "$_new"; then
    log "VALIDATE FAIL: root tag missing in $_new"
    return 1
  fi
  _n_new=$(grep -c '<item' "$_new" 2>/dev/null)
  _n_old=$(grep -c '<item' "$_old" 2>/dev/null)
  if [ -n "$_n_old" ] && [ "$_n_new" -lt "$_n_old" ]; then
    log "VALIDATE FAIL: item count $_n_old -> $_n_new"
    return 1
  fi
  return 0
}

# 写档位前先记下原值，卸载时按原值还原（不做“删除系统设置”这种粗暴恢复）
save_orig_setting_mode() {
  case "$STATE_DIR" in
    /data/adb/modules/*/state) ;;
    *) log "FATAL: refusing state dir '$STATE_DIR'"; return 1 ;;
  esac
  [ -f "$ORIG_MODE_FILE" ] && return 0
  mkdir -p "$STATE_DIR" 2>/dev/null || return 1
  printf '%s\n' "${1:-null}" > "$ORIG_MODE_FILE"
}

restore_orig_setting_mode() {
  [ -f "$ORIG_MODE_FILE" ] || return 0
  _orig=$(cat "$ORIG_MODE_FILE" 2>/dev/null)
  rm -f "$ORIG_MODE_FILE"
  case "$_orig" in
    ''|null)
      # 原本就没有这个键：删掉我们自己写的，恢复“未设置”状态
      settings delete secure "$SETTING_KEY" 2>/dev/null
      log "restored setting: deleted (was unset before)"
      ;;
    *[!0-9]*)
      log "restore skipped: unexpected saved value '$_orig'"
      ;;
    *)
      settings put secure "$SETTING_KEY" "$_orig" 2>/dev/null
      log "restored setting: -> $_orig"
      ;;
  esac
}

# 记录固件指纹，OTA 后与上次对比：变了就打一条显眼的日志
# （补丁本身在每次开机时从新系统文件重新生成，这里只负责“让人看见换了系统”）
note_firmware() {
  case "$STATE_DIR" in
    /data/adb/modules/*/state) ;;
    *) return 1 ;;
  esac
  _fw=$(getprop ro.build.fingerprint 2>/dev/null)
  _id=$(getprop ro.build.display.id 2>/dev/null)
  [ -n "$_fw" ] || _fw="unknown"
  log "firmware: ${_id:-unknown}"
  mkdir -p "$STATE_DIR" 2>/dev/null || return 1
  if [ -f "$STATE_DIR/firmware.txt" ]; then
    _old=$(cat "$STATE_DIR/firmware.txt" 2>/dev/null)
    if [ "$_old" != "$_fw" ]; then
      log "FIRMWARE CHANGED: ${_old} -> $_fw (patches regenerated from the new files)"
    fi
  else
    log "firmware baseline recorded"
  fi
  printf '%s\n' "$_fw" > "$STATE_DIR/firmware.txt" 2>/dev/null
  return 0
}
