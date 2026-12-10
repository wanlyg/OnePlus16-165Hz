# 一加16（PYB110）刷新率配置分析

数据来源：`dump/165dump/`（2026-11-30 抓取，固件 PYB110_17.0.1.201(CN01)，Android 17 / ColorOS 17）。

## 1. 机型与固件

| 项 | 值 |
|---|---|
| 型号 | PYB110（一加16 国行） |
| 固件 | `PYB110_17.0.1.201(CN01)` |
| 编译 | `CP2A.260605.016` / `C.3601857-f47121-f4775e` |
| 指纹 | `OnePlus/PYB110/OP64E1L1:17/...:user/release-keys` |

## 2. 面板模式（`dumpsys display`）

分辨率 1272×2772（默认）与 1080×2354（两套 mode 表）：

| modeId | 1272 宽 | modeId | 1080 宽 |
|---|---|---|---|
| 1 | 60.000004 | 7 | 60.000004 |
| 2 | 90.0 | 8 | 90.0 |
| 3 | 120.00001（默认模式） | 9 | 120.00001 |
| 4 | 144.00002 | 10 | 144.00002 |
| **5** | **165.0** | **11** | **165.0** |
| 6 | 185.00002 | 12 | 185.00002 |

关键点：

- 165Hz 的 `Display.Mode.modeId = 5`（1272 宽）/ `11`（1080 宽），与一加15 相同，但不能硬编码，需按 fps 反查。
- `supportedRefreshRates` 里同时有 **185Hz**：本机有「极速」档，面板能力上限 185。
- 抓取瞬间 `mActiveModeId=5`、`mActiveRenderFrameRate=165.0`，即采集时系统已经跑在 165Hz（用户已开 165 档）。
- `mDesiredDisplayModeSpecs`：`baseModeId=5`，render 范围 `(0.0, 165.0)`，说明当前上限就是 165。

## 3. `/my_product/etc/refresh_rate_config.xml`

```xml
<config defaultRateId="1-1-2-3" maxrefreshsettings="3"
        disableViewOverrideDefault="false" enableAppSwitchBoost="true"
        appSwitchBoostType="2" appSwitchBoostMaxTemperature="47"
        inputMethodLowRate="false" enableFodHighRate="true" />
```

- 只有 **1 个 `<config>`**，`<item>` 共 2364 条（其中 2193 条带 `rateId`）。
- `config` 的 `defaultRateId` 是 **4 列**：auto / 90 / 60 / 120。
- `item` 的 `rateId` 是 **5 列**：auto / 90 / 60 / 120 / 「高刷档（144/165/185）选择」。
  第 5 列是本代新增，一加15 的 4 列模板不能照抄。
- 值的语义（与 rateId 映射一致）：`1=90Hz 2=60Hz 3=120Hz 4=144Hz 7=165Hz 8=185Hz`。
- **没有通配条目**（没有 `package="*"`，也没有空 package）。没被收录的应用 —— 包括后装的新应用 —— 全部落到 `<config defaultRateId>` 这个兜底档位。这是「新装应用怎么配」的唯一答案。
- 另有 4 条只有 `disableViewOverride` 的 `<item>`（`com.guandan*`），以及大量 **activity 级**条目（`package="com.tencent.mm" activity=".../AppBrandUI0"`），它们会覆盖包级配置。

列值分布（2193 条）：

| 列 | 分布 |
|---|---|
| 第 1 列 auto | 1×1217, 2×538, 3×231, 4×1, 7×52, 8×154 |
| 第 2 列 90 | 1×1628, 2×565 |
| 第 3 列 60 | 2×2193（恒为 60） |
| 第 4 列 120 | 1×201, 2×535, 3×1250, 4×1, 7×52, 8×154 |
| 第 5 列 高刷 | 1×196, 2×535, 3×1175, 4×1, 7×132, 8×154 |

由此得到本项目最关键的结论：

- **只有 132 个应用在高刷档被映射到 165（7）**，而 **1175 个应用仍是 120（3）**。这就是「开了 165，很多应用/场景还是 120」的直接原因。
- 196 个应用第 5 列是 `1`（90），535 个是 `2`（60）：视频、音乐、直播类被明确压低，属于原厂策略。
- 154 个应用三列全是 `8`（`8-1-2-8-8`），全部是游戏（和平精英、王者、CODM、原神、MC 等）：游戏走 **185（极速）**，不经过 165。

## 4. `/my_product/etc/sys_dynamic_frame_config.xml`

- `<thermalLimit>47</thermalLimit>`；`<common>` 下 108 条 `<item>` 控制「动态帧率」场景。
- 全部 `targetFramerate="120"`，`enableEndLowRate` / `enableBreakAppRate60` / `enableBreakAppRate90` 控制是否允许回落到 60/90。
- 含义：滑动、转场、输入法进入退出（type 20103）、列表 fling（10003）等动画，目标帧率被写死 **120**。即便面板在 165，动画也按 120 生成 → 这是「UI 不够 165」的第二处根因。

## 5. `oplus_vrr_config.json`

23 个顶层对象，关键项：

- `[16]`：`frtc_capability=120`、`level_list_for_165="1-2-3"`、`level_threshold_for_165="600-214"`、`touch_frame_change=true`，`blacklist=["com.android.systemui","com.android.launcher"]`。
- `[9] frtc`、`[12] refreshrate_director`、`[5] game_list`（游戏逐条 fps 表）。

即：165 档的 FRTC 分级表只到 3（120），需要时（v0.2）再扩到 7。`blacklist` 把 SystemUI 和桌面排除在 touch-frame-change 之外。

## 6. 结论：v0.1 模块该改什么

| 目标 | 手段 | 文件 |
|---|---|---|
| 让原本 120 的应用/场景在 165 档跑 165 | `rateId` 第 4/5 列 `3 → 7` | refresh_rate_config.xml |
| 让滑动/转场/输入法动画按 165 生成 | `targetFramerate 120 → 165` | sys_dynamic_frame_config.xml |
| 保留视频低帧、游戏 185、LTPO | 不动 `1/2/4/8` 列值 | 同上 |

不改、也不建议 v0.1 改的东西：

- `maxrefreshsettings`：本机 Settings 已经能选 165，改了意义不明且有风险。
- `thermalLimit=47` 与 `appSwitchBoostMaxTemperature=47`：温控是安全边界，先别绕。
- `frtc_capability`：影响游戏 FRTC，等实机验证再做。

## 7. 待补的验证数据

`settings list` 在抓取时失败（`Failed transaction`），所以缺当前档位值。请补：

```sh
settings get secure oplus_customize_screen_refresh_rate
settings get system peak_refresh_rate
settings get system min_refresh_rate
```

以及：切到「微信 / 抖音 / B站 / 相机 / 和平精英」各跑一次
`sh /data/adb/modules/oplus165hz/tools/verify.sh`，记录实际 `mActiveRenderFrameRate`。
