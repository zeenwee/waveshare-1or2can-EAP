# 三路 CAN 双板方案（ESP32-S3-CAN-2CH + ESP32-S3-RS485-CAN）

> 文档日期：2026-12-02（v2，接入方确认分工后更新）
> 关联仓库：`E:\tesla-fsd\t2can-waveshare-2ch`（分支 `feature/party-only`，提交 `02d9a0a`）
> 关联固件包：`E:\tesla-fsd\T2CAN-3CAN-DualBoard-package\`（v3.30.3-ws2ch.11，两块板）
> 上一版固件包：`E:\tesla-fsd\T2CAN-WS2CH-SingleCAN-package\`（单 CAN，已刷入板 1，**保留未动**）
> 关联资料：`E:\tesla-fsd\device_read\ref-rs485can\`（官方 demo + 原理图 V2.2）

本文结论均标注 **【实测】**（本机命令输出 / 读到的官方源码与原理图网表）或 **【推断】**（基于实测证据的推导，未经实车验证）。

---

## 0.0 实施状态（2026-12-02）

方案已按**路线 A（拓扑驱动重构）**实现完毕并编译通过，详见
`板2 PARTY-ONLY 固件实现规格.md` 的「实施结果」一节。

- 固件版本 `v3.30.3-ws2ch.11`，两块板**同号同源**（一份源码、两个产物）
- 交付包 `E:\tesla-fsd\T2CAN-3CAN-DualBoard-package\`
- 回归：基线 204/46/158 → 改动树 205/47/158，**零新增失败**
- **仍然待实物确认**（见文末「实车前必做」）：板 2 分区表、0x370/0x399 归属、三对针脚实测

---

## 0. 已确认的分工

| 板 | 硬件 | 固件形态 | 接 X179 | 角色 |
|---|---|---|---|---|
| 板 1 | 微雪 ESP32-S3-CAN-2CH（双 CAN） | **双 CAN 模式**（`canAAbsent=False`） | `CAN_1`→13/14，`CAN_2`→9/10 | Chassis + Body |
| 板 2 | 微雪 ESP32-S3-RS485-CAN（单 CAN） | **新增 PARTY-ONLY 固件** | `CAN`→2/3 | Party |

- 9/10 之前不通是**线束问题**，已定位解决【用户确认】
- 后续会采购一根 3 CAN 线束【用户确认】
- 当前无实物板子在手，本阶段只做方案【用户确认】

---

## 1. 硬件核对（全部实测）

### 1.1 新板 CAN 是 ESP32-S3 内置 TWAI，不是 SPI MCP2515

官方 `demo\Arduino\examples\MAIN_WIFI_AP\WS_CAN.cpp:11-12`：

```c
twai_general_config_t g_config = TWAI_GENERAL_CONFIG_DEFAULT((gpio_num_t)TXD2, (gpio_num_t)RXD2, TWAI_MODE_NORMAL);
twai_timing_config_t t_config = TWAI_TIMING_CONFIG_250KBITS();
```

官方 `WS_GPIO.h:6-13`：

```c
#define GPIO_PIN_CH1      47    // CH1 Control GPIO
#define TXD1              17    // RS485 UART1 TX
#define RXD1              18    // RS485 UART1 RX
#define TXD1EN            21    // RS485 TX enable
#define TXD2              15    // CAN TWAI TX
#define RXD2              16    // CAN TWAI RX
```

| 项目 | 板 1 · ESP32-S3-CAN-2CH | 板 2 · ESP32-S3-RS485-CAN |
|---|---|---|
| CAN 控制器 | TWAI(内置) + XL2515QF20(SPI) | **仅 TWAI(内置)** |
| TWAI 引脚 | TX 15 / RX 16 | **TXD2 15 / RXD2 16** ✅ 一致 |
| SPI/MCP2515 | CS 17 / SCLK 21 / MOSI 41 / MISO 42 | **不存在** |
| 其它 GPIO | — | 17=RS485 TXD、18=RS485 RXD、21=RS485 TXD1EN、47=CH1 |

### 1.2 波特率不用改【实测】

`can_runtime.h:1012` → `twai_timing_config_t t = TWAI_TIMING_CONFIG_500KBITS();`
Tesla 总线 500 kbps。官方 demo 的 250 kbps 只是 demo 默认值。

### 1.3 原理图 V2.2 网表要点【实测】

| 项 | 结论 |
|---|---|
| CAN 收发器 | `U8`（TXD/GND/VCC/RXD/**VIO**/CANL/CANH/S）→ **内置数字隔离的隔离型收发器** |
| 数字隔离 | `U9 π163E31`：`TXD2→TXD2'`、`RXD2→RXD2'`（逻辑侧↔隔离侧） |
| 隔离侧地 | `SGND`（`U8.2`、端子 J5） |
| 逻辑侧地 | `GND` |
| DC 输入 | `J2: VIN(1) / GND(5)` → `XL1509-ADJE1` → 5V → `MP1605GTF-Z` → 3V3 |
| DC 输入地 | **逻辑侧 GND**（与 CAN 隔离侧 SGND 分开） |

**推论【推断】**：接车载 12V 不会破坏 CAN 隔离（DC 入口在逻辑侧，CAN 收发器在隔离侧）。

### 1.4 固件不会碰 RS485 引脚【实测】

- 全仓库 `Serial1 / Serial2 / HardwareSerial / UART_NUM` **零匹配**
- `.ino:39-40` 强制 `#if !ARDUINO_USB_MODE || !ARDUINO_USB_CDC_ON_BOOT → #error`，即 `Serial` 走 **USB CDC**，不占 UART0
- `.ino:30` `#include <SPI.h>` 需在新板变体里条件化

→ 只要新板变体把 MCP2515/SPI 段**编译期剔除**，GPIO 17/18/21 完全干净。

---

## 2. 为什么现有包不能刷到新板

### 2.1 阻断 1（致命）：MCP2515 不存在 → 开机无限重启

```
pin_config.h:14-16      新板无匹配板型 → fallback BOARD_WAVESHARE_S3_CAN_2CH
  └ .ino:281            SPI.begin(21, 42, 41, 17)       // CS=17 是 RS485 TXD，SCLK=21 是 TXD1EN
  └ .ino:284            if (activeCanAAbsent())          // 默认 true
      └ .ino:288        mcpParkForAbsentBus()
          └ can_runtime.h:963   Can_A.reset()
              └ mcp2515.cpp:41   reset()
                  └ setFilter → setConfigMode()
                      └ mcp2515.cpp:185 setMode()
                          └ readRegister(MCP_CANSTAT) & CANSTAT_OPMOD == mode?
```

`setMode()` 用**回读比对**判模式。新板无 MCP2515 → MISO 悬空 → 回读 `0x00`/`0xFF` → `OPMOD` 永远 ≠ `CONFIG(0x80)` → **`ERROR_FAIL`**。

```
→ mcpParkForAbsentBus() 返回 false
→ .ino:289-290  "absent-bus park failed! Rebooting..." → restartT2CanSafely()
→ 无限重启，板子起不来
```

### 2.2 阻断 2：逻辑角色反了

固件把 **Party 绑在 CAN A（MCP2515）**【实测】：

- `README.zh-CN.md:59` —— Party 接 `CAN_2`：NAG 扭矩 `0x370`、ALC `0x293`、`0x331`(YL)、转向意图 `0x24A`
- `continuous_ap_frames_pure.h:31` / `continuous_ap_fsm_pure.h:83` —— `PartyA && id==0x370` → Torque

新板只有 TWAI，而 TWAI 在模型里是 **CAN B 槽位 = Chassis**。

### 2.3 阻断 3：没有「Party 单总线」拓扑【实测】

| 位置 | 现状 |
|---|---|
| `vehicle_profile.h:63-68` | 拓扑只有 `YL_PARTY_VH` / `STANDARD_BODY_CHASSIS` / `STANDARD_PARTY_CHASSIS`，**每个恰好 2 条总线** |
| `vehicle_profile.h:122-137` | `CanAIsParty`/`CanAIsBody` 只在 CAN A；`CanBIsChassis` 只在 CAN B |
| `continuous_ap_types.h:4` | `enum class ContApRoute { None, BodyA, ChassisB, PartyA }` —— **无 PartyB** |
| `continuous_ap_runtime.h:46` | 硬映射 `bus==1?ChassisB:(topology==BODY_CHASSIS?BodyA:PartyA)` |
| `continuous_ap_runtime.h:145-146` | 注入路由 BodyA→MCP2515 / ChassisB→TWAI |

---

## 3. 板 2 固件的三条路线（待选）

### 路线 A · 拓扑驱动重构（推荐）

新增第 4 个拓扑 `VEHICLE_TOPOLOGY_PARTY_ONLY`，把「逻辑角色 ↔ 物理控制器」从硬编码改成拓扑表解析。

改动点：

| # | 文件 | 内容 |
|---|---|---|
| 1 | `pin_config.h` | 新增 `BOARD_WAVESHARE_S3_RS485_CAN`：`CAN_TX 15 / CAN_RX 16`，`MCP2515_PRESENT 0` |
| 2 | `pin_config.h` | 置 `SPI_SCLK/MOSI/MISO=-1`、`MCP2515_CS=-1` |
| 3 | `.ino:30` | `#include <SPI.h>` 条件化 |
| 4 | `vehicle_profile.h:63-68` | 新增 `VEHICLE_TOPOLOGY_PARTY_ONLY = 4` |
| 5 | `vehicle_profile.h:122-137` | 新增 `vehicleProfileCanBIsParty()`；三态判定改为拓扑表解析 |
| 6 | `vehicle_profile.h:106-112` | `vehicleProfileTopologyValid()` 接受新拓扑 |
| 7 | `continuous_ap_types.h:4` | `ContApRoute` 新增 `PartyB` |
| 8 | `continuous_ap_runtime.h:46` | 路由映射重写，支持 PartyB |
| 9 | `continuous_ap_runtime.h:145-146` | 注入路由加 `PartyB → TWAI` |
| 10 | `continuous_ap_frames_pure.h:31` + `continuous_ap_fsm_pure.h:83` | `PartyA||PartyB` 认 `0x370` |
| 11 | `continuous_ap_policy_pure.h:14-21` | 新增 Party 侧 gesture route 规则 |
| 12 | `can_runtime.h:662` | TWAI 帧的 TX 屏障标记：Party-only 板标 `CAN_TX_FRESH_PARTY`（不是 VH） |
| 13 | `can_runtime.h:774-781` | 单 CAN 模式的补位逻辑按板型调整 |
| 14 | `can_runtime.h:336-341 / 961-1004 / 1130-1142 / 1203-1210` | MCP2515 路径编译期剔除 |
| 15 | `continuous_ap_runtime.h:145` | `canTxMcpSendValidated` 编译期剔除 |
| 16 | `preheat_runtime.h:986 / 1037` | Vehicle/Body 路由编译期剔除 |
| 17 | `vehicle_logic.h` | NVS 拓扑持久化/校验接受新值 |
| 18 | `web_api.h` + 面板（EN/zh） | 拓扑选择 UI 新增一项；CAN A 显示 `ABSENT` |

**规模【推断】**：约 14 个文件、40–60 处角色相关站点。

**优点**：语义干净；以后再上第 4 块板只是加一条拓扑；不留下「在新板上 CAN A 其实指 TWAI」的语义陷阱。
**缺点**：改动面大，回归风险集中（但有基线增量回归兜底）。

### 路线 B · 板型级「控制器角色对调」

新板上让 TWAI 顶替 CAN A 的角色，复用 `YL_PARTY_VH` 拓扑（= CAN A Party + CAN B VH）。

改动点：把 `canAAbsent` 从「CAN A 缺席」泛化为「次要控制器缺席」；新增板型级控制器↔槽位别名。

**优点**：改动小得多。
**缺点**：「CAN A / CAN B」在代码里已渗透 14 个文件 36 处引用，做别名对调会留下长期陷阱；且 `YL_PARTY_VH` 的语义是「Party+VH」不是「Party-only」，新板用它会导致 VH 相关的 gate 逻辑判错。

### 路线 C · Party 专用精简固件

只保留 0x370 R-M-R、0x399/0x39B TSL9、0x24A 转向意图。

**优点**：体积小、行为可控、绝不会误碰 Chassis 功能。
**缺点**：单独一套代码要长期维护；放弃板 2 的 OTA/面板/BLE 等既有基础设施。

### 推荐：路线 A

理由：路线 B 的语义陷阱会长期存在；路线 C 是长期负债。路线 A 的成本集中在一次可控的重构，且本仓库有基线增量回归可兜底。

---

## 4. 跨板协作的三个坑（双板方案独有）

### 坑 1 · TSL9 不能两块板同时开

`continuous_ap_policy_pure.h:14-21`：

```c
if(!vehicleProfileTopologyValid(p,t)||vehicleProfileUsesYlTopology(p)) return ContApRoute::None;
const bool legacy = p==VEHICLE_MODEL_Y_LEGACY||p==VEHICLE_MODEL_3_LEGACY;
if(legacy) return t==VEHICLE_TOPOLOGY_STANDARD_BODY_CHASSIS && m==ContApMethod::StalkDouble
    ? ContApRoute::BodyA : ContApRoute::None;
```

- **板 1**（Y Legacy + BODY_CHASSIS）→ TSL9 走 **Body CAN(9/10)**，用 `0x372/0x373` 扭矩（`continuous_ap_frames_pure.h:31`）
- **板 2**（PARTY-ONLY）→ 需要新规则，TSL9 走 **Party(2/3)**，用 `0x399/0x39B`

两块板同时开 TSL9 会在两条总线上各发一轮转向灯请求 → 行为不确定。**必须只开一块**（建议只开板 1，板 2 只做扭矩 NAG + 0x24A）。

### 坑 2 · 功能所有权表必须写死并在面板上体现

| 功能 | 所需总线 | 归属 | 板 1 | 板 2 |
|---|---|---|:--:|:--:|
| 扭矩 NAG `0x370` | Party | 板 2 | ❌ | ✅ |
| TSL9 `0x399/0x39B` | Body 或 Party | **二选一** | ✅(Body) | ✅(Party) |
| 转向意图 `0x24A` | Party | 板 2 | ❌ | ✅ |
| `0x331` 免重启补发 | Chassis | 板 1 | ✅ | ❌ |
| TLSSC restore | Chassis | 板 1 | ✅ | ❌ |
| EU Unlock / Summon / R79 | Chassis | 板 1 | ✅ | ❌ |
| ISA 抑制 | Chassis | 板 1 | ✅ | ❌ |
| ULC `0x3F8` | Chassis | 板 1 | ✅ | ❌ |
| 踏板 `0x334` | Body | 板 1 | ✅ | ❌ |
| 电池预热 | Body | 板 1 | ✅ | ❌ |

> 依据：`tlssc_replay.h:104`、`can_core.h:894 / 1766-1768`、`vehicle_profile.h:266-285`、`vehicle_logic.h:1222`、`README.zh-CN.md:59`

### 坑 3 · AP 门控的数据可得性

扭矩 NAG 需要 AP 激活状态做门控（`can_core.h:1139-1172` 的 `c.targetId = 0x370`、仪表盘默认 `apStateId:'0x399'`）。

`CHANGELOG.md:1224` 明确写 **"Party-CAN `0x399 DAS_status`"** → 板 2 在 Party 上能自己读到 `0x399`【实测：读 CHANGELOG】→ **闭环在板 2 内部完成，不需要跨板通信** ✅

**但这依赖两个前提，都必须实车抓包确认**：

| 待确认 | 若在 Chassis | 若在 Party |
|---|---|---|
| `0x370` EPAS 扭矩 | 板 2 拿不到扭矩 NAG，价值只剩 TSL9/0x24A | 板 2 拿到扭矩 NAG ✅ |
| `0x399` DAS_status | 板 2 没有 AP 门控输入 → 扭矩 NAG 不可用 | 板 2 门控自洽 ✅ |

> **这是整个方案最大的单点风险。** 若两个帧都不在 Party，板 2 就没有任何可用功能，3 CAN 的意义要重新评估。

资料本身有冲突：本项目 `README.zh-CN.md:59` 说 Party 有 `0x370`；`flipper-tesla-fsd` 的 `HARDWARE.md` 说 `0x370 EPAS3P` 在 **Chassis(13/14)** 可见。

**判定方法（无需改代码）**：`driver_monitor_capture.h:12` + `driver_monitor_capture_pure.h:13` 已在 CAN A / CAN B **两侧同时**盯 `0x389 / 0x5D9 / 0x247 / 0x399 / 0x370`。

---

## 5. 板 1 侧的操作（不需要重刷）

| 步骤 | 操作 | 判据 |
|---|---|---|
| 1 | 面板「设置 → Service Mode → 单 CAN 模式」**关掉** | `canAAbsent=False` |
| 2 | 重启板 1 | `mcpReady=True`，`canHardReinit` 保持 0 |
| 3 | 看面板 | `CAN A LIVE BODY` + `CAN B LIVE CHASSIS`，`trafficAgeMs` 几百毫秒内 |
| 4 | 车型/拓扑 | 保持 `Model Y Legacy` + `BODY+CHASSIS`（与现状一致，无需改） |

**新收益**：切回双 CAN 后 Body 功能回归 —— **踏板 `0x334` 映射、电池预热**（`vehicle_profile.h:266-285` 走 `VehicleBusOnCanA`）。这两项目前在单 CAN 模式下是失效的。

**风险提醒**：之前「只拔 CAN_2 不改固件」会触发 11~15 秒硬重启风暴。现在 `CAN_2` 接到活的 9/10，`mcpReady=True`，storm 前提消失。但**先量 9/10 是活线再切**。

---

## 6. 供电与摆放

| 项 | 结论 |
|---|---|
| 新板 DC 输入 | `J2 VIN/GND`，7~36V，**逻辑侧**【实测：原理图】 |
| CAN 隔离 | 隔离型收发器 + π163E31 数字隔离，隔离侧地 = `SGND`【实测：原理图】 |
| 接车载电 | **可以**，不破坏 CAN 隔离【推断】 |
| 但 X179 | **没有 12V** —— 1 号针是空的（`docs/WIRING_X179.md:68`） |
| 默认方案 | 两块板各自 USB 供电（两条线）→ 建议带独立供电的 USB 集线器 |
| 可选 | 从车上别处取 12V 喂板 2，省一根 USB；取电点务必确认不与逻辑地混接 |

两个 AP：`T2CAN-xxxx`（板 1）、`T2CAN-yyyy`（板 2）。切热点切面板。

---

## 7. 3 CAN 线束采购与接线核对单

- [ ] 三对 CAN **各自双绞**，不与电源线捆在一起
- [ ] 两端都带 **H/L 标识**，接线前确认不接反
- [ ] **不要在总线中间并 120 Ω**
- [ ] 板 1 的 `R23`(CAN_1) / `R30`(CAN_2) 出厂通常不贴；新板 120R 跳线帽默认 NC → **中途分支接入时都别贴**
- [ ] **X179-20 车身地不接模块逻辑地**（两侧是隔离的，隔离侧参考地是板内 SGND）
- [ ] **不要接 X179-1**（空孔，不是 +12V）
- [ ] 接线前量线束两端 H-L：正常 ≈60 Ω（车两端各 120 Ω 并联）；≈120 Ω = 只有一端有终端；∞ = 空脚

---

## 8. 待办顺序

1. **板子接上** → 恢复板 1 的 `banned` / `tlsscRestore`（当前无实物，API 调不到）
2. **万用表量 9/10、2/3、13/14**（200 Ω 档量 H-L）
3. **板 1 切回双 CAN**（关「单 CAN 模式」+ 重启），确认 `CAN A LIVE BODY`
4. **板 2 刷 PARTY-ONLY 固件**，接 2/3，看面板 CAN 流量 + boot-capture 的 `0x370`/`0x399`
5. **抓包判定 `0x370`/`0x399` 归属** → 决定板 2 的最终功能集（最大风险点）
6. **分配功能开关**，尤其 TSL9 只开一块板

---

## 9. 验收口径（沿用本项目既有规范）

- **回归判定必须做基线对比**：本仓库测试套件对 v3.30.3 已过时（HEAD 上本身 158/204 失败），只看**新增失败数**
- Python 回归须设 `PYTHONUTF8=1`；控制台设 `PYTHONIOENCODING=utf-8`
- JS 面板回归唯一差异用例在两棵树上均随机翻转 → 环境抖动，非回归
- 产物验收：`verify_package.py`（明文字面量、NVS 契约、gzip dashboard 逐语言核对、app 镜像 magic `0xE9`、内嵌版本、回退固件哈希、分区表）
- 分区表三方一致：板上实测 = 包内 = 微雪原厂，逐字节
- **文档结论必须标明「推断」还是「实测」**
- 新板分区表**不能照抄板 1**（不同产品线）→ 刷前先 `read-flash 0x8000 0x1000` 读新板自己的核对
