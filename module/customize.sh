#!/system/bin/sh
# Magisk/KernelSU 安装脚本：只做权限与提示，不生成补丁（补丁在每次开机由
# post-fs-data.sh 从设备自身文件现场生成，随固件更新自动适配）。

SKIPUNZIP=0

ui_print "- OnePlus 16 全局 165Hz (ColorOS 17)"
ui_print "- 配置层 bind mount，不改 system 分区，不碰 system_server"

# 脚本可执行
set_perm_recursive "$MODPATH" 0 0 0755 0644
set_perm "$MODPATH/post-fs-data.sh" 0 0 0755
set_perm "$MODPATH/service.sh" 0 0 0755
set_perm "$MODPATH/uninstall.sh" 0 0 0755
set_perm "$MODPATH/customize.sh" 0 0 0755

# 创建 work 目录（补丁副本落在这里，需可写）
mkdir -p "$MODPATH/work"
set_perm "$MODPATH/work" 0 0 0755

ui_print "- 开关文件: /data/adb/modules/oplus165hz/config/config.sh"
ui_print "- 日志:     /cache/oplus165hz.log"
ui_print "- 开机后建议跑一次: sh /data/adb/modules/oplus165hz/tools/verify.sh"
