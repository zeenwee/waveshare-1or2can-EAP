# T2CAN 三路 CAN 双板固件包 · v3.30.3-ws2ch.12

两块微雪 ESP32-S3 板凑齐 X179 的三对 CAN 总线。

|  | 板 1 | 板 2 |
|---|---|---|
| 硬件 | Waveshare **ESP32-S3-CAN-2CH** | Waveshare **ESP32-S3-RS485-CAN** |
| 固件镜像 | `T2CAN-v3.30.3-ws2ch.12-ws2ch-{en,zh}.app.bin` | `T2CAN-v3.30.3-ws2ch.12-wsrs485-{en,zh}.app.bin` |
| CAN A | XL2515（SPI），GPIO 17/21/41/42 | **不存在**（本板没有 MCP2515） |
| CAN B | ESP32-S3 内置 TWAI，GPIO 15/16 | ESP32-S3 内置 TWAI，GPIO 15/16 |
| 面板拓扑 | Body + Chassis / Party + Chassis | Party only |
| 接到 X179 | 13/14 (Chassis) + 9/10 (Body) | 2/3 (Party) |

> 这套固件解决了原来「3 对总线只有 2 个通道 → Advanced EAP 与扭矩 NAG 物理二选一」的死结：
> Advanced EAP / Body 系功能留在板 1，扭矩 NAG 挪到板 2。

---

## 1. 先看这三条（实车前必做）

### ① 板 2 的功能取决于 0x370 到底在哪条总线上 —— 最大单点风险

板 2 唯一的功能是**扭矩 NAG**，它靠 Party 总线上的 `0x370`。
但 `0x370` / `0x399` 归属哪条总线目前**没有实车判定**：

- 本项目文档写 Party
- flipper 的 HARDWARE.md 写 Chassis

**若 0x370 实际在 Chassis，板 2 就是一块没有功能的板。**
判定办法：板 1 切回双 CAN（下面第 4 节），用 `driver_monitor_capture` 让 CAN A / CAN B 同时监听，
看 `0x370` 出现在哪一路。

### ② 刷板 2 之前必须先读它自己的分区表

`partitions.bin` 是**板 1（2CH）实测**的表，板 2（RS485-CAN）属于微雪另一条产品线，分区可能不同。
`FLASH-RS485CAN.bat` 已经把这一步做进去了：先读回 `0x8000`、再校验 `app0` 是否在 `0x10000` 且 ≥ 1.82 MB，
**不通过就自动中止**，不会误写。

### ③ 万用表先量三对针脚

接之前用万用表确认 2/3、9/10、13/14 的归属，别照抄别人的针脚表。
X179 至少有 4 种电气变体（20/26 针、post-SOP10、X177），靠年份推不可靠。

---

## 2. 包内文件

```
firmware/
  T2CAN-v3.30.3-ws2ch.12-ws2ch-en.app.bin           板1 英文界面（写 0x10000）
  T2CAN-v3.30.3-ws2ch.12-ws2ch-zh.app.bin           板1 中文界面
  T2CAN-v3.30.3-ws2ch.12-ws2ch-en.FULLFLASH.merged.bin   板1 整片镜像(16MB)
  T2CAN-v3.30.3-ws2ch.12-ws2ch-zh.FULLFLASH.merged.bin
  T2CAN-v3.30.3-ws2ch.12-wsrs485-en.app.bin         板2 英文界面（写 0x10000）
  T2CAN-v3.30.3-ws2ch.12-wsrs485-zh.app.bin         板2 中文界面
  T2CAN-v3.30.3-ws2ch.12-wsrs485-en.FULLFLASH.merged.bin
  T2CAN-v3.30.3-ws2ch.12-wsrs485-zh.FULLFLASH.merged.bin
  partitions.bin            ← 板1实测，板2仅作对照，不直接写
  bootloader.bin / boot_app0.bin
  ROLLBACK-singlcan-v3.30.3-ws2ch.11-en.app.bin   ← 上一版单CAN固件(板1回退)
  ROLLBACK-original-v3.30.3.app.bin                ← 原始官方固件(回退)
tools/
  esptool.exe
  verify-partition.py     ← 校验读回的分区表
FLASH-WS2CH.bat           ← 刷板1
FLASH-RS485CAN.bat        ← 刷板2（自带分区表读取+校验）
manifest.json / SHA256SUMS.txt
```

**日常刷机只用 `.app.bin` 写 0x10000 就行**（分区刷）。
`FULLFLASH.merged.bin` 是整片 16MB 镜像，只在板子已经变砖、或者要连引导程序一起换时才用；
用之前务必先确认本板分区表一致。

---

## 3. 刷机

### 板 2（RS485-CAN）—— 有分区表闸门

```
FLASH-RS485CAN.bat COM3
```

流程：备份 NVS + otadata → 读回分区表 → 校验 → 写 app0 → 回读校验。
校验不通过会直接中止并提示不要烧。

### 板 1（CAN-2CH）

```
FLASH-WS2CH.bat COM3
```

流程：备份 NVS + otadata → 写 app0 → 回读校验。分区表和引导程序不动。

> 两个脚本都**不写** bootloader / partitions / boot_app0，也**不动 NVS**——
> 危险区开关、车型、拓扑设置全部保留。

> ### ⚠️ 升级固件不要用设备上的「Check for updates / Install update」
>
> 面板里那个按钮读的是**上游单板仓库** `HalfBilt/t2can-waveshare-2ch` 的 release feed
> （`update_check.h` 的 `T2CAN_FW_REPO` 编译期写死）。
>
> - **实测**：上游当前 `releases/latest` 是 `v3.30.3-ws2ch.10`，比本包固件的 `v3.30.3-ws2ch.12` 旧，
>   所以现在点它不会弹更新。
> - **推断**：上游一旦发布 `.13` 以上的稳定版，它会把**单 CAN 固件**推给双板设备，
>   装上去会丢掉 PARTY ONLY 拓扑和板型门控。
>
> 升级双板固件请用包里的 `FLASH-*.bat`，或面板里的 **Upload an Arduino application .bin**。

---

## 4. 面板设置

### 板 2

设置 → 接线 → 拓扑 → **Party only**（中文界面是「仅 Party」）。
板 2 的「单 CAN 模式」开关在界面上不可用（本板根本没有 CAN A，接口会返回 409）。

### 板 1

设置 → 接线 → 拓扑 → **Body + Chassis**（三路方案下选这个）。

刷完新固件后，如果之前开着「单 CAN 模式」（CAN A 缺席），把它**关掉**再重启，
CAN A 就会重新初始化、重新采集。**这一步不需要重刷固件。**

---

## 5. 功能矩阵

### 板 2 · Party only（CAN B = Party）

| 功能 | 状态 | 原因 |
|---|---|---|
| 扭矩 NAG（0x370） | ✅ 可用 | Party 在 CAN B |
| Advanced EAP / Auto Blinker 0x24A | ❌ | 没有 Body CAN，也没有 Chassis CAN |
| TSL9 NAG | ❌ | TSL9 走 Body CAN A 0x39B，归板 1 |
| EU Unlock / Summon R79 | ❌ | 需要 Chassis 总线 |
| ISA 抑制 | ❌ | 需要 Chassis 总线 |
| ULC 0x3F8 免确认 | ❌ | 需要 Chassis 总线 |
| TLSSC 恢复注入 | ❌ | 需要 Chassis 总线 |
| Banned Car | ❌ | 需要 Chassis 总线 |
| Body Controls | ❌ | 需要 Body CAN |
| 踏板 0x334 / AP Drive Profile | ❌ | 需要 Body CAN |
| 电池预热 | ❌ | 需要 Vehicle/Body 总线 |
| 0x331 补发 | ❌ | 走 Chassis 总线，归板 1 |

### 板 1 · Body + Chassis（CAN A = Body, CAN B = Chassis）

| 功能 | 状态 |
|---|---|
| Advanced EAP / Auto Blinker 0x24A | ✅ |
| TSL9 NAG（Body CAN A 0x39B） | ✅ |
| 0x331 补发（Chassis CAN B） | ✅ |
| TLSSC 恢复注入 / Banned Car | ✅ |
| EU Unlock / Summon R79 / ISA 抑制 / ULC 0x3F8 | ✅ |
| Body Controls / 踏板 0x334 / AP Drive Profile / 电池预热 | ✅ |
| 扭矩 NAG | ❌ Party 不在这块板上，归板 2 |

---

## 6. 接线

### 板 2（RS485-CAN）

- X179 **2/3（Party）** → 板子 CAN 端子的 H/L
- 本板 CAN 走数字隔离（π163E31），逻辑侧地 = `GND`，隔离侧地 = `SGND`
- DC 输入 `J2 VIN/GND` 在**逻辑侧**——所以接车载 12V 不会破坏 CAN 隔离
- 固件**完全不使用** UART/RS485：GPIO 17/18/21 一个都没碰，SPI 也没有初始化

### 板 1（CAN-2CH）

- X179 **13/14（Chassis）** → `CAN_1`（TWAI，GPIO 15/16）
- X179 **9/10（Body）** → `CAN_2`（XL2515，SPI）

### 接地

- X179-20 的**车身地不要接逻辑地**
- 接前量 13/14 约 120 Ω（R23/R30 出厂不贴）

---

## 7. 回退

把 `firmware/ROLLBACK-*.app.bin` 写到 `0x10000` 即可：

- `ROLLBACK-singlcan-v3.30.3-ws2ch.11-en.app.bin` → 上一版单 CAN 固件（板 1 已知可用）
- `ROLLBACK-original-v3.30.3.app.bin` → 原始官方固件

上一版完整单 CAN 包在 `E:\tesla-fsd\T2CAN-WS2CH-SingleCAN-package\`，**本包没有覆盖它**。

---

## 8. 验收记录

| 项 | 结果 |
|---|---|
| 仓库回归（基线树 `1b54261`） | 204 项 / 46 通过 / 158 失败 |
| 仓库回归（改动树） | 205 项 / 47 通过 / 158 失败 |
| 新增失败 | **0**（唯一变化是多了一个新用例 `test_party_only_topology_static.py`，通过） |
| 编译（两块板 × EN/zh） | 全部 SUCCESS |
| Sketch 占用 | 1,816,155 B / 3,145,728 B = **57%** |
| 分区表（板 1 实测） | app0 @ `0x10000` / `0x300000`（3 MB），镜像装得下 |

> 基线那 158 个失败是**仓库既有问题**：本机没有 C++ 编译器（g++/clang++/gcc 全无），
> 所有 C++ host 用例必然失败。判定回归必须跟基线做**集合比对**，不能只看绝对数字。

新增用例 `tests/test_party_only_topology_static.py` 直接从 `vehicle_profile.h` **解析真实角色表**
再算真值表，覆盖：角色表、拓扑族、板级能力集门控、PARTY_ONLY 下 Chassis/Body 系功能全 false、
板 1 三个老拓扑行为不变。

---

## 9. 还没做的（等实物）

1. 板 1 的 `banned` / `tlsscRestore` 恢复为开 —— 已确认要恢复，但板 1 不在线，API 不可达，未执行
2. 万用表量 2/3、9/10、13/14
3. 板 1 切双 CAN 后抓包判定 0x370 / 0x399 归属
4. 刷板 2 前读它自己的分区表（脚本已内置闸门）

---

## 10. 免责

本固件用于 Tesla Model 3/Y 的 CAN 总线研究与实验，涉及 AP 状态注入、扭矩干预等高风险功能。
在公共道路上使用可能违反当地交通法规，并可能导致车辆进入不受控状态。
使用者需自行承担全部风险，车辆行驶期间不得操作本设备。切勿在行驶中调整任何参数。
