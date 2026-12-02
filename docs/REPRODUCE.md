# 复现与溯源：单 CAN 固件 `v3.30.3-ws2ch.11-singlcan`

本文回答一个问题：**Release 里那份二进制，能不能由仓库里的某个源码标签重新编出来？**

**结论（2026-12-02 实测）：能。**
标签 `v3.30.3-ws2ch.11-singlcan` → 提交 `1b542617010879ccc88523d155cf78c89e51dea5`
就是产出该二进制的源码。本机从该标签**干净重建**，产物与发布资产
**除 71 字节（编译时间戳及其派生哈希）外逐字节相同**；
而且 2026-12-01 那次构建的原始产物仍留在磁盘上，可以与发布资产做**逐字节闭环比对**。

> 标注口径沿用本仓库规范：**【实测】**＝本机命令输出可复现；**【推断】**＝基于实测证据的推导；
> **【待实测】**＝需要上车/实物才能确认。

---

## 0. 证据链总览

| # | 环节 | 结论 | 口径 |
|---|---|---|---|
| 1 | 标签 → 提交 | `v3.30.3-ws2ch.11-singlcan` → `1b542617010879ccc88523d155cf78c89e51dea5` | 【实测】 |
| 2 | 提交 → 当时实际编译的源码树 | EN **477/477**、ZH **476/476** 个源文件的 git blob SHA-1 与提交树**完全相同**，**0 处内容差异** | 【实测】 |
| 3 | 源码树 → ELF | `SHA-256(ELF)` **等于**二进制内嵌的 `esp_app_desc_t.app_elf_sha256` | 【实测】 |
| 4 | ELF → 发布的 `.bin` | 与 Release 资产**逐字节相同**（EN、ZH 均是） | 【实测】 |
| 5 | 发布的 `.bin` → 板上实刷 | ZH 资产 SHA-256 = `d33b50fe…`，与 2026-12-01 刷机日志一致 | 【实测】 |
| 6 | 标签 → 重新编译 | 产物与发布资产**仅差 71 字节**，全部是编译时间戳及由它派生的两个哈希 | 【实测】 |

---

## 1. 标签指向哪

```
v3.30.3-ws2ch.11-singlcan  →  1b542617010879ccc88523d155cf78c89e51dea5
   "feat(single-can): CAN A 缺席语义 + 免重启安全修复 S1/S2/S3（路线 A 的实现基线）"
```

这个标签同时是 **Release 的 tag**，所以在 GitHub 上「Releases → 该版本 → Source code (zip/tar.gz)」
下载到的就是产出这份二进制的源码快照。

> **注意**：这个 Release tag 最初是用 `--target main` 建的，指向 `c81ab37`（含 12-02 的
> party-only 重构），**与产出二进制的提交不符**。已于 2026-12-02 强制改指 `1b54261`，
> 并把 Release 的 target_commitish 一并改成该提交。

---

## 2. 为什么能证明「当时编译的源码树 = 这个提交」

2026-12-01 19:48 那次构建用的是脚本的 **stage 机制**：先把工程整棵复制到
`build_variants/<批次>/<语言>/work/T2CAN-Universal-v3.30.3-LP_YL/`，
再在副本里生成 `index_html.h` / `fw_lang.h`，然后编译。**这个副本至今仍在本机磁盘上**：

```
E:\tesla-fsd\t2can-waveshare-2ch\build_variants\20261201-194859-ws2ch-4161d1d7\
    ├─ en\     build\  firmware\  work\T2CAN-Universal-v3.30.3-LP_YL\  compile.log
    └─ zh-CN\  build\  firmware\  work\T2CAN-Universal-v3.30.3-LP_YL\  compile.log
```

比对方法：把该目录下**排除构建期生成物**（`build/`、`dist/`、`index_html.h`、`fw_lang.h`）
的全部文件逐个算 git blob SHA-1，与 `git ls-tree -r 1b54261` 的 blob 对照。

| 语言 | 参与比对的源文件 | 与 `1b54261` 相同 | 内容有差异 |
|---|---:|---:|---:|
| EN | 477 | **477** | **0** |
| ZH | 476 | **476** | **0** |

ZH 侧少 1 个是因为它把 `zh-CN/dashboard_source_zh-CN.html` 覆盖成了 `dashboard_source.html`——
已单独核对：该副本里的 `dashboard_source.html` 的 blob 与提交中
`zh-CN/dashboard_source_zh-CN.html` 的 blob **完全相同**；`fw_lang.h` 内容为
`#pragma once\n#define FW_LANG_SUFFIX "zh"\n`，与脚本逻辑一致。

提交树里多出来的 23 个文件全部是 `dist/` 下的历史二进制与 `manifest.json`
（构建期不参与编译），以及 `index_html.h`、`fw_lang.h` 两个生成物。

---

## 3. 怎么从标签重建

```powershell
# 0) 准备：从标签拉一个干净 worktree
git -C <repo> worktree add --detach <workdir> v3.30.3-ws2ch.11-singlcan

# 1) 设置 Arduino 数据目录（工具链在本机 E:\tesla-fsd\toolchain）
$env:ARDUINO_DIRECTORIES_DATA = 'E:\tesla-fsd\toolchain\arduino15'

# 2) 用仓库自带的编译脚本构建 ws2ch 双语言
pwsh -NoProfile -ExecutionPolicy Bypass -File <workdir>\Compile-T2CAN-Variants.ps1 `
  -ProjectPath <workdir> `
  -ArduinoCli 'E:\tesla-fsd\toolchain\arduino-cli.exe' `
  -Python 'python' `
  -OutputRoot <workdir>\build_variants

# 产物落在 <workdir>\Final-Build\
#   T2CAN-Universal-v3.30.3-LP_YL.ws2ch.OTA.bin        (EN)
#   T2CAN-Universal-v3.30.3-LP_YL.ws2ch.zh-CN.OTA.bin  (ZH)
```

> 注意用**标签内那份** `Compile-T2CAN-Variants.ps1`（`1b54261` 时代的脚本没有
> `-Board` / `-Language` 参数，固定构建 ws2ch + en/zh-CN 双语言）。
> 后续 `main` 上那版脚本加了 `-Board`，那是后来的改动。

### 3.1 复现所需的完整参数

| 项 | 值 |
|---|---|
| FQBN | `esp32:esp32:esp32s3:FlashSize=16M,PartitionScheme=app3M_fat9M_16MB,USBMode=hwcdc,CDCOnBoot=cdc,DFUOnBoot=default,MSCOnBoot=default,DebugLevel=none,EraseFlash=none,EventsCore=1,LoopCore=1,JTAGAdapter=default,UploadMode=default,PSRAM=opi` |
| `compiler.cpp.extra_flags` | `-DBOARD_WAVESHARE_S3_CAN_2CH -DHTTP_MAX_SEND_WAIT=1500 -DHTTP_MAX_CLOSE_WAIT=1500 -DHTTP_MAX_DATA_WAIT=4000` |
| `build_opt.h` | `-fno-exceptions`（关闭 C++ 异常） |
| arduino-cli | 1.6.0（commit `50a0e80da`） |
| ESP32 核心 | `esp32:esp32` **3.3.12** |
| 库 | `autowp-mcp2515` **1.3.1**（user 目录） |
| Python | 3.14.5 |
| zopfli | **0.4.3**（`tools/build_dashboard.py` 用它压 dashboard；缺了它会退回 zlib-9，字节会变） |

---

## 4. 重建结果（2026-12-02 实测）

| 语言 | 发布资产 SHA-256 | 重建产物 SHA-256 | 大小 | 逐字节 |
|---|---|---|---|---|
| EN | `1124bb221fd20d6c91b772a50dffbb81b74081a13bc84b52a8db949bf859c8a3` | `3597a79270dfd7f224629b390b41acf0999755c385c672ca55a258a74a98838c` | 均 1,818,640 B | 差 71 B |
| ZH | `d33b50feeccb2676dddaee2ba479f85b00978685509c019bab7841f21833d587` | `59e1767592605734f72c316b0d1245cf69e8ff5d15504afba197ac5a13d5ce6d` | 均 1,822,736 B | 差 71 B |

两份重建产物的 `VERDICT` 均为 `timestamp-only`：

```
VERDICT: timestamp-only
  - differing bytes: 71 / 1822736 in 6 run(s)
  - app_desc project_name  built='arduino-lib-builder' released='arduino-lib-builder'
  - app_desc version        built='6671d0b' released='6671d0b'
  - app_desc date/time      built='Sep 16 2026' '21:14:44' released='Sep 16 2026' '21:14:44'
  - app_desc idf_ver        built='v5.5.5' released='v5.5.5'
  - app_elf_sha256          built=1dbfaf153bbe30ce… released=bfc044d9e9abee40…
  - esptool image hash trailer = SHA-256(file[:-32]) for both: True
  - every differing byte is the compile timestamp (__DATE__/__TIME__) or a hash derived from it
```

sketch 体积也一致（编译器报告值）：

| 语言 | 重建 sketch bytes | 包 README 记载 |
|---|---:|---:|
| EN | 1,818,495 | 1,818,495 ✅ |
| ZH | 1,822,579 | 1,822,579 ✅ |

**ZH 发布资产 `d33b50fe…` 就是板上实刷那份**（2026-12-01 20:28，COM3，MAC `c4:9e:7e:0f:c0:b0`，
写入 `0x10000`，`Verification successful (digest matched)`）。

---

## 5. 71 字节差异的机理（逐项实测）

差异全部落在 6 个连续区段，**每一段都能追溯到同一个根因：编译时钟**。

| 区段（文件偏移） | 长度 | 内容 | 为什么变 |
|---|---:|---|---|
| `0x0000b0`–`0x0000cf` | 32 | `esp_app_desc_t.app_elf_sha256` | = `SHA-256(ELF)`。ELF 里嵌了 `__DATE__`/`__TIME__` 字面量 → ELF 变 → 哈希变 |
| `0x00a815`–`0x00a823` | 6 | `__DATE__` / `__TIME__` 字符串字面量 | 编译时钟本身。实测：重建 `Dec  2 2026 22:35:42` vs 发布 `Dec  1 2026 19:57:40` |
| `0x01bbfef` | 1 | ESP-IDF 镜像 16 字节校验和的末字节 | 载荷变了 → 校验和变了 |
| `0x01bbfef`+1–`0x01bc00f` | 32 | esptool 追加的整镜像 SHA-256 | 实测满足 `tail32 == SHA-256(file[0 : 1818608])`，**两份二进制都成立** |

实测锚点：

- 发布版 EN 的 `app_elf_sha256` = `deb2bbac3da65cd0c3d00de3b2a82ef7b0ca0d68e9512140451415ff829d1a5e`
  = 2026-12-01 那次构建产出的 `T2CAN-Universal-v3.30.3-LP_YL.ino.elf` 的 SHA-256 **完全相同**
- 发布版 ZH 的 `app_elf_sha256` = `bfc044d9e9abee40fbcf6118ffef0a2910780ad7a0f27836c3103ecdba24485c`
  = 同批次 ZH 的 `.elf` 的 SHA-256 **完全相同**
- 那次构建产出的 `.bin` 与 Release 资产**逐字节相同**（EN、ZH 均是）

### 5.1 为什么第三方无法做到逐字节相同

ESP-IDF / Arduino 这条工具链**设计上就不是 bit-reproducible**：

1. 编译器把 `__DATE__` / `__TIME__` 写进 `chip-debug-report.cpp`（`cores/esp32/`）
2. ELF 内嵌**绝对路径**（实测本机一次构建的 ELF 里有 617 处 `E:/tesla-fsd`、804 处 `E:\tesla-fsd`）
   → `app_elf_sha256` 依赖构建目录的绝对路径
3. ELF 哈希 → 镜像哈希 → 末尾校验和，一层层派生

所以**逐字节相同需要同时满足**：同一份源码 + 同一套工具链 + **同一个构建绝对路径** +
**同一分钟内的编译时钟**。跨机器复现做不到，这是工具链属性，不是源码缺陷。

本仓库提供的核验工具 `tools/verify_release_rebuild.py` 会把差异分类成
`exact` / `timestamp-only` / `mismatch` 三种结论，并打印 `app_desc` 的
版本、project_name、date、time、idf_ver 与两个哈希，便于逐项核对。

---

## 6. 一个必须披露的口径差异

| 位置 | 值 |
|---|---|
| 固件**内嵌**的 `FW_VERSION` | **`v3.30.3-ws2ch.10`** |
| 包名 / Release 名 / 标签名 | `v3.30.3-ws2ch.11-singlcan` |

`.11` 是**发布批次号**，不是编进固件的值；源码在 `1b54261` 的 `FW_VERSION` 就是
`v3.30.3-ws2ch.10`（`T2CAN-Universal-v3.30.3-LP_YL.ino:73`）。
从二进制里直接搜版本串得到的也是 `v3.30.3-ws2ch.10`——这一点已实测。

---

## 7. 给第三方复核者的最短路径

```powershell
# 1) 下载发布资产
gh release download v3.30.3-ws2ch.11-singlcan --repo zeenwee/waveshare-1or2can-EAP

# 2) 从标签重建（命令见 §3）

# 3) 比对
python tools/verify_release_rebuild.py `
  --built  <workdir>\Final-Build\T2CAN-Universal-v3.30.3-LP_YL.ws2ch.zh-CN.OTA.bin `
  --released firmware/single-can/firmware/T2CAN-ws2ch-v3.30.3-ws2ch.11-singlcan-zh.app.bin
```

期望输出：`VERDICT: timestamp-only`，差异 71 字节，全部落在编译时间戳及其派生哈希上。

若你的构建目录与本机一致（`E:\tesla-fsd\t2can-waveshare-2ch\build_variants\...`），
并且恰好在同一分钟内编译，理论上可以得到 `VERDICT: exact`——这属于运气，不是要求。
