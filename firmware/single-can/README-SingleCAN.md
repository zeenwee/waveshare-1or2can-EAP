# T2CAN-WS2CH 单 CAN 固件包

**基线**：`HalfBilt/t2can-waveshare-2ch` @ `88edd9f`（v3.30.3-ws2ch.10）
**本包定位**：微雪 ESP32-S3-CAN-2CH 板子，**只接一路 CAN**（X179 13/14 = Chassis），CAN_2（XL2515）悬空。

---

## 一、这个包解决什么问题

你的车是 Model Y Legacy（X179 上 13/14 有针、4/5 空 → 旧车），且没装 Advanced EAP。
所以 X179 的 **9/10（Body CAN）在这台车上是空脚**，只有 **Party（2/3）** 和 **Chassis（13/14）** 两路总线。

把 CAN_2 接在 9/10 上的后果（实测）：

| 现象 | 实测数据 |
|---|---|
| CAN A 一帧都收不到 | `mcp_rx_count=0`、`canARxFramesProcessed=0`、`mcpTrafficSeen=false` |
| 固件把它当故障 | 每 11~15 秒一次硬重启：`canHardReinit` 176 秒内 +16 |
| 硬重启会拆掉 CAN B | `recoveryTwaiFullReinit()` → TWAI stop/uninstall/install/start，**CAN B 每次盲 163 ms** |
| 永不收敛 | CAN B 一直有活帧 → `anyFresh` 恒真 → 重试计数被反复清零（`can_runtime.h:1433`）|

**本包把 CAN A 当作「合法缺席」而不是故障**，上述风暴从根上消失。

同时修掉了 0x331 免重启补发的**收尾失效**（见第四节）—— 那是「车机一直重启」更可能的主因。

---

## 二、接线

```
        X179（诊断口）                    Waveshare ESP32-S3-CAN-2CH
  ┌──────────────────────┐
  │ 13 Chassis CAN H  ●──┼──────────────▶ CAN_1 · H
  │ 14 Chassis CAN L  ●──┼──────────────▶ CAN_1 · L
  │                      │
  │  9 Body CAN H    ○   │   ← 不接（这台车上是空脚）
  │ 10 Body CAN L    ○   │   ← 不接
  │                      │
  │  2 Party CAN H   ○   │   ← 暂时不接；以后挪线就用它（能换回扭矩 NAG / TSL9 NAG）
  │  3 Party CAN L   ○   │
  │                      │
  │ 20 车身地        ○   │   ← 不要接到模块逻辑地（模块是隔离的）
  └──────────────────────┘
```

**要点**

1. **接的是 `CAN_1` 端子，不是 `CAN_2`**。板子丝印和固件角色是相反的：
   `CAN_1` = 固件 **CAN B · Chassis**（ESP32-S3 内置 TWAI），`CAN_2` = 固件 **CAN A · Body**（XL2515）。
2. **不要接 X179-20**（车身地）到模块逻辑地 —— 会让隔离失效。
3. **终端电阻**：板上的 `R23`（CAN_1）/`R30`（CAN_2）出厂不贴。诊断口是总线分支，**保持不贴**。
   接之前用万用表量 **13/14 之间应约 120 Ω**（车上两个 60 Ω 终端并联）；开路多半是接错口。
4. 供电用 USB 或车上常电都行。

---

## 三、单 CAN 模式下能用什么 / 不能用什么

| 功能 | 状态 | 原因 |
|---|---|---|
| **0x331 免重启补发** | ✅ 保留 | 补发全程走 CAN B（`twai_transmit`），门控四项条件与 CAN A 无关，TX 屏障只要 `CAN_TX_FRESH_VH` |
| **TLSSC 恢复注入（读改重发 0x331）** | ✅ 保留 | 同样走 CAN B；单 CAN 下 TX 屏障把 CAN A 记为已新鲜，等价于 VH-only |
| EU Unlock / Summon / R79 | ✅ 保留 | 与拓扑无关，走 CAN B 0x3FD |
| ISA Suppression / ULC 0x3F8 LAB | ✅ 保留 | CAN B |
| 扭矩 NAG（0x370） | ❌ 失效 | 0x370 在 Party 总线 |
| TSL9 NAG（0x399 / 0x39B） | ❌ 失效 | Legacy 的 TSL9 走 Body 或 Party，都不在 CAN B |
| Advanced EAP / 自动转向灯（0x24A） | ❌ 失效 | 0x24A 在 Party 总线 |
| 踏板映射 / AP Drive Profile（0x334） | ❌ 失效 | 0x334 在 Vehicle/Body 总线 |
| 电池预热 / Body controls | ❌ 失效 | 需 Vehicle/Body 总线 |

> 以后把 CAN_2 挪到 X179 **2/3**（Party），在面板上关掉「单 CAN 模式」并把拓扑切成 `PARTY + CHASSIS`，就能把扭矩 NAG 和 TSL9 NAG 一起拿回来。**不需要重刷固件。**

---

## 四、0x331 补发的安全修复（必须同批）

原实现里两道保险被同一个动作清零了，导致补发**永不收尾**（实测 ~0.94 帧/秒持续跑）：

| 保险 | 判据 | 原实现为什么失效 |
|---|---|---|
| 让位（车自己在发就让路） | `tlsNrStockMs && (now - tlsNrStockMs) < 2000` | `tlsNrArmWindow()` 把 `tlsNrStockMs = 0` → 整段判据被跳过 → 变成**无条件抢占** |
| 收尾（60 s 窗口 / 600 帧上限） | `tlsNrBurst >= 600` | `tlsNrArmWindow()` 把 `tlsNrBurst = 0` → **上限永远达不到** |

而窗口之所以被不停重开，是因为唤醒判定把 **CAN 子系统内部恢复**（epoch++ / recovery wake count++）当成了整车唤醒 —— 在 CAN A 死线场景下那每 11~15 秒变一次。

**本包的修法**

| 编号 | 改法 |
|---|---|
| S1 | 开窗**不再**清 `tlsNrStockMs` —— 让位判据永远有效，车自己在发 0x331 时不与真帧抢总线 |
| S2 | 新增本次上电的**绝对上限** `TLS_NR_MAX_TOTAL_FRAMES = 2400`，任何开窗都不能清零它；即使前面的判据全部失效，本次上电最多也只补 2400 帧（约 4 分钟 @10 Hz） |
| S3 | CAN 子系统内部恢复**不再**是唤醒信号，改为「本窗口停手」，等真正的总线级唤醒（总线静默后恢复 / 0x331 消失后重现）再开新窗 |

新的可观测字段（`/api/tlssc-replay/status`）：`totalFrames`、`maxTotalFrames`、`maxWindowFrames`、`suppressed`、`internalRecoveries`。

---

## 五、刷机

### 方式 A：面板 OTA（板子在线时最省事）

面板 → 设置 → 固件更新 → 「选择 .bin 文件」→ 选 `firmware/T2CAN-ws2ch-v3.30.3-ws2ch.11-singlcan-zh.app.bin` → 上传并刷写。

走 Arduino `Update` 库：写入 **app1** 分区并改 otadata，**NVS 不动**（危险区开关、车型、拓扑全部保留）。

### 方式 B：USB 分区刷（离线，推荐本包用这个）

双击 `FLASH-SingleCAN.bat`（可带串口参数，默认 COM3）。脚本会：

1. 备份 NVS（`0x9000`）与 otadata（`0xE000`）到 `backup-COMx/`
2. 把 `app.bin` 写进 app0（`0x10000`）
3. 回读校验

**不写** bootloader / partitions / boot_app0。

> 分区表**已实测**：板上 `0x8000` 的分区表与本包 `firmware/partitions.bin` **逐字节一致**（app0 @ `0x10000` / size `0x300000`），与本次构建用的 `app3M_fat9M_16MB` 方案吻合 —— 所以不动它是安全的。

### 回退

把 `firmware/ROLLBACK-original-v3.30.3.app.bin` 写到 `0x10000` 即可回到原厂 v3.30.3。

### 校验

`firmware/` 下所有文件的 SHA-256 见包根目录 `SHA256SUMS.txt` 与 `manifest.json`：

```powershell
Get-FileHash -Algorithm SHA256 '.\firmware\T2CAN-ws2ch-v3.30.3-ws2ch.11-singlcan-zh.app.bin'
```

---

## 六、刷完之后的面板

| 位置 | 表现 |
|---|---|
| 首页 CAN A | 徽章 `ABSENT`，流量 `ABSENT`，提示「CAN A 未接线」 |
| 首页 CAN B | 正常 `LIVE` |
| 系统页 | `canAAbsent: true`、`mcpReady: false`、`mcpState: 0`（READY）|
| 设置 → 接线 | **单 CAN 模式 · CAN A 缺席** 开关（默认开），切换后需重启生效 |

新 API：`POST /api/features/can-a-absent?enabled=0|1`

---

## 七、上车前的三阶段验证

**阶段 ① 台架（不接车，只插 USB）30 分钟**

| 检查 | 通过判据 |
|---|---|
| 硬重启 | `canHardReinit` **保持 0**（对照：现在 176 秒内 +16） |
| boot-capture | `hard_reinit_events=0` |
| CAN B 收帧 | `twaiTrafficAgeMs` 稳定 1~3 ms；高频采样 **max age < 20 ms** |
| CAN A | `ABSENT`，`mcpErrorFlags` 恒 0，无假帧 |
| 补发 | 没缓存到真 0x331 → **一帧都不发**；两个 `*-tx.csv` 的 `entry_count=0` |
| 系统面 | heap 稳定、`twaiBusOffCount=0`、`mcpBusOffCount=0` |

**阶段 ② 上车但先不开补发 15 分钟**

只接 13/14。开「恢复 TLSSC」+「封禁车辆」，但**先不开补发**。
观察：面板 `tlsNrCacheValid` 几秒内变 true（缓存到真 0x331）；`replayOk` 保持 0；`canHardReinit` 保持 0。
车机此时应完全正常（板子对车只读不写）。

**阶段 ③ 开补发，观察车机 30 分钟**

通过判据：

- `replayOk` 开始增长 → **但应在 60 s 窗口 / 600 帧上限 / 2400 帧总上限处停住**（S1+S2 生效的直接证据）
- `tlsWakeRearms` **不再持续增长**
- `tlsNrYielded` 开始增长（车自己在发 → 补发让位）
- 车机**不再重启** ← 最终验收指标

---

## 八、变更清单

| 文件 | 改动 |
|---|---|
| `vehicle_profile.h` | 新增 `canAAbsent` 状态与 `activeCanAAbsent()`；**13 个** `active*` 功能判据加入缺席降级（11 个无条件 + `PreheatSupported` / `ApDriveProfileSupported` 2 个条件式） |
| `can_runtime.h` | `mcpParkForAbsentBus()`（MCP2515 停在 configuration，不发不收）；监督器单总线分支纳入缺席模式；不创建 CAN A 采集任务；CAN B 服务循环把 CAN A 记为已新鲜 |
| `T2CAN-...ino` | 上电时缺席模式走 park 分支；跳过 CAN A 任务创建 |
| `can_input_arbitration.h` / `continuous_ap_runtime.h` | `mcpReady` 门槛在缺席模式下放宽 |
| `vehicle_logic.h` | NVS 键 `canAAbsent`（默认 **true**）；`canAAbsentApply()` |
| `web_api.h` | `POST /api/features/can-a-absent`；`/api/features/status`、`/api/system/stats`、`/api/snapshot` 增加 `canAAbsent` |
| `tlssc_replay.h` | S1 / S2 / S3 安全修复 + 新增观测字段 |
| `dashboard_source.html` / `zh-CN/dashboard_source_zh-CN.html` | CAN A 显示 `ABSENT`；设置页新增「单 CAN 模式」开关 |

---

## 九、构建与验收记录（实测）

| 项目 | 结果 |
|---|---|
| 编译 EN | `Sketch uses 1818495 bytes (57%)`，globals 98,688 B |
| 编译 zh-CN | `Sketch uses 1822579 bytes (57%)`，globals 98,688 B |
| 产物大小 | EN app 1,818,640 B / zh app 1,822,736 B（app0 = 3,145,728 B，余量充足）|
| 体积对照基线 ws2ch.10 | EN +2,096 B（+0.115%）/ zh +2,240 B（+0.123%）|
| Python 回归（204 项） | 基线 46 通过 / 改动版 46 通过，**新增失败 0、转通过 0**（共同失败 158 是仓库套件对 v3.30.3 本就过时）|
| JS 面板回归（28 项，Chromium） | 基线 16 / 改动版 17 通过，**新增失败 0**。唯一有差异的 `test_r79_hw3_browser.js` 在**两棵树上都随机翻转**（基线同样翻：b1 过 / b2 挂），属浏览器用例抖动，非本改动引起；不存在「改动版稳定失败而基线稳定通过」的用例 |
| 产物验收 | 明文字面量 8 项、NVS 契约 4 项、内嵌 dashboard 逐语言 6 项 + 未串台、app 镜像 magic `0xE9`、内嵌版本 `v3.30.3`、回退固件哈希、分区表 —— **全部通过** |
| 分区表 | 板上 `0x8000` 实测 = 包内 `partitions.bin` = 微雪原厂，**逐字节一致**；app0 @ `0x10000` / `0x300000`，nvs @ `0x9000` / `0x5000`，otadata @ `0xE000` / `0x2000` |
| 内嵌 dashboard | 直接从**已发布二进制**里解出 gzip 并核对文案（不是只看源码）|

---

## 十、已知边界

- **CAN A 缺席时不会初始化 MCP2515**，所以「CAN A 是活的」这件事没有任何验证手段 —— 靠的是你确认 9/10 是空脚。
- 切换「单 CAN 模式」需要整机重启（CAN A 采集任务是否存在在上电时决定）。
- **单 CAN 模式下 USB 采集模式的切换会被拒绝**（`canUsbRequestMode()` 要求 CAN A 任务存在且 `mcpReady`）。单 CAN 下这个模式本来也无意义，但面板上的切换会静默失败。
- 本包**没有**改 AP 口令、**没有**清默认上行 Wi-Fi、**没有**挂串口监听（按你的要求保持现状）。
- 原厂固件的 `banned` / `tlsscRestore` 两个危险区开关在 NVS 里保留，刷完仍然有效。
