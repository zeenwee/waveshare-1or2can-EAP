# HalfBilt/t2can-waveshare-2ch 开源度审计与风险评估

审计日期：2026-12-01
审计对象：`https://github.com/HalfBilt/t2can-waveshare-2ch` @ `88edd9f`（本地克隆 `E:\tesla-fsd\t2can-waveshare-2ch`）
审计方法：静态审计发布二进制 + 源码树 + 依赖链 + 实机接口 + 源码重建交叉验证
板子状态：已刷入 `v3.30.3-ws2ch.10`（SHA-256 与 `dist/manifest.json` 一致）

---

## 一、结论速览

| 问题 | 结论 | 依据 |
|---|---|---|
| 有没有源码没开源？ | **没有。** 仓库是上游公开仓库的**严格超集** | 上游公开 84 文件 = 本地副本 84 文件，零缺失；HalfBilt = 上游 84（13 个内容修改、0 删除）+ 22 个新增 |
| 有没有藏起来的预编译二进制？ | **没有。** 所有 `.bin` 都是构建产物 | `web/bin/factory-*.bin` 与 `dist/` 对应产物**逐字节相同**；`.gitignore` 只排构建缓存 |
| 依赖链有没有闭源组件？ | **没有。** | `autowp-mcp2515@1.3.1` = **MIT**，全 C++ 源码（mcp2515.cpp 784 行 / .h 503 行 / can.h 45 行）；ESP32 核心 = Espressif Apache-2.0；字体 = Geist OFL |
| 固件有没有偷偷往外发数据？ | **没有。** | 已发布二进制中**无任何源码之外的域名**；无长 base64/hex 负载；无遥测端点 |
| 有没有硬编码密钥？ | **只有公开的默认口令** | `T2CAN_AP_DEFAULT_PASSWORD "12345678"`、`T2CAN_DEFAULT_UPLINK_SSID "WIFI-5G"` / `"wt11112222"` —— 全是公开常量，不是后门 |
| 能不能从源码重建出发布产物？ | **能。** 残差 **0.12%**，且已全部解释 | 用 `esp32:esp32@3.3.12` + manifest 里同一个 FQBN 重建：HTTP 路由 **116 条逐条一致**、字符串集共 7,805 条、权威标记 11/11 + 4/4。体积差的 96,608 B 来自**一个编译开关** `build_opt.h` 的 `-fno-exceptions`（详见第六节） |
| 那风险在哪？ | **不在"藏源码"，在"设计取舍"** | 见第四节：API 无鉴权、默认上行凭据、OTA 无签名、默认 AP 口令 |

> **一句话**：这个项目在"代码透明"这一项上是干净的，你装的就是源码编译出来的东西。
> 真正的风险不在供应链，而在**几个开放默认值 + 无鉴权的控制面板**。

---

## 二、逐项核查过程

### 2.1 源码树完整性

```
上游 06066060606060/t2can-universal-unlock (公开)  84 文件
你本地 t2can-universal-unlock 副本               84 文件   → 完全一致，零缺失零多余
HalfBilt/t2can-waveshare-2ch                     106 文件   → 上游 84（13 改 0 删）+ 22 新增
```

22 个新增文件全部可解释，**没有一个是二进制 blob**：

| 类别 | 文件 |
|---|---|
| 新功能实现 | `tlssc_replay.h`（0x331 免重启）、`ota_rollback.h`（OTA 回滚）、`update_check.h`（在线更新）、`captive_portal.h`（强制门户）、`fw_lang.h`（语言标记） |
| 生成的头文件 | `index_html_en.h` / `index_html_zh-CN.h`（由 `tools/build_dashboard.py` 从 `dashboard_source.html` 生成，生成脚本在仓库里） |
| 文档 | `README.{md,en.md,fr.md,zh-CN.md}`、`NO_REBOOT.md` |
| 网页资源 | `web/index.html`、`web/manifest-*.json`、`web/demo/*` |
| 构建产物 | `web/bin/factory-{en,zh}.bin`（与 `dist/` **逐字节相同**） |

**13 个被修改的上游文件**（全部在 git 历史里可查）：
`pin_config.h`（硬件引脚）、`T2CAN-Universal-v3.30.3-LP_YL.ino`（版本号+新模块引入）、
`web_api.h`（+67KB，10 个新接口）、`can_core.h`（NAG 安全门）、`runtime_gate_pure.h`、
`tsl9_input_scheduler_pure.h`、`t2can_core_state.h`、`can_runtime.h`、`vehicle_logic.h`、
`dashboard_source.html`、`index_html.h`、`Compile-T2CAN-Variants.ps1`

### 2.2 预编译二进制排查

仓库里 22 个 `.bin`，全部是**构建产物**，不是黑盒：

| 文件 | 性质 |
|---|---|
| `dist/*.app.bin` ×10 | 历史版本发布物（.6/.7/.8/.9/.10 × zh/en） |
| `dist/*.factory.bin` ×10 | 上面这些的整片合并镜像（`0x0` 起） |
| `web/bin/factory-{en,zh}.bin` | 与 `dist/` 对应产物**逐字节相同**（SHA-256 一致），供网页端救砖用 |

`.gitignore` 只排除 `build_variants/`、`Final-Build/`、`__pycache__/`、`*.pyc` —— **没有任何源码被排除在仓库外**。

### 2.3 依赖链

| 依赖 | 版本 | 许可 | 源码 |
|---|---|---|---|
| Arduino CLI | 1.6.0 | GPL | 官方 |
| ESP32 核心 | `esp32:esp32@3.3.12` | Apache-2.0 | Espressif |
| MCP2515 驱动 | `autowp-mcp2515@1.3.1` | **MIT** | `github.com/autowp/arduino-mcp2515` |
| Geist / Geist Mono 字体 | 子集内嵌 | SIL OFL 1.1 | Vercel |
| Python zopfli | — | Apache-2.0 | 官方 |

**无闭源依赖。** `autowp-mcp2515` 我已实际下载验证：MIT 许可 + 全 C++ 源码 + 3 个示例。

### 2.4 已发布二进制 vs 源码：交叉验证

**域名审计**（把二进制里所有 ASCII 串里的域名提取出来，逐个和源码里的域名集合比对）：

```
ws2ch.10-zh : 二进制中域名 115 个
   源码可解释的: api.github.com, manifest.json, app.bin, t2can.local,
                 hotspot-detect.html, connecttest.txt, canonical.html,
                 apple-touch-icon.png, boot-capture.csv, cana-tx.csv, canb-tx.csv,
                 capture.csv, log.csv, geist-lab.woff, geist-mono-lab.woff
   不可解释的: 全部是误报
     · sta.ssid / ap.chan / sta.pswd ...  → ESP-IDF 内部结构体成员名
     · www.entrust.net / www.digicert.com / e-szigno.hu / godaddy.com /
       ssl.com / www.xrampsecurity.com → mbedTLS **内置 CA 包**的签发者
                                              （e-szigno.hu 是 WiFi Alliance 测试 CA）
```

**可疑负载扫描**：长 base64 串 **0 条**、长 hex 串 **0 条** → 没有藏起来的加密负载。

**敏感关键词**：`beacon`(WiFi beacon) / `vin`(MOVING/univInit 等词内子串) / `secret`(TLS 扩展名) /
`password`(WPA 校验) / `BEGIN RSA`+`BEGIN PRIVATE`(mbedTLS CA 包自带的测试私钥) —— **全部来自 ESP-IDX/mbedTLS 运行时，没有一项来自项目代码**。

**证书材料**：7 组 `-----BEGIN/END`，222 个 DER 头 —— 就是 mbedTLS 内置 CA 包，**不是项目私钥**。

**结论：已发布二进制里不存在源码解释不了的东西。**

---

## 三、源码重建交叉验证

**已完成，结果见第六节。** 一句话：从仓库源码重建出来的固件，和已发布产物在**功能面完全一致**（116 条 HTTP 路由逐条相同、权威标记 15/15 命中），
体积差 **94 KB（4.8%）** 已被 100% 归因到**一个编译选项**（`build_opt.h` 的 `-fno-exceptions`），归因后残差仅 **0.12%**。

> 这是本次审计最关键的一条：它排除了"发布二进制里多了一块你看不见的代码"这个可能性。

---

## 四、真正的风险点

### 🔴 R1 高：控制面板 API 完全无鉴权、无 CSRF 防护

全仓库 `web_api.h` 里 **没有任何** `Authorization` / `Bearer` / token / session / 登录校验；
也 **没有** `Origin` / `Referer` / CSRF / Host 头校验（`server.hostHeader()` 只在强制门户的 404 处理里用来判断要不要返回门户页）。

后果：
- **只要能访问到 `192.168.4.1` 或 `t2can.local`，就能调用任何接口** —— 包括 `/api/features/banned`（改变 0x331 注入）、`/api/nag/update`（改变扭矩 NAG）、`/api/r79/update`、`/api/system/factory-reset`、`/api/system/reboot`。
- **CSRF**：任何恶意网页都能用普通 form POST 打 `http://192.168.4.1/api/...`（不需要 CORS，只需要副作用发生），从而**在你开车时改掉注入策略**。
- **DNS rebinding**：没有 Host 校验，攻击者可以把域名解析到 192.168.4.1 来绕过"同源"限制。

**这是本项目最实际的风险** —— 不是后门，是"没锁门"。

**缓解**：不要把外部 Wi-Fi 上行开在公共/不受信网络；AP 密码改掉；不要在浏览器里同时开着可疑页面。

### 🔴 R2 高：默认外部 Wi-Fi 上行凭据硬编码，且**每次上电自动启用**

```c
// web_api.h:1610-1612
#define T2CAN_DEFAULT_UPLINK_SSID "WIFI-5G"
#define T2CAN_DEFAULT_UPLINK_PASS "wt11112222"
```

源码逻辑 `wifiStaLoadConfig()`（`web_api.h:2319-2364`）：
- NVS 里 `wifista` 命名空间**不存在** → 用内置默认，`wifiStaEnabled = true`
- 命名空间存在但没存过 SSID，且用户**没显式清除过** → 同样用内置默认
- 只有用户清除过（`cleared=true`）才不会复活

**你板子上的实测状态**（刷完新固件后）：
```
sta: { enabled: true, configured: true, ssid: "WIFI-5G", connected: false,
       lastError: "ssid-not-found", attempts: 2, apClients: 1 }
```

`configured` 的含义是 `wifiStaActiveSsid.length() > 0`（`web_api.h:2639`），即"有一个目标 SSID"。

**精确核实（我实读了板子 NVS）**：
| 字符串 | 刷机前 NVS | 刷机后 NVS | 结论 |
|---|---|---|---|
| `WIFI-5G` | 0 次 | **0 次** | **只在 RAM，没落盘** |
| `wt11112222` | 0 次 | 0 次 | 同上 |
| `wifista` | 0 次 | 1 次 | 命名空间被创建（写入了 appark/napt 之类） |
| `12345678` | 14 次 | 9 次 | AP 默认口令，早就在 |

**所以准确的风险陈述是**：
不是"你已经被别人连上了"，而是 —— **固件每次上电都会自动去尝试连接一个公开 SSID、公开口令的网络，并按 10/20/40 秒退避持续重试**。
如果你的车机热点或家里路由恰好叫 `WIFI-5G`，板子就会接上去；而此时控制面板在那个网络里是**无鉴权可达**的（叠加 R1）。

**建议**：改成你自己的网络，或 `POST /api/wifi/sta/clear` 永久清除
（源码 L2346-2349 明确保证 `cleared` 后不会复活）。


### 🟠 R3 中：OTA 更新链只验哈希，不验签名

`update_check.h` 的实现是正确的一半：
- ✅ 强制 `https`（`if (... != "https") return false;` —— "asset URL is not https"）
- ✅ `client.useBuiltinCALCertBundle()` 真 TLS 证书校验
- ✅ 下载流式 SHA-256 校验
- ✅ 重定向链有上限（"too many redirects"）
- ✅ 只跟 `/releases/latest`（GitHub 的 latest **不含 pre-release 和 draft**）→ 未经实车验证的构建不会自动推给你
- ✅ 自动检查**默认关闭**（实测 `"auto":false`）

但：
- ❌ **没有 GPG / minisign / 任何公钥固定**
- ❌ SHA-256 的来源是**同一个 GitHub 仓库**的 `manifest.json`

**残余风险**：维护者的 GitHub 账号若被接管，攻击者可以同时替换 manifest 和二进制，SHA-256 校验形同虚设。开了「每日自动检查」后，设备会自动装上。

**缓解**：保持自动检查关闭（默认状态）；只在你手动触发「检查更新」时升级；升级前备份 NVS。

### 🟠 R4 中：默认 AP 口令 `12345678`

源码里写死并注释说明"保持这样主人每次刷机不用重新输"。任何人靠近你的车（连 USB 都不要），
知道 SSID 规则（`T2CAN-` + MAC 后 4 位）就能连上热点。
**MAC 后 4 位是可以从 USB 设备描述符里直接读到的** —— 也就是说你这块板的热点口令几乎等于公开信息。

**缓解**：在「设置 → 无线连接」把热点密码改掉。

### 🟡 R5 低：强制门户的 DNS 劫持

`captive_portal.h` 在 AP 模式下接管 DNS（53 端口），把所有域名解析到模块自己，
并对 Apple 的探测请求返回 302。

**范围是受控的** —— 源码注释明确写了「走外部 Wi-Fi 时 DNS server 是停的，真实网络的 DNS 绝不会被劫持」。
但要知道：连上模块热点的手机，**所有域名都指向模块**，这本身是个流量可见性/中间人面。

### 🟡 R6 低：浏览器刷写页依赖 CDN

`web/index.html` 引 `https://unpkg.com/esp-web-tools@10/dist/web/install-button.js?module`。
这是**浏览器端**的 Web Serial 刷写工具，只在你自己打开那个网页时运行在浏览器里，不进固件。
供应链风险限于「刷机那一刻」，且你需要主动点。

### 🟡 R7 低：字体授权文件未随仓库附带

内嵌了 Geist / Geist Mono 的 WOFF2 子集（SIL OFL 1.1 要求随附许可与版权声明），
仓库 `fonts/` 下只有 `.woff2`，没有 OFL 文本。属于 GPL 合规上的小瑕疵，不影响使用。

### 🟡 R8 低：引用了已失效的仓库

`README` 的 Credits 写「Waveshare support: `YemaoLuo/t2can-universal-unlock` PR #34」，
但该仓库现在 **404**（已删除或改名）。出处链断了一环，不影响代码本身
（上游 `06066060606060/t2can-universal-unlock` 和 `baicyber/t2can-no-reboot` 都还在，200 OK）。

### 🟡 R9 低：上游测试集与源码脱节（维护者自陈）

仓库 `docs/AUDIT_2026-11-30.md` 自己写：327 个测试文件里，硬编码版本号的断言已失效，
抽查 14 个纯 Python 用例只有 2 个能过（其余是 Windows GBK 读文件、相对路径、缺 pytest 等环境问题）。
**测试不是安全网**，别把"有测试"当成质量保证。

---

## 五、必须区分的两类风险

| 类别 | 是什么 | 现状 |
|---|---|---|
| **信息安全风险** | 面板被入侵、被 CSRF、被劫持 | R1–R4，真实存在，但都是"开放默认值 + 无鉴权"，不是恶意代码 |
| **车辆/行车安全风险** | 固件往 CAN 总线写错东西 | 这是功能本身。0x331 免重启会主动写 `0x331`；NAG 会写扭矩；R79 会写 `0x3FD`。仓库 `NO_REBOOT.md` 自陈**「没有任何真车验证」** |

第二类比第一类重要得多。官方原话：

> 这是对车辆 CAN 总线的写入操作。**没有在任何真车上做过验证**，只在代码与台架层面审阅过。

再加上仓库审计自陈的 P1：
- `prepareCanForMaintenance()` 半途失败会**粘住** CAN hold，之后改车型/恢复出厂/重启全卡死，**只能断电**
- OTA 上传中断后 **CAN 会一直停着**直到重启

**所以真正的风险不是"有人在固件里藏了东西"，而是"这套东西只经过台架验证，就在你的车上写 CAN 总线"。**

---

## 六、重建验证结果

**结论：已发布的 4 个固件产物可以从仓库源码在 `esp32:esp32@3.3.12` 上重建出来，残差 0.12%，且残差已全部解释。**

### 6.1 重建环境（实测）

| 组件 | 版本 | 出处 |
|---|---|---|
| Arduino CLI | 1.6.0 | 官方 |
| ESP32 核心 | `esp32:esp32@3.3.12` | Espressif（与 `dist/manifest.json` 记录一致） |
| 工具链 | `esp-x32/2601` / `xtensa-esp32s3-elf` | 随核心安装 |
| MCP2515 库 | `autowp-mcp2515@1.3.1` | MIT |
| FQBN | `esp32:esp32:esp32s3:FlashSize=16M,PartitionScheme=app3M_fat9M_16MB,USBMode=hwcdc,CDCOnBoot=cdc,PSRAM=opi,LoopCore=1,EventsCore=1` | **与已发布二进制内嵌字符串逐字符一致** |
| 额外 flag | `-DBOARD_WAVESHARE_S3_CAN_2CH -DHTTP_MAX_SEND_WAIT=1500 -DHTTP_MAX_CLOSE_WAIT=1500 -DHTTP_MAX_DATA_WAIT=4000` | `tools/release.py:EXTRA_FLAGS` |

EN / zh-CN 两个变体均编译成功（`Sketch uses 1816391 bytes (57%)`）。

### 6.2 仓库自带的权威标记全部命中

`tools/release.py` 自己定义了一份"产物必须包含什么"的清单，我直接复用它做校验（不手抄）：

| 校验项 | 已发布 EN | 重建 EN | 已发布 zh | 重建 zh |
|---|---|---|---|---|
| `REQUIRED_STRINGS`（11 条字符串） | 11/11 | **11/11** | 11/11 | **11/11** |
| `REQUIRED_SYMBOLS`（4 个链接符号，查 `.map`） | — | **4/4** | — | **4/4** |
| HTTP 路由条数（重建 vs 已发布） | — | **116 / 116，零差异** | — | **116 / 116，零差异** |

4 个符号：`httpWifiStaApply`、`httpNotFound`、`tlsNrPersistFrame`、`otaRollbackConfirm`
（release.py 的设计是查链接产物 `.map` 的符号表，因为发布出去的 `.bin` 是剥离符号表的裸镜像。）

### 6.3 功能面比对

| 比对项 | 结果 |
|---|---|
| HTTP 路由面 | **116 条路由，逐条完全一致，零差异**（EN 与 zh 各自独立验证） |
| 字符串集合共有 | **7,805 条**；两边各 51 条独有，其中"有语义"的只有 7 条 |
| 这 7 条是什么 | 全部是**构建路径字符串**（同一批源文件，不同根目录）+ 随机二进制数据误匹配 |
| 仪表盘压缩块 | gzip 块长度**完全一致**，解压内容一致 |
| app descriptor | `App version: 6671d0b`、`Compile time: Sep 16 2026 21:14:44` —— **两边相同**（同一份核心库） |
| 入口点 | `0x40375de4` —— **两边相同** |

**没有任何一条有语义的字符串是"重建有、已发布没有"的。** 也就是说，已发布二进制里不存在源码解释不了的功能。

### 6.4 那 94KB 差在哪 —— 归因结论

初次重建比已发布产物**小 94,160 B（EN）**。逐条排除后，根因锁定在**一个编译开关**上：

**仓库根目录的 `build_opt.h` 内容只有一行：**

```
-fno-exceptions
```

**ESP32-S3 SDK 的默认 C++ flag（`esp32s3-libs/3.3.12/flags/cpp_flags`）恰恰相反：**

```
... -fno-rtti ... -std=gnu++2b -fexceptions -fuse-cxa-atexit ...
```

`build_opt.h` 的唯一作用就是用 `-fno-exceptions` 覆盖掉 SDK 默认的 `-fexceptions`（Arduino CLI 把它作为 `@build_opt.h` 响应文件追加在 `cpp_flags` **之后**，后面的 flag 胜出）。

**判定性实验**（同一份源码、同一 FQBN，只改这一个文件）：

| 构建 | EN app.bin | zh-CN app.bin |
|---|---|---|
| 带 `build_opt.h`（`-fno-exceptions`） | 1,816,432 B | 1,820,496 B |
| **不带** `build_opt.h`（SDK 默认 `-fexceptions`） | **1,913,040 B** | **1,917,008 B** |
| 已发布产物 | **1,910,704 B** | **1,914,688 B** |
| **残差** | **+2,336 B（0.1223%）** | **+2,320 B（0.1212%）** |

**两种语言各自独立收敛到同一个残差比例（0.12%）**，残差全部落在：
- 构建路径字符串长度差（维护者 `C:\Users\Ting\Documents\Codex\2026-11-27\...` vs 本机 `E:\tesla-fsd\...`，同一批文件约 79 字符 × 4 处）
- 少量链接布局抖动

段表也已经对齐（EN）：

| 段 | 已发布 EN | 重建（无 build_opt.h） |
|---|---|---|
| 0 DROM | 0x74b84 (478,084) | 0x75430 (480,304) |
| 1 DRAM | 0x05ff0 (24,560) | 0x05ff0 (24,560) ← **完全相同** |
| 2 IRAM @0x40374000 | 0x05474 (21,620) | 0x04bc8 (19,400) |
| 3 IROM | 0x13e750 (1,304,912) | 0x13e7c0 (1,305,152) |
| 4 IRAM | 0x13fe8 (81,896) @0x40379474 | 0x14894 (84,628) @0x40378bc8 |
| 5 RTC | 0x24 | 0x24 |

### 6.5 为什么已发布产物没有这个开关（时间线，实测）

| 时间 | 事件 |
|---|---|
| 2026-11-29 **19:34:27** | 已发布二进制内嵌的草图编译时间戳（10 个产物**全部相同**） |
| 2026-11-29 **21:23:57** | 提交 `d431278`「T2CAN Waveshare ESP32-S3-CAN-2CH v3.30.3-ws2ch.1」**首次把 `build_opt.h` 加入仓库** |

产物比这个开关进仓库**早了 1 小时 49 分**。而且 `.6`～`.10` 五个版本（10 个 app.bin）体积全部落在 `-fexceptions` 区间（1,903,904 ～ 1,914,688），**没有一个版本用上 `-fno-exceptions`** —— 说明维护者的发版流程始终没有把这个文件带进暂存目录。

**推断（非实测）**：维护者的发版脚本（工作目录 `2026-11-27` 下的一次性脚本）只拷贝了它需要的文件，没有把 `build_opt.h` 一起带上。

### 6.6 这算不算问题？—— 结论

**不算安全风险，算"发布产物与仓库当前配置不一致"的可复现性偏差。**

- **功能上完全等价**：全仓库 `throw` / `try` / `catch` 使用次数为 **0**，C++ 异常从未被用到。`-fexceptions` 只是在二进制里多带了一套编译器生成的 LSDA / unwinder 表（EN 96,608 B / zh 96,512 B），运行行为不变。
- **对安全审计是加分项**：正因为把异常关掉/打开的差异能解释得如此干净，才能确认**体积差 100% 来自编译选项，而不是"多了 94KB 你看不见的代码"**。这正是本次审计最想排除的可能性。
- **要注意的是**：仓库现在的 `build_opt.h` **不会**让你得到和已发布产物一样的字节。你自己重编出来的是 1,816,432 B（EN）/ 1,820,496 B（zh）的版本，比官方产物小 94KB。两者功能相同、路由相同，只是字节不同。

### 6.7 另外两个顺手发现的事实

1. **10 个已发布产物共享同一个编译时间戳 `Nov 29 2026 19:34:27`**，而 `.9` 与 `.10` 之间有 **477,362 字节**的代码差异 —— 两者必然是两次独立编译，因此该时间戳是**被冻结/回填**的（实测现象；是否为有意为之的"可复现构建"手段为推断）。**不影响 SHA-256 校验** —— manifest 里的哈希对发布字节当然仍然成立，只是不能用内嵌时间戳去反推构建时间。

2. **`.gitignore` 没有排除任何源码**，但 `dist/` 里存了 **5 个历史版本 × zh/en × app/factory = 20 个二进制**共约 38 MB 提交进仓库。这不是安全问题，是仓库卫生问题。

---

## 七、给你的行动清单

> **执行状态（2026-12-01 15:22 记录）**：第 1、2 条**经用户决定暂缓**，本次未改动设备任何设置。
> 板子仍为出厂默认状态：AP 口令 `12345678`、上行仍在每次上电尝试 `WIFI-5G`。
> 第 3 条**已满足**（实测 `auto:false`，自动检查本就是关的）。

**立刻做（5 分钟）** ⬜ 待办
1. 改 AP 热点密码（别用 `12345678`）
2. 把外部 Wi-Fi 上行改成你自己的，或 `POST /api/wifi/sta/clear` 清掉 `WIFI-5G`
3. 保持「每日自动检查更新」**关闭** ✅ 已是关闭状态

**上车前做**
4. 先 Listen-Only 确认两路 CAN 都在收帧、`CAN A=BODY` / `CAN B=CHASSIS` 没接反
5. **一次只开一个功能**，每开一个跑一趟再开下一个
6. 0x331 免重启第一趟有人在旁边，别在高速上试

**备份（做完后立刻）**
7. `nvs.bin` / `otadata.bin` 已在 `E:\tesla-fsd\device_read\backup-before-ws2ch-20261201-112342\`
8. 当前能跑的 v3.30.3 回退固件在 `E:\tesla-fsd\device_read\stage-ws2ch\OLD_v3.30.3.app.bin`，app1 槽里也还留着

**想更安全**
9. 把 Web API 加上鉴权（这是社区 PR 能做的最有价值的改动）—— 源码全在，门槛不高
10. 关注上游 `06066060606060/t2can-universal-unlock` 和 `HalfBilt/t2can-waveshare-2ch` 的 issue，那是唯一能拿到上游修复的渠道
