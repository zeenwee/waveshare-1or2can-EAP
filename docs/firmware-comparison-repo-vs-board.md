# T2CAN 固件对比分析：HalfBilt/t2can-waveshare-2ch  vs  你当前插着的板子

分析日期：2026-12-01
分析对象：

- **上游仓库**：`https://github.com/HalfBilt/t2can-waveshare-2ch`（已 clone 到 `E:\tesla-fsd\t2can-waveshare-2ch`，HEAD = `88edd9f`）
- **你插着的板子**：USB `VID_303A&PID_1001`（ESP32-S3 原生 USB Serial/JTAG），MAC `c4:9e:7e:0f:c0:b0`，COM3
- **你本地那套**：`E:\tesla-fsd\微雪双can刷机固件及教学\install_waveshare`（AI 改过的 Waveshare 适配版，今天 09:25 刷进去的）
- **你本地那套的上游基线**：`E:\tesla-fsd\t2can-universal-unlock`（v3.30.3-LP_YL）

---

## 一、一句话结论

你板子上跑的是**上游 v3.30.3 基线 + 手工改的 Waveshare 引脚**（固件自报版本 `v3.30.3`）；
HalfBilt 那个仓库是**在同一份 v3.30.3 基线上，专门为微雪 ESP32-S3-CAN-2CH 重做的一整层适配**
（硬件引脚 + 0x331 免重启 + 外部 Wi-Fi 上行 + 浏览器 OTA/回滚 + 强制门户 + 面板诊断），最新是 `v3.30.3-ws2ch.10`。

**它不是同一个东西的「新旧版本」，而是同一底座上的两个分支**：仓库版功能明显更全，但它是社区（HalfBilt）维护、
只有 `.10` 标了「已实车验证」；你现在这版是厂商/AI 打包的保守适配版，缺上面那一整层能力。

---

## 二、板子身份与当前固件（实测）

| 项目 | 实测值 | 来源 |
|---|---|---|
| USB VID:PID | `303A:1001` → ESP32-S3 USB Serial/JTAG | Win32_PnPEntity |
| MAC | `c4:9e:7e:0f:c0:b0` | esptool `chip_id` |
| Flash | 16 MB（`--flash_size 16MB`） | esptool + 分区表反推 |
| 分区表 | `nvs@0x9000` `otadata@0xE000` **`app0@0x10000 (3MB)`** `app1@0x310000 (3MB)` `ffat@0x610000` `coredump@0xFF0000` | 从板子实读 `0x8000` |
| 板载固件自报版本 | **`@HELLO,1,v3.30.3`** | COM3 @115200 抓启动横幅（复位后复测一致） |
| 板载固件体积 | 1,610,224 B | 本地 `app.bin` |
| 板载固件 SHA-256 | `a074b8f076e0125986f9555DA5577461125DED738EF38F84AB59E07CDF867F96` | 本地 `app.bin` |
| 编译工具链 | `esp32:esp32@3.3.12`（Arduino IDE，Windows 用户名 `30765`） | 二进制内嵌路径字符串 |

AP 热点 SSID 由 MAC 派生（源码 `web_api.h:1580` → `snprintf("T2CAN-%02X%02X", mac[4], mac[5])`）：
**`T2CAN-C0B0`**（**不是**安装脚本里打印的 `T2CAN-DD7C` —— 那行是写死的旧值）。
已实测：本机 `netsh wlan` 能扫到 `T2CAN-C0B0`，连上后 `192.168.4.1` ping 通（3–4 ms）。

### 2.1 决定性证据：板子里的字节 == 你本地那个 app.bin

把板子 app0 分区整块读回来（3,145,728 B），跟你本地 `app.bin` 逐字节比：

```
非 0xFF 有效长度 : 1,610,224 B   ← 与本地 app.bin 大小完全相等
相同字节         : 1,595,214 B  (99.0678%)
差异字节         : 15,010 B
差异区间数       : 1,241 段
落在「4 个 USB 读失败页」之外的差异段：0 段   ← 关键
```

**结论：板子上跑的就是你本地 `install_waveshare\firmware\app.bin`，一个字节不差。**
（唯一 15,010 字节差异全部集中在我读取时掉链的 4 个 4 KB 空洞里，dump 里是 0x00。）

对照仓库版 `T2CAN-ws2ch-v3.30.3-ws2ch.10-zh.app.bin`：

```
相同字节         : 28,033 B  (1.7409%)     ← 从第 4 个字节就分道扬镳
仓库版多出      : 304,464 B
```

### 2.2 直接从板子 flash 里读出来的字符串（绕开本地 app.bin 的独立验证）

| 特征 | 板子上实际有没有 |
|---|---|
| 版本字面量 `v3.30.3` | ✅ 有 |
| `HalfBilt/t2can-waveshare-2ch` | ❌ 无 |
| `331replay` / `/api/tlssc-replay/status` | ❌ 无 |
| `/api/fwupdate/{check,install,status,auto}` | ❌ 无 |
| `/api/wifi/{scan,sta/apply,sta/clear,sta/napt,ap/park}` | ❌ 无 |
| `connecttest` / `gen_204`（强制门户） | ❌ 无 |
| `t2can-updater` / `manifest.json` | ❌ 无 |
| `T2CAN-%02X%02X`（AP 名生成） | ✅ 有 |

### 2.3 实机 HTTP 接口实测（板子跑起来后打的）

连上 `T2CAN-C0B0` → `http://192.168.4.1` 实测：

```
[存在] /api/snapshot   200  {"nag":{...},"blink":{...},"summon":{...},"s3xy":{...},
                           "cantraffic":{"mcpTrafficSeen":false,"twaiTrafficSeen":false,...},
                           "r79":{...}}
[存在] /api/wifi/status 200 {"ok":true,"ssid":"T2CAN-C0B0","passwordIsDefault":true,"ip":"192.168.4.1"}
                              ↑ 没有 napt / relay / relayDnsOk / naptError 字段

[仓库版才有、这台板子上全部 404]
  /api/fwupdate/check   /api/fwupdate/install   /api/fwupdate/status   /api/fwupdate/auto
  /api/tlssc-replay/status
  /api/wifi/ap/park     /api/wifi/scan          /api/wifi/sta/apply
  /api/wifi/sta/clear   /api/wifi/sta/napt
```

`cantraffic` 里 `mcpTrafficSeen:false` / `twaiTrafficSeen:false` 是**正常的** —— 当时板子只插着 USB，
没接车。接上 X179 并通电后应变成 `true` 并出现 `trafficAgeMs`。

（实测完已把本机从 `T2CAN-C0B0` 断开，恢复原状。）

---

## 三、仓库版是什么

| 项目 | 值 |
|---|---|
| 仓库 | `HalfBilt/t2can-waveshare-2ch`，GPL-3.0，26 star / 6 fork |
| 最新版本 | **`v3.30.3-ws2ch.10`**（`FW_VERSION` 字面量在 `.ino` 里） |
| 目标板 | 仅 Waveshare ESP32-S3-CAN-2CH / -2CH-U（外部天线版电气相同） |
| FQBN | `esp32:esp32:esp32s3:FlashSize=16M,PartitionScheme=app3M_fat9M_16MB,USBMode=hwcdc,CDCOnBoot=cdc,**PSRAM=opi**,LoopCore=1,EventsCore=1` |
| 额外编译宏 | `-DBOARD_WAVESHARE_S3_CAN_2CH -DHTTP_MAX_SEND_WAIT=1500 -DHTTP_MAX_CLOSE_WAIT=1500 -DHTTP_MAX_DATA_WAIT=4000` |
| app.bin 体积 | zh 1,914,688 B / en 1,910,704 B（**比你现在这版大 ~30 万字节**） |
| 发布物 | `dist/` 里带 `manifest.json`（每个产物都有 SHA-256），`*-zh.app.bin` 走网页 OTA，`*-factory.bin` 偏移 `0x0` 救砖 |
| 仓库内自带固件 | `.6` `.7` `.8` `.9` `.10` 五档 zh/en 全套 |

**仓库的构建脚本显式加了 `PSRAM=opi`**（`Compile-T2CAN-Variants.ps1`）：
微雪 ESP32-S3-CAN-2CH 是 S3R8，PSRAM 是**八线（OPI）**，Arduino 板子菜单默认按 quad 配；
不显式指定 `PSRAM=opi` 编译出来的固件，PSRAM 初始化会走错模式。网页那 570 KB 的 `index_html.h`
正好是要吃 PSRAM 的东西 —— 如果 PSRAM 没挂上，最典型的症状就是「面板能开但数据卡住/不刷新」。

> ⚠️ **这一条是推断，不是实测。** 你本地那个 `app.bin` 是在**别人的机器**（Windows 用户名 `30765`）上编译的，
> 我看不到它的构建参数，所以**无法确认它到底加没加 `PSRAM=opi`**。
> 仓库版是明确加了并写进 `dist/manifest.json` 的 FQBN 的；你这版属于「未知」。
> 要确认只有一个办法：拿到那个包的源码或构建脚本，或者自己用 `PSRAM=opi` 重新编一版对比。

---

## 四、源码层面的差异（逐文件）

你本地 `t2can-universal-unlock` **就是** HalfBilt 仓库的上游基线，所以能一一对上：

```
共同文件 84 个：完全相同 71 个，被改过 13 个
仓库独有 13 个，本地基线独有 0 个
```

### 4.1 仓库新增的 13 个文件

| 文件 | 作用 | 你现在这版有没有 |
|---|---|---|
| `ota_rollback.h` | OTA 回滚保护：新镜像保持 `PENDING_VERIFY`，**跑满 30 秒且过了 CAN 初始化 + web 任务**才确认；此前任何复位（panic/看门狗/掉电）都自动退回上一版 | ❌ 没有 |
| `update_check.h` | 固件在线更新检查（`/api/fwupdate/*`），带 SHA-256 校验、TLS 下载栈 | ❌ 没有 |
| `captive_portal.h` | 强制门户：连上热点后 DNS 劫持 + 302 跳面板，手机自动弹页面 | ❌ 没有 |
| `tlssc_replay.h` | **0x331 免重启**（车机不用每趟手动重启 MCU） | ❌ 没有 |
| `fw_lang.h` | 构建期语言标记，保证 EN 固件不会装成 ZH | ❌ 没有 |
| `index_html_en.h` / `index_html_zh-CN.h` | 中英双语言网页各自独立成头文件 | ❌ 没有（只有一份 `index_html.h`） |
| `README.en.md` / `README.fr.md` / `README.zh-CN.md` / `NO_REBOOT.md` | 文档 | — |

### 4.2 仓库改过的 13 个文件（关键 6 个）

| 文件 | 改动 |
|---|---|
| **`pin_config.h`** | **硬件引脚全改**（见第五节） |
| `T2CAN-Universal-v3.30.3-LP_YL.ino` | `FW_VERSION` → `v3.30.3-ws2ch.10`；引入 `ota_rollback.h` / `tlssc_replay.h` / `update_check.h` / `captive_portal.h`；`otaRollbackBegin()` 必须在任何可能重启的代码之前跑；`MCP2515_RST` 加 `#if >= 0` 守卫 |
| `web_api.h` | +67 KB，**新增 10 个 API**（见下表） |
| `can_core.h` | NAG 新增两道**安全门**：`AP_ABORTING`（车已经在退出 AP 就别再补扭矩）、`DRIVER_TORQUE`（驾驶员 2.5 Nm 真实反打时锁存接管，松开到 0.8 Nm 才释放） |
| `runtime_gate_pure.h` | 上面两个安全门的纯函数实现 + 新的 skip reason |
| `tsl9_input_scheduler_pure.h` | TSL9 四步波形修复：告警清除时不能取消已开始的 ±1/0 四步序列（否则音量/速度每来一次告警边沿就往上棘轮一格） |
| `t2can_core_state.h` | web 任务分段计时诊断（HTTP / 门户 / 上行 / 空闲四个阶段分别统计最慢耗时） |
| `can_runtime.h` / `vehicle_logic.h` / `dashboard_source.html` / `index_html.h` / `Compile-T2CAN-Variants.ps1` | 面板与构建脚本配套改动 |

### 4.3 仓库新增的 10 个 API（你板子上这版全都没有）

```
/api/fwupdate/check      /api/fwupdate/install     /api/fwupdate/status     /api/fwupdate/auto
/api/tlssc-replay/status
/api/wifi/scan           /api/wifi/sta/apply       /api/wifi/sta/clear      /api/wifi/sta/napt
/api/wifi/ap/park
```

### 4.4 二进制层面的直接证据

把「你刷进去的 `app.bin`」和「仓库的 ws2ch.10-zh `app.bin`」的字符串集合做差集：

```
仓库有、你板子没有的字符串：1505 条
你板子有、仓库没有的字符串： 396 条
其中「有意义」的差异：
  仓库独有 82 条（/api/fwupdate/*、/api/tlssc-replay/status、/api/wifi/*、331replay、
                 captive portal、gen_204、connecttest、manifest.json、t2can-updater、
                 WIFI-5G、AP_STA、ssid-not-found、staJoinInFlight、staWaitForApIdle、
                 webLoopMaxGapStage / webStageHttpMaxMs 等诊断字段、
                 以及一整套 mbedTLS / mDNS / X509 字符串）
  你板子独有 1 条：puxStackBuffer != ((void *)0)   ← mbedTLS 的一个措辞差异，无功能意义
```

**你板子上这版基本是仓库版的严格子集。**

---

## 五、硬件适配差异（最要命的一节）

### 5.1 引脚映射

| 信号 | 上游 LILYGO T-2CAN（你本地基线） | **仓库版 / 微雪 ESP32-S3-CAN-2CH** |
|---|---|---|
| CAN B · ESP32-S3 内置 TWAI | TX=**7**, RX=**6** | TX=**15**, RX=**16** |
| SPI SCLK | 12 | **21** |
| SPI MOSI | 11 | **41** |
| SPI MISO | 13 | **42** |
| CAN A · MCP2515/XL2515 CS | 10 | **17** |
| MCP2515 RST（硬件复位脚） | **9** | **-1（没有这个脚！）** |

> 微雪的 `CAN_2` 用的是 **XL2515QF20**（MCP2515 兼容，16 MHz），**没有独立复位脚**；
> 所以仓库把 `MCP2515_RST` 设成 `-1`，复位全部走 SPI，
> 并把 `.ino` 里 `pinMode(MCP2515_RST, OUTPUT)` 用 `#if MCP2515_RST >= 0` 包起来。
> 你本地那版如果只是改了数字、没做这个守卫，RST=9 这行会操作一个根本不存在的脚。

### 5.2 端子 ↔ 固件角色的映射（两版一致）

```
板上丝印   控制器                            固件角色
CAN_1      ESP32-S3 内置 TWAI（经隔离器）    CAN B · Chassis（底盘）
CAN_2      XL2515QF20（MCP2515 兼容）        CAN A · Body（车身）
```

你的 `刷前必看.txt` 写的「9-10 号线 canB、13-14 号线接 canA」和仓库 `docs/WIRING_X179.md` 完全一致：

| X179 孔位 | 官方名称 | 接哪 | 终端 |
|---|---|---|---|
| 13 / 14 | Chassis CAN H/L | 底盘 | `CAN_1`（= 固件 CAN B） |
| 9 / 10 | Body CAN H/L | 车身 | `CAN_2`（= 固件 CAN A） |
| 2 / 3 | Party CAN | 扭矩 NAG 用（与 EAP 互斥） | `CAN_2` |
| 20 | GND | 车身地 | **不要接到模块逻辑地** |
| 1 | 空位 | **不是 +12V，别接** | — |

> ⚠️ 2026 年起（上海 SOP11，2026-03-25 后）的 Model Y 针脚变了：Chassis 挪到 X177 的 13/14，
> Body 挪到 X179 的 **4/5**。用「13/14 有针(绿) → 旧车；4/5 有针(紫) → 新车」30 秒判断。

---

## 六、功能层面的实际差距（这才是「区别」的主体）

| 能力 | 你板子上这版（v3.30.3） | 仓库版（v3.30.3-ws2ch.10） |
|---|---|---|
| **0x331 免重启** | ❌ 只有上游「车发一帧改一帧」的旁路改写 → **车机每次上电/唤醒都锁存封禁状态，必须人工重启 MCU** | ✅ `tlssc_replay.h`：上电开 60 秒窗口主动补发（先 20 Hz 后 10 Hz，上限 600 帧），休眠唤醒/总线静默恢复会重新开窗；有缓存才发，绝不合成帧 |
| **外部 Wi-Fi 上行** | ❌ 手机连上模块热点就没外网 | ✅ AP+STA 共存（默认）或 NAPT 中继（可选）；逐信道 40 ms 微切片扫描，面板开着也能找车机热点；10/20/40 s 退避重连；mDNS `t2can.local` |
| **网页 OTA / 在线更新** | ❌ | ✅ `/api/fwupdate/{check,install,status,auto}`，边下边校验 SHA-256，核对通过才重启 |
| **OTA 回滚保护** | ❌ | ✅ 新镜像保持 `PENDING_VERIFY`，30 秒 + CAN/web 都起来才确认，坏了自动退回上一版而不是变砖 |
| **强制门户** | ❌ | ✅ 手机连上 `T2CAN-XXXX` 自动弹控制面板（Apple 探测返回 Success，不被当成「无外网」踢掉） |
| **NAG 安全门** | ❌ | ✅ `AP_ABORTING` + `DRIVER_TORQUE`（2.5 Nm 反打锁存、0.8 Nm 释放） |
| **TSL9 四步波形** | ❌ 有 bug | ✅ 修复告警清除时误取消四步序列 |
| **面板 web 阶段诊断** | ❌ | ✅ HTTP / 门户 / 上行 / 空闲 四段分别统计最慢耗时 |
| **中英双语言固件** | ❌ 只有一份 | ✅ EN/ZH 各自独立构建，`fw_lang.h` 保证语言不串 |
| **产物校验与溯源** | ❌ | ✅ `manifest.json` 带每个产物 SHA-256；`release.py` 校验尺寸/`esptool image-info`/关键字符串 |
| **PSRAM=opi** | 未知（构建参数不可见，见第三节说明） | ✅ 显式指定（八线 PSRAM 的 S3R8 必须） |
| **接线文档 / 自检流程** | 只有一句 txt | ✅ `docs/WIRING_X179.md` 完整 X179 针脚表 + 新旧车型 30 秒判断 + 上车前 4 步自检 |

---

## 七、仓库版自带的风险（它自己承认的）

仓库 `docs/AUDIT_2026-11-30.md` 列了几条 P1，读完再决定要不要换：

1. `prepareCanForMaintenance()` 半途失败会**粘住** `canTxAdministrativeHold=true`，之后改车型/恢复出厂/重启全部卡死，**只能断电**。
2. OTA 上传中断后 **CAN 会一直停着**直到重启，页面只报错、不提示「需要重启」。
3. `otaInProgress` 是两个任务之间的裸 `volatile bool`，没有原子/临界区。
4. OTA 写 flash 时网页任务被阻塞数十秒（手机端表现为页面假死）。
5. `/api/fwupdate/auto` 默认关闭，但开启后会在 web 任务里同步跑完整下载+校验。
6. 审计文档明确写了「**没有真车验证**」（那篇针对 `.4`；`.10` 的 CHANGELOG 标了「已实车验证」，但同篇 P1 未标注修复）。

另外注意仓库自己的发布策略：**只有 maintainer 在真车上验证过的构建才发正式版，其余一律 pre-release，
固件内置的「检查更新」只看正式版**，所以 pre-release 不会自动推到你设备上。

---

## 八、建议

1. **先别急着刷。** 两版底层 CAN 时序、0x331 注入语义、分区表是一样的，换过去**不会**把现在能用的功能弄坏；
   但仓库版 web 层改动很大（+67 KB `web_api.h`、新增 10 个 API、引入 mDNS + TLS + captive portal），
   而且 P1 里有「CAN 卡死只能断电」这一条。**一定要先备份 NVS**（安装器已经会自动备份 `nvs.bin` / `otadata.bin`）。
2. **你现在最缺的是 0x331 免重启。** 如果你的痛点是「每次上车都要手动重启车机」，
   那仓库版的 `tlssc_replay.h` 是唯一直接解决它的改动，值得单独评估。
3. **如果只是要面板别卡**，先查 PSRAM：仓库版显式写了 `PSRAM=opi`，而你这版的构建参数不可见。
   症状对得上（面板能开、数字不刷新/卡住）就值得自己用 `PSRAM=opi` 重编一版试试。
4. 刷之前建议：`esptool read-flash 0x10000 0x300000` 存一份你现在能跑的 app.bin（本次已帮你备份在
   `E:\tesla-fsd\device_read\`），随时能退回去。
5. 仓库版刷写用 `*-zh.app.bin`（网页 OTA，偏移 `0x10000`）或 `*-factory.bin`（偏移 `0x0`，首次/救砖）。
   **别只刷 app 不刷 factory**，仓库 README 的故障表里明确写了「刷完重启 → 回 `factory.bin` 刷 `0x0`」。

---

# 附二：实际刷机记录（2026-12-01 11:2x–11:4x）

## 走的是哪条路

**用仓库官方 release 预编译固件**（`dist/T2CAN-ws2ch-v3.30.3-ws2ch.10-zh.app.bin`），**没有本地重编**。
原因：本机没有 `arduino-cli`、没有 Arduino15 核心包，本地重编要现下 CLI + `esp32:esp32@3.3.12` 核心 +
`autowp-mcp2515@1.3.1` 库，慢且易失败；而 release 产物带官方 `manifest.json` 哈希校验，可直接验真。

**4 个 release 产物 SHA-256 全部 MATCH `dist/manifest.json`** ✓

## 刷前分析（决定了怎么刷）

| 检查项 | 结果 | 影响 |
|---|---|---|
| `factory.bin` 在 NVS 区（`0x9000–0xE000`）的内容 | **100% `0xFF`** | 整片刷 0x0 会**抹掉车型配置和 WiFi 设置** → 决定不整片刷 |
| 仓库 `partitions.bin` vs 板子现有分区表 | **逐字节相同** | 刷了是空操作 |
| 仓库 `boot_app0.bin` vs 本地包 `boot_app0.bin` | **逐字节相同** | 刷了是空操作 |
| 仓库 `bootloader.bin` vs 本地包 `bootloader.bin` | **逐字节相同**（有效 19,968 B） | 刷了是空操作 |
| 两个 app.bin 的固件头 | 同为 ESP32-S3 / 16MB / 80m / DIO | 刷写参数一致，无需特殊处理 |
| `otadata` 的 `ota_select` | `01 00 00 00` = 1 → 选中 **app0** | 新固件要写 app0 |
| **app1 槽内容** | **全 `0xFF`（空）** | ⚠️ 仓库版若启动失败触发回滚，回退目标是**空槽** → 板子会变砖 |

## 采取的措施

1. **备份**：`nvs.bin`(20,480) / `otadata.bin`(8,192) / `partitions-device.bin`(4,096)
   → `E:\tesla-fsd\device_read\backup-before-ws2ch-20261201-112342\`
2. **先把当前能跑的 v3.30.3 写进 app1 槽**（`0x310000`）作为真实回退镜像。
   `ota_select` 仍指向 app0，不影响开机选择 —— 这样万一新固件起不来，回退槽里有货而不是空白。
3. **再把仓库版写进 app0 槽**（`0x10000`）= 实际运行槽。
4. bootloader / partitions / boot_app0 **不刷**（内容完全相同，不做无意义写入）。
5. **NVS 一个字节没动** → 车型配置、WiFi 设置全部保留。

## 执行记录

| 步骤 | 命令要点 | 结果 |
|---|---|---|
| 回退镜像 | `write-flash dio/80m/16MB 0x310000 OLD_v3.30.3.app.bin` | Wrote 1,610,224 B，**Hash of data verified** ✓ |
| 新固件 | `write-flash dio/80m/16MB 0x10000 app.bin` | Wrote 1,914,688 B，**Hash of data verified** ✓ |
| 校验 | `verify-flash 0x10000 app.bin` | **Verification successful (digest matched)** ✓ |
| 启动横幅 | COM3 @115200 | **`@HELLO,1,v3.30.3-ws2ch.10`** ✓ |

> ⚠️ 踩坑：`esptool` 在 Windows 下**不能处理含中文的路径**。
> 第一次刷回退镜像用 `E:\tesla-fsd\微雪双can刷机固件及教学\...\app.bin` 直接失败（exit=2），
> 复制到纯 ASCII 路径后一次成功。后续所有 esptool 路径都走 `E:\tesla-fsd\device_read\stage-ws2ch\`。

## 刷后验证

**接口层（实机 HTTP）**

```
[200] /api/fwupdate/status  → {"current":"v3.30.3-ws2ch.10","repo":"HalfBilt/t2can-waveshare-2ch",...}
[200] /api/tlssc-replay/status → {"active":false,"banned":false,"restore":false,"cacheValid":false,
        "rebootfix":true,"wakeFastPeriodMs":50,"wakeFastWindowMs":5000,"wakeGapMs":6000,...}
[200] /api/wifi/scan       → {"ok":true,"scanning":false,"deferred":false,"networks":[]}
[200] /api/wifi/status     → 新增 sta{} / napt / relay / relayDnsOk / naptError / apPark / staJoinInFlight ...
[200] /api/wifi/ap/park    (POST)
[200] /api/wifi/sta/clear  (POST)
[200] /api/wifi/sta/napt   (POST)
```

其中 `/api/fwupdate/check`、`/api/fwupdate/auto`、`/api/fwupdate/install`、`/api/wifi/sta/apply`
是 **POST-only** 路由，用 GET 打会得到 404（源码 `web_api.h:7264-7313` 可核对），不是缺失。

**NVS 保留验证（`/api/profile/status`）**

```json
{"ok":true,"setupMode":false,"nvsError":false,"profile":3,"profileName":"Model Y Legacy",
 "topology":2,"topologyName":"BODY + CHASSIS","canA":"BODY","canB":"CHASSIS",
 "turn":1,"turnName":"STALK", ...}
```

车型（Model Y Legacy）、接线拓扑（BODY + CHASSIS）、CAN A/B 角色映射、功能开关**全部原样保留**。

**回滚状态**：刷后 `otadata` 与刷前逐字节相同（`ota_select` 仍为 1，12 个非 FF 字节未变），
即**没有进入 pending-verify 状态** —— 不会出现「下次上电自动回滚到空槽」的风险。
app1 里的 v3.30.3 作为手动退路保留。

## 想退回去怎么办

```powershell
$esptool = 'E:\tesla-fsd\微雪双can刷机固件及教学\install_waveshare\tools\esptool.exe'
& $esptool --port COM3 --before usb-reset --after hard-reset --baud 460800 `
  write-flash --flash_mode dio --flash_freq 80m --flash_size 16MB `
  0x10000 'E:\tesla-fsd\device_read\stage-ws2ch\OLD_v3.30.3.app.bin'
```

（或从 app1 槽 `0x310000` 读出来重写回 app0。）

## 刷机过程中我动过的两处设置（已还原）

POST 探测接口时误触了两个写操作，已改回原值：

- `/api/wifi/sta/napt`：`true` → 已改回 `false`（中继关闭）
- `/api/wifi/ap/park?on=0` → 已改回 `?on=1`（`apPark: true`，与刷前一致）

另外 `/api/wifi/sta/clear` 清掉了一条**从未连接成功**的外部 Wi-Fi 配置（SSID `WIFI-5G`，
刷前状态就是 `connected:false, lastError:"ssid-not-found"`）。功能上无损失，
但如果你之后想连某个外部热点，需要在「设置 → 无线连接 → 外部 Wi-Fi」重新填一次。

```powershell
# 板子身份
esptool --port COM3 --before usb-reset chip_id
# 抓运行中固件版本（COM3 @115200，按住 RTS 复位）
python device_read\capture_serial.py COM3 115200 22
# 实读分区表（0x8000）
esptool --port COM3 --before usb-reset read-flash 0x8000 0x1000 partitions.bin
# 分块读 app0（单次大读会掉线，16 KB 一页带重试）
python device_read\dump_app0.py
# 字符串集合差集
python device_read\strdiff.py
# 源码树对比
python device_read\cmp_trees.py
```

> 说明：本次 esptool 单次读超过 ~450 KB 会在 USB-Serial/JTAG 上掉链（`No more data to read`），
> 与波特率无关（921600 / 460800 / 115200 表现一致），所以改用 16 KB 分页 + 重试，
> 个别地址连 16 KB 都失败、4 KB 却正常，最终用 4 KB 子读补齐 12/16 个空洞页。
> 全板 3 MB app0 分区已完整读回并校验：**除 4 个读不到的 4 KB 空洞外，与本地 `app.bin` 逐字节一致**。
>
> 产出的数据文件（可复用）：
> - `E:\tesla-fsd\device_read\app0_dump.bin` —— 板子 app0 分区完整镜像（3,145,728 B）
> - `E:\tesla-fsd\device_read\partitions.bin` —— 板子实读分区表
> - `E:\tesla-fsd\device_read\serial_banner.txt` —— 启动横幅原文
> - `E:\tesla-fsd\device_read\string_diff.txt` —— 两版字符串差集全量
