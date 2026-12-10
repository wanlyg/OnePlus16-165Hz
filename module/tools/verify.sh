#!/system/bin/sh
# 一键自检：补丁是否挂上、当前档位、当前实际刷新率。
# 用法（root）: sh /data/adb/modules/oplus165hz/tools/verify.sh

MODDIR=${0%/*}/..
. "$MODDIR/common/util.sh"

echo "== 1. 补丁挂载状态"
mount | grep 'oplus165hz/work' || echo "  (没有挂载任何补丁)"

echo
echo "== 1b. 目标路径上的挂载来源（check 是否被别的模块/overlay 盖住）"
for f in /my_product/etc/refresh_rate_config.xml \
         /my_product/etc/sys_dynamic_frame_config.xml \
         /my_product/etc/oplus_vrr_config.json; do
  line=$(mount | grep -F " $f " | head -1)
  if [ -n "$line" ]; then
    echo "  $f <- $line"
  else
    echo "  $f <- (原生文件)"
  fi
done

echo
echo "== 2. 设置档位 (oplus_customize_screen_refresh_rate, 7=165 8=极速)"
settings get secure oplus_customize_screen_refresh_rate

echo
echo "== 3. 显示模式 (mActiveModeId / mActiveRenderFrameRate)"
dumpsys display 2>/dev/null | grep -m2 -E 'mActiveModeId=|mActiveRenderFrameRate='

echo
echo "== 4. SurfaceFlinger 当前刷新率"
dumpsys SurfaceFlinger --latency 2>/dev/null | head -3
dumpsys SurfaceFlinger 2>/dev/null | grep -m5 -E 'activeMode|DesiredDisplayModeSpecs|render:'

echo
echo "== 5. 固件与补丁内容（升级系统后先看这里）"
echo "  固件: $(getprop ro.build.display.id 2>/dev/null)"
echo "  指纹: $(getprop ro.build.fingerprint 2>/dev/null)"
echo "  模块记录的基线: $(cat "$STATE_DIR/firmware.txt" 2>/dev/null || echo '(无)')"
if [ -f /my_product/etc/refresh_rate_config.xml ]; then
  echo "  表版本: $(sed -n 's/.*<refresh_rate_config version="\([^"]*\)".*/\1/p' /my_product/etc/refresh_rate_config.xml | head -1)"
  echo "  defaultRateId: $(sed -n 's/.*defaultRateId="\([^"]*\)".*/\1/p' /my_product/etc/refresh_rate_config.xml | head -1)"
  echo "  rateId 以 7(165) 结尾的条目: $(grep -c 'rateId="[^"]*-7"' /my_product/etc/refresh_rate_config.xml 2>/dev/null)"
  echo "  rateId 以 3(120) 结尾的条目: $(grep -c 'rateId="[^"]*-3"' /my_product/etc/refresh_rate_config.xml 2>/dev/null)"
fi

echo
echo "== 6. 日志尾部"
tail -n 20 /cache/oplus165hz.log 2>/dev/null || echo "  (无日志)"

echo
echo "提示：切到目标应用、滑动几下再执行本脚本，才能看到该应用实际跑的刷新率。"
