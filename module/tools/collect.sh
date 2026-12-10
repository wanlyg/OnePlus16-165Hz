#!/system/bin/sh
# 收集诊断材料（不修改任何东西）。root 运行：
#   sh collect.sh            -> /sdcard/165dump
OUT=/sdcard/165dump
mkdir -p "$OUT" 2>/dev/null

# 1) 刷新率相关配置
for f in \
  /my_product/etc/refresh_rate_config.xml \
  /my_product/etc/oplus_vrr_config.json \
  /my_product/etc/sys_dynamic_frame_config.xml \
  /my_product/etc/sys_multiwindow_frame_config.xml
do
  [ -f "$f" ] && cp -f "$f" "$OUT/" 2>/dev/null
done
ls /my_product/etc > "$OUT/my_product_etc.txt" 2>/dev/null
find /my_product/etc -maxdepth 2 -type f \
  \( -iname '*refresh*' -o -iname '*vrr*' -o -iname '*frame*' -o -iname '*display*' \) \
  > "$OUT/file_list.txt" 2>/dev/null

# 2) 显示与合成器状态
dumpsys display > "$OUT/display.txt" 2>/dev/null
dumpsys SurfaceFlinger > "$OUT/surfaceflinger.txt" 2>/dev/null

# 3) 当前设置值（settings list 在部分 ROM 上会失败，逐个 get 更稳）
{
  echo "oplus_customize_screen_refresh_rate=$(settings get secure oplus_customize_screen_refresh_rate 2>&1)"
  echo "peak_refresh_rate=$(settings get system peak_refresh_rate 2>&1)"
  echo "min_refresh_rate=$(settings get system min_refresh_rate 2>&1)"
  echo "low_power_refresh_rate=$(settings get system low_power_refresh_rate 2>&1)"
  echo "user_refresh_rate=$(settings get system user_refresh_rate 2>&1)"
} > "$OUT/settings_values.txt"

# 4) 机型与固件
{
  getprop ro.product.model
  getprop ro.build.display.id
  getprop ro.build.version.incremental
  getprop ro.build.version.release
  getprop ro.build.fingerprint
  echo "magisk=$(magisk -V 2>/dev/null)"
} > "$OUT/model.txt" 2>/dev/null

# 5) 当前前台应用 + 该应用刷新率（切到目标应用后再跑一次最有用）
dumpsys activity activities 2>/dev/null | grep -m3 -E 'mResumedActivity|topResumedActivity' > "$OUT/foreground.txt"
dumpsys display 2>/dev/null | grep -m1 'mActiveRenderFrameRate=' >> "$OUT/foreground.txt"

mount | grep -E 'my_product|oplus165hz' > "$OUT/mount.txt" 2>/dev/null

echo "done -> $OUT"
