# 单 CAN 固件方案 —— T2CAN-WS2CH · Model Y Legacy · 仅接 Chassis 总线

> **状态**：方案稿。**未改任何代码，未再动板子。**
> **日期**：2026-12-01
> **依据**：仓库 `E:\tesla-fsd\t2can-waveshare-2ch` @ `88edd9f`（v3.30.3-ws2ch.10）；上游 `E:\tesla-fsd\upstream-t2can-universal-unlock`（v3.30.3 源码）
> **标注约定**：`【实测】`＝本机跑出来的数据；`【代码推导】`＝读源码得到，未上机验证；`【推断】`＝合理但未坐实

---

## 一、结论先讲

1. **这个想法成立，而且是固件侧最对症的解法。** CAN A 物理上不存在时，固件就不该把它当故障 —— 现有代码恰恰把它当故障，于是每 11～15 秒把整个 CAN 子系统拆一次。
2. **但单 CAN 固件必须和 0x331 补发的「收尾失效」一起修。** 补发无限持续（实测 ~0.94 帧/秒、永不收尾）才是「车机一直重启」更可能的主因；单 CAN 只解决 CAN 侧，不解决这个。
3. **另有一条零固件改动的路**：把 CAN_2 挪到 X179 **2/3**（接法二，Party CAN），拓扑切 `PARTY+CHASSIS`。两路都收帧 → 风暴自然消失，还额外保住扭矩 NAG。**建议和单 CAN 固件一起评估**（见 §4.2 路线 R0）。

---

## 二、当前状态复核【实测】

刷回原固件后，2026-12-01 18:0x 实测：

| 项目 | 实测值 | 来源 |
|---|---|---|
| 固件版本 | **`v3.30.3`** | `/api/system/stats` + `boot-capture.csv` 的 `BOOT_SETUP_START`，双份一致 |
| 免重启模块 | **不存在** | `/api/tlssc-replay/status` → **HTTP 404** |
| 车型 / 拓扑 | `Model Y Legacy` + `BODY + CHASSIS` | `/api/profile/status`：`profile=3, topology=2` |
| 危险区开关 | `banned=true`、`tlsscRestore=true` | `/api/features/status`（NVS 未被动，开关仍在） |
| CAN A（丝印 CAN_2 / XL2515） | **零帧** | `mcp_rx_count=0`、`canARxFramesProcessed=0`、`mcpTrafficSeen=false` |
| CAN B（丝印 CAN_1 / TWAI） | **正常** | `vh_rx_count=441141`、`twaiTrafficAgeMs=1 ms` |
| 板子发出的帧 | **CAN A 0 帧 / CAN B 0 帧** | `mcpTxOk=0`、`cana-tx.csv entry_count=0`、`canb-tx.csv entry_count=0` |
| 补发状态 | 未激活 | `summon.tlsscInjectedActive=false`、`nag.txOk=0`、`tlssc.txOk=0` |
| 自发重启 | **176 s 观测窗内 0 次** | `uptimeS` 366 → 542 单调递增，无回退 |
| 硬重启风暴 | **仍在** | `canHardReinit` 34 → 50（176 s 内 +16，≈ 11 s 一次），`canHardReinitFail=0` |
| AP | 正常 | `ssid=T2CAN-C0B0`、`ip=192.168.4.1`、`passwordIsDefault=true`（按你要求未改） |

**要点**：车机侧的危险源**已经解除** —— 板子现在对两路总线都是**纯接收、零发送**，不再有任何注入。

**但硬重启风暴还在**，而且它现在是唯一还在动的东西。

### 2.1 顺带更正一处我之前的推理错误

我此前把「TX 侧错误计数干净」解读为「对方 ACK 了我们」。**这不成立** —— 固件从未在 CAN A 发过帧，TX 错误计数天然为 0。EFLG 也**无法**区分死线与 H/L 接反。CAN A 不通的结论来自 `mcp_rx_count=0`（收不到任何帧）和 EFLG 的 RX 侧错误位，与 TX 无关。

---

## 三、根因（代码级）

### 3.1 硬重启风暴为什么不收敛

监督器主循环 `can_runtime.h:1337-1438`：

```
1337  bool aFresh = recoveryFresh(now, lastCanAFrameMs, 3000);   // CAN A 新鲜？
1338  bool bFresh = recoveryFresh(now, lastCanBFrameMs, 3000);   // CAN B 新鲜？
1339  bool bothFresh = aFresh && bFresh;
1340  bool anyFresh  = aFresh || bFresh;
...
1399  } else {   // ← 没到过 bothFresh：走「冷启动采集」分支
1404    if (anyFresh && recoveryWakeAcquireStartMs == 0) recoveryWakeAcquireStartMs = now;
1407    acquisitionTimedOut = (now - recoveryWakeAcquireStartMs) >= RECOVERY_COLD_FIRST_ACQUIRE_MS(2000)
1408                            || sinceInit >= 2000;
1411    interval = (recoveryColdRetryCount == 0) ? 2000 : RECOVERY_COLD_RETRY_INTERVAL_MS(15000);
1416    if (acquisitionTimedOut && intervalPassed && recoveryColdRetryCount < 3) {
1418      recoveryColdRetryCount++;
1420      recoveryWakeAcquireStartMs = 0;          // ← 计时器归零，下轮重来
1424      requestCanSubsystemRestart(CAN_SUP_HARD_ACQUIRE, CAN_REC_COLD_ACQUIRE_TIMEOUT);
1425    } else if (recoveryColdRetryCount >= 3 && !recoveryColdRetriesExhausted) {
1428      recoverySleeping = true;                 // ← 本该进入被动休眠
1433    if (recoveryColdRetriesExhausted && anyFresh) {   // ← 但 CAN B 一直有帧
1434      recoveryColdRetriesExhausted = false;
1436      recoveryColdRetryCount = 0;              // ← 重试计数被清零 → 重新开始
1437      recoveryWakeAcquireStartMs = now;
```

**闭环**：CAN B 一直有帧 → `anyFresh` 恒真 → 1404 行不断把计时器重置成 now → 每 2000/15000 ms 就触发一次硬重启；计数本该在 3 次后被 `RECOVERY_COLD_MAX_RETRIES=3` 收口进被动休眠，但 1433 行见 `anyFresh` 就把计数清零 → **永远回不到休眠态**。

实测完全吻合：boot-capture 的 HARD_REINIT 起始时间 = 2178 / 17240 / 32307 / 34568 / 49630 / 64692 / 66954 / 82016 ms —— **间隔 15062 ms，另有每 ~32 s 一次的 2261 ms 补刀**（正是 1425→1433 重置后再等 2000 ms 的那一发）。

### 3.2 每次硬重启为什么会伤到 CAN B

`can_runtime.h:1204-1212`：

```
1204  recoveryStopCanTasks();
1205  invalidateCanTxStateForFullRecovery();   // epoch++
1206  bool aOk = recoveryMcpColdInit();
1207  bool bOk = recoveryTwaiFullReinit();      // ← TWAI 整个 stop→uninstall→install→start
1208  bool tasksOk = aOk && bOk && recoveryStartCanTasks();
```

`recoveryTwaiFullReinit()` 会 `twai_stop()` → `twai_driver_uninstall()` → 重新 install → start（`can_runtime.h:998-1043`）。**CAN B 在这个窗口里是瞎的。**

> ⚠️ 一个必须说清的测量陷阱：`canBMaxRxGapMs` **不统计跨硬重启的空窗** —— 因为 1210 行把 `lastCanBFrameMs = 0` 清零了，而 652 行只在 `previousCanBFrameMs != 0` 时才更新间隔。所以在原固件下我看到 `canBMaxRxGapMs = 8`，**不能**据此说 CAN B 没断流。真正的空窗只能靠外部高频采样（`probe_canb_gap.py`）或 boot-capture 的 HARD_REINIT 起止时间来看 —— 后者显示每次拆装 **163 ms**（例：2178 → 2341 ms）。

### 3.3 免重启「收尾」为什么从未生效

`tlssc_replay.h` 里两道保险，**都被开窗动作清零了**：

| 保险 | 判据 | 为什么失效 |
|---|---|---|
| 让位（车自己在发就让路） | `:262` `if (tlsNrStockMs && (now - tlsNrStockMs) < TLS_NR_STOCK_FRESH_MS)` | `tlsNrArmWindow()` `:101` 把 `tlsNrStockMs = 0` → `tlsNrStockMs` 为 0，**整段判据被跳过** |
| 收尾（60 s 窗口 / 600 帧上限） | `:257` `if ((now - tlsNrArmedMs) > TLS_NR_WINDOW_MS) return;` / `:258` `if (tlsNrBurst >= TLS_NR_MAX_FRAMES) return;` | `tlsNrArmWindow()` `:98` 把 `tlsNrBurst = 0` → **上限计数被反复归零，永远达不到 600** |

而开窗为什么会反复发生？`tlsNrDetectWake()` `:112-144` 判定「唤醒」的三个依据里有两个是 **CAN 子系统内部的恢复动作**：

- `canTxEpochSnapshot()` 变化 → 1210/1205 行的 epoch++（每次硬重启都变）
- `canRecoveryWakeCount` 变化 → 1374 行（每次恢复唤醒计数 +1）

**硬重启风暴 → epoch 一直变 → 一直判成「整车唤醒」→ 一直开窗 → 一直清零两个计数器 → 补发永不收尾。** 实测 `canHardReinit` 与 `tlsWakeRearms` 1:1 同步（52→63→71→79→83→109），`replayOk` 稳定 ~0.94 帧/秒。

### 3.4 「车机一直重启」的因果链【推断】

```
CAN A 物理死线（9/10 在你这台无 EAP 的车上是空脚）
   └→ CAN A 永不就绪
        └→ 硬重启风暴（每 11~15 s）
             ├→ epoch++ → 免重启误判「整车唤醒」→ 反复开窗
             │    └→ 让位判据 + 600 帧上限双双失效
             │         └→ 0x331 以 ~0.94 帧/秒持续补发，永不收尾
             │              └→ 车机持续读到被改写的 DAS 配置 → 反复重启  【推断】
             └→ CAN B 每 ~15 s 盲 163 ms                                  【实测】
```

**未坐实的环节**：「被改写的 0x331 导致车机重启」这一步没有直接证据（当时没挂串口、复位原因没抓到）。但「补发无限持续」这一环是**实测**的，且是逻辑上唯一能让车机反复重启的持续性激励源。

---

## 四、单 CAN 固件设计

### 4.1 核心语义：缺席总线（Absent Bus）

> 当某一路 CAN 在物理上**不存在**（未接线 / 该车没有这条总线）时，固件必须把它当作「正常缺席」，而不是「故障待恢复」。

代码里**已经有一套现成的「单总线正常」语义** —— `can_runtime.h:1342-1345`：

```
1342  if (canUsbPassive()) {
1343    // A single connected bus or sleeping vehicle is normal in survey mode.
1344    recoveryOneBusStaleStartMs = 0;
1345    recoveryWakeAcquireStartMs = 0;
1346  } else if (bothFresh) { ...
```

USB 勘测模式下，单总线是合法的，监督器**完全不做硬重启**。我们要做的，就是把同一个语义**提升为用户可选的运行模式**，由拓扑/开关驱动，而不是必须进 USB 模式。

### 4.2 路线对比

| 路线 | 做法 | 改动量 | 运行时可切 | 评价 |
|---|---|---|---|---|
| **R0 改接线**（零固件） | CAN_2 从 X179 **9/10** 挪到 **2/3**（接法二，Party CAN），拓扑切 `3 = PARTY+CHASSIS` | **0** | — | ✅ **首选**。两路都收帧 → 风暴自然消失；还额外保住扭矩 NAG（0x370 在 Party）。前提：能挪两根线 |
| **R1 新增拓扑**（推荐） | 加 `VEHICLE_TOPOLOGY_STANDARD_CHASSIS_ONLY = 4`，监督器识别「缺席总线」 | 中 | ✅ 复用 `POST /api/profile/select?profile=3&topology=4` | ✅ **推荐做**。语义集中、一处持久化、面板/API 都不用新增概念 |
| **R2 独立 NVS 开关** | 拓扑不动，另加 `canAAbsent` 开关 | 中偏大 | ✅ | 语义更干净，但功能矩阵要按「拓扑 AND 开关」组合判断，更容易出 bug |
| **R3 编译期常量** | `-DT2CAN_SINGLE_CAN` | 小 | ❌ | 一个固件只能一种模式；两种都要分别刷。仅在 R1/R2 都不做时兜底 |
| **R4 复用 USB 模式** | 运行时进 USB 采集模式 | 0 | — | ❌ 勘测模式不是常规模式，会停掉正常功能 |

### 4.3 推荐路线（R1）的改动清单

> 底座：`t2can-waveshare-2ch` @ `88edd9f`（ws2ch.10，带 `tlssc_replay.h` 免重启模块）
> 行号以该仓库为准。

**① `vehicle_profile.h` —— 拓扑与功能矩阵**

| 位置 | 改动 |
|---|---|
| `:63-68` 枚举 | 新增 `VEHICLE_TOPOLOGY_STANDARD_CHASSIS_ONLY = 4` |
| `:106-112` `vehicleProfileTopologyValid` | Standard 车型允许 4 |
| `:122-137` | 新增 `vehicleProfileCanAAbsent(id, topology)`；`canAIsParty/canAIsBody` 对 4 返回 false；`canBIsChassis` 对 4 返回 **true** |
| `:139-142` `Tsl9InputSupported` | 4 → true（TSL9 输入取自 CAN B） |
| `:151-153` `NagTorqueSupported` | 4 → **false**（0x370 在 Party，缺席） |
| `:162-165` `NagTsl9Supported` | 4 → **false**（Legacy 的 TSL9 走 Body 0x39B / Party 0x399，都不在 CAN B） |
| `:201-206` `AdvancedEapSupported` | 4 → **false** |
| `:208-212` `EuUnlockSupported` | 4 → **true**（与拓扑无关） |
| `:218-220` `DmsNagSupported` | 4 → true（同上） |
| `:222-225` `BodyControlsSupported` | 4 → **false** |
| `:231-235` `PedalMapSupported` / `:240-242` `ApDriveProfileSupported` | 4 → **false**（0x334 走 Vehicle/Body） |
| `:266-268` `VehicleBusSupported` / `:283-285` `PreheatSupported` | 4 → **false**（预热帧在 Vehicle/Body 总线） |
| `:303-313` `TlsscRestoreSupported` / `BannedCarSupported` | **不改** —— 这两个只看车型不看拓扑，**免重启与危险区开关全部保留** ✅ |
| `:395-505` `active*` 包装 | 新增 `activeProfileCanAAbsent()` |

**② `can_runtime.h` —— 监督器（核心）**

| 位置 | 改动 |
|---|---|
| `:1337-1340` | `aFresh` 计算：`activeProfileCanAAbsent()` 为真时，**把 CAN A 视为「本就新鲜」**（不需要帧也不算故障） |
| `:1342-1345` | 把 `canUsbPassive()` 的单总线分支扩成 `canSingleBusMode() = canUsbPassive() \|\| activeProfileCanAAbsent()` —— **直接复用已有的「单总线合法」语义，不重写一套** |
| `:1204-1212` 硬重启流程 | 缺席模式下**不会**被触发（上游条件已被上面改掉），此处可不动；但建议加一条 `if (activeProfileCanAAbsent())` 的早退保护，防止将来其它路径误触发 |
| CAN A 任务启动处 | 缺席模式下**根本不启动 MCP2515 采集任务**（省 SPI/中断、避免未接线的 RX 脚悬空产生假帧与错误标志） |

**③ `web_api.h` —— 面板与 API**

| 位置 | 改动 |
|---|---|
| `:4411-4472` `httpProfileSelect` | 允许 `topology=4`（沿用现有 `prepareCanForMaintenance()` → 存 NVS → `restartT2CanSafely()` 流程；**PARTY+CHASSIS 类拓扑不要传 `turn`**，`:4442` 同理） |
| `/api/profile/status` | 增加 `canAAbsent: true` 字段 |
| 面板 | `CAN A` 行显示 `ABSENT · 单CAN模式`（不是 `READY` 也不是 `BODY`） |

**④ `tlssc_replay.h`** —— 见 §五（必须同批做）

**⑤ `pin_config.h`** —— 不动（物理接线不变）

### 4.4 单 CAN 模式下的功能矩阵

| 功能 | 单 CAN（仅 Chassis） | 原因 |
|---|---|---|
| **0x331 免重启（TLSSC Restore）** | ✅ **保留** | 补发全程走 CAN B：`tlsNrTransmitLocked()` → `twai_transmit()`；门控 `tlsNrActive()` 四项条件全与 CAN A 无关；TX 屏障只要 `CAN_TX_FRESH_VH` |
| Banned Car（危险区） | ✅ 保留 | 只看车型 |
| EU Unlock / Summon / R79 | ✅ 保留 | 与拓扑无关，走 CAN B 0x3FD |
| ISA Suppression | ✅ 保留 | CAN B |
| ULC 0x3F8 LAB 实验 | ✅ 保留 | CAN B |
| 扭矩 NAG（0x370） | ❌ 失效 | 0x370 在 Party 总线 |
| TSL9 NAG（0x399 / 0x39B） | ❌ 失效 | Legacy 的 TSL9 走 Body 或 Party，都不在 CAN B |
| Advanced EAP / 自动转向灯（0x24A） | ❌ 失效 | 0x24A 在 Party 总线 |
| 踏板映射 / AP Drive Profile（0x334） | ❌ 失效 | 0x334 在 Vehicle/Body 总线 |
| Body controls | ❌ 失效 | 需 Body 总线 |
| 电池预热 | ❌ 失效 | 需 Vehicle/Body 总线（0x082/0x212/0x241/0x252/0x2E1/0x332） |
| 上行/预热相关 | — | — |

> **一句话**：单 CAN 模式 = **放弃所有 Party/Body 系功能，保留 Chassis 系的一切**，其中最关键的「0x331 免重启」完整保留。

### 4.5 与 R0（改接线）的关系

| | R0 改接线（2/3） | R1 单 CAN 固件 |
|---|---|---|
| 硬重启风暴 | ✅ 消除 | ✅ 消除 |
| 0x331 免重启 | ✅ 保留 | ✅ 保留 |
| 扭矩 NAG | ✅ **额外保住** | ❌ 失效 |
| TSL9 NAG | ✅ 额外保住（0x399 on Party） | ❌ 失效 |
| 需要的改动 | 挪 2 根线 + 切 topology=3 | 改固件 + 刷机 |
| 适用 | 线能挪 | 线不能挪 / 想要一台「只接一路就能用」的板子 |

**R1 不必二选一**：可以先做 R1 让板子安全可用，等方便时再按 R0 挪线、切回 topology=3 拿回全部功能。拓扑是运行时可切的，不用重刷。

---

## 五、必须同批做的安全修复（0x331 补发）

> **这是整个方案里优先级最高的一项。** 单 CAN 只解决 CAN 侧；补发无限持续才是车机反复重启的更可能主因。

| 编号 | 位置 | 问题 | 改法 |
|---|---|---|---|
| **S1** | `tlssc_replay.h:101` | `tlsNrArmWindow()` 清 `tlsNrStockMs = 0` → `:262` 让位判据整段跳过 | **不再清 `tlsNrStockMs`**。让位判据永远基于「最后一次见到真 0x331 的时间」 |
| **S2** | `tlssc_replay.h:98` | `tlsNrArmWindow()` 清 `tlsNrBurst = 0` → 600 帧上限永远达不到 | **开窗不清 burst**。改为「窗口内计数 `tlsNrWindowFrames`」+「本次上电全局计数 `tlsNrTotalFrames`」，**两个上限都保留** |
| **S3** | `tlssc_replay.h:112-144` | 「唤醒」判据把 **CAN 子系统内部恢复**（epoch++ / recoveryWakeCount++）误当成整车唤醒 | 区分「外部唤醒」与「内部恢复」：**内部恢复不重开窗**（或最多重开一次）。单 CAN 模式下硬重启没了会自动缓解，但仍应显式修掉 |
| **S4** | `tlssc_replay.h:274-279` | 补发载荷 = 缓存的真帧改 1 bit。若缓存本身过期，车机读到的是过时配置 | 加**内容指纹**：缓存的真 0x331 若与最近一次真帧差异超过阈值，或超过有效期（建议 30 s），则**不补发**（降级为不动） |
| **S5** | `tlssc_replay.h` | 补发与「危险区开关」耦合在一起，无法单独关闭 | 新增**独立「补发」子开关（默认关）**，与 TLSSC Restore 开关分开。上车验证时可分阶段：先开 TLSSC Restore（读改重发 + 缓存）→ 观察面板 → 再开补发 |

**S1+S2 是最小必要集**：这两条修完，60 s 窗口和 600 帧上限就真正生效，补发一定收尾。

---

## 六、构建 / 刷机 / 验证计划

### 6.1 构建

沿用已验证的本地工具链（本机已有，实测编译通过）：

```
E:\tesla-fsd\toolchain\arduino-cli.exe 1.6.0
ARDUINO_DIRECTORIES_DATA=E:\tesla-fsd\toolchain\arduino15
核心 esp32:esp32@3.3.12   工具链 esp-x32/2601
库 autowp-mcp2515@1.3.1（C:\Users\zeenw\Documents\Arduino\libraries\autowp-mcp2515）
FQBN 见 tools/release.py:43-53
```

- 基线：`E:\tesla-fsd\t2can-waveshare-2ch` @ `88edd9f`
- 产出 **zh-CN 变体**（你板上原本是中文固件）
- 参照上一轮的做法：编译产物与「已发布二进制」做体积/字符串对照，确认没有引入意外的大改动
- **额外加一道**：`tools/release.py:140-167` 的 `REQUIRED_SYMBOLS` / `REQUIRED_STRINGS` 校验清单要更新（新增 `CHASSIS_ONLY` 相关字符串与符号）

### 6.2 刷机（沿用已验证流程）

```
esptool --port COM3 --before usb-reset --after hard-reset --baud 460800 \
        write-flash --flash_mode dio --flash_freq 80m --flash_size 16MB \
        0x10000 <新app.bin>
```

- 旧固件已在 `app1` 槽（`0x310000`）留有 v3.30.3，回退只需改目标地址
- **不整片刷 factory.bin**，NVS 保持不动（`banned` / `tlsscRestore` 两个开关会继续保留）
- 路径必须纯 ASCII（esptool 在 Windows 下处理不了中文路径）

### 6.3 验证（分三阶段，每阶段都有明确的通过判据）

**阶段 ①：台架（不接车，只插 USB）—— 30 分钟**

| 检查 | 通过判据 |
|---|---|
| 硬重启 | `canHardReinit` **保持 0**（对照：现在 176 s 内 +16） |
| boot-capture | `hard_reinit_events=0` |
| CAN B 收帧 | `twaiTrafficAgeMs` 稳定 1～3 ms；`probe_canb_gap.py` 高频采样 **max age < 20 ms**（现在每次拆装盲 163 ms） |
| CAN A | 显示 `ABSENT`；`mcpErrorFlags` 恒 0；无假帧 |
| 补发 | `tlsNrFrameValid=false`（没缓存到真 0x331）→ **一帧都不发**；`cana-tx/canb-tx` 的 `entry_count=0` |
| 系统面 | heap 稳定、无 slow loop、`twaiBusOffCount=0`、`mcpBusOffCount=0` |

**阶段 ②：上车但先不开补发 —— 15 分钟**

- 只接 CAN_1（X179 13/14 = Chassis），CAN_2 **不接**
- 开启 TLSSC Restore（Banned Car + TLSSC Restore），**补发子开关保持关**
- 观察：面板 `tlsNrCacheValid` 应在几秒内变 true（缓存到了真 0x331）；`replayOk` 保持 0；`canHardReinit` 保持 0
- 车机应**完全正常**（此时板子对车只读不写）

**阶段 ③：开补发 —— 观察车机 30 分钟**

- 打开补发子开关
- 通过判据：
  - `replayOk` 开始增长 → **但应在 60 s 窗口 / 600 帧上限处停住**（S1+S2 生效的直接证据）
  - `tlsWakeRearms` **不再持续增长**
  - `tlsNrYielded` 开始增长（车自己在发 → 补发让位）
  - 车机**不再重启** ← 这是最终验收指标

### 6.4 回退

- 随时可 `POST /api/profile/select?profile=3&topology=2` 切回双 CAN 拓扑
- 随时可刷回 `E:\tesla-fsd\device_read\stage-ws2ch\OLD_v3.30.3.app.bin`
- 备份在 `E:\tesla-fsd\device_read\backup-before-ws2ch-20261201-112342\`

---

## 七、风险

| 编号 | 风险 | 等级 | 缓解 |
|---|---|---|---|
| K1 | **补发仍在跑且车机仍重启** | 高 | S1/S2/S5 必须先做；阶段③ 前台架先验证收尾逻辑真的停手 |
| K2 | 改固件引入新 bug，CAN B 也收不到帧 | 中 | 阶段① 台架 30 分钟 + `canHardReinit=0` 判据；app1 槽保留回退固件 |
| K3 | 未接线的 CAN_2 悬空 RX 产生假帧 | 中 | 缺席模式下**不启动 MCP2515 任务**；面板明确显示 ABSENT |
| K4 | 拓扑 4 让某些功能「显示可用但实际失效」 | 中 | 按 §4.4 逐项改 `vehicleProfile*Supported`，让面板如实显示不可用 |
| K5 | 切换拓扑时 `prepareCanForMaintenance()` 半途失败，CAN 被粘住 | 低（已知 P1） | 切换后确认 `twaiReady/mcpReady`；异常则断电重启 |
| K6 | 新拓扑让免重启门控意外失效 | 低 | `tlsNrActive()` 的 `activeCanBIsChassis()` 对 4 必须返回 **true**（代码审查 + 台架断言） |

---

## 八、待你拍板

1. **R0 改接线能不能做？**（把 CAN_2 从 9/10 挪到 2/3）—— 能做的话，R0 是零固件改动的正解，R1 变成备用。
2. **单 CAN 固件的底座**：基于 **ws2ch.10**（保留免重启 + 同批做 S1/S2/S3/S5）还是基于 **v3.30.3**（无免重启，最保守）？
3. **补发子开关**要不要加？（建议加，否则上车验证无法分阶段）
4. **台架阶段 ① 的 30 分钟**要不要现在开始跑？

---

## 附录：实测数据文件

| 文件 | 内容 |
|---|---|
| `E:\tesla-fsd\device_read\orig_monitor.csv` | 原固件下 36 次 5 s 采样（uptime / reinit / CAN A-B / gap / heap） |
| `E:\tesla-fsd\device_read\orig_monitor.log` | 同上，带逐行输出 |
| `E:\tesla-fsd\device_read\state\_api_*.json` | 刷回后拉取的 9 个接口原始 JSON |
| `E:\tesla-fsd\device_read\flash_verify\` | flash 读取产物（partitions / otadata 已取，app0 分块读取进行中） |
