# P4can 三路 CAN 控制板 · 接线表 + 采购单

> 适用：ESP32-P4-WIFI6 开发板（32MB Flash + 板载 ESP32-C6）+ 3× SN65HVD230
> 固件：P4can Universal Unlock v3.35.3（本地 `E:\tesla-fsd\P4can-universal-noreboot-plus`）
> 车辆：Model Y Legacy，X179 20 孔诊断口
> 编制日期：2026-12-02

---

## 0. 先看这三条硬约束

1. **SN65HVD230 是 3.3 V 器件，不是 5 V。** 直接吃板载 3V3，不需要电平转换，也不需要 5 V 供电。
2. **RS 脚必须接地 = 高速模式。** RS 接 VCC 或悬空 → 进入「低功耗待机」→ **驱动器关闭，完全不发送**（能收不能发）。这是最常见的翻车点。
3. **模块上的 120 Ω 终端电阻必须拆掉。** Tesla 总线两端自带终端，诊断口是中途分支；三个 120 Ω 会把总线拉到 40 Ω。

---

## 1. 采购单

### 1.1 必买

| # | 物料 | 规格 / 型号 | 数量 | 参考价 | 备注 |
|---|---|---|---:|---|---|
| 1 | **ESP32-P4-WIFI6 开发板** | 32MB NOR Flash + 板载 ESP32-C6 + 40PIN 排针 | 1 | ¥139.49–151 | 斑梨 `spotpear.cn` / 天猫「微雪旗舰店」。**不要买 16MB 版**，32MB 可直刷现成固件 |
| 2 | **SN65HVD230 CAN 收发器模块** | **3.3 V，丝印 VP230**（常见蓝色小板） | 3 | ¥3–8 / 个 | ⚠ 认准丝印 **VP230**。VP231/VP232/MCP2551 是 5 V 器件，不能直接接 3.3 V |
| 3 | **X179 连接器** | Tesla PN `1042620-02-A`（住友 6098-5620，20 孔） | 1 | ¥15–40 | 淘宝/1688 搜「1042620-02-A」或「6098-5620」 |
| 4 | **X179 端子** | Tesla PN `1099529-00-A`（住友 8100-3623） | 6 | ¥1–3 / 个 | 约 0.35 mm²，每孔一个 |
| 5 | **12V→5V 车载降压模块** | ≥2A，带保险丝 / 防反接 / TVS | 1 | ¥15–30 | 车规必备；也可直接选 12V→3.3V |
| 6 | **汽车保险丝 + 保险丝座** | 2A | 1 | ¥10 | |
| 7 | **屏蔽双绞线** | 2 对，0.2–0.35 mm² | 3 m | ¥10–20 | CAN H/L 必须成对绞合 |
| 8 | **USB-C 数据线** | 数据线（非充电线） | 1 | ¥10 | 烧录 + 串口日志 |

### 1.2 明确不需要买

| 不用买 | 原因 |
|---|---|
| 120 Ω 终端电阻 | 车端总线两端自带；模块上那个还要**拆掉** |
| 隔离 CAN 收发器 | 本方案是**非隔离共地**方案；隔离反而要多飞一根地线 |
| CAN 分析仪 / USB-CAN dongle | 跑不了现有固件 |
| 5 V CAN 收发器（TJA1050 / MCP2551 / VP231） | 电平与 SN65HVD230 不同，且本板 3.3 V 直驱 |
| 水平转接线 / 面包板 | 车内振动环境，直接焊接更可靠 |

### 1.3 可选但强烈建议

| 物料 | 用途 |
|---|---|
| TVS 二极管（如 SMAJ24CA）×3 | 车载瞬态保护，CAN 线入口处 |
| 120 Ω 电阻（备 2 个） | 仅在台架测试需要自建总线时用 |

---

## 2. 接线表

### 2.1 三路 CAN 控制器 → GPIO

> 来源：`P4can-universal-noreboot-plus\docs\README-upstream-v3.35.3.md` 第 51–62 行，
> 与本地 `can_gpio_pure.h:27` 的默认值 `{TX 20,22,26 / RX 21,23,27}` 完全一致。

| 控制器 | 物理总线 | TX | RX |
|---|---|---|---|
| **CAN 1** | BODY | **GPIO20** | **GPIO21** |
| **CAN 2** | CHASSIS | **GPIO22** | **GPIO23** |
| **CAN 3** | PARTY | **GPIO26** | **GPIO27** |

**ESP32-P4-WIFI6-POE-ETH 排针位置**（已按官方引脚定义图核对）：

| GPIO | 排针位置 | GPIO | 排针位置 |
|---|---|---|---|
| GPIO20 | 左列 第7 | GPIO22 | 右列 第6 |
| GPIO21 | 左列 第6 | GPIO23 | 左列 第4 |
| GPIO26 | 左列 第16 | GPIO27 | 右列 第19 |

> ⚠ **微雪 P4-WIFI6（非 POE 版）排针布局可能与上表不同**（27 GPIO vs 28 GPIO）。
> **接线以你手上那块板的丝印 / 引脚定义图为准，按 GPIO 号对号入座。**
> 3V3 取电：左列第1 / 第9；5V：右列第1 / 第2；GND：左右多针位。

**如果面板显示的 CAN GPIO 不是上面这组**：v3.35.2 加了 GPIO Settings，可在 Web 面板里改，写入 NVS 持久化（`can_gpio_runtime.h:58` 开机读取，`web_api.h:4474` 落盘）。
可用 GPIO 范围 = 0–54 去掉 SDIO 占用的 6 / 14–19 / 24 / 25 / 54。

### 2.2 SN65HVD230 模块 ↔ ESP32-P4（每路 6 根线）

| 模块丝印 | 芯片引脚 | 接到 P4-P4 | 说明 |
|---|---|---|---|
| `3V3` / `VCC` | 3 | 板载 **3V3** | ⚠ **3.3 V**，接 5 V 会烧 |
| `GND` | 2 | 板载 **GND** | 必须与板子共地 |
| `CTX` / `D` / `TXD` | 1 | 控制器 TX（GPIO20 / 22 / 26） | MCU → 驱动器 |
| `CRX` / `R` / `RXD` | 4 | 控制器 RX（GPIO21 / 23 / 27） | 接收器 → MCU |
| `CANH` | 7 | X179 对应脚 H | |
| `CANL` | 6 | X179 对应脚 L | |
| `RS` / `S`（若有） | 8 | **GND** | ⚠ **必须接地 = 高速模式**；接 VCC = 待机模式（只收不发）；悬空也不可靠 |
| `Vref` | 5 | 悬空 | 不用 |

单路完整接法（以 CAN 1 BODY 为例）：

```
SN65HVD230 #1                ESP32-P4-WIFI6            X179
  3V3  ────────────────────  3V3 (排针左1)              ─
  GND  ────────────────────  GND (排针左5)               ─
  CTX  ────────────────────  GPIO20 (排针左7)            ─
  CRX  ────────────────────  GPIO21 (排针左6)            ─
  RS   ────────────────────  GND                         ─
 CANH  ────────────────────────────────────────────────  9  (BD CAN H)
 CANL  ────────────────────────────────────────────────  10 (BD CAN L)
                                                        20 (GND) ──► 板子 GND
```

### 2.3 X179 针脚表

> 来源：Tesla `service.tesla.cn` Model Y `prog-188` connector `x179`

| 孔位 | 官方名称 | 线色 | 含义 |
|---:|---|---|---|
| 1 | — | — | ⚠ **空位，不是 +12 V，不要接** |
| 2 | Party CAN P | YE/LTBU | Party CAN H |
| 3 | Party CAN N | YE | Party CAN L |
| 4 | Body CAN P | （新车型） | Body CAN H（SOP10 之后） |
| 5 | Body CAN N | （新车型） | Body CAN L（SOP10 之后） |
| 9 | BD CAN P | BN/WH | Body CAN H |
| 10 | BD CAN N | BN | Body CAN L |
| 13 | CH CAN P | DKGN/WH | Chassis CAN H |
| 14 | CH CAN N | GN | Chassis CAN L |
| 20 | GND | BK | 车身地 |

### 2.4 两种总线方案（**先测针脚再选**）

**方案 A —— 常规 3/Y，Advanced EAP 方案**

| 信号 | X179 | 控制器 |
|---|---|---|
| Body CAN H / L | **9 / 10** | CAN 1 |
| Chassis CAN H / L | **13 / 14** | CAN 2 |
| Party CAN H / L | 2 / 3 | CAN 3（可选） |

**方案 B —— Model Y/YL 2026-04 之后（YL Profile）**

| 信号 | X179 | 控制器 |
|---|---|---|
| VH CAN H / L | **9 / 10** | CAN 1 |
| Body CAN H / L | **4 / 5** | CAN 2 |
| Party CAN H / L | 2 / 3 | CAN 3 |

> 固件里的 YL Profile 定义：CAN 1 = VH，CAN 2 = BODY，CAN 3 = PARTY。

**30 秒判断新旧**：万用表量 X179 上 **4/5 和 13/14 哪一对不是开路**
- 13/14 有针、4/5 开路 → 老车，用方案 A
- 4/5 有针、13/14 开路 → 新车，用方案 B

> **判据是「开不开路」，不是「60 Ω 还是 120 Ω」。** 车端终端是两端各 120 Ω 并联（量到 60 Ω）或只有一端有终端（量到 120 Ω）都说明这路有针且已终止；**∞（开路）才是空脚**。

### 2.5 供电与接地

| 项 | 接法 |
|---|---|
| 12 V 输入 | ⚠ **X179 诊断口没有 12 V**（1 号孔是空的）。12 V 必须从车上的常电 / ACC **另拉一根线** |
| 降压 | 12 V → 保险丝(2A) → 防反接 → TVS → 5 V → 板子 **5V 端子**（右列第1/第2）或 USB-C |
| SN65HVD230 供电 | 板载 **3V3**（3 片共约 30–60 mA，板载 3V3 轨足够） |
| **车身地** | ⚠ **X179-20（车身地）必须接板子 GND** |

> **接地这条和微雪隔离 2CH 板完全相反。** SN65HVD230 是非隔离器件，逻辑地与总线地必须共地；
> 否则接收器读到的共模电压超出 ±2~7 V 范围，会收不到帧甚至损坏芯片。
> （隔离板才是不接 X179-20。）

---

## 3. 刷固件

**32 MB 版可直接刷现成固件，无需编译。**

固件位置：`E:\tesla-fsd\P4can-universal-noreboot-plus\Final-Build\`
选 `*.FULLFLASH.REV3.X.merged.bin`（约 32 MB 全量镜像）。

1. 用**原生 USB** 口（板上标 `USB` 的 Type-C，不是标 `UART` 的那个）连接电脑
2. 下载模式：按住 **BOOT** → 点一下 **RST** → 松开 BOOT
3. 烧录（ESP32 Download Tool 或 esptool）：
   - 固件选 `.merged.bin`
   - 地址 `0x0`
   - Flash size **32MB**
   - 波特率 921600
4. 复位后打开串口（115200），确认启动日志

**烧录参数（若需要自己重编）：**

```
FQBN: esp32:esp32:esp32p4:ChipVariant=postv3,FlashSize=32M,PartitionScheme=app3M_fat9M_16MB,
       PSRAM=enabled,USBMode=hwcdc,CDCOnBoot=cdc,FlashMode=qio
```

- `ChipVariant`：**postv3（v1.x–3.2）/ prev3**，按你芯片版本选
- `USBMode=hwcdc` + `CDCOnBoot=cdc` → 运行时串口日志走原生 USB 口

**若买到的是 16 MB 版**：把 `FlashSize=32M` 改成 `FlashSize=16M`，
`PartitionScheme` 改 `app3M_fat9M_16MB`（该方案已存在于本地 boards.txt，
且与 32MB 表的 nvs@0x9000 / otadata@0xe000 / app0@0x10000 偏移一致，代码零改动）。
改 `Compile-P4-C5-C6.ps1` 第 59 行的 `$options` 即可。

---

## 4. 上电自检顺序（照着做，别跳步）

| 步骤 | 动作 | 期望 |
|---:|---|---|
| 1 | **只接 USB，不接车** | Web 面板能打开，三路都显示 `READY` |
| 2 | 万用表量 X179 4/5 与 13/14 | 确定方案 A 还是 B |
| 3 | 接 X179 + 降压供电，**仍不注入** | 打开 Listen-Only，三路都有帧，`trafficAgeMs` 在几百毫秒内 |
| 4 | 核对总线对应关系 | CAN 1 = BODY/VH、CAN 2 = CHASSIS/BODY、CAN 3 = PARTY，角色对不上就换线 |
| 5 | 量总线 H-L（断电） | 约 60 Ω 或 120 Ω，**不能是 40 Ω**（说明模块终端没拆） |
| 6 | 逐个打开功能 | 先开无风险的，观察有无新报警 |

---

## 5. 常见故障速查

| 现象 | 排查 |
|---|---|
| 面板打不开 | Wi-Fi 没起（板载 C6 未烧固件 / SDIO 接触不良）。先看 USB 串口日志有没有 `HOSTED_PINS_FAILED` |
| 能收不能发 | **RS 脚接了 VCC 或悬空** → 待机模式。改接地 |
| 一路完全无帧 | 该路 CANH/CANL 接反；或 X179 该对脚是空脚；或 3.3V 没上 |
| 帧有但错乱 | 终端电阻没拆（总线阻抗 40 Ω）；或没共地（X179-20 未接 GND） |
| 报 `bus off` | 波特率不对；或 CANH/CANL 接反；或地没共 |
| 复位 / 跑飞 | 供电电流不足或压降过大；检查降压模块和保险丝 |
| 串口无输出 | 插错口了 —— 用标 `USB` 的原生口，不是标 `UART` 的 |

---

## 6. 待实测项（**下单前先做**）

你车是 Model Y Legacy，实测 4/5 与 9/10 为空脚、只有 Party(2/3) + Chassis(13/14) 两路真针。

**请先做这两步再下单**：

1. 万用表量 **X179 的 13/14 之间**：不是开路 → Chassis 确认有针
2. 万用表量 **X179 的 2/3 之间**：不是开路 → Party 确认有针
3. 顺带量 **4/5 和 9/10**：若开路 → 确认是方案 A（老车）

> **如果确认只有两路真针**，CAN 3 就是摆设 —— 你手上现有的 Waveshare ESP32-S3-CAN-2CH
> （`CAN_1` = Chassis 13/14，`CAN_2` = Party 2/3）配合单/双 CAN 固件即可覆盖
> Chassis + Party 两路，上面这份采购单里的 **P4 板 + 3 个收发器都可以省掉**。

---

## 7. 本文档的证据来源

| 结论 | 来源 |
|---|---|
| 三路 CAN GPIO 映射 | `P4can-universal-noreboot-plus\docs\README-upstream-v3.35.3.md:51-62` |
| 120Ω 拆除 + 高速模式 | 同上 `:68-79` |
| CAN GPIO 可改 + NVS 持久化 | `can_gpio_pure.h:27-34`、`can_gpio_runtime.h:58`、`web_api.h:4474`、`P4can-universal-noreboot.ino:200` |
| 无串口命令入口 | 全工程 `Serial.read()` 仅 `can_usb_logger_task.h:58`（日志任务） |
| 无 C6 不致命 | `p4_network.h:198-208`（`p4NetworkPrepare` 失败仅置状态位） |
| 参考板为 ESP32-P4-WIFI6 | `pin_config.h:2` |
| 16MB 重编可行 | `toolchain\arduino15\...\boards.txt` + `tools\partitions\*.csv` 偏移一致 |
| X179 针脚表 | `device_read\exp_noexc\sketch\...\docs\WIRING_X179.md`（引自 Tesla 官方 `prog-188`） |
| SN65HVD230 引脚 / RS 模式 | TI SLOS346O datasheet（3.0–3.6 V；RS 接地=高速，接 VCC=待机） |
| 排针位置 | 斑梨官方引脚定义图（ESP32-P4-WIFI6-POE-ETH） |
| 现货价格 | 2026-12-02 实抓 spotpear.cn / 立创商城 / 天猫 |

> 标注说明：**规格与接线为文档/数据手册实证**；**价格为 2026-12-02 实抓报价**（会变）；
> **X179 哪几对脚有针为你的车的实测项，文档中未替你确认**。

---

# 附录 A · 备选板型方案（买不到 ESP32-P4-WIFI6 时）

> 2026-12-02 实抓 spotpear.cn 库存状态

## A.1 先看现货状态

| 板子 | 价格 | 库存 | 板载 C6 | Flash | 形态 |
|---|---:|---|:---:|---|---|
| 微雪 ESP32-P4-WIFI6（天猫旗舰店） | ¥151 | **有货** | ✅ | 32MB | 开发板 40PIN/27GPIO |
| 斑梨 ESP32-P4-WIFI6-POE-ETH | ¥139.49 | 未确认 | ✅ | 32MB | 开发板 40PIN/28GPIO |
| 斑梨 ESP32-P4-WIFI6 | ¥87 | ⚠ **缺货** | ✅ | 32MB（页面）/16MB（URL 冲突） | 开发板 40PIN/27GPIO |
| 斑梨 ESP32-P4-Module | ¥59.9 | ⚠ **缺货** | ✅ | 16/32MB | 模组 25×25mm |
| **立创商城 VIEWE P4+C6** | **¥37.58** | ✅ **自营现货** | ✅ | 16MB | 开发板 34GPIO |
| 斑梨 ESP32-P4-Core-DEV-KIT | ¥65.9 | ✅ 在售 | ❌ | 32MB | 开发板 2×20 |
| 斑梨 ESP32-P4-Core 核心板 | ¥48.9 | ✅ 在售 | ❌ | 16/32MB | 模组 24×20mm |

> ⚠ **斑梨 ESP32-P4-WIFI6 的 Flash 标注自相矛盾**：商品页正文与「资源简介」第 3 项都写
> **32MB Nor Flash**，但商品 URL 是 `...-16MB-Flash-...`，英文站描述也是 16MB。
> 下单前请**问客服确认**，或买回来看丝印/用 Flash 下载工具读 ID。

## A.2 路线 A：买斑梨 Core-DEV-KIT（¥65.9，在售）

### 采购增量（板子换掉，其余与主采购单一致）

| # | 物料 | 规格 | 数量 | 参考价 |
|---|---|---|---:|---|
| 1 | ~~ESP32-P4-WIFI6~~ → **ESP32-P4-Core-DEV-KIT** | 32MB，无 C6 | 1 | ¥65.9 |
| 2 | SN65HVD230 模块 | 丝印 VP230（3.3V） | 3 | ¥3–8 |
| 3 | X179 连接器 | `1042620-02-A` | 1 | ¥15–40 |
| 4 | X179 端子 | `1099529-00-A` | 6 | ¥1–3 |
| 5 | 12V→5V 车载降压 | ≥2A，带保险丝/防反接/TVS | 1 | ¥15–30 |
| 6 | 汽车保险丝 2A + 座 | | 1 | ¥10 |
| 7 | 屏蔽双绞线 | 2 对 | 3m | ¥10–20 |
| 8 | USB-C 数据线 | | 1 | ¥10 |

### 排针位置（**与 ESP32-P4-WIFI6 完全不同**，按此图接）

| 信号 | 位置 | | 信号 | 位置 |
|---|---|---|---|---|
| **GPIO20** (CAN1 TX) | 右列 第6 | | **3V3** | 右列 第5 |
| **GPIO21** (CAN1 RX) | 右列 第7 | | **VSYS** (5V 系统输入) | 右列 第2 |
| **GPIO22** (CAN2 TX) | 右列 第9 | | **VBUS** (USB 5V) | 右列 第1 |
| **GPIO23** (CAN2 RX) | 右列 第10 | | **EN** | 右列 第4 |
| **GPIO26** (CAN3 TX) | 右列 第12 | | **RUN** | 右列 第11 |
| **GPIO27** (CAN3 RX) | 右列 第14 | | GND | 右列 第3/8/13/18 |

右列完整（1→20）：VBUS · VSYS · GND · EN · 3V3 · GPIO20 · GPIO21 · GND · GPIO22 · GPIO23 · RUN · GPIO26 · GND · GPIO27 · GPIO32 · GPIO33 · GPIO46 · GND · GPIO47 · GPIO48
左列完整（1→20）：GPIO54 · GPIO53 · GND · GPIO13 · GPIO12 · GPIO11 · GPIO10 · GND · GPIO9 · GPIO6 · GPIO5 · GPIO4 · GND · GPIO3 · GPIO2 · GPIO8 · GPIO7 · GND · DM · DP

### 供电接法

- **12V → 降压 5V → `VSYS`（右列第2）**
- 3.3V：`3V3`（右列第5）→ 3 片 SN65HVD230
- ⚠ **3 片收发器 + P4 + C6 全挤板载 3V3，电流偏大**。建议降压模块**再出一路 3.3V** 专供收发器；至少保证 3.3V 轨能出 500mA。

### 这条路的后果（必须接受）

| | |
|---|---|
| ✅ CAN 三路 | 正常（GPIO 20/21、22/23、26/27 都在排针上） |
| ✅ 刷固件 | 32MB 直刷现成 merged，零改动 |
| ✅ 串口日志 | 插 Type-C（标 USB 的那个），115200 |
| ❌ **Web 面板** | **没有板载 C6 → 没有 Wi-Fi → 没有配置界面** |
| ❌ **装车后改配置** | **只能改代码重刷固件**（工程里 `Serial.read()` 只有 CAN 日志任务，无命令行解析器） |
| ❌ 补 C6 | 排针**没引出 GPIO14~19**（SDIO 六脚），只能焊模块底部焊盘 → 不建议 |

> **判断：这条路适合台架调试，不适合装车。**

## A.3 路线 B：买斑梨 Core 核心板（¥48.9，在售）

### 采购增量

| # | 物料 | 规格 | 数量 | 参考价 |
|---|---|---|---:|---|
| 1 | **ESP32-P4-Core 核心板** | 32MB 版，24×20mm，76 针 1mm 邮票孔 | 1 | ¥48.9–52.9 |
| 2 | SN65HVD230 模块 | VP230（3.3V） | 3 | ¥3–8 |
| 3 | X179 连接器 + 端子 | `1042620-02-A` / `1099529-00-A` | 1 套 | ¥20–50 |
| 4 | 12V→5V 车载降压 | ≥2A，带保险丝/防反接/TVS | 1 | ¥15–30 |
| 5 | **自研 carrier 板** | 76 针 1mm 邮票孔 | 1 | ¥20–60（嘉立创打样） |
| 6 | 汽车保险丝 2A + 座 | | 1 | ¥10 |
| 7 | 屏蔽双绞线 | 2 对 | 3m | ¥10–20 |
| 8 | USB-C 插座 + BOOT/RST 按键 | 贴片 | 若干 | ¥5 |

### carrier 板必须画的东西

- **3.3V 供电**：`ESP_3V3`（2 脚）+ `ESP_LDO_VO1~VO4`（4 脚）按技术手册的供电方案与上电时序接，
  **不能只拉 3.3V 就完事**
- **VBAT**（74 脚）单独引出（低功耗系统电源）
- USB 原生口（`USBD_N`/`USBD_P`，35/36 脚）+ BOOT/RST 按键（`ESP_EN` 1 脚 + GPIO35/36）
- 3 颗 SN65HVD230（3.3V）+ CANH/CANL 引到 X179
- X179-20 车身地 → carrier GND（**非隔离，必须共地**）

### 引脚可用性（已核对官方引脚表）

| 分类 | GPIO | 说明 |
|---|---|---|
| ✅ 可用 | 2–13、20–23、26–34、39–54 | **共 41 个** |
| ❌ 不可用 | 0、1 | 接了板载 32.768kHz 晶振 |
| ❌ 不可乱接 | 35–38 | 参与启动模式配置 |
| ⚠ 非 GPIO | 24、25 | USB2.0 FS 差分对（固件 `can_gpio_pure.h` 也把它们标为占用） |
| ❌ 未引出 | **14–19** | USB JTAG/HS 相关 |

默认 CAN 脚 **20/21、22/23、26/27 全部落在可用区** ✓

### 死结：这条路的无线救不回来

核心板**没有引出 GPIO14~19**，而 ESP32-C6 走 SDIO 恰好需要 18/19/14/15/16/17。
→ **在 carrier 板上加 C6 模块也接不了 SDIO**。
→ 唯一理论路径是让 C6 跑 UART AT 模式，但 P4can 固件的 `p4_network.h` 是按 SDIO 写的，
需要改固件（工作量大、且要与本地 `Compile-P4-C5-C6.ps1` 的 C5/C6 分支重新对齐）。

**所以路线 B 同样没有 Web 面板。**

### 这条路的价值

- 体积最小（24×20mm），最终成品完全可控，适合做**车规小板塞进车里**
- 便宜（¥48.9 vs ¥151）
- 但：**要打样、要等 5–7 天、要自己焊 76 针邮票孔、有 41 个 GPIO 要自己分配**

## A.4 三条路横评

| | 淘宝微雪 P4-WIFI6 ¥151 | Core-DEV-KIT ¥65.9 | Core 核心板 ¥48.9 |
|---|---|---|---|
| 现货 | ✅ 有货 | ✅ 有货 | ✅ 有货 |
| Flash | 32MB | 32MB | 16/32MB |
| 板载 C6 | ✅ | ❌ | ❌ |
| Web 面板 | ✅ | ❌ | ❌ |
| 三路 CAN | ✅ | ✅ | ✅（需 carrier） |
| 直刷现成固件 | ✅ | ✅ | ✅（需 carrier） |
| 额外工作 | 无 | 12V 降压 + X179 + 3 收发器 | **再打一块 carrier 板** |
| 装车后能否改配置 | ✅ | ❌ 重刷固件 | ❌ 重刷固件 |
| 适合 | **装车使用** | 台架调试 | 追求小型化车规成品 |

## A.5 结论

**如果目的是装车用**：A.1 表里带 C6 的才值得买 —— 淘宝微雪 ¥151（现货）
或斑梨 POE-ETH ¥139.49（32MB+C6）。比 Core-DEV-KIT 贵 74~85 块，
换来的是 Web 面板 + Wi-Fi 中继 + 抓包，以及**装车后能改配置**。这笔钱省不得。

**如果买不到 32MB+C6**：立创商城 VIEWE 那块 **¥37.58** 是最优解（16MB+C6，自营现货，成交 100+ 单），
代价是按 `app3M_fat9M_16MB` 重编一次固件（改 `Compile-P4-C5-C6.ps1:59` 一行）。

**如果一定要降到 ¥65.9 以下**：Core-DEV-KIT 只适合台架；Core 核心板适合做小体积成品，
但两者**都放弃 Web 面板**，装车后每次改配置都要拆线重刷 —— 请确认你能接受。

---

# 附录 B · 不用 Wi-Fi，改用 USB 访问 HTTP

> 需求：不要 Wi-Fi，用 USB 连电脑就能打开 HTTP 页面配置。

## B.1 先说结论：现有固件做不到，换板子也没用

| 事实 | 证据 |
|---|---|
| HTTP 服务器是 Arduino `WebServer server(80)`，**只绑在 Wi-Fi AP 的 netif 上** | `p4can_core_state.h:174` |
| 固件里**没有任何以太网代码** | 全工程 grep 无 `ETH.begin` / `esp_eth` |
| USB 上只有 **CDC/JTAG 串口**，Arduino 3.x 的 USB-OTG 栈不暴露 ECM/RNDIS 网卡 | `boards.txt:461-464`（`USBMode` 只有 `usb-otg` / `hwcdc`） |
| Arduino core 3.3.12 给 P4 的**板级菜单没有 ETH 选项** | `boards.txt` esp32p4 仅 14 个菜单项，无 `ETH*` |

→ **"USB 插上就用浏览器访问 HTTP"必须改固件。** 但改法有现成路径 ↓

## B.2 好消息：core 的 Ethernet 库已支持 ESP32-P4

| 证据 | 含义 |
|---|---|
| `libraries/Ethernet/src/ETH.cpp:199` `#elif CONFIG_IDF_TARGET_ESP32P4` | **P4 有专属 RMII 配置分支** |
| `ETH.cpp:55` `#define esp_eth_phy_new_ip101 esp_eth_phy_new_generic` | **IP101 PHY 已内建**（`ETH.h:84` `ETH_PHY_IP101` → TLK110 兼容） |
| `ETH.h:178` `begin(type, phy_addr, mdc, mdio, power, clk_mode)` | RMII 模式（板载 RJ45） |
| `ETH.h:181/183` `begin(type, phy_addr, cs, irq, rst, SPIClass&...)` | **SPI 模式（W5500）→ 任何 P4 板都能用** |
| 官方例程 | `ETH_W5500_Arduino_SPI` / `ETH_W5500_IDF_SPI` / `ETH_TLK110` |

> P4 的 RMII 引脚（`ETH_RMII_TX_EN/TX0/TX1/RX0/RX1_EN/CLK`）是**芯片固定的**，
> 所以走 RMII 必须用官方设计的板（IP101 就位）；走 W5500 则无此限制。

## B.3 硬件推荐

### 方案 A（最推荐）Core-DEV-KIT + W5500 + USB 网卡

| # | 物料 | 规格 | 数量 | 参考价 |
|---|---|---|---:|---|
| 1 | **斑梨 ESP32-P4-Core-DEV-KIT** | 32MB，无 C6，2×20 排针，Type-C 原生 USB | 1 | ¥65.9 |
| 2 | **W5500 以太网模块** | SPI 接口 + RJ45（SPI 模式，**不占 P4 固定 RMII 脚**） | 1 | ¥10–15 |
| 3 | **USB 转以太网适配器** | 千兆或百兆，电脑侧即插即用 | 1 | ¥20–40 |
| 4 | 3× SN65HVD230 + X179 连接器/端子 + 12V 降压 + 保险丝 + 双绞线 + USB-C 线 | 见正文 §1 | 1 套 | ¥60–120 |

**链路**：电脑 USB 网卡 → 网线 → W5500 → SPI → P4 → 浏览器 `http://<P4的IP>/`
**为什么最优**：Core-DEV-KIT 本来就没有 C6，正好符合"不要 Wi-Fi"；
Type-C 一根线同时供电 + 出串口日志；CAN 接线按 §2.1 / 附录 A.2 的 Core-DEV-KIT 排针表。

### 方案 B（少一个模块）直接用带 RJ45 的板

| # | 物料 | 规格 | 数量 | 参考价 |
|---|---|---|---:|---|
| 1 | **斑梨 ESP32-P4-WIFI6-POE-ETH** | 32MB + **板载 IP101 + RJ45** + 40PIN/28GPIO | 1 | ¥139.49 |
| 2 | **USB 转以太网适配器** | | 1 | ¥20–40 |
| 3 | 3× SN65HVD230 + X179 + 降压 + 保险丝 + 双绞线 | 见正文 §1 | 1 套 | ¥60–120 |

- 固件用 `ETH.begin(ETH_PHY_IP101, ...)` 直接驱动板载 PHY，不用外挂模块
- 板载 C6 硬件在，但你不用它（不配网、不开 AP）
- 总硬件 ≈ ¥220–300，比方案 A 贵约 ¥100，少一个 W5500 模块但板子贵

### 方案 C（不加任何以太网硬件）USB CDC 命令行

| # | 物料 | 规格 | 数量 | 参考价 |
|---|---|---|---:|---|
| 1 | 斑梨 ESP32-P4-Core-DEV-KIT（或立创 VIEWE ¥37.58） | | 1 | ¥38–66 |
| 2 | 其余同上，但不含 W5500 / USB 网卡 | | | |

- 给固件加串口命令解析（`web_api.h` 的 handler 底层可直接复用）
- 插 USB 敲命令配置，**不是浏览器页面**
- 硬件最省、固件改动最小

## B.4 固件要改的地方（无论哪个方案都得改）

| # | 位置 | 改动 |
|---:|---|---|
| 1 | `p4can_core_state.h:174` | `WebServer server(80)` 保留，但启动时机从 Wi-Fi 改为 ETH |
| 2 | `web_api.h:7150` | `IPAddress ip = WiFi.softAPIP()` → 改成 ETH 的 IP（页面显示用） |
| 3 | `web_api.h:4679` 附近 | 基于 AP IP 的主机校验 → 放行 ETH 侧 Host，否则浏览器会被拒 |
| 4 | `p4_network.h:198-208` | Wi-Fi 初始化改成**可跳过**（你要的就是不启 Wi-Fi） |
| 5 | 新增 | `ETH.begin(...)` 初始化（IP101 RMII 或 W5500 SPI）+ `server.begin()` 绑 `0.0.0.0` |
| 6 | 编译选项 | `USBMode=hwcdc,CDCOnBoot=cdc` 保持不变（USB 串口还要用） |

> ⚠ **第 3 条最容易漏**：不改主机白名单，页面能打开但 API 全 403。

## B.5 三方案对照

| | 方案 A（DEV-KIT+W5500） | 方案 B（POE-ETH+网卡） | 方案 C（命令行） |
|---|---|---|---|
| 硬件总价 | **≈¥102–200** | ≈¥220–300 | ≈¥100–190 |
| 外加模块 | W5500 + USB 网卡 | USB 网卡 | 无 |
| 浏览器 HTTP 页面 | ✅ | ✅ | ❌ 命令行 |
| 需要 Wi-Fi | ❌ | ❌ | ❌ |
| 固件改动量 | 中（ETH + W5500） | 中（ETH + IP101，RMII 脚固定） | 小（串口命令） |
| 板子是否带 C6 | 无 | 有但不用 | 无 |
| 推荐度 | ★★★★★ | ★★★☆ | ★★★（只要命令行就够） |

## B.6 ⚠ 三个必须澄清的误解

### 误解 1：两个 Type-C 可以各干一件事 → 不行

Core-DEV-KIT 的两个 Type-C（斑梨商品页「资源简介」原文）：

| 口 | 实际是什么 | 能干什么 |
|---|---|---|
| **Type-C** | **原生 USB**（FS，Hardware CDC/JTAG，固件默认用它） | 供电 + 烧录 + 运行时 CDC 串口 |
| **Type-C UART** | **CH343 桥接芯片**转出来的 UART | 供电 + 烧录 + 传统 UART 日志 |

第二个口是 **UART 桥**，不是第二个 USB 设备口 —— 它在硬件层面就不是 USB 协议，
**通不了 USB 网络协议**。而一个原生 USB 物理口也只能枚举成一个功能
（做 composite device 需要 tinyusb 手工组描述符，Arduino 不暴露）。

### 误解 2：P4 上做 USB 网卡 → Arduino 框架下不可行

实证：`arduino15\...\esp32\3.3.12\libraries\USB\src\` 全部头文件为
`USBHID / USBMSC / USBMIDI / USBAudioCard / USBVendor / USBHost*`，
**无 RNDIS、无 ECM**。

→ 要做 USB 网卡必须回到 ESP-IDF 手写 tinyusb ECM + lwIP netif，
且与现有 Arduino 工程冲突（工程量巨大，不可行）。

### 误解 3：需要两个口，一路供电一路数据 → 一根线就够

**USB 线本身同时供电和传数据。** 一根 Type-C 线插电脑，板子由电脑 5V 供电，
数据也走这根线。P4 侧的 USB 只需承担两件事：**供电 + 串口日志**。

### 那"USB 访问 HTTP 页面"到底怎么实现？

**在电脑侧实现，不在 P4 侧实现：**

```
电脑  ──[USB 网卡]── 网线 ──[W5500 / IP101]── SPI/RMII ──[P4]── HTTP 面板
```

浏览器访问 `http://<P4 以太网 IP>/`。USB 只是电脑到以太网的载体。
**P4 的 USB 完全不参与网络。**

## B.7 供电：12V→5V 是物理必需，可以换个形式买

只要板子要**脱离电脑、在车上独立工作**，12V→5V 这一步无法省 —— 降压电路是必需的，
区别只在于做成什么形态：

| 形态 | 物料 | 参考价 | 备注 |
|---|---|---|---|
| **车载 USB 充电器**（推荐） | 点烟器 12V → USB 5V，带保险丝/防反接/过压 | ¥20–30 | 一件顶掉「降压模块 + 保险丝 + 部分防反接」，自带 USB 口直接插 Type-C 线 |
| 裸降压模块 | 12V→5V 车载模块 + 2A 保险丝 + TVS | ¥25–40 | 布线自由、电流余量大 |
| 车机 USB 口取电 | —— | ¥0 | ⚠ **车机 USB 通常受电源管理控制**（熄火/开关断电），诊断设备需要常电；输出能力多为 500mA–1A，带 Wi-Fi 时峰值电流可能超 |
| 充电宝 | —— | ¥0 | 不含车规保护，不推荐 |

## B.8 ⚠ 地环流警告（别踩这个坑）

SN65HVD230 是**非隔离**器件，**X179-20 车身地必须接板子 GND**（见正文 §2.5）。
于是：

- 板子 GND ↔ 车身地 已连通
- 再用 USB 线连电脑 → **电脑地 ↔ 车身地 也被连通**

后果：

| 场景 | 风险 |
|---|---|
| 笔记本（电池供电、隔离良好） | 可接受 |
| 台式机（接市电） | ⚠ **地环流**，可能把车身地电位差灌进电脑 USB 口/主板 |
| 用电脑 USB 给板子供电 | ❌ **不要**：车地 → 板子 → 电脑USB地，把车载地电位差直接灌进电脑 |

**正确做法**
1. 板子**单独**用车载 12V→5V 供电，USB 线只做通信 —— 且最好用 **USB 隔离器**（¥20–40）
   或只接笔记本
2. 绝不要用电脑 USB 口给已接车的板子供电

## B.9 提醒

三方案都还是要**先量 X179 的 13/14 和 2/3 是否开路**（见正文 §6）。
如果只有两路真针，整条 P4 采购线都可以省掉。

---

# 附录 C · 修正：USB CDC-NCM 网卡方案（Type-C 选错了，要改用 MX1.25 口）

> **本附录修正附录 B 的三处结论**：B.1 表格第 3 行、B.6「误解 1」、B.6「误解 2」。
> 证据：本地 toolchain 实测 + 微雪官方文档 + Espressif 官方文档。
> 标注约定：**［实测］**＝本地代码/库直接读到的；**［文档］**＝厂商官方原文；**［推断］**＝由前两者推导。

## C.1 一句话结论

**方案成立，但你指定的那个 USB 口是错的。**

Core-DEV-KIT 上唯一能跑 USB 协议的是 **MX1.25 4PIN 口（USB 2.0 High-Speed OTG）**；
两个 Type-C 都是 **CH343 USB-UART 桥**，USB 协议在桥芯片里就终结了，P4 只能收到串口字节流，
**永远做不成网卡**。

换到 MX1.25 之后，Arduino-ESP32 3.3.12 核心里**已经内置了 NCM class 的脚手架**，
不需要重编 IDF，也不需要换框架 —— 但仍要自己写一段 lwIP 网卡胶水层（见 C.4）。

## C.2 三个 USB 接口的真实身份

| 物理接口 | 实际电路 | P4 侧看到什么 | 能做网卡吗 |
|---|---|---|---|
| Type-C（烧录） | CH343 USB-UART 桥 → P4 的 UART | 普通串口字节流 | ❌ |
| Type-C UART | CH343 USB-UART 桥 → P4 的 UART | 普通串口字节流 | ❌ |
| **MX1.25 4PIN**（+ 排针 DM/DP） | **P4 原生 USB_OTG HS 控制器** | USB 包 | ✅ 唯一 |

**证据**

- **［文档］** 微雪官方文档 `docs.waveshare.com/ESP32-P4-Core-DEV-KIT`「资源简介」原文：
  - "MX1.25 4Pin Connector — Uses an MX1.25 4Pin connector to expose the ESP32-P4's **USB 2.0 High-Speed OTG** signals"
  - "Type-C Interface — It can be used for power supply and program flashing"
  - "Type-C UART Interface — It can be used for power supply, program flashing, and serial debugging"
  - 三个接口被官方**分开列出**，说明 Type-C 与 MX1.25 走的是**两条不同的通路**。
- **［实测］** 本地引脚图 `_research\core_devkit_pinout_abra.jpg`：
  左列第 19/20 脚是橙色的 **DM / DP**（P4 的 HS 专用差分脚），
  而右列第 12/14 脚另标 **GPIO26 / GPIO27**（FS OTG）→ **DM/DP 不是 GPIO26/27**，
  说明 HS 差分对是独立引出、且与 MX1.25 相连。
- **［文档］** 同族板实测报告（GitHub `espkvm` / HARDWARE-NOTES.md）：
  "one USB-C: the CH343 flashing/console bridge. The USB 2.0 OTG HS that presents the
  keyboard/mouse to the target is on the **MX1.25 connector**, not a USB port"

## C.3 换对端口后，固件侧为什么成立

### C.3.1 控制器不冲突，但要改 USBMode

**［实测］** `boards.txt` 里 `esp32p4.menu.USBMode` 只有两个值：

| 选项 | `build.usb_mode` | 跑在哪个控制器上 |
|---|---|---|
| `USB-OTG (TinyUSB)`（默认） | 0 | **USB_OTG HS**（`esp32-hal-tinyusb.h:80` 注释：P4 上 rhport 固定为 1） |
| `Hardware CDC and JTAG` | 1 | 芯片内部 USB Serial/JTAG（GPIO24/25） |

**［实测］** 当前固件 `Compile-P4-C5-C6.ps1:59` 用的是 `USBMode=hwcdc`。
**但 Core-DEV-KIT 根本没把 USB Serial/JTAG 引到任何连接器**（两个 Type-C 都是 CH343），
所以刷到这块板子上：

- `Serial` = `HWCDCSerial`（`HardwareSerial.h:442-445`）→ **看不到任何日志**
- `can_usb_logger_task.h` 那套 `LOGGER HELLO` 命令行**永远不会有响应**

→ 换板子后第一个会踩的坑。

**正确配法**：`USBMode=usb-otg` + `CDCOnBoot=default`
→ 此时 `Serial` = `Serial0` = UART0（`HardwareSerial.h:450-454`），
串口日志走 CH343 的 Type-C UART 口，**USB_OTG HS 控制器整个留给 NCM**。

**［实测］** 端点够用：`esp32-hal-tinyusb.h:41-47` → P4 `CFG_TUD_NUM_EPS=15`、`CFG_TUD_NUM_IN_EPS=8`、
`CFG_TUD_ENDPOINT_SIZE=512`；NCM 只需 1 中断 + 1 bulk in + 1 bulk out。

### C.3.2 Arduino 核心里已经内置了 NCM class

**［实测］** `cores/esp32/esp32-hal-tinyusb.c:537-545`：

```c
#if CFG_TUD_NCM
__attribute__((weak)) bool     tud_network_recv_cb(const uint8_t *src, uint16_t size) { return false; }
__attribute__((weak)) uint16_t tud_network_xmit_cb(uint8_t *dst, void *ref, uint16_t arg) { return 0; }
__attribute__((weak)) void     tud_network_init_cb(void) {}
#endif
```

→ **在 sketch 里定义同名函数即可覆盖**，不用改 core。

**［实测］** `cores/esp32/esp32-hal-tinyusb.h:98-114`：

- `tinyusb_interface_t` 枚举含 `USB_INTERFACE_CUSTOM`
- 公开 API：`tinyusb_enable_interface(interface, descriptor_len, cb)`、
  `tinyusb_get_free_duplex_endpoint()` 等

→ 用 `USB_INTERFACE_CUSTOM` + `TUD_NCM_DESC_LEN` 就能把 NCM interface 拼进复合设备描述符。

**［实测］** 预编译库 `esp32p4-libs/3.3.12/sdkconfig`：

```
CONFIG_TINYUSB_NCM_ENABLED=y
```

**［实测］** `include/arduino_tinyusb/tinyusb/src/class/net/ncm.h` 存在，
`CFG_TUD_NCM_OUT/IN_NTB_MAX_SIZE=3200`。

→ **NCM class 驱动已经编进 libtinyusb.a，不需要重编 IDF。**

> **修正附录 B 的判断**：B.6「误解 2」当时写的是"Arduino 框架下不可行，
> 必须回 ESP-IDF 手写 tinyusb **ECM** + lwIP netif，工程量巨大"。
> 实测两点都不对：
> ① TinyUSB 官方**没有 ECM class**（本地 `class/net/` 下只有 `ncm.h`），
>    IDF 的 `usb_device_ecm` 组件本地也没有 → **NCM 才是唯一可用的**；
> ② Arduino core 里 NCM 的描述符挂载点、weak 回调、端点分配器**全都有**，
>    并不是"框架下不可行"。

### C.3.3 HTTP 服务几乎不用改

**［实测］** Arduino 的 `WebServer` 是**裸 lwIP socket** 实现：

- `libraries/Network/src/NetworkServer.cpp:57` → `lwip_accept(...)`
- `libraries/Network/src/NetworkClient.cpp` → **全文没有任何 `esp_netif`**

→ 只要 NCM 网卡的 netif 注册进 lwIP 并拿到静态 IP，
`p4can_core_state.h:174` 的 `static WebServer server(80)` **一行都不用动**，
浏览器直接开 `http://<P4 的 NCM IP>/`。

### C.3.4 Windows 免驱

**［文档］** CDC-NCM 在 Windows 10 1803 起 / Windows 11 **系统自带 UsbNcm.sys**，
枚举为网络适配器，无需手动装 INF。
（旁证：GitHub `CRThu/esp32-ncm` 实测描述"Windows 11 原生加载 UsbNcm.sys，
设备名 Espressif Systems USB net"，macOS/Linux 更直接即插即用。）

**［推断］** 首次插上会提示"网络不可访问"，需把该网卡手动设成与板子同网段
（例如板子 `192.168.7.1/24`、电脑 `192.168.7.2/24`），或让板子跑 DHCP server。

## C.4 固件要改的 4 处（方案 A 专属）

| # | 文件 | 改动 | 工作量 |
|---:|---|---|---|
| 1 | `Compile-P4-C5-C6.ps1:59` | `USBMode=hwcdc` → `USBMode=usb-otg`；`CDCOnBoot=cdc` → `CDCOnBoot=default` | 1 行 |
| 2 | 新增 `usb_ncm_netif.h/.cpp` | 实现 `tud_network_xmit_cb/recv_cb/init_cb`；lwIP netif 胶水；`tinyusb_enable_interface(USB_INTERFACE_CUSTOM, TUD_NCM_DESC_LEN, cb)` | **大头，≈300 行** |
| 3 | `p4_network.h` / `p4can_core_state.h` | 无 Wi-Fi 构建跳过 AP 启动；`WebServer` 80 端口不动 | 少量 |
| 4 | `web_api.h:4679`、`:7150` | 主机校验 + IP 显示从 `WiFi.softAPIP()` 换成 NCM 网卡 IP | 各 1 处 |

**唯一的技术风险在第 2 项的 lwIP netif 胶水层**：
本地预编译 include 里**没有** `esp_tinyusb` 组件（也就没有 `tinyusb_cdc_ncm_netif.c`），
需要从 ESP-IDF 官方 `esp_tinyusb` 组件搬一份过来，或自己手写 NTB 解包 + `netif->linkoutput` + pbuf 注入。

**可参考的现成实现**
- **［文档］** ESP-IDF v5.4 官方 `esp_tinyusb` 组件提供 **USB Network Device Example**，
  乐鑫 TinyUSB 指南明列支持 "CDC-ACM, MSC, MIDI, HID, DFU, **ECM/NCM/RNDIS**"
  → https://docs.espressif.com/projects/esp-iot-solution/en/release-v2.0/usb/usb_overview/tinyusb_guide.html
- **［文档］** 社区项目 `ESPNetkit/esp_usbnet_usbserial_with_web`：
  TinyUSB NCM + 板上 webserver，浏览器访问 `192.168.4.1` —— **与本项目目标完全一致**，可直接对照移植
  → https://github.com/ESPNetkit/esp_usbnet_usbserial_with_web

## C.5 接线（方案 A 最终版）

| 用途 | 接哪里 | 说明 |
|---|---|---|
| 常供电 5V | **Type-C（烧录口）** | 点烟器 12V→5V USB 充电器；**不要从车机 USB 口取电** |
| 烧录 | 同一个 Type-C，临时换接电脑 + 按 BOOT 进下载模式 | ⚠ **烧录时必须拔掉车载 5V**（两个 5V 源会打架） |
| 串口日志 | Type-C UART 口 | 平时插电脑看日志；`CDCOnBoot=default` 后走这里 |
| **USB 网卡** | **MX1.25 4PIN → USB-A 母座线 → 电脑** | 买 MX1.25 4P 转 USB-A 母线（¥5–10） |
| CAN | X179 | 不变，见正文 §2 |

**MX1.25 线必须先确认排针顺序**（VBUS / GND / D+ / D−）。
接错会把 5V 短到数据线上 → 板子烧毁或电脑 USB 口烧毁。
买回来先用万用表量通断再插。

**备选**：用排针的 DM / DP + GND + VBUS 自己接 USB-A 母座，
但 HS 差分线对阻抗/长度敏感，**别用面包板、别走长杜邦线**。

## C.6 采购增量（相对附录 B 方案 A）

| # | 物料 | 规格 | 数量 | 参考价 |
|---|---|---|---:|---|
| 1 | MX1.25 4P 转 USB-A 母座线 | USB 2.0 HS 数据线，短线优先 | 1 | ¥5–10 |
| 2 | **USB 隔离器** | 电脑侧必加，见附录 B.8 地环流 | 1 | ¥20–40 |
| 3 | （可选）车载 USB 充电器 | 12V→5V，见附录 B.7 | 1 | ¥20–30 |

**W5500 模块（¥12）+ USB 网卡（¥25）在本方案里可以省掉。**

## C.7 三条路横评（更新）

| 方案 | 新增硬件 | 固件工作量 | 风险 | 结论 |
|---|---|---|---|---|
| **A. USB NCM 网卡**（本附录） | MX1.25 线 ¥5–10 + 隔离器 ¥20–40 | ≈300–500 行，含 lwIP 胶水 | 中：描述符/胶水写错就枚举失败 | 你的目标形态 |
| **B. W5500 以太网**（附录 B 方案 A） | W5500 ¥12 + USB 网卡 ¥25 | 小：`ETH.h:181/183` 已有 SPI W5500 begin | 低：Arduino 官方库现成 | 兜底，最快跑通 |
| **C. USB CDC 命令行**（附录 B 方案 C） | 0 | 小：`can_usb_logger_task.h` 已有命令行 | 无网页 | 只能敲命令 |

**建议**：先走 B 验证三路 CAN 全部正常（当天可完成），
再决定是否投入 A 把链路换成"一根 USB 线直连"。

## C.8 提醒

无论走哪条，**都要先量 X179 的 13/14 和 2/3 是否开路**（见正文 §6）。
如果只有两路真针，整条 P4 采购线都可以省掉。



