# OnePlus 16 / ColorOS 17 全局 165Hz Magisk 模块

真机：**PYB110（一加16 国行）**，固件 **PYB110_17.0.1.201(CN01)**，Android 17 / ColorOS 17。

当前状态：**v0.1.2 已生成并可刷入**（`build/oplus165hz-v0.1.2.zip`），属于配置层补丁，不改 system 分区、不碰 system_server。破坏性命令审计见 [AUDIT.md](AUDIT.md)。

## 结论先行（基于 `dump/165dump/` 真机文件）

- 165Hz 面板模式确实存在：`Display.Mode.modeId = 5`（1272×2772）/ `11`（1080×2354）；系统采集时已跑在 165。
- 但 `refresh_rate_config.xml` 里 **2193 条应用配置中只有 132 条在「高刷档」映射到 165**，1175 条仍映射到 120 —— 这是「开了 165，很多应用还是 120」的直接原因。
- `sys_dynamic_frame_config.xml` 里 **所有动画场景的 `targetFramerate` 都是 120**（滑动、转场、输入法、fling），这是 UI 不够 165 的第二处根因。
- 154 个游戏是 `8-1-2-8-8`，走 **185（极速）**；视频/音乐类被原厂压到 90/60。本模块 v0.1 不动这些。

完整分析见 [ANALYSIS.md](ANALYSIS.md)。

## 模块做什么

| 开关 | 默认 | 作用 |
|---|---|---|
| `PATCH_RATEID_120_TO_165` | 1 | `rateId` 里值为 `3`(120) 的档位改成 `7`(165)；不动 `1/2/4/8` |
| `PATCH_DEFAULT_AUTO_165` | 1 | 改 `<config defaultRateId>` 兜底档 → `7-1-2-7`（**新装应用靠它**） |
| `PATCH_ANIM_165` | 1 | 动画 `targetFramerate` 120 → 165 |
| `FORCE_SETTING_MODE_165` | 0 | 开机把设置档位写成 7 |
| `PATCH_VRR_LEVEL165` | 0 | 改 `level_list_for_165`（v0.2 再用） |

补丁文件在**每次开机时**从设备现有文件现场生成，固件升级后自动适配；校验不通过就放弃挂载、保持原厂。

## 新安装的应用怎么办

这是配置层方案的关键点，答案在 `refresh_rate_config.xml` 的 `<config>`：

```xml
<config defaultRateId="1-1-2-3" ... />   <!-- 原厂 -->
<config defaultRateId="7-1-2-7" ... />   <!-- 本模块 -->
```

- 表里没有对应 `<item>` 的应用（**包括后装的新应用**）不会报错，而是走这个**兜底档位**：4 列依次是 auto / 90 / 60 / 120 四档的默认值。
- 原厂 auto 档兜底是 `1`(90Hz) → 所以新装应用在自动档只有 90Hz，这也是为什么必须打开 `PATCH_DEFAULT_AUTO_165`。
- 改成 `7-1-2-7` 后：自动档 = 165、90 档 = 90、60 档 = 60、120 档 = 165。**新装应用不需要重启、也不需要加条目**，装上就是 165（配置在开机时已加载进 system_server，兜底值对所有未收录包名生效）。
- 同理，卸载过的应用再装、或者改了包名的马甲包，都自动落在这条兜底上。

反过来说：如果某个新应用装上后不是 165，说明它被 **表内已存在但你没注意的条目**（比如 `com.tencent.mm` 的微信小游戏 activity 级条目）或者云端下发的应用列表覆盖了，这时候才需要单独立条目。

## 目录

```text
module/                  # 模块本体（build.ps1 打包内容）
  module.prop
  customize.sh           # 安装脚本
  post-fs-data.sh        # 生成补丁 + bind mount
  service.sh             # boot 后补挂、可选写档位、自检
  uninstall.sh
  common/util.sh         # 日志/挂载/校验
  config/config.sh       # 用户开关
  tools/verify.sh        # 一键自检（挂载/档位/实际帧率/日志）
  tools/collect.sh       # 重新抓 dump
  META-INF/...           # Magisk 安装入口
tools/build.ps1          # 打包 zip
ANALYSIS.md              # 真机文件分析
dump/165dump/            # 本次抓取的原始材料
build/                   # zip 与参考补丁产物
```

## 安装

1. 刷 `build/oplus165hz-v0.1.2.zip`（Magisk / KernelSU 均可）。
2. 重启。
3. 确认设置里刷新率选的是 **165**（档位 7）。

## 验证

```sh
su -c 'sh /data/adb/modules/oplus165hz/tools/verify.sh'
```

要点：**切到目标应用、滑动几下再跑**，看 `mActiveRenderFrameRate`；只跑一次只能看到当前前台。

日志：`/cache/oplus165hz.log`。

## 回退

- 关开关：改 `config/config.sh` 里的 `=1` 为 `=0`，重启。
- 完整卸载：管理器里删除模块并重启，`uninstall.sh` 会清掉 work 目录与写入的档位。

## 与 Mountify / 其它挂载类模块的兼容性

结论：**可以共存**，因为两者挂的不是同一层。

- Mountify 是 OverlayFS 元模块，只处理「模块目录里有 `system/`」的模块，把这些文件 overlay 到 `/system`（以及 `system/product` 这类映射）。**本模块没有 `system/` 目录**，所以 Mountify 不会接管它，也不会与它抢同一路径。
- 本模块是在 `post-fs-data` 里 `mount --bind` 单个文件到 `/my_product/etc/*`。`/my_product` 不是 `/system`，两者不重叠，谁先谁后都没有影响。
- 模块里放了 `skip_mount` / `skip_mountify` 两个标记文件，明确告诉 KernelSU/APatch/Mountify 不要走挂载流程（本模块本来也无需被挂载）。删掉这两个文件不影响功能。

真正需要注意的是**可检测性**，而不是兼容性：

- bind mount 会出现在 `/proc/mounts` 里，来源路径带模块 ID（`/data/adb/modules/oplus165hz/work/...`）。如果你的目的是躲检测（银行/反作弊），这个条目比 Mountify 的 overlay 更显眼；Mountify 只负责它自己那块，不会隐藏本模块的挂载。
- 如果哪天想更隐蔽，可以把补丁文件放到一个与模块无关的通用路径（例如 `/dev/xxx` 之类的临时目录），或者改成把补丁写进 Mountify 能覆盖的分区——但对 `/my_product` 静态配置这条路，bind mount 是最直接的做法。

## 系统更新（OTA）后还能用吗

**能，设计上就是为升级准备的**：补丁不在包里写死，而是**每次开机从当前系统自己的文件重新生成**，再用结构校验确认只改了目标属性。所以 OTA 改了配置内容、加了新应用、调了 `rateId` 值，模块下次开机会跟着新文件走。

自动适配的部分：

| 变化 | 结果 |
|---|---|
| `/my_product/etc/*.xml` 内容、条目增减、应用列表更新 | 自动跟随（每次开机重新生成） |
| `rateId` 数值变化（例如某应用从 120 改 144） | 只把 `3`(120) 改 `7`，其它值原样保留 |
| 新增/删除应用 | 新应用落在兜底档（`defaultRateId`），已被我们改成 `7-1-2-7` |
| 动画 `targetFramerate` 数值 | 只把 `120` 改成 `165`，别的值不动 |

**不会**自动适配、需要更新模块的情况（都是「失效但不搞坏系统」）：

| 变化 | 表现 | 日志关键字 |
|---|---|---|
| 属性名/格式变了（`rateId` 改名、列数变 6、换单引号） | 一个都没匹配到 → 放弃挂载，保持原厂 | `no value matched (format changed?)` |
| 配置路径变了（文件挪走 / `/my_product` 改名） | 找不到文件 → 跳过 | `not present, skip` |
| 165 的 `rateId` 语义变了（`7` 不再是 165） | **能改但效果不对**，这条最关键 | `mounted, rateId-165=...` 数字正常但实际不是 165 |
| 档位设置键换了 | 只影响可选的 `FORCE_SETTING_MODE_165` | — |

v0.1.4 起，每次开机会把固件指纹写进 `/data/adb/modules/oplus165hz/state/firmware.txt`；换了系统会打一条：

```
FIRMWARE CHANGED: OnePlus/PYB110/...:17/... -> OnePlus/PYB110/...:18/...
```

同时日志会记下原厂表版本和条目数（`version=20261030 rateId-entries=2193`）以及挂载后的统计（`mounted, rateId-165=1307 rateId-120=0`）——升级后对比这几个数就知道有没有生效。

升级后自检（3 条命令）：

```sh
su -c 'tail -n 40 /cache/oplus165hz.log'          # 看有没有 FIRMWARE CHANGED / no value matched
su -c 'sh /data/adb/modules/oplus165hz/tools/verify.sh'   # 看表的版本、165/120 条目数、实际帧率
su -c 'sh /data/adb/modules/oplus165hz/tools/collect.sh'  # 有问题就重新抓 dump，我来改模块
```

OTA 本身的两点常识：

- A/B OTA 后 `/data` 里的模块还在，但 **root 会掉**，需要重新 patch boot；恢复 root 后模块照常工作，不用重刷模块。
- 跨大版本（ColorOS 17 → 18）风险最高，建议先关掉模块再升级（把 `config.sh` 里的开关置 0 或删模块），升完抓一份新 dump 再决定。

## 已知边界

- 温控（`thermalLimit=47`、`appSwitchBoostMaxTemperature=47`）不绕过，高温仍会降频。
- 游戏仍是 185，视频仍是 90/60；要改是单独的取舍。
- 面板能力 165 ≠ 应用渲染 165；应用自身只画 60 帧时强制 165 只是重复帧。

## 下一步

1. 实机验证 v0.1 是否真的把 120 的应用拉到 165（`verify.sh` + 逐应用记录）。
2. 根据结果决定是否需要 LSPosed 兜底（`OplusRefreshRatePolicyImpl` 最终 mode 出口、`OplusRefreshRateCore$Vote`、`startAppSwitchBoost`）。
3. v0.2 再考虑 `frtc_capability` / `level_list_for_165` / 逐应用白名单。

## 原对话要点（沿用）

- 仅改 `peak_refresh_rate` / `min_refresh_rate` 不够，ColorOS 私有层会覆盖。
- rateId 语义：`1=90 2=60 3=120 4=144 7=165 8=185`（本机已按 `getRefreshRateById` 标定口径核对，与一加15 一致，但 modeId 必须按机型查）。
