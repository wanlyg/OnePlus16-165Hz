# 破坏性命令审计（v0.1.2）

审计范围：`module/` 全部脚本 + `tools/build.ps1`。逐条检查所有会**删除、覆写、提权、改系统状态**的命令。

## 一、结论

**当前版本（v0.1.2）没有任何删除系统文件、覆写分区、改挂载表、关 SELinux、清数据的命令。**

模块对外只做两件事，且都可逆：

1. `mount --bind` 把「自己生成的补丁文件」盖在 `/my_product/etc/*` 上 —— 只影响当前这次开机，重启即消失，不写原分区（该分区是 erofs 只读）。
2. 可选地 `settings put secure` 写一个刷新率档位 —— 默认关闭，且写入前记录原值、卸载时按原值还原。

审计中发现的 **6 处不安全写法已全部修掉**，见下文。

## 二、命令清单（模块运行期）

| 命令 | 位置 | 作用 | 风险评估 |
|---|---|---|---|
| `mkdir -p` | post-fs-data / service / util | 建 `/cache`、`work`、`state` | 无（`work`/`state` 有前缀白名单） |
| `sed -E > $WORK/...` | post-fs-data | 生成补丁副本 | 只写 `$MODDIR/work`，不碰系统文件 |
| `rm -f $WORK/*.xml` | post-fs-data | 校验失败时删自己的副本 | 无（4 处，路径固定） |
| `cmp -s` | post-fs-data | 判断“没匹配到” | 只读 |
| `grep` / `md5sum` / `tail` / `head` | 多处 | 校验与日志 | 只读 |
| `chown 0:0` / `chmod 0644` | util | 自己的副本 | 无 |
| `chcon` | util | 给副本复制 SELinux 上下文 | 只改自己副本的 label，不改策略 |
| `mount --bind` | util | 挂补丁 | **会话级**，重启消失，不写盘 |
| `umount` | util | 解除旧补丁 | **已加归属检查**，只卸自己挂的 |
| `settings get/put/delete` | service / util | 刷新率档位 | 默认关闭；写入前存原值，卸载还原 |
| `getprop` / `sleep` | service | 等 boot_completed | 只读 |
| `dumpsys` | service / verify / collect | 读显示状态 | 只读 |
| `cp -f` | tools/collect | 收集诊断材料 | 只写 `/sdcard/165dump`（会覆盖同名文件） |
| `mount`（无参） | 多处 | 查挂载表 | 只读 |

**不存在的命令**（已用 grep 全量确认）：`dd`、`mkfs`、`/dev/block/*`、`mount -o remount`、`setprop persist.*`、`reboot`、`rm -rf /`、`chmod 777`、`selinux permissive`。

## 三、发现并已修复的问题

| # | 问题 | 严重度 | 修法 |
|---|---|---|---|
| 1 | `umount "$dst"` 只判断“该路径有挂载”，**会误卸别人挂的东西**（如未来 ROM 或别的模块在同路径 bind） | 中 | `mounted_by_us()`：只有挂载源在 `$WORK/` 下才卸载；否则记日志并放弃挂载 |
| 2 | `uninstall.sh` 直接 `settings delete oplus_customize_screen_refresh_rate`，**把用户档位删掉**，不还原 | 中 | 改为“写前存原值 → 卸载按原值 `settings put` 回去”；原本未设置才删除 |
| 3 | `MODDIR=${0%/*}` 没有校验，`rm -rf "$MODDIR/work"` 在 `$0` 异常时会指向未知路径 | 中 | `moddir_ok()`：必须是 `/data/adb/modules/*` 且 `module.prop` 存在；`work`/`state` 再加路径白名单；`${MODDIR:?}` 式守卫 |
| 4 | `post-fs-data` 里两个 `wait_file ... 15`，`/my_product` 缺失时**开机最多多等 30 秒** | 低（体验） | 降到 5 秒；晚挂载交给 `service.sh` 兜底 |
| 5 | 补丁校验只看“行数/条目数”，XML 被 sed 改坏（引号、标签）**拦不住** | 高（唯一可能导致显示配置失效） | 新增 `xml_structure_same()`：把被改的属性值归一化后与原文件做 **md5 逐字节比对**，证明“只有目标属性变了” |
| 6 | `build.ps1` 用 `module.prop` 里的 id/version 拼路径后 `Remove-Item`，理论上可路径穿越 | 低（构建机） | id/version 白名单正则 + 解析后的绝对路径必须落在 `build/` 下 |

第 5 条是这次审计里最有价值的修改 —— 它把“补丁可能把配置改坏”从**概率问题**变成了**可证明的约束**：归一化后字节完全一致（已在真机文件上验证：209968 字节归一化后完全相同，原始文件不同）。

## 四、仍然存在的风险（不可消除，只能管理）

1. **Bootloop 风险不为零**：`/my_product` 在 `post-fs-data` 阶段被 bind 覆盖，如果厂商解析器对语义非法（而非结构非法）的配置报错，可能卡开机。缓解：结构校验 + 只改数值 + 救援手段（Magisk 音量键安全模式、删除 `/data/adb/modules/oplus165hz`）。因为本机确有 165 档，语义非法的可能性很低。
2. **删除模块后到重启前仍生效**：bind mount 属于运行时命名空间，删模块不会自动卸载；已写进日志提示，重启即恢复。
3. **云端应用列表可能覆盖**：ColorOS 有可能在 `/data` 侧下发应用刷新率列表，优先级高于 `/my_product/etc` 的静态表；静态改法无法拦截。
4. **`settings put` 是用户可见变更**：会改“屏幕刷新率”档位，默认关闭（`FORCE_SETTING_MODE_165=0`），且现在可还原。
5. **`tools/collect.sh` 会覆盖 `/sdcard/165dump` 里的同名文件**：诊断用，不影响系统。

## 五、给使用者的最低要求

- 刷入前确保 Magisk/KernelSU 能进安全模式（音量下键），或准备好 recovery。
- 第一次刷完若卡开机：进安全模式 → 删除 `/data/adb/modules/oplus165hz` → 重启。
- 看日志：`/cache/oplus165hz.log`，`VALIDATE FAIL` 开头即为主动放弃挂载（这种情况系统保持原厂）。
