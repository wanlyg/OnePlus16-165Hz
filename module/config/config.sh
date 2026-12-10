# OnePlus 16 全局 165Hz —— 用户开关
# 修改后重启生效。

# 1 = 把 refresh_rate_config.xml 里值为 3(120Hz) 的档位改成 7(165Hz)
#     影响：120 档、以及「高刷/极速」档下原本被钉在 120 的 2193 条应用配置
#     不动：1=90 / 2=60 / 4=144 / 8=185（视频低帧、游戏极速保持原样）
PATCH_RATEID_120_TO_165=1

# 1 = 改 <config defaultRateId>：这是「没被表收录的应用」的兜底档位
#     改成 7-1-2-7（auto=165 / 90=90 / 60=60 / 120=165）
#     ★ 新安装的应用没有自己的 <item>，走的就是这个兜底，所以这一项必须开，
#       否则新装应用在自动档只会拿到原厂的 90Hz。
PATCH_DEFAULT_AUTO_165=1

# 1 = 把 sys_dynamic_frame_config.xml 的动画目标帧率 120 改成 165
#     影响：列表滑动/转场/输入法这类动态帧率场景可以跑满 165
PATCH_ANIM_165=1

# 1 = 开机后把「屏幕刷新率」设置强制写成 7(165)；0 = 不碰用户设置
FORCE_SETTING_MODE_165=0

# 1 = 把 oplus_vrr_config.json 的 level_list_for_165 改成 "1-2-3-7"
#     让 165 档的 FRTC 分级表包含 165（v0.2 再开）
PATCH_VRR_LEVEL165=0

# 日志路径
LOG_FILE=/cache/oplus165hz.log
