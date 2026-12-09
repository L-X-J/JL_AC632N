# Project Status

Last updated: 2026-09-22

## Current Focus

Validate Rider firmware `0.1.16` on hardware after tightening M601 1-Wire critical-section boundaries for periodic CRC failures.

## In Progress

- Flash `0.1.16` and observe at least 60 consecutive M601 samples with the Flutter 200 ms debug notification enabled.

## Recently Completed

- Traced the reported repeating normal / not-worn / CRC pattern through the Flutter status fields, debug notification cadence, estimator invalidation, and PB7 M601 driver.
- Changed M601 timing so the reset-low/presence window and each complete byte remain uninterrupted; interrupts resume between bytes rather than after every bit.
- Kept the existing CRC scratchpad reread and left filter, estimator, BLE fields, and GPIO ownership unchanged.
- Bumped Firmware Revision to `0.1.16` and synchronized Rider maintenance documentation.
- Compiled the modified `m601_1wire.c` code-model object successfully; firmware version/document contract checks and diff checks passed.

## Next

- Build with the q32s toolchain, flash the board, and compare `crc=calculated/received` plus raw nine-byte frames before and after the fix.
- If failures persist, inspect PB7 with a logic analyzer and verify external pull-up, supply rail, wiring, and the vendor CRC algorithm.

## Blockers

- Local macOS does not have the q32s firmware toolchain, so full link and flash validation remain external.
- The repository's broader host test suite has pre-existing failures in codec test linkage, one filter assertion, and an unrelated non-ASCII diagnostic string.

## Relevant Files

- `apps/rider_core_temp/modules/temp/m601_1wire.c`
- `apps/rider_core_temp/modules/main/rider_core_temp_app.c`
- `apps/rider_core_temp/modules/bt/core_temp_gatt.c`
- `apps/rider_core_temp/include/rider_core_temp.h`
- `apps/rider_core_temp/DEBUG.md`
