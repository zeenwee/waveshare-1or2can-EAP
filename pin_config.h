/*
 * @Description: T-2CAN pin map
 * @Author: LILYGO_L
 * @Date: 2023-06-05 13:01:59
 * @LastEditTime: 2026-12-02
 */
#pragma once

// ── Board selection ─────────────────────────────────────────
// Three targets share this firmware:
//
//   BOARD_WAVESHARE_S3_CAN_2CH    Waveshare ESP32-S3-CAN-2CH (and the -U
//                                 external-antenna variant, electrically
//                                 identical). TWAI on CAN_1 + XL2515 over SPI
//                                 on CAN_2.
//
//   BOARD_WAVESHARE_S3_RS485_CAN  Waveshare ESP32-S3-RS485-CAN. TWAI only
//                                 (CAN terminal) + RS485 on UART1. There is
//                                 no MCP2515/XL2515 on this board.
//
//   BOARD_LILYGO_T2CAN            kept only so older T-2CAN builds compile.
//
// The define is set by the build script; it defaults to the 2CH board so a
// plain Arduino IDE build also produces the right pin map.
#if !defined(BOARD_WAVESHARE_S3_CAN_2CH) && !defined(BOARD_LILYGO_T2CAN) && \
    !defined(BOARD_WAVESHARE_S3_RS485_CAN)
#define BOARD_WAVESHARE_S3_CAN_2CH
#endif

// ── CAN controller capability set ────────────────────────────
// Every board declares which CAN controllers it physically has.
//
// A vehicle topology is only selectable when the controllers it needs are a
// subset of this set. That makes it impossible to select a topology that
// asks for a bus the board does not have (e.g. PARTY_ONLY on the 2CH board,
// whose only controller pair is MCP2515+TWAI).
//
//   CAN_CTRL_MCP  MCP2515 / XL2515 over SPI (CAN A slot)
//   CAN_CTRL_TWAI ESP32-S3 built-in TWAI      (CAN B slot)
#define CAN_CTRL_MCP  1u
#define CAN_CTRL_TWAI 2u

#if defined(BOARD_WAVESHARE_S3_RS485_CAN)
  #define BOARD_CAN_CONTROLLERS (CAN_CTRL_TWAI)
  // No SPI CAN controller on this board: every MCP2515 path is compiled out.
  #define MCP2515_PRESENT 0
#else
  #define BOARD_CAN_CONTROLLERS (CAN_CTRL_MCP | CAN_CTRL_TWAI)
  #define MCP2515_PRESENT 1
#endif

#if defined(BOARD_WAVESHARE_S3_RS485_CAN)

// Waveshare ESP32-S3-RS485-CAN (ESP32-S3R8, 16 MB flash, isolated CAN).
//
// The CAN terminal is the ESP32-S3 built-in TWAI behind the on-board digital
// isolator. Pins come from the official demo (WS_GPIO.h):
//   TXD2 = 15 (CAN TXD), RXD2 = 16 (CAN RXD)
// The board has no MCP2515/XL2515 at all, so CAN A does not exist here.
//
// GPIO 17/18/21 belong to the RS485 UART1 (TXD / RXD / TXD1EN) and are never
// touched by this firmware: no UART1 is opened and SPI is not initialised.
#define CAN_TX 15
#define CAN_RX 16

// No SPI CAN controller. MCP2515_CS points at an unused GPIO so that any
// residual call site degrades to a harmless no-op instead of driving the
// RS485 pins (GPIO 17/21) or the boot strap (GPIO 0).
#define SPI_SCLK -1
#define SPI_MOSI -1
#define SPI_MISO -1
#define MCP2515_CS 42
#define MCP2515_SCLK SPI_SCLK
#define MCP2515_MOSI SPI_MOSI
#define MCP2515_MISO SPI_MISO
#define MCP2515_RST -1

#elif defined(BOARD_WAVESHARE_S3_CAN_2CH)

// Waveshare ESP32-S3-CAN-2CH / -2CH-U (ESP32-S3R8, 16 MB flash, 8 MB octal PSRAM)
// CAN_1 terminal = ESP32-S3 TWAI through the digital isolator  -> firmware CAN B
// CAN_2 terminal = XL2515QF20 (MCP2515-compatible, 16 MHz)     -> firmware CAN A
// Pins from Waveshare's schematic and BSP (waveshareteam/ESP32-S3-CAN-2CH).
// The XL2515 has no reset pin: MCP2515_RST = -1 and every reset goes over SPI.
// INT (GPIO 18) is unused; the driver polls the status register.

// CAN B / ESP32-S3 TWAI (CAN_1 terminal)
#define CAN_TX 15
#define CAN_RX 16

// Shared SPI bus (CAN_2 / XL2515)
#define SPI_SCLK 21
#define SPI_MOSI 41
#define SPI_MISO 42

// CAN A / XL2515 (CAN_2 terminal)
#define MCP2515_CS 17
#define MCP2515_SCLK SPI_SCLK
#define MCP2515_MOSI SPI_MOSI
#define MCP2515_MISO SPI_MISO
#define MCP2515_RST -1

#else  // BOARD_LILYGO_T2CAN — kept only so older T-2CAN builds still compile

// CAN B / ESP32-S3 TWAI
#define CAN_TX 7
#define CAN_RX 6

// Shared SPI pins
#define SPI_SCLK 12
#define SPI_MOSI 11
#define SPI_MISO 13

// CAN A / MCP2515
#define MCP2515_CS 10
#define MCP2515_SCLK SPI_SCLK
#define MCP2515_MOSI SPI_MOSI
#define MCP2515_MISO SPI_MISO
#define MCP2515_RST 9

#endif
