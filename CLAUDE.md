# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Overview

Two generations of a Rubik's cube solving robot. They share no code.

- `MRCS 1.0/`: finished machine. A Java Swing app solves a hand-entered cube; an Arduino Uno drives 6 steppers.
- `MRCS 2.0/`: in progress. An ESP32-S3 in the machine mirrors a Bluetooth smart cube live and solves on-chip, using 5 AC servos plus one stepper. `MRCS 2.0/MRCS2_PLAN.md` holds the goals, hardware decisions, bring-up order and known worries; read it before hardware-related changes.

Directory names contain spaces, so quote paths.

## Commands

There is no build system or automated test suite. Run these from the repo root.

**Firmware** (Arduino IDE, or its bundled CLI). The receiver needs the AccelStepper library; both sketches compile on esp32 core 3.3.x.

```sh
CLI="/Applications/Arduino IDE.app/Contents/Resources/app/lib/backend/resources/arduino-cli"
"$CLI" compile -b esp32:esp32:esp32s3:PSRAM=opi,FlashSize=8M,PartitionScheme=default_8MB "MRCS 2.0/SmartCubeDesign/firmware/mrcs_main_receiver"
"$CLI" compile -b esp32:esp32:esp32s3:CDCOnBoot=cdc "MRCS 2.0/SmartCubeDesign/firmware/cube_esp32s3_mini"
```

**Solver check** (desktop Java version; self-checks the move model, then verifies every solution). Arguments: number of cubes, comma-separated time limits in ms.

```sh
javac -d /tmp/mrcs2 "MRCS 2.0/MRCS2_sim/FiveFaceSolver.java" && java -cp /tmp/mrcs2 FiveFaceSolver 5 100
```

**Geometry checks and power simulation** (need `numpy`; `--plot` also needs `matplotlib`). The checks print `OK`/`BAD` lines, so look for `BAD`.

```sh
python3 "MRCS 2.0/SmartCubeDesign/tools/check_geometry.py"   # smart cube
python3 "MRCS 2.0/SmartCubeDesign/tools/check_machine.py"    # machine, reads the exported STLs
python3 "MRCS 2.0/MRCS2_sim/mrcs2_power_sim.py" [--plot]
```

**3D viewer** (needs internet for three.js): run `python3 -m http.server 8000` in `MRCS 2.0/SmartCubeDesign`, then open `http://localhost:8000/viewer.html` (`#machine` for the robot).

**STL export**: `tools/export_stl.ps1` and `tools/export_machine_stl.ps1` are Windows PowerShell scripts with a hardcoded OpenSCAD path. Elsewhere, export a single part with `openscad -o out.stl -D 'part="edge"' smart_cube.scad`.

**MRCS 1.0 app**: `ColorWindow` has a statement before `super(...)`, which is a preview feature before JDK 25. On JDK 24:

```sh
javac --enable-preview --release 24 -d /tmp/mrcs1 "MRCS 1.0/src/java/"*.java && java --enable-preview -cp /tmp/mrcs1 Main
```

## MRCS 2.0 architecture

**Data flow:** Hall sensors in the smart cube → `cube_esp32s3_mini.ino` decodes face turns → BLE notifications → `mrcs_main_receiver.ino` queues moves → servos over RS485 Modbus (U R F L B) or the TB6600 stepper (D).

**BLE protocol.** The service/characteristic UUIDs and the text messages are duplicated in both sketches and must be changed together. The cube sends `M <seq> <move>`, `? <seq> <face>` (misread), `S <mV> [LOW]`, `R`, `C`, `P`; the receiver sends `RESET`, `CAL`, `PING`. Gaps in `seq` are how the receiver detects lost moves.

**Receiver state:**
- `Mode` (IDLE / FLASH / SOLVING) is what the machine is doing; FLASH means mirroring the smart cube. `Motion` is the state machine for the single move in progress. `loop()` steps everything, so avoid blocking calls there: AccelStepper needs `dMotor.run()` called continuously.
- `machineState` tracks the *machine's* cube, assumed solved at power-up and updated as each move starts. `inSync` is only about whether it still matches the hand cube; solving works even when out of sync.
- The solver runs in a FreeRTOS task on core 0 and exchanges jobs and results through queues. Solutions are re-verified before any motor moves.
- A face with no responding drive is simulated, so the firmware can be exercised over serial (115200 baud) without servos. Type `help` for commands.

**Solver.** `five_face_solver.cpp` is a port of `MRCS2_sim/FiveFaceSolver.java` (Kociemba two-phase). Keep algorithm changes in step, and try them in Java first. By default it never turns D (`SOLVER_USES_D = false`), because D is a slow stepper used only for mirroring. It needs about 5.3 MB of PSRAM for tables.

**Move encoding.** Face order is always `URFDLB` (D is index 3). Move index = `3 * face + quarters - 1`, where quarters 1 = clockwise, 2 = half, 3 = counter-clockwise.

**Servo drives.** Drives are configured over Modbus at start-up and not saved to EEPROM; only the station number is set on the keypad (F=1 front/blue, R=2 left/red, B=3 back/green, L=4 right/orange, U=5 bottom/yellow; the cube sits upside down). Register comments cite the drive manual's parameter names. The motor code was written from the manual and, per the plan, has not been tested on a real drive.

**CAD pipeline.** `.scad` → export script → `stl/**/print` (print orientation) and `stl/**/view` (in place, loaded by the viewer). After changing geometry, re-export and rerun the matching check:
- `smart_cube.scad` dimensions are copied by hand into `tools/check_geometry.py`; update both.
- `machine/mrcs2_machine.scad` dimensions reach `check_machine.py` and `machine_view.js` through the generated `stl/machine/machine.json`; don't edit that file by hand.

## MRCS 1.0 architecture

`Cube.java` holds the sticker model (six 3x3 int arrays) and the beginner-method solver, which mutates the cube while building the move string. `SolverWindow` collects colours through static arrays in `ColorWindow`. `Cube.solve()` prints both readable moves and an encoded string that is pasted by hand into `instructions` in the Arduino sketch before uploading; there is no serial link. The encoding table is in the comment at the top of the sketch.

Known mismatch: `Cube.solve()` encodes F', B', D' as `X`, `S`, `V`, but the sketch expects `B`, `D`, `F` and silently skips unknown characters.
