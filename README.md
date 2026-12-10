# OnePlus 16 全局 165Hz（ColorOS 17）

![module](https://img.shields.io/badge/module-v0.1.4-blue)
![device](https://img.shields.io/badge/device-OnePlus%2016%20%2F%20PYB110-green)
![os](https://img.shields.io/badge/ColorOS-17.0.1.201%28CN01%29-orange)
![type](https://img.shields.io/badge/type-Magisk%20%2F%20KernelSU%20%2F%20APatch-lightgrey)
![license](https://img.shields.io/badge/license-MIT-green)

一加16（PYB110）在 ColorOS 17 上的**配置层**全局 165Hz 模块：不改分区、不碰 system_server、不用 LSPosed，卸载即恢复。

> 只针对一加16 / ColorOS 17 的刷新率配置表。别的机型（包括一加15）**不要刷**，表格式和 rateId 语义都不一样。

---

## 这个模块解决什么问题

一加16 官方宣传「全局 165Hz」，设置里也确实有 165 档，实测面板也能跑到 165。但真机 dump 显示有两处把帧率压在 120：

**1）应用配置表里，绝大多数应用在高刷档只给到 120**

`/my_product/etc/refresh_rate_config.xml` 共 2364 条 `<item>`，其中 2193 条带 `rateId`，每条的 5 列分别是 `auto / 90 / 60 / 120 / 高刷档`：

| 列 | 原厂分布 |
|---|---|
| 第 4 列（120 档） | 1×201、2×535、**3×1250**、4×1、7×52、8×154 |
| 第 5 列（高刷档） | 1×196、2×535、**3×1175**、4×1、**7×132**、8×154 |

也就是说：**只有 132 条应用配置真正被映射到 165，1175 条仍然映射到 120**。这就是「开了 165，切到很多应用还是 120」的直接原因。

**2）动画场景的生成帧率被写死成 120**

`/my_product/etc/sys_dynamic_frame_config.xml` 里 108 条场景（列表滑动、转场、输入法、fling…）全部是 `targetFramerate="120"`。面板在 165，动画也只按 120 生成。

模块就是把这两处的目标值改到 165，**保留**视频/音乐的低帧策略、以及游戏的 185 极速策略。

---

## 工作原理

不做任何「Hook 系统服务」的事，只做两件事：

```text
开机 post-fs-data
        │
        ├─ 读 /my_product/etc/refresh_rate_config.xml  ──► sed 改 rateId/defaultRateId
        ├─ 读 /my_product/etc/sys_dynamic_frame_config.xml ──► sed 改 targetFramerate
        │
        ├─ 校验：根标签 / 条目数 / 「归一化后与原文件逐字节相同」
        │        （证明只改了目标属性，没有破坏 XML 结构）
        │
        └─ mount --bind 补丁副本 → 覆盖 /my_product/etc 原文件（仅本次开机）
```

关键点：

- **补丁每次开机现场生成**，不随包发死表 —— 固件升级后自动适配新文件。
- **校验不过就放弃挂载**，系统保持原厂状态，不会把显示配置改坏。
- bind mount 只存在于运行时，**重启即消失**，不写 `/my_product`（该分区是 erofs 只读），也不会让 OTA 的完整性校验失败。
- 想关掉：把开关置 0 或删模块，重启后完全回到原厂。

---

## 支持范围

| 项 | 值 |
|---|---|
| 机型 | 一加16（`PYB110`，国行） |
| 系统 | ColorOS 17，实测固件 `PYB110_17.0.1.201(CN01)` |
| Root | Magisk / KernelSU / APatch 均可 |
| 面板模式 | 1272×2772 → modeId 5 是 165Hz；1080×2354 → modeId 11 是 165Hz；两块表都另有 185Hz |

已知不适用：

- 一加15 / 其它 OPPO / realme 机型（rateId 表列数不同：一加15 是 4 列）。
- OxygenOS / 国际版（未验证，表内容可能不同）。
- 没有 165Hz 面板模式的机型。

---

## 安装

前置条件：

1. 手机已 root（Magisk / KernelSU / APatch）。
2. 系统设置里能把刷新率选到 **165**（档位值 7）—— 模块不负责「造出 165」，只负责让应用真的用上 165。
3. 能进救援模式（Magisk 音量下键安全模式，或 recovery），第一次刷建议先确认这一点。

步骤：

1. 从 [Releases](https://github.com/wanlyg/OnePlus16-165Hz/releases) 下载 `oplus165hz-v0.1.4.zip`。
2. 在模块管理器里刷入，重启。
3. 设置 → 显示 → 屏幕刷新率，确认选的是 **165**（不是「极速」185）。
4. 跑一次自检（见下）。

首次开机后可以看日志确认：

```sh
su -c 'tail -n 40 /cache/oplus165hz.log'
```

正常应该能看到：

```text
refresh_rate_config: version=20261030 rateId-entries=2193
refresh_rate_config: mounted, rateId-165=1302 rateId-120=0
```

---

## 开关（`/data/adb/modules/oplus165hz/config/config.sh`）

改完**重启生效**。

| 开关 | 默认 | 作用 |
|---|---|---|
| `PATCH_RATEID_120_TO_165` | `1` | 把 `rateId` 里值为 `3`(120) 的列改成 `7`(165)；不动 `1/2/4/8` |
| `PATCH_DEFAULT_AUTO_165` | `1` | 改 `<config defaultRateId>` 兜底档 → `7-1-2-7`。**新装应用、未收录包名靠这一项** |
| `PATCH_ANIM_165` | `1` | 动画 `targetFramerate` 120 → 165 |
| `FORCE_SETTING_MODE_165` | `0` | 开机把设置档位写成 7（写前记原值，卸载时还原） |
| `PATCH_VRR_LEVEL165` | `0` | 改 `oplus_vrr_config.json` 的 `level_list_for_165`（实验项，暂不建议开） |
| `LOG_FILE` | `/cache/oplus165hz.log` | 日志路径 |

为什么兜底档必须开：表里没有对应 `<item>` 的应用（包括**后装的新应用**）不会报错，而是走 `<config defaultRateId>`。原厂 auto 档兜底是 `1`(90Hz)，不改的话新装应用在自动档只有 90Hz。

---

## 验证

```sh
su -c 'sh /data/adb/modules/oplus165hz/tools/verify.sh'
```

输出分 6 段：

| 段 | 看什么 |
|---|---|
| 1 | 补丁是否挂上（`mount \| grep oplus165hz/work`） |
| 1b | 三个目标路径上的挂载来源，确认没被别的模块/overlay 盖住 |
| 2 | 设置档位（7=165，8=极速） |
| 3 | `mActiveModeId` / `mActiveRenderFrameRate` |
| 4 | SurfaceFlinger 的当前刷新率 |
| 5 | 固件、基线指纹、表版本、`defaultRateId`、165/120 条目数 |
| 6 | 日志尾部 |

**注意**：`dumpsys` 反映的是「当前前台」。要验证某个应用，先切到它、滑动几下，再跑脚本。

建议的逐项测试清单：

- [ ] 桌面左右滑、打开抽屉
- [ ] 设置里上下滚
- [ ] 微信 / QQ 聊天列表滑动
- [ ] 浏览器滚动
- [ ] 抖音 / B站（预期仍是低帧，属正常）
- [ ] 相机取景（预期有自己的策略）
- [ ] 游戏（预期 185 或游戏自身帧率）
- [ ] 指纹解锁、下拉控制中心、多任务

---

## 系统更新（OTA）后

**能用**，因为补丁是每次开机从新系统文件重新生成的。

自动跟随：配置内容、条目增减、应用列表、`rateId` 数值、动画帧率值。

会「失效但不搞坏系统」的情况：

| 变化 | 日志关键字 |
|---|---|
| 属性名/列数/引号风格变了 | `no value matched (format changed?)` |
| 配置文件路径变了 | `not present, skip` |
| `rateId` 语义变了（7 不再是 165） | `mounted, rateId-165=N` 正常，但实测不是 165 —— 需要更新模块 |

v0.1.4 起每次开机会记录固件指纹，换系统会打一条 `FIRMWARE CHANGED: 旧 -> 新`。

OTA 常识：

- A/B OTA 后 `/data` 里的模块还在，但 **root 会掉**，需要重新 patch boot；root 恢复后模块照常工作。
- 跨大版本（17 → 18）风险最高：建议先把开关全置 0 或删模块，升级后抓一份新 dump 再决定。

---

## 与其它模块的兼容性

| 模块 | 关系 |
|---|---|
| **Mountify** | 兼容。Mountify 只接管「模块目录里有 `system/`」的模块并 overlay 到 `/system`；本模块没有 `system/`，且带了 `skip_mount` / `skip_mountify` 标记，两者路径不重叠 |
| **LSPosed 刷新率模块**（Refresh165、Screen Tuner 等） | **不要同时开**。它们 Hook `OplusRefreshRatePolicyImpl` 的最终出口，会和本模块的配置表叠加，行为难以预测 |
| 其它改 `refresh_rate_config.xml` 的模块 | 冲突（同路径 bind mount）。只能留一个 |
| 改 `peak_refresh_rate` / `min_refresh_rate` 的脚本 | 一般不冲突，但可能互相覆盖，建议只留一个 |
| 温控类模块 | 不冲突；本模块不绕温控 |

> 可检测性提醒：bind mount 会出现在 `/proc/mounts`，来源路径含模块 ID。如果目的是躲银行/反作弊检测，这条记录比 Mountify 的 overlay 更显眼。

---

## 目录结构

```text
module/                        模块本体（打包进 zip 的内容）
├── module.prop                模块信息
├── customize.sh               安装脚本（权限、提示）
├── post-fs-data.sh            生成补丁 + 校验 + bind mount
├── service.sh                 boot 后补挂、可选写档位、自检记录
├── uninstall.sh               按原值还原设置、清理 work/state
├── common/util.sh             日志 / 挂载 / 校验 / 固件指纹
├── config/config.sh           用户开关
├── tools/verify.sh            一键自检
├── tools/collect.sh           重新抓 dump（不修改任何东西）
├── skip_mount                 KernelSU/APatch 挂载跳过标记
├── skip_mountify              Mountify 跳过标记
└── META-INF/...               Magisk 安装入口

tools/build.ps1                打包 zip
ANALYSIS.md                    真机 dump 的完整分析
AUDIT.md                       破坏性命令审计报告
CHANGELOG.md                   更新记录
```

---

## 从源码构建

需要 Windows + PowerShell（Windows PowerShell 5.1 或 PowerShell 7 均可）：

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\tools\build.ps1
# 产物：build/oplus165hz-v0.1.4.zip
```

脚本会：

- 从 `module/module.prop` 读 `id` / `version` 生成文件名；
- 校验 id/version 字符白名单，并确认输出路径在 `build/` 内；
- 按目录结构打包全部 13 个文件。

> 改 `module/` 下任何脚本后记得重新打包；`.gitattributes` 已确保 `.sh` 入库为 LF（CRLF 会让 Android 的 `sh` 报 bad interpreter）。

---

## 排障

**完全不生效**

1. `tail -n 40 /cache/oplus165hz.log`，看有没有 `MOUNT OK`。
2. 有 `MOUNT FAIL` → 检查 SELinux 上下文是否复制成功（日志里的 `WARN: could not copy SELinux context`）。
3. 有 `no value matched (format changed?)` → 固件改了表格式，需要更新模块（把 `collect.sh` 抓的 dump 提 issue）。
4. 没有挂载记录 → 模块没被识别，确认 `/data/adb/modules/oplus165hz/` 存在且没有 `disable` 文件。

**只对部分应用有效**

先确认这些应用在表里的第 4/5 列是什么。原厂把视频/音乐压到 90/60（第 4 列 `1`/`2`），本模块**故意不动**这些。想连视频一起拉 165，属于另一个取舍（会有 pulldown 抖动）。

**卡开机 / 黑屏**

1. 长按音量下键进 Magisk 安全模式（模块会被禁用）。
2. 或进 recovery，删除 `/data/adb/modules/oplus165hz`。
3. 重启后跑一次 `collect.sh`，把 dump 提 issue。

本模块的所有校验都是「失败就保持原厂」，如果真卡开机，大概率是厂商解析器对语义非法的配置报错 —— 请务必保留 dump 以便定位。

**升级系统后失效**

见上面「系统更新（OTA）后」，把日志里的 `FIRMWARE CHANGED` 和新 dump 一起提。

---

## 安全性与可逆性

- 不修改 `/system`、`/my_product` 等分区文件，只做 bind mount。
- 不写 `persist.*` 属性，不关 SELinux，不绕温控，不 reboot 用户设备。
- 唯一的系统状态写入是「可选的档位设置」，写前存原值、卸载按原值还原。
- 完整审计（每条命令的作用与风险）见 [AUDIT.md](AUDIT.md)。

---

## 已知限制

- 不绕温控：`thermalLimit=47`、`appSwitchBoostMaxTemperature=47` 保持原厂，高温照旧降频。
- 不动 185（极速）与视频的 90/60 策略。
- 不动 `frtc_capability`（游戏 FRTC 上限），`PATCH_VRR_LEVEL165` 仍是实验项。
- 静态配置无法表达「未知应用如果是视频就压回 60」这类运行时判断；需要那层逻辑只能上 LSPosed。
- 面板 165 ≠ 应用渲染 165：应用只画 60 帧时强制 165 只是重复帧，更费电。

---

## 更新记录

见 [CHANGELOG.md](CHANGELOG.md)。当前 [v0.1.4](https://github.com/wanlyg/OnePlus16-165Hz/releases/tag/v0.1.4)。

---

## 致谢

思路与 hook 点参考（本模块只用了其中的配置层结论，没有复用代码）：

- [Refresh165](https://github.com/wanwei1028/Refresh165) — ColorOS 17 的 rateId 语义与厂商类清单
- [OnePlus15-165HZ](https://github.com/barsikus007/OnePlus15-165HZ) — `refresh_rate_config.xml` 的 bind mount 做法
- [Screen-Tuner](https://github.com/MaZaGnGy/Screen-Tuner) — per-app 与 LTPO 策略参考

---

## 许可证

[MIT](LICENSE) © 2026 wanlyg

可以自由使用、修改、分发（包括商用），保留版权声明即可。二次分发或移植到其它机型时，欢迎开 issue 说一声，方便别人找到上游。

---

## 免责声明

刷机有风险。模块虽然做了校验与回退设计，但仍可能导致开机异常。请自行备份、确认能进安全模式，并承担相应后果。作者不对任何设备损坏、数据丢失或保修失效负责。
