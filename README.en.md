# waveshare-1or2can-EAP

> Repository: <https://github.com/zeenwee/waveshare-1or2can-EAP>

## ⚡ Firmware currently flashed on the board (flashed 2026-12-01)

| Item | Value |
|---|---|
| File | [`firmware/single-can/firmware/T2CAN-ws2ch-v3.30.3-ws2ch.11-singlcan-zh.app.bin`](firmware/single-can/firmware/T2CAN-ws2ch-v3.30.3-ws2ch.11-singlcan-zh.app.bin) |
| Version | `v3.30.3-ws2ch.11-singlcan` (**Chinese UI**; the `-en` build sits in the same directory) |
| Size / SHA-256 | 1,822,736 bytes / `d33b50feeccb2676dddaee2ba479f85b00978685509c019bab7841f21833d587` |
| Write target | app0 `0x10000` (bootloader / partitions / NVS untouched — vehicle profile and danger-zone switches survive) |
| Flash record | 2026-12-01 20:28, COM3, board MAC `c4:9e:7e:0f:c0:b0` (ESP32-S3 rev v0.2) |
| Read-back verify | `Verification successful (digest matched)` ✅ |
| Source tag | [`v3.30.3-ws2ch.11-singlcan`](https://github.com/zeenwee/waveshare-1or2can-EAP/releases/tag/v3.30.3-ws2ch.11-singlcan) → commit `1b54261`, **byte-level provenance traced and rebuild verified** → [`docs/REPRODUCE.md`](docs/REPRODUCE.md) |

**What it is**: a **single-CAN firmware** running on the Waveshare `ESP32-S3-CAN-2CH` (dual-CAN
hardware) — this build treats CAN A as a **legitimate absence** rather than a fault (panel shows
CAN A `ABSENT`, `canAAbsent: true`), so the **11–15 second hard-reboot storm is gone** (measured
baseline: the faulty build rebooted 16 times in 176 seconds).

> ⚠️ **Whether X179 9/10 (Body CAN) is an empty cavity or a harness fault is recorded two
> contradictory ways in this repository** (this README and `firmware/single-can/README-SingleCAN.md`
> say "empty pins"; `docs/dual-3can-board-plan.md` says "harness problem, located and fixed
> [user-confirmed]"). One multimeter measurement settles it:
> [#3](https://github.com/zeenwee/waveshare-1or2can-EAP/issues/3).
> **The firmware is safe either way** — single-CAN mode treats an absent CAN A as a legitimate state.

**Masking 9/10 and switching back**:

- Panel → Settings → Wiring → **single CAN mode · CAN A absent** (on by default) = mask 9/10,
  Chassis 13/14 only
- Move `CAN_2` to X179 **2/3 (Party)**, turn the single-CAN mode off and set the topology to
  `PARTY + CHASSIS`, and torque NAG plus TSL9 NAG come back — **no reflash needed**
- To reflash, use [`firmware/single-can/FLASH-SingleCAN.bat`](firmware/single-can/FLASH-SingleCAN.bat)
  (or upload the .bin through the panel's OTA)

> Release download: [`v3.30.3-ws2ch.11-singlcan`](https://github.com/zeenwee/waveshare-1or2can-EAP/releases/tag/v3.30.3-ws2ch.11-singlcan)
> Wiring diagram, feature matrix, the 0x331 safety fixes and the three-stage on-car validation
> checklist are in [`firmware/single-can/README-SingleCAN.md`](firmware/single-can/README-SingleCAN.md).

---
**One source tree that supports both single-CAN and dual-CAN configurations** — one board in
single-channel or dual-channel mode; add a second board and you cover all three CAN buses of a
Tesla Model 3/Y (X179).

| Configuration | Hardware | Buses covered | Firmware |
|---|---|---|---|
| **Single CAN** | `ESP32-S3-CAN-2CH`, "single CAN mode" in the panel | 1 pair | [`firmware/single-can/`](firmware/single-can/) |
| **Dual CAN** | `ESP32-S3-CAN-2CH`, both channels | 2 pairs (Body + Chassis) | [`firmware/dual-board/`](firmware/dual-board/) board 1 artifact |
| **Dual board, 3 buses** | `ESP32-S3-CAN-2CH` + `ESP32-S3-RS485-CAN` | 3 pairs (Party + Body + Chassis) | [`firmware/dual-board/`](firmware/dual-board/) both board artifacts |

A single `ESP32-S3-CAN-2CH` has only two CAN channels, while the X179 exposes three bus pairs
(Party / Body / Chassis). On a regular 3/Y that means **Advanced EAP and torque NAG are physically
mutually exclusive** — one of them can never be used.

A second board (`ESP32-S3-RS485-CAN`) supplies the third channel and removes the either/or:

|  | Board 1 | Board 2 |
|---|---|---|
| Hardware | Waveshare **ESP32-S3-CAN-2CH** | Waveshare **ESP32-S3-RS485-CAN** |
| CAN A | XL2515 over SPI (GPIO 17/21/41/42) | **absent** (no MCP2515 on this board) |
| CAN B | ESP32-S3 built-in TWAI (GPIO 15/16) | ESP32-S3 built-in TWAI (GPIO 15/16) |
| Wired to X179 | 13/14 Chassis + 9/10 Body | 2/3 Party |
| Panel topology | Body + Chassis | Party only |
| Owns | Advanced EAP, TSL9 NAG, 0x331 no-reboot, TLSSC restore, EU Unlock/Summon R79, ISA suppression, ULC 0x3F8, Body Controls, pedal map 0x334, battery preheat | Torque NAG |

**One source tree, several artifacts.** The same code is compiled with either
`-DBOARD_WAVESHARE_S3_CAN_2CH` or `-DBOARD_WAVESHARE_S3_RS485_CAN`; both boards report the same
firmware version. Board 1's **single CAN mode is a panel switch — it needs no separate build**.

---

## Screen previews

These are the **actual dashboard pages rendered by this firmware** (generated from the production
dashboard source plus an offline API shim, so they cannot drift from the firmware).

**Board 2 (ESP32-S3-RS485-CAN), first boot** — the dashboard sees that this board has no CAN A,
so it offers exactly one legal topology, "Party CAN only", and hides Model Y L / Model S/X, which
that board cannot run:

![Board 2 first-boot setup](docs/images/preview-dual-party-only-setup.png)

The same board in Chinese:

![Board 2 first-boot setup (Chinese)](docs/images/preview-dual-party-only-setup-zh.png)

**Board 1 (ESP32-S3-CAN-2CH), first boot** — two CAN channels, two topologies to choose from:

![Board 1 first-boot setup](docs/images/preview-dual-body-chassis-setup.png)

**The running console (desktop)** — CAN A absent, CAN B carrying Party:

![Running console](docs/images/preview-dual-dashboard.png)

**Board 2's feature list** — the vehicle card shows only `✓ NAG`; `ADV EAP` and `EU UNLOCK` are struck
through, because board 2 can run neither (no Body CAN, no Chassis CAN):

![Board 2 feature list](docs/images/preview-dual-settings.png)

> To regenerate: `python tools/build_demo_preview.py <out.html> --lang en|zh --step vehicle|topology|turn`,
> then screenshot with a headless browser. The preview driver script only exists in the generated
> HTML and never reaches the firmware.

---

## Why this split

The X179 bus assignment is fixed, but there are only two CAN channels:

- **Advanced EAP** needs Body CAN *and* Chassis CAN
- **Torque NAG** needs Party CAN

With one board you either wire Body+Chassis (no Party → no torque NAG) or Party+Chassis
(no Body → no Advanced EAP). Two boards, each owning a non-overlapping feature set, removes the
choice.

### Topologies are role-driven, not slot-hardcoded

This work replaces hard-coded "physical controller ↔ logical bus" assumptions with a
**topology table + board capability set**:

- `vehicleProfileCanARole()` / `vehicleProfileCanBRole()` in `vehicle_profile.h` are the single
  source of truth for "which wire carries which bus"; every feature gate derives from a role
  comparison
- A fourth topology `VEHICLE_TOPOLOGY_PARTY_ONLY = 4` was added (Party on CAN B, CAN A has no role)
- Each board declares which CAN controllers it owns (`BOARD_CAN_CONTROLLERS`); a topology is only
  selectable when the controllers it needs are a subset of that set — a board without an MCP2515
  **cannot** select a topology that needs CAN A
- The NAG engine is parameterised by **slot** (`nagProcessPartyFrame(rxf, slot)`): board 1 uses
  CAN A (MCP2515), board 2 uses CAN B (TWAI), with identical logic

See [docs/party-only-firmware-spec.md](docs/party-only-firmware-spec.md) and
[docs/dual-board-plan.md](docs/dual-board-plan.md) for the details.

---

## Feature matrix

### Board 2 · Party only (CAN B = Party)

| Feature | State | Why |
|---|---|---|
| Torque NAG (0x370) | ✅ | Party is on CAN B |
| Advanced EAP / Auto Blinker 0x24A | ❌ | no Body CAN and no Chassis CAN |
| TSL9 NAG | ❌ | TSL9 rides Body CAN A 0x39B → board 1 |
| EU Unlock / Summon R79 | ❌ | needs the Chassis bus |
| ISA suppression | ❌ | needs the Chassis bus |
| ULC 0x3F8 no-confirm | ❌ | needs the Chassis bus |
| TLSSC restore / Banned Car | ❌ | needs the Chassis bus |
| Body Controls | ❌ | needs Body CAN |
| Pedal map 0x334 / AP Drive Profile | ❌ | needs Body CAN |
| Battery preheat | ❌ | needs the Vehicle/Body bus |
| 0x331 no-reboot | ❌ | rides Chassis → board 1 |

### Board 1 · Body + Chassis (CAN A = Body, CAN B = Chassis)

| Feature | State |
|---|---|
| Advanced EAP / Auto Blinker 0x24A | ✅ |
| TSL9 NAG (Body CAN A 0x39B) | ✅ |
| 0x331 no-reboot (Chassis CAN B) | ✅ |
| TLSSC restore / Banned Car | ✅ |
| EU Unlock / Summon R79 / ISA suppression / ULC 0x3F8 | ✅ |
| Body Controls / pedal map 0x334 / AP Drive Profile / battery preheat | ✅ |
| Torque NAG | ❌ Party is not on this board → board 2 |

---

## Wiring

### Board 2 (ESP32-S3-RS485-CAN)

- X179 **2/3 (Party)** → the board's CAN terminal H/L
- The CAN path is digitally isolated (π163E31): logic-side ground = `GND`, isolated-side = `SGND`
- The DC input `J2 VIN/GND` sits on the **logic side**, so feeding it vehicle 12 V does not break
  the CAN isolation
- The firmware never touches RS485: GPIO 17/18/21 are unused and SPI is not initialised

### Board 1 (ESP32-S3-CAN-2CH)

- X179 **13/14 (Chassis)** → `CAN_1` (TWAI, GPIO 15/16)
- X179 **9/10 (Body)** → `CAN_2` (XL2515, SPI)

Full pin table: [docs/WIRING_X179.md](docs/WIRING_X179.md).
**Measure with a multimeter before wiring** — the X179 has at least four electrical variants
(20/26-pin, post-SOP10, X177), and copying someone else's pin table can connect the wrong bus.

---

## Download

The firmware lives **in this repository** — no hunting through release pages:

| Directory | Contents | Use for |
|---|---|---|
| [`firmware/dual-board/`](firmware/dual-board/) | Board 1 (`ESP32-S3-CAN-2CH`, dual CAN) + board 2 (`ESP32-S3-RS485-CAN`, single-bus Party): **EN and ZH `app.bin` plus 16 MB `FULLFLASH` images for both boards**, rollback images, bootloader/partitions, `FLASH-WS2CH.bat`, `FLASH-RS485CAN.bat`, `verify_partition.py`, `manifest.json`, `SHA256SUMS.txt` | Dual board, 3 buses; or board 1 only |
| [`firmware/single-can/`](firmware/single-can/) | **Single CAN mode** package: EN and ZH `app.bin` + `FULLFLASH` for board 1 in single-channel mode, rollback image, `FLASH-SingleCAN.bat`, `manifest.json`, `SHA256SUMS.txt` | Single CAN configuration |

Verify the hashes before flashing:

```powershell
cd firmware\dual-board\firmware
certutil -hashfile T2CAN-v3.30.3-ws2ch.12-ws2ch-zh.FULLFLASH.merged.bin SHA256
# or run the check from the package root: cd firmware\dual-board; Get-Content SHA256SUMS.txt
```

> Paths in the checksum lists are **relative to the package root** (e.g. `firmware/xxx.bin`), so run
> the verification from there.

> The release assets for the same version live in the sibling repository
> [`zeenwee/waveshare-2plus1can-EAP`](https://github.com/zeenwee/waveshare-2plus1can-EAP/releases/tag/v3.30.3-ws2ch.12)
> (**pre-release**, not yet validated on a car).

The repository's [`dist/`](dist/) directory is the firmware archive: `.6`–`.10` are the upstream
single-board historical builds (same names, same bytes as the upstream releases), and the
**dual-board line starts at `.12`**. The `.11` slot belongs to upstream (whose `.11` is a
pre-release), so this repository ships no file under that name — that avoids shipping a
same-named/different-content binary.

> ### ⚠️ Do not upgrade the dual-board firmware with the panel's "Check for updates / Install update"
>
> That button reads the release feed of the **upstream single-board repository**
> `HalfBilt/t2can-waveshare-2ch` — `T2CAN_FW_REPO` in `update_check.h` is hard-coded at compile
> time (guarded by `#ifndef`, so a build flag can override it).
>
> - **Measured**: upstream's current `releases/latest` is `v3.30.3-ws2ch.10`, older than this
>   firmware's `v3.30.3-ws2ch.12`, so nothing is offered today. The daily auto-check
>   (off by default) only queries the feed — it never installs on its own.
> - **Inferred**: once upstream ships a stable `.13` or newer, that button would push a
>   **single-CAN firmware** to a dual-board device, and a single click on "Install update"
>   would install it, losing the PARTY_ONLY topology and the board-capability gating.
>
> Upgrade the dual-board build with the panel's **Upload an Arduino application .bin**, or with the
> `FLASH-*.bat` scripts in the package. To point the updater at this repository, define
> `T2CAN_FW_REPO="zeenwee/waveshare-1or2can-EAP"` in the build flags.

---

## Flashing

```
flashing\FLASH-WS2CH.bat COM3       # board 1
flashing\FLASH-RS485CAN.bat COM3    # board 2 (reads and gates on the partition table)

firmware\single-can\FLASH-SingleCAN.bat COM3   # board 1 in single CAN mode
```

Both scripts write **only the app0 partition (0x10000)** and leave bootloader / partitions / NVS
untouched, so your vehicle profile, topology and danger-zone switches survive.

> **Read board 2's own partition table before the first flash.**
> `FLASH-RS485CAN.bat` reads `0x8000` back and runs `tools/verify_partition.py` to check that
> `app0` sits at `0x10000` and is ≥ 1.82 MB — it **aborts automatically** if the check fails.
> The RS485-CAN board is a different Waveshare product line and may not share the 2CH layout.

### Panel setup

- **Board 2**: Settings → Wiring → Topology → **Party only**
- **Board 1**: Settings → Wiring → Topology → **Body + Chassis**
- The "single CAN mode" toggle is unavailable on board 2 (it has no CAN A; the API returns 409)
- If board 1 had "single CAN mode" on, turn it **off and reboot** to restore dual CAN — no
  reflash needed

---

## Building

Needs Arduino CLI 1.5+, `esp32:esp32@3.3.12`, `autowp-mcp2515@1.3.1`, Python 3 with zopfli.
See [docs/BUILD.md](docs/BUILD.md).

```powershell
# board 2: single-bus Party
.\Compile-T2CAN-Variants.ps1 -ProjectPath . -Board rs485can

# board 1: dual CAN
.\Compile-T2CAN-Variants.ps1 -ProjectPath . -Board ws2ch
```

The script builds the English and Chinese dashboards and publishes the artifacts to `Final-Build/`.
When only one side of the UI changed, `-Language zh-CN` (or `en`) rebuilds just that side;
the artifact file names stay the same:

```powershell
.\Compile-T2CAN-Variants.ps1 -ProjectPath . -Board rs485can -Language zh-CN
```

### Tests

```powershell
python device_read/run_tests.py .
```

The suite has 205 cases. **On a machine without a C++ compiler** every C++ host case fails with
`FileNotFoundError` — that is an environment limit, not a code defect, so regressions must be
judged by **set comparison against the baseline** (this change: baseline 204/46/158 →
205/47/158, zero new failures).

The new `tests/test_party_only_topology_static.py` parses the **real role table** out of
`vehicle_profile.h` and evaluates the truth table on top of it, covering the role table, topology
families, board capability gating, "every Chassis/Body feature is false under PARTY_ONLY", and the
unchanged behaviour of board 1's three legacy topologies.

---

## Repository layout

```
T2CAN-Universal-v3.30.3-LP_YL.ino   main sketch
pin_config.h                        board selection / CAN controller capability set / pins
vehicle_profile.h                   topology role table (single source of truth) + board gating
can_core.h / can_runtime.h          slot-parameterised NAG engine and CAN runtime
vehicle_logic.h / web_api.h         feature gates and the web API
dashboard_source.html               English dashboard source
zh-CN/                              Chinese dashboard source
flashing/                           flashing scripts and partition-table verifier
firmware/dual-board/                dual-board firmware package (both boards, EN + ZH, full images)
firmware/single-can/                single CAN mode firmware package (app.bin + full image + flasher)
docs/                               wiring, build, changelog, dual-board plan and spec
tests/                              test suite
tools/                              dashboard build, release helpers
```

---

## Relationship to upstream

This repository is **based on** the following GPL-3.0 projects and adds the dual-board,
topology-driven refactor on top:

- [HalfBilt/t2can-waveshare-2ch](https://github.com/HalfBilt/t2can-waveshare-2ch) — direct origin of this repo (single-board dual-CAN version)
- [06066060606060/t2can-universal-unlock](https://github.com/06066060606060/t2can-universal-unlock) v3.30.3 (commit `7463e08`) — base upstream
- [baicyber/t2can-no-reboot](https://github.com/baicyber/t2can-no-reboot) — 0x331 no-reboot module
- [YemaoLuo/t2can-universal-unlock](https://github.com/YemaoLuo/t2can-universal-unlock) PR #34 — Waveshare pin support
- Hardware: [waveshareteam/ESP32-S3-CAN-2CH](https://github.com/waveshareteam/ESP32-S3-CAN-2CH)

The full upstream single-board documentation is preserved in
[README.upstream.md](README.upstream.md) (also [English](README.upstream.en.md) ·
[Français](README.upstream.fr.md) · [中文](README.upstream.zh-CN.md)).

### Credits & license

- Upstream: [06066060606060/t2can-universal-unlock](https://github.com/06066060606060/t2can-universal-unlock) (GPL-3.0)
- No-reboot: [baicyber/t2can-no-reboot](https://github.com/baicyber/t2can-no-reboot)
- Waveshare support: [YemaoLuo/t2can-universal-unlock](https://github.com/YemaoLuo/t2can-universal-unlock) PR #34
- Hardware: [waveshareteam/ESP32-S3-CAN-2CH](https://github.com/waveshareteam/ESP32-S3-CAN-2CH)

**Distributed under GPL-3.0; upstream `LICENSE.txt` and notices are kept.**
This repository is a derivative work of the upstream GPL-3.0 project and is distributed under the
same license.

---

## Disclaimer and scope

This project is for **CAN protocol research, embedded study and bench validation only** — on a
closed course, a test bench, or your own car. Source, firmware, docs and the installer are provided
**AS IS**, without warranty of any kind.

- **Not for road use.** Never use it on public roads, in traffic, or anywhere a fault could
  endanger people or property, and never on rental, fleet, shared or third-party vehicles.
- **Not a cracking tool.** It exists for interoperability research. It does not provide, condone
  or support bypassing manufacturer security, paid feature licensing, regional restrictions or
  regulation, and no unlocking service is offered.
- **You own the risk.** Driver assistance and vehicle control are safety-critical. Any non-OEM
  firmware that injects CAN frames can leave the car in an unexpected state. You are responsible
  for every frame your installation puts on the bus.
- **Never operate the console while driving.** Not the panel, not the USB logger, not the
  terminal.

The complete upstream disclaimer is in
[README.upstream.md](README.upstream.md#disclaimer-and-scope).

---

## Known open questions

Every item below has a matching GitHub issue that states the current evidence, how to settle it
and what closes it — there are no floating "to be confirmed" checkboxes left. Items that need the
car, a multimeter or the hardware in hand carry `needs-vehicle` / `needs-meter` /
`needs-hardware`; items that only need one answer carry `needs-answer`.

| # | Question | Why it matters | How it closes | Labels |
|---|---|---|---|---|
| [#1](https://github.com/zeenwee/waveshare-1or2can-EAP/issues/1) | Is `0x370` / `0x399` on Party or Chassis? **Never determined on a real car** | Decides whether board 2 has any usable function — if `0x370` rides Chassis, board 2 gets no torque NAG | Put board 1 back into dual-CAN, `POST /api/drivermonitor/start`, capture 2–5 min, then `GET /api/drivermonitor/log.csv` and see which bus carries `0x370` / `0x399` (the firmware's `targetFrame()` already lists both IDs) | `needs-vehicle` |
| [#2](https://github.com/zeenwee/waveshare-1or2can-EAP/issues/2) | Board 2 (`ESP32-S3-RS485-CAN`) has a different partition table than board 1 | **The only irreversible risk**: flashing board 1's table bricks board 2's partitions | Before flashing anything, `read_flash 0x8000 0x1000` on board 2 and compare all three copies byte for byte | `needs-hardware` |
| [#3](https://github.com/zeenwee/waveshare-1or2can-EAP/issues/3) | X179 pin measurement never done, **and the repo holds two contradictory claims about 9/10** | Decides the single-CAN firmware's scope, whether the dual-board three-bus plan stands, and whether the BOM needs a P4 board | Multimeter, 200 Ω range, measure H-L across 13/14, 2/3, 9/10, 4/5 (≈60 Ω / ≈120 Ω / ∞) | `needs-meter` |
| [#4](https://github.com/zeenwee/waveshare-1or2can-EAP/issues/4) | Glovebox USB port current and the boards' 5V peak under full Wi-Fi load are unmeasured | The power budget in `docs/power-supply-usb-vs-12v.md` is still derived, not measured | Measure both with a USB current meter, write the numbers back into §2/§3 | `needs-meter` |
| [#5](https://github.com/zeenwee/waveshare-1or2can-EAP/issues/5) | Three supply questions unanswered: vehicle build date, dashcam media, whether parking-time power is needed | The power path cannot be finalised without them | Three answers, written back into `docs/power-supply-usb-vs-12v.md` §6 | `needs-answer` |

### On the contradiction in #3

Two opposite statements about **this** car's 9/10 (Body CAN) exist in the repository:

- `README.md` and `firmware/single-can/README-SingleCAN.md`: **"9/10 is an empty cavity"** (2026-12-01)
- `docs/dual-3can-board-plan.md` §0: **"9/10 not passing was a harness problem, located and fixed
  [user-confirmed]"** (2026-12-02)

This repository does not adjudicate that on the owner's behalf — one multimeter measurement
settles it (see #3). **The firmware is safe under either reading**: single-CAN mode treats an
absent CAN A as a legitimate state, so the hard-reboot problem does not come back either way.

---

## Source and reproducibility of this firmware

| Item | Value |
|---|---|
| Source tag | [`v3.30.3-ws2ch.11-singlcan`](https://github.com/zeenwee/waveshare-1or2can-EAP/releases/tag/v3.30.3-ws2ch.11-singlcan) → commit `1b542617010879ccc88523d155cf78c89e51dea5` |
| Provenance | The source tree actually compiled on 2026-12-01 is file-for-file identical to that commit (same git blob SHA-1; EN 477/477, ZH 476/476, zero content differences) |
| Rebuild check | A clean rebuild from the tag differs from the release asset by **71 bytes only** — the compile timestamp and the hashes derived from it → [`docs/REPRODUCE.md`](docs/REPRODUCE.md) |
| Verification tool | [`tools/verify_release_rebuild.py`](tools/verify_release_rebuild.py) |
| Version inside the firmware | `v3.30.3-ws2ch.10` (the real `FW_VERSION`; the `.11` in the package and tag names is the release-train label) |

