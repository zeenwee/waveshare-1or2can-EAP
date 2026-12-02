#!/usr/bin/env python3
"""Verify that a firmware binary rebuilt from a source tag matches the binary
published in a GitHub Release.

The ESP-IDF / Arduino toolchain is not bit-reproducible by design:

  * the sketch embeds the compiler's ``__DATE__`` / ``__TIME__`` literals
    (``cores/esp32/chip-debug-report.cpp``);
  * ``esp_app_desc_t.app_elf_sha256`` is the SHA-256 of the linked ELF, and the
    ELF embeds absolute build paths, so it changes with the build directory;
  * the ESP-IDF segment checksum and the SHA-256 image hash that esptool
    appends are derived from the payload.

This tool therefore reports one of three verdicts:

  exact           - byte-for-byte identical
  timestamp-only  - identical except for the compile timestamp and the hashes
                    derived from it
  mismatch        - some difference that is not explained by the above

Usage:
    python tools/verify_release_rebuild.py --built <OTA.bin> --released <app.bin>
"""
from __future__ import annotations

import argparse
import hashlib
import re
import struct
import sys
from pathlib import Path

APP_DESC_MAGIC = 0xABCD5432
DATE_RE = re.compile(rb"(Jan|Feb|Mar|Apr|May|Jun|Jul|Aug|Sep|Oct|Nov|Dec)  ?\d{1,2} 20\d{2}")
TIME_RE = re.compile(rb"\d{2}:\d{2}:\d{2}")


def sha256(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()


def find_app_desc(blob: bytes) -> int:
    """Offset of esp_app_desc_t inside an app/OTA image (-1 if not found)."""
    for off in range(0, min(len(blob), 4096) - 4, 4):
        if struct.unpack_from("<I", blob, off)[0] == APP_DESC_MAGIC:
            return off
    return -1


def parse_app_desc(blob: bytes, off: int) -> dict:
    p = off + 8 + 8  # magic, secure_version, reserv1

    def cstr(n: int) -> str:
        nonlocal p
        raw = blob[p:p + n]
        p += n
        return raw.split(b"\x00", 1)[0].decode("latin-1")

    out = {
        "version": cstr(32),
        "project_name": cstr(32),
        "time": cstr(16),
        "date": cstr(16),
        "idf_ver": cstr(32),
    }
    out["elf_sha_off"] = p
    out["app_elf_sha256"] = blob[p:p + 32].hex()
    return out


def literal_spans(blob: bytes) -> list[tuple[int, int]]:
    spans = []
    for rx in (DATE_RE, TIME_RE):
        for m in rx.finditer(blob):
            spans.append((m.start(), m.end()))
    return spans


def diff_runs(a: bytes, b: bytes) -> list[tuple[int, int]]:
    diff = [i for i in range(len(a)) if a[i] != b[i]]
    if not diff:
        return []
    runs, start, prev = [], diff[0], diff[0]
    for i in diff[1:]:
        if i == prev + 1:
            prev = i
            continue
        runs.append((start, prev))
        start = prev = i
    runs.append((start, prev))
    return runs


def classify(a: bytes, b: bytes) -> tuple[str, list[str]]:
    if len(a) != len(b):
        return "mismatch", [f"size differs: {len(a)} vs {len(b)}"]

    notes: list[str] = []
    runs = diff_runs(a, b)
    if not runs:
        return "exact", ["byte-for-byte identical"]

    desc_a = parse_app_desc(a, find_app_desc(a))
    desc_b = parse_app_desc(b, find_app_desc(b))
    spans = literal_spans(a) + literal_spans(b)

    # The ESP-IDF image ends with a 16-byte segment checksum; esptool then
    # appends a 32-byte SHA-256 of everything before it.
    tail32_from = len(a) - 32
    trailer_ok = (sha256(a[:tail32_from]) == a[tail32_from:].hex()
                  and sha256(b[:tail32_from]) == b[tail32_from:].hex())

    notes.append(f"differing bytes: {sum(e - s + 1 for s, e in runs)} / {len(a)}"
                 f" in {len(runs)} run(s)")
    notes.append(f"app_desc project_name  built={desc_a['project_name']!r}"
                 f" released={desc_b['project_name']!r}")
    notes.append(f"app_desc version        built={desc_a['version']!r}"
                 f" released={desc_b['version']!r}")
    notes.append(f"app_desc date/time      built={desc_a['date']!r} {desc_a['time']!r}"
                 f" released={desc_b['date']!r} {desc_b['time']!r}")
    notes.append(f"app_desc idf_ver        built={desc_a['idf_ver']!r}"
                 f" released={desc_b['idf_ver']!r}")
    notes.append(f"app_elf_sha256          built={desc_a['app_elf_sha256'][:16]}…"
                 f" released={desc_b['app_elf_sha256'][:16]}…")
    notes.append(f"esptool image hash trailer = SHA-256(file[:-32]) for both: {trailer_ok}")

    unexplained = []
    for (s, e) in runs:
        if any(s >= lo and e < hi for (lo, hi) in spans):
            continue                                  # __DATE__ / __TIME__ literal
        if desc_a["elf_sha_off"] <= s and e < desc_a["elf_sha_off"] + 32:
            continue                                  # esp_app_desc_t.app_elf_sha256
        if s >= tail32_from - 1:
            continue                                  # image checksum tail + image hash
        unexplained.append((s, e))

    if unexplained:
        notes.append("UNEXPLAINED differences: "
                     + ", ".join(f"0x{s:x}-0x{e:x}" for s, e in unexplained))
        return "mismatch", notes

    notes.append("every differing byte is the compile timestamp (__DATE__/__TIME__)"
                 " or a hash derived from it")
    return "timestamp-only", notes


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--built", required=True, type=Path)
    ap.add_argument("--released", required=True, type=Path)
    args = ap.parse_args()

    a = args.built.read_bytes()
    b = args.released.read_bytes()
    print(f"built   : {args.built}")
    print(f"          {len(a)} B  sha256={sha256(a)}")
    print(f"released: {args.released}")
    print(f"          {len(b)} B  sha256={sha256(b)}")
    verdict, notes = classify(a, b)
    print(f"\nVERDICT: {verdict}")
    for n in notes:
        print(f"  - {n}")
    return 0 if verdict in ("exact", "timestamp-only") else 1


if __name__ == "__main__":
    sys.exit(main())
