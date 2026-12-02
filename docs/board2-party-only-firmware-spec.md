# 板 2 PARTY-ONLY 固件 · 路线 A 实现规格

> 文档日期：2026-12-02
> 路线选择：**路线 A · 拓扑驱动重构**（用户 2026-12-02 确认）
> 目标仓库：`E:\tesla-fsd\t2can-waveshare-2ch`
> 关联总方案：`E:\tesla-fsd\三路CAN双板方案.md`
> 状态：**已实现并编译通过**（分支 `feature/party-only`，提交 `02d9a0a`）

本文所有事实标注 **【实测】**（读源码/网表/命令输出）或 **【推断】**。

---

## 实施结果（2026-12-02 收尾）

| 项 | 结果 |
|---|---|
| 实现分支 | `feature/party-only`，提交 `02d9a0a`（`main` 仍在 `88edd9f`） |
| 基线分支 | `baseline/single-can` @ `1b54261`，worktree `E:\tesla-fsd\t2can-baseline-singlecan` |
| 仓库回归 | 基线 204 项 / 46 通过 / 158 失败 → 改动树 **205 / 47 / 158**，**零新增失败** |
| JS 套件 | 基线与改动树**完全一致**（28 项 / 1 通过 / 27 失败，失败原因是缺浏览器运行时模块 `MODULE_NOT_FOUND`） |
| 新增用例 | `tests/test_party_only_topology_static.py`——从 `vehicle_profile.h` **解析真实角色表**再算真值表 |
| 编译 | 两块板 × EN/zh 全部 SUCCESS；Sketch 1,816,155 B / 3,145,728 B = 57% |
| 产物包 | `E:\tesla-fsd\T2CAN-3CAN-DualBoard-package\`（新目录，**未覆盖**旧的 `T2CAN-WS2CH-SingleCAN-package\`） |

**规格与实现的两处偏离**（均为实现阶段发现并已修正/取舍）：

1. **TX 屏障没有做「角色泛化」**。原规格设想把屏障语义从槽位改成角色，实现阶段判定这是过度设计：
   屏障位本来就是**槽位语义**（`CAN_TX_FRESH_PARTY`=CAN A 位，`CAN_TX_FRESH_VH`=CAN B 位），
   消费端用 `useCanA ? PARTY : VH` 选择。新板天然成立，**只需改补偿条件**为
   `activeCanAAbsent() && MCP2515_PRESENT`，无 MCP2515 板 fail-closed。
2. **`continuous_ap_policy_pure.h` 没有改**。实现阶段确认**生效的是 `continuous_ap_fsm_pure.h`**
   （`.ino` 第 75 行 include），它有 `vehicleProfileCanAIsBody` 守卫，PARTY_ONLY 下 CAN A 无 Body 角色
   → 手势路由自然返回 `None`，Advanced EAP 不会误挂到 Party 线上。
   `continuous_ap_policy_pure.h` 是被 C++ 用例 `test_v328_continuous_ap_policy.cpp` 覆盖的**旧版副本**，
   语义已被 fsm 版取代（ChassisB → BodyA），改动它会破坏既有用例，因此冻结不动。

---

## 0. 一句话设计

> 把「物理控制器 ↔ 逻辑角色」从**硬编码**改成**拓扑表 + 板级能力集**，
> 再用已有的 `canAAbsent` 缺席机制承载「RS485-CAN 板只有 TWAI」这个事实。

**关键洞察【推断，但由实测代码结构直接支撑】**：新板缺 MCP2515 这件事，**和现在单 CAN 模式缺 CAN A 是同一件事** —— 都是「CAN A 缺席、CAN B 在场」。所以现有的缺席机制（`canAAbsent`）可以**原样复用**，不需要新造一套单总线架构。差别只在：**缺席的 CAN A 在新拓扑下承载什么角色**。

| | 板 1 单 CAN 模式（现状） | 板 2 PARTY-ONLY（新增） |
|---|---|---|
| 在场控制器 | TWAI = CAN B | TWAI = CAN B |
| 缺席控制器 | MCP2515 = CAN A | MCP2515 = CAN A（板子就没这颗芯片） |
| CAN A 本应承载 | PARTY | **NONE** |
| CAN B 实际承载 | Chassis/VH | **PARTY** |

---

## 1. 三个设计支柱

### 支柱 1 · 角色表（`vehicle_profile.h` 纯函数层）

新增角色枚举与两个解析函数，把现有的「谁在哪条总线」判定全部改写成角色比较。

```c
// vehicle_profile.h（纯函数层，文件顶部枚举区）
enum VehicleBusRole : uint8_t {
  VEHICLE_ROLE_NONE    = 0,
  VEHICLE_ROLE_PARTY   = 1,
  VEHICLE_ROLE_BODY    = 2,
  VEHICLE_ROLE_CHASSIS = 3,
  VEHICLE_ROLE_VH      = 4
};

// 拓扑 → CAN A / CAN B 各自承载的角色
static inline VehicleBusRole vehicleProfileCanARole(uint8_t id, uint8_t topology);
static inline VehicleBusRole vehicleProfileCanBRole(uint8_t id, uint8_t topology);
```

拓扑 → 角色对照表：

| 拓扑 | 值 | CAN A 角色 | CAN B 角色 | 所需控制器 |
|---|:--:|---|---|---|
| `VEHICLE_TOPOLOGY_YL_PARTY_VH` | 1 | PARTY | VH | MCP + TWAI |
| `VEHICLE_TOPOLOGY_STANDARD_BODY_CHASSIS` | 2 | BODY | CHASSIS | MCP + TWAI |
| `VEHICLE_TOPOLOGY_STANDARD_PARTY_CHASSIS` | 3 | PARTY | CHASSIS | MCP + TWAI |
| **`VEHICLE_TOPOLOGY_PARTY_ONLY`（新增）** | **4** | **NONE** | **PARTY** | **TWAI 即可** |

现有判定的改写方式（保持纯函数、无状态、可单测）：

| 现有函数（行号） | 改写后 |
|---|---|
| `vehicleProfileCanAIsParty` (:122) | `vehicleProfileCanARole(id,topo)==VEHICLE_ROLE_PARTY` |
| `vehicleProfileCanAIsBody` (:128) | `vehicleProfileCanARole(id,topo)==VEHICLE_ROLE_BODY` |
| `vehicleProfileCanBIsChassis` (:133) | `vehicleProfileCanBRole(id,topo)==VEHICLE_ROLE_CHASSIS` |
| **新增** `vehicleProfileCanBIsParty` | `vehicleProfileCanBRole(id,topo)==VEHICLE_ROLE_PARTY` |

> **兼容性**：现有三个拓扑的角色表与原判定**逐一等价**，行为不变。这是路线 A 的回归安全前提。

### 支柱 2 · 板级能力集（`pin_config.h`）

拓扑合法性不再只看「车型配不配这个拓扑」，还要看**板子上有没有对应的控制器**。

```c
// pin_config.h
#define CAN_CTRL_MCP  1u
#define CAN_CTRL_TWAI 2u

#if defined(BOARD_WAVESHARE_S3_RS485_CAN)
  #define BOARD_CAN_CONTROLLERS (CAN_CTRL_TWAI)
#else
  #define BOARD_CAN_CONTROLLERS (CAN_CTRL_MCP | CAN_CTRL_TWAI)
#endif
```

拓扑合法性 = **拓扑所需控制器 ⊆ 板级能力集**。自动达成三件事：

- RS485-CAN 板 → 只允许 `PARTY_ONLY`（setup UI 里别的选项直接不合法，用户选不了）
- 2CH 板 → 保持现有三种拓扑不变
- 杜绝「拓扑说要用 CAN A，但这块板根本没有 CAN A」这类组合

> 这是**新增拓扑不会误配**的根本保障，比在 UI 层做过滤更可靠。

### 支柱 3 · 缺席语义复用（`vehicle_profile.h` active\* 包装层）

`canAAbsent` 现在的含义是「CAN A（MCP2515）物理缺席」。**新板沿用同一含义**：

- 新板 `canAAbsent` 恒为 `true`（**编译期常量，不给用户开关**）
- 监督器的「CAN A 缺席是合法状态」分支（`can_runtime.h:1387`）天然成立 → 不会进 cold-acquire 风暴 ✅
- 不创建 CAN A 采集任务（`recoveryStartCanTasks` 已按 `activeCanAAbsent()` 门控）✅
- `mcpParkForAbsentBus()` **必须编译期剔除**（它会去 reset 一颗不存在的芯片 → 回读失败 → 重启循环）⚠️

新增包装：

```c
static inline bool activeCanBIsParty() {
  return vehicleProfileCanBRole(activeVehicleProfile, activeVehicleTopology)
         == VEHICLE_ROLE_PARTY;
}
```

---

## 2. TX 屏障泛化（最容易漏、影响最大的两处）

`can_runtime.h` 里两处 TX 屏障标记**当前是硬编码角色**的：

| 位置 | 现状 | 问题 |
|---|---|---|
| `:662` CAN B 帧处理 | `canTxMarkFresh(CAN_TX_FRESH_VH)` | 硬编码「CAN B = VH/Chassis」 |
| `:780` CAN B 服务循环 | `if (activeCanAAbsent()) canTxMarkFresh(CAN_TX_FRESH_PARTY);` | 硬编码「缺席的 CAN A = PARTY」 |

**泛化规则**：

> **在场控制器收到帧 → 按它本拓扑下承载的角色标新鲜；
> 缺席控制器 → 由在场控制器代标它本应承载的角色（若为 NONE 则不代标）。**

```c
// 角色 → 屏障位的映射（新增小helper）
static inline void canTxMarkFreshForRole(VehicleBusRole role) {
  if (role == VEHICLE_ROLE_PARTY)                    canTxMarkFresh(CAN_TX_FRESH_PARTY);
  else if (role == VEHICLE_ROLE_VH ||
           role == VEHICLE_ROLE_CHASSIS)              canTxMarkFresh(CAN_TX_FRESH_VH);
  // ROLE_NONE / ROLE_BODY 不参与屏障（Body 无独立屏障位）
}
```

代入三个场景验证：

| 场景 | CAN B 角色 | CAN A 角色（缺席时） | 代标 | 结果 |
|---|---|---|---|---|
| 板 1 双 CAN | CHASSIS | PARTY（真实帧） | — | PARTY + VH 都新鲜 ✅ |
| 板 1 单 CAN 模式 | CHASSIS | PARTY（缺席） | 代标 PARTY | VH 真新鲜 + PARTY 代标 → BOTH 通过 ✅ **与现状一致** |
| 板 2 PARTY-ONLY | PARTY | NONE（缺席） | 不代标 | PARTY 真新鲜；VH 永不新鲜 → 要求 BOTH 的 TX 被正确挡住 ✅ |

> 第三行是路线 A 成立的关键：**PARTY_ONLY 下 CAN A 无角色，所以不代标**，而 Chassis 系功能又被拓扑 gate 掉，两边自洽。

---

## 3. 逐文件改动清单

### 3.1 `pin_config.h`

| 改动 | 内容 |
|---|---|
| 板型选择 | 现有 `:14-16` 的 fallback 保持；新增 `BOARD_WAVESHARE_S3_RS485_CAN` 分支 |
| RS485-CAN 分支 | `CAN_TX 15` / `CAN_RX 16`（官方 `WS_GPIO.h:12-13`）；`MCP2515_CS -1` / `MCP2515_RST -1` / `SPI_SCLK -1` / `SPI_MOSI -1` / `SPI_MISO -1` |
| 能力集 | 新增 `CAN_CTRL_MCP` / `CAN_CTRL_TWAI` / `BOARD_CAN_CONTROLLERS` |
| 存在性宏 | `MCP2515_PRESENT`（2CH 板 =1，RS485-CAN 板 =0） |

### 3.2 `vehicle_profile.h`（核心，12 处）

| # | 位置 | 改动 |
|---|---|---|
| 1 | `:63-68` | 新增 `VEHICLE_TOPOLOGY_PARTY_ONLY = 4` |
| 2 | 新增 | `enum VehicleBusRole` |
| 3 | 新增 | `vehicleProfileCanARole()` / `vehicleProfileCanBRole()`（唯一角色真值表） |
| 4 | `:106-112` | `vehicleProfileTopologyValid()` 增板级能力集门控 + 接受新拓扑 |
| 5 | `:122-137` | 三个 `CanAIsParty/CanAIsBody/CanBIsChassis` 改为角色比较；新增 `CanBIsParty` |
| 6 | `:139-149` | `Tsl9InputSupported` / `Tsl9InputOnBodyCanA` 角色化 |
| 7 | `:151-153` | `NagTorqueSupported` → 改为「Party 角色在任一槽位」，PARTY_ONLY 走 CAN B |
| 8 | `:157-160` | `IsaSuppressionSupported` 角色化（ISA 需要 DAS_status 与注入同总线） |
| 9 | `:162-165` | `NagTsl9Supported` 角色化 |
| 10 | `:196-206` | `NagSupported` / `AdvancedEapSupported` 角色化（0x24A 在 Party） |
| 11 | `:208-235` | `EuUnlockSupported` / `DmsNagSupported` / `BodyControlsSupported` / `PedalMapSupported` / `ApDriveProfileSupported` —— 这些是 Chassis/Body 侧，PARTY_ONLY 下必须为 false |
| 12 | `:266-301` | `VehicleBusOnCanA/B` / `PreheatSupported` / `NagGateDependsOnCanB` 角色化 |
| 13 | `:303-313` | **`vehicleProfileTlsscRestoreSupported(id)` 与 `vehicleProfileBannedCarSupported(id)` 当前签名不含 topology** —— PARTY_ONLY 下必须为 false，**需加 topology 参数**（这是签名破坏性改动，见 §6 风险） |
| 14 | `:338-344` | `vehicleProfileTopologyName()` 新增 `"PARTY ONLY"` |
| 15 | `:395` | `canAAbsent` 默认值改为按板型：RS485-CAN 板恒 true |
| 16 | `:414-550` | active\* 包装层：新增 `activeCanBIsParty()`；`activeCanAIsParty/IsBody` 保持语义；`activeProfilePreheatSupported` 等按角色重写 |

### 3.3 `can_runtime.h`（9 处 + 编译期剔除）

| 位置 | 改动 |
|---|---|
| `:336-341` `mcpInitChecked()` | `#if MCP2515_PRESENT` 包裹 |
| `:441-533` CAN A 帧处理块 | `#if MCP2515_PRESENT` 包裹 |
| `:662` | `canTxMarkFresh(CAN_TX_FRESH_VH)` → `canTxMarkFreshForRole(vehicleProfileCanBRole(...))` |
| `:774-781` | `:780` 的硬编码 PARTY → `canTxMarkFreshForRole(vehicleProfileCanARole(...))`（缺席角色为 NONE 时不代标） |
| `:953-972` `mcpParkForAbsentBus()` | **整函数 `#if MCP2515_PRESENT`**（新板不编译） |
| `:974-1004` `recoveryMcpColdInit()` | 缺席分支在无 MCP2515 板直接返回 true，不碰 SPI |
| `:1130-1142` `prepareCanForMaintenance()` | `:1141` 的 `(void)Can_A.reset()` 用 `#if MCP2515_PRESENT` 包裹 |
| `:1203-1210` `recoveryStartCanTasks()` | CAN A 任务创建已被 `activeCanAAbsent()` 门控，仅需保证 `Can_A` 对象本身条件编译 |
| `:1277-1313` `canUsbModeService()` | 确认无 MCP2515 引用 |
| `:1383-1396` 监督器 | `activeCanAAbsent()` 分支位置正确（新板恒真），无需改 |
| `canTaskMcp` 函数 | `#if MCP2515_PRESENT` 包裹 |

### 3.4 `continuous_ap_runtime.h` / `continuous_ap_types.h` / `continuous_ap_frames_pure.h` / `continuous_ap_fsm_pure.h` / `continuous_ap_policy_pure.h`

| 文件 | 位置 | 改动 |
|---|---|---|
| `continuous_ap_types.h` | `:4` | `ContApRoute` 新增 `PartyB` |
| `continuous_ap_runtime.h` | `:46` | 硬映射 `bus==1?ChassisB:(BODY_CHASSIS?BodyA:PartyA)` → **改为按角色解析**（`bus` → 槽位 → 角色 → route） |
| `continuous_ap_runtime.h` | `:145-146` | 注入路由：`PartyB → TWAI`；`BodyA → MCP2515` 用 `#if MCP2515_PRESENT` 包裹 |
| `continuous_ap_frames_pure.h` | `:31` | `PartyA && id==0x370` → `(PartyA||PartyB) && id==0x370` |
| `continuous_ap_fsm_pure.h` | `:83` | 同上 |
| `continuous_ap_policy_pure.h` | `:14-21` | 新增 PARTY_ONLY 的 gesture route 规则 |

### 3.5 `vehicle_logic.h`（9 处 mcpReady + 拓扑持久化）

- `mcpReady` 的 9 处：新板上恒 false，语义正确，**多数无需改**；需逐个确认没有「恒 false 会导致功能不可用但功能本该可用」的误判
- `featureCfgLoad` `:5287-5392`：`canAAbsent` 持久化读取 → 新板强制 true（忽略 NVS 里的值）

### 3.6 `web_api.h`（3 处 mcpReady + 拓扑 API）

- `:4170-4171` status JSON 已有 `topology` / `topologyName` → 新拓扑自动带上
- 拓扑选择端点：校验走 `vehicleProfileTopologyValid`（已含板级门控）→ 新板只会接受 `PARTY_ONLY`
- 3 处 `mcpReady`：同 `vehicle_logic.h`

### 3.7 `.ino`

| 位置 | 改动 |
|---|---|
| `:30` | `#include <SPI.h>` → 条件包含（`#if MCP2515_PRESENT`） |
| `:267-300` | CAN A 初始化段：无 MCP2515 板直接跳过，**不调用 `SPI.begin`**、**不调用 `Can_A.reset()`** |
| `:284-291` | 缺席分支：新板走「无控制器」路径，不进 `mcpParkForAbsentBus()` |
| `:335-344` | CAN A 任务创建：已被 `activeCanAAbsent()` 门控 |

### 3.8 面板（EN + zh）

- 拓扑选择项新增 `PARTY ONLY`（仅 RS485-CAN 板可见）
- CAN A 徽章显示 `ABSENT`（现有单 CAN 逻辑可复用）
- CAN B 徽章在 PARTY_ONLY 下显示 `PARTY`
- `vehicle_profile.h:543-548` 的 `activeProfileCanAName/CanBName` 按角色返回名称

### 3.9 `runtime_gate_pure.h` —— **不用改** ✅

`:155-165` `mcpTxResultReasonPure(msgValid, mutexAcquired, mcpReady, ...)` 是**参数化纯函数**，`mcpReady` 是入参不是全局量。新板不调用 MCP TX 路径即可，无需改动。

---

## 4. 编译产物策略

**一份源码，两个编译产物**（板型宏区分）：

| 产物 | 板型宏 | 控制器 | 允许拓扑 | 用途 |
|---|---|---|---|---|
| **包 A** | `BOARD_WAVESHARE_S3_CAN_2CH` | MCP + TWAI | 现有 3 种 | 刷板 1（双 CAN 模式，切回后 13/14 + 9/10） |
| **包 B** | `BOARD_WAVESHARE_S3_RS485_CAN` | TWAI only | 仅 `PARTY_ONLY` | 刷板 2（2/3 Party） |

> **两板固件必须同版本同逻辑**，否则角色表会漂移。所以板 1 也要刷新包 A —— 不能让板 1 停在旧的单 CAN 包上。
>
> FW_VERSION 建议：`v3.30.3-ws2ch.11`（两包同号，靠面板上的板型/拓扑标识区分），或 `.11-partyonly` / `.11-dualcan` 分开标记（更直观，但两板版本号不同）。

---

## 5. 测试影响面

【实测】涉及拓扑的测试用例共 **89 处，分布在 21 个测试文件**：

| 文件 | 命中数 |
|---|---:|
| `test_tsl9_routes_suite.cpp` | 25 |
| `test_tsl9_profile_capability_pure.cpp` | 9 |
| `test_tsl9_legacy_body_route_pure.cpp` | 7 |
| `test_v372_dms_nag_profiles_pure.cpp` | 6 |
| `test_v390_tsl9_legacy_route_pure.cpp` | 6 |
| `test_driver_monitoring_suite.cpp` | 6 |
| 其余 15 个文件 | 30 |

**好消息**：全部是**纯函数测试**，路线 A 的角色表改动正好落在这 89 处的覆盖范围内 —— 改错了会立刻被测出来。

### 需要新增的测试

1. `PARTY_ONLY` 的角色解析（CAN A = NONE，CAN B = PARTY）
2. `vehicleProfileTopologyValid` 的板级门控（RS485-CAN 板拒绝现有三种拓扑）
3. 代标规则：缺席角色 NONE 时不标新鲜；缺席角色 PARTY 时标 `CAN_TX_FRESH_PARTY`
4. `activeCanBIsParty()` 的缺席降级语义
5. `PARTY_ONLY` 下 Chassis/Body 系功能全部为 false（TLSSC restore / Banned / EU Unlock / ISA / ULC / PedalMap / Preheat / BodyControls）

### 回归口径（沿用本项目既有规范，不改）

- **必须做基线对比**：本仓库测试套件对 v3.30.3 已过时（HEAD 上本身 158/204 失败）→ 只看**新增失败数**
- Python 回归：`PYTHONUTF8=1` + `PYTHONIOENCODING=utf-8`
- JS 面板回归：`test_r79_hw3_browser.js` 在两棵树上均随机翻转 → 环境抖动，非回归
- 产物验收：`verify_package.py` 全过
- 分区表：板 1 已有基线（板上 = 包内 = 微雪原厂，逐字节一致）；**板 2 必须单独读它自己的 `0x8000` 核对**

---

## 6. 风险清单

| 风险 | 等级 | 说明 | 缓解 |
|---|---|---|---|
| `vehicleProfileTlsscRestoreSupported(id)` / `BannedCarSupported(id)` **签名不含 topology** | 高 | PARTY_ONLY 下必须为 false，否则板 2 会去注入 Chassis 帧 | 加 topology 参数；这是**破坏性签名变更**，会波及 `tlssc_replay.h:104`、`vehicle_logic.h`、NVS 加载路径 |
| `continuous_ap_runtime.h:46` 的硬路由映射 | 高 | 一处写错 → 帧发到错误总线 | 改为按角色解析；新增纯函数测试覆盖 4 种拓扑 × 2 个槽位 |
| `canAAbsent` 语义从「用户开关」变成「板型常量」 | 中 | 板 1 上仍是用户开关，板 2 上恒 true | 用编译期宏区分；板 2 隐藏该开关 |
| 新板分区表与板 1 不同 | 中 | 照抄会写坏分区 | 刷前 `read-flash 0x8000 0x1000` 读新板自己的核对 |
| `0x370` / `0x399` 到底在 Party 还是 Chassis | **最高** | 若不在 Party，板 2 无功能可用 | 实车抓包判定（`driver_monitor_capture` 两侧同时盯），**在固件开工前就该做** |
| `Can_A` 对象与 MCP2515 库在新板上的条件编译 | 中 | 编译期漏网 → 链接错误或运行期访问不存在的 SPI | 编译后 `verify_package.py` 增一条「无 MCP2515 符号」检查 |

---

## 7. 实施顺序建议

1. **先做抓包判定 `0x370`/`0x399` 归属** —— 这决定板 2 有没有功能可做，若没有则整个路线 A 不必做（板 2 退化为纯抓包器）
2. 支柱 1（角色表）+ 支柱 2（板级能力集）—— 纯函数层改动，先跑回归确认**现有三个拓扑行为零变化**
3. 支柱 3 + TX 屏障泛化 + 缺席语义
4. `continuous_ap_*` 的 `PartyB` 与路由重写
5. `.ino` / `can_runtime.h` 的编译期剔除
6. 面板与 API
7. 编译 EN + zh 两个包 → 基线增量回归 → `verify_package.py` → 打包
8. 等板子到位：刷板 2 → 接 2/3 → 抓包验证 → 板 1 刷包 A + 切双 CAN

---

## 8. 验收判据（板 2 上车后）

| 项 | 判据 |
|---|---|
| 启动 | 无重启循环，`uptimeS` 单调，`canHardReinit = 0` |
| 面板 | `CAN A ABSENT` + `CAN B LIVE PARTY`，`trafficAgeMs` 几百毫秒内 |
| TX 屏障 | 无 `CAN_TX_FRESH_MASK` 错误堆积 |
| 抓包 | `driver_monitor_capture` 在 CAN B 侧看到 `0x370` / `0x399` |
| 功能 | 扭矩 NAG 可开且 AP 门控自洽；Chassis/Body 系功能全部显示不可用 |
| 产物 | `verify_package.py` 全过；包内明文字面量无 `MCP2515` 残留路径 |
