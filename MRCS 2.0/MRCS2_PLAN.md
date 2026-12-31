# MRCS 2.0: The Big Plan

*(Written down before the chat got deleted, so future us doesn't have to remember everything.)*

## What we're building

A Rubik's cube robot that's much faster and much smarter than MRCS 1.0. It also comes with a **smart cube** that a real human can scramble in their hands while the robot copies every move live, like a very obedient, very expensive mirror.

## The human goals (the real reason)

- **Show it to real people.** Hand someone the smart cube, let them twist it, and watch their face as the machine copies them in real time. Then press solve and watch them say "wait, what?"
- **Make it fast enough to impress people who can solve a cube.** Anyone can be impressed by a cube being solved. We want speedcubers to be impressed.
- **Learn real power systems.** This turned into a power project as much as a robotics one: stepping voltage up, splitting it safely, and understanding power factor, apparent power and capacitors.
- **Talk it through with the EE professor.** They already approved the idea of a step-up converter. They should be there for the first live power test.
- **Put it on the resume.** It's a proper redesign: AC servos, an RS485 motor bus, an optimal solver running on a tiny chip, and a custom smart cube.
- **Don't get shocked.** 240 V is not a toy. Cover every bare terminal and box up the wiring.

## MRCS 1.0 vs 2.0 (the glow-up)

| | MRCS 1.0 | MRCS 2.0 |
|---|---|---|
| Brain | Arduino Uno + Java app on a laptop | One ESP32-S3 does everything |
| Motors | 6 NEMA 17 steppers (wobbly) | 5 AC servos (very precise) + the old NEMA on top |
| Solve length | ~150 moves (beginner method) | About 20 moves, Kociemba-style solver |
| Colour input | Typed in by hand | Copied live from the smart cube |
| Shaft parts | Printed couplers that kept snapping | Printed part pushed straight onto the servo's keyed shaft |
| Control | Laptop | Small screen + joystick on the machine |

## The plan, in plain words

### Motors
- We ordered **5 AC servos** (StepperOnline A6, 400 W). Only a few were in stock, so they came in two shipments. They've arrived.
- Servos go on **U, R, F, L, B**. **D** keeps the old NEMA stepper, and it only moves when *copying* the smart cube.
- **The cube sits upside down in the machine:** yellow (U) faces down onto a servo, white (D) faces up to the NEMA. The heavy servo stands on the wood and the light NEMA goes on top, and the firmware stays the same. Seen from the front (blue), red (R) is on the left, orange (L) is on the right and green (B) is at the back.
- The solver never turns D. It solves using only 5 faces, which costs a few extra moves but saves a sixth expensive motor.
- All 5 servo drives talk to the ESP32 over **one RS485 cable** chained from drive to drive, so they need only **one small RS485 module**. Get a 3.3 V one that sends both ways. Skip the 5 V-only MAX485 boards and the "unidirectional" ones.
- Leave a **generous pause between turns** at first. Speed things up once it's reliable.

### Power (the fun, slightly scary part)
- **The converter:** an LVYUAN **800 W** step-up converter (120 V → 240 V). We checked: 800 W is enough, because the drives have big capacitors that cover the short spikes.
- **The power box:** the converter's transformer, wall plug, breaker and switch now sit in a printed holder (`power_box` + `power_lid`) screwed to the board. Its metal case is gone, so the plug's **ground pin must be wired straight to the drives' ground**, every bare joint needs heat-shrink, and the lid stays on whenever it is plugged in.
- **The split:**
  1. Run a **3-wire** cable (two power wires + green ground) out of the power box's cable hole. A 3-prong computer cord with its plug cut off works; the laptop one doesn't, since we want the ground wire.
  2. Join it to the transformer's 240 V wires and the wall plug's ground pin inside the power box.
  3. Split them with **lever nuts**, held in the printed `lever_holder` on the wood beside the last drive, as drawn in `SmartCubeDesign/wiring/power_wiring.svg`: two linked Wago 221-415 for red 1 (white wires to the 5 drives; red 2 is not used, cap its end), two linked for neutral, and one 3-way for blue 2 (12 V board and outlet). First measure that the two blues match each other. The box's wall under the plug comes off to reach them. **Ground** uses no lever nuts: one wire runs from the plug's ground pin to the first drive's ground screw, then on from drive to drive. The 12 V board and the outlet don't use ground.
- **Where the wiring goes:** no separate electrical box. The split happens inside the closed power box, and only whole insulated wires come out.
- **No GFCI outlet.** Servo drives can trip them for no reason.
- **The old TB6600** (for the NEMA) runs off the **12 V adapter's bare board**, wired to 120 V inside the power box (after the breaker and switch). It carries live 120 V, so it needs a cover. The **5 V USB charger** for the ESP32 plugs into the outlet in the power box's lid.
- Add a **120 Ω resistor** on the last drive in the RS485 chain.

### The smart cube
- **Cube:** a big **100 mm fully 3D-printed cube** (`SmartCubeDesign/smart_cube.scad`), not a modified store-bought one.
- **Sensors:** 2 Hall effect sensors (US1881 "latch" type) per face and small magnets, so the cube can tell which face turned and which way.
- **Brain:** an ESP32-S3 Mini inside the cube sends each move over Bluetooth.
- **Battery:** a small LiPo, but **only after** the one-face test works.
- **Tension:** set it a little tighter than for hand solving so pieces don't fly off at robot speed.

### The machine
- Everything sits on **one small platform**.
- **Servo drives:** screwed straight to the board side by side, front panels up, no spacers. Leave at least 1 mm between them. The manual only allows vertical mounting (it warns of overheating) and limits 400 W drives to 75% load below a 10 mm gap, so point a fan at them and check their temperature.
- The bottom servo stands shaft-up in a **printed cradle** that fits round its 50 mm circle, bolts to its flange and screws into the wood. The NEMA sits in the middle of an **H-shaped bridge** clamped on top of the left and right brackets; lift it off to load the cube.
- The 4 side servos have **brackets underneath** for support, plus a **slide-in stop** behind each one that pushes it into the cube.
- The cube attachment is a **3D-printed part that goes straight onto the servo shaft's key**, with no metal shaft in between. The key is wide, so it shouldn't snap like the old ones.
- **The screen and joystick** sit on a **tilted console** so humans can read them without kneeling. Push the joystick in and hold to solve. The console is also the cover for the TB6600, which is screwed to its right pillar; the breadboard stays visible on its left.
- **The LCD:** it needs an **I2C backpack** (PCF8574) so it only uses 2 wires.

### 3D printing
- **Fit tests:** use the **Ender** with PLA or PETG.
- **Final parts:** use the **Bambu** with **PAHT-CF** (carbon-fibre nylon). Dry it first, and use a hardened nozzle.
- All print settings are in the **Notes** dropdown in the 3D viewer.

## To do (in roughly this order)

1. **Measure before printing.** The 3D model assumed these, so check them on the real parts:
   - Servo shaft length from the flange (should be 30 mm).
   - Shaft key size.
   - NEMA shaft length.
   - Joystick hole spacing.
   - TB6600 box size.
2. **Test the smart cube with one face first.** Use just the Hall sensors and magnets with printed parts, and see if it catches every turn.
3. **Set up each servo drive on its keypad.** Give them station numbers 1 = front, blue (F); 2 = left, red (R); 3 = back, green (B); 4 = right, orange (L); 5 = bottom, yellow (U). Or use `setid <1-5>` in `servo_90_test`, with one drive connected at a time.
4. **First power-up:** connect **one** servo only, with the professor nearby. Type `drives`, then `speed 100`, then `U`. If it turns the wrong way, flip that face's direction in the code.
5. **Add the other servos** one at a time.
6. **Connect the smart cube** and test live copying.
7. **Speed it up:** shrink the gap between turns little by little until something complains.
8. **Show people.** That was the whole point.

## Where stuff lives

- **GitHub:** `OliverSimser/Mechanical-Rubiks-Cube-Solver`, in the folder `MRCS 2.0/SmartCubeDesign/`.
- **3D viewer:** in that folder, run `python -m http.server 8000`, then open `http://localhost:8000/viewer.html` (add `#machine` for the robot).
- **Firmware:** `firmware/mrcs_main_receiver/` (the robot) and `firmware/cube_esp32s3_mini/` (the smart cube).
- **Power simulation for the professor:** `MRCS 2.0/MRCS2_sim/`.

## Known worries (so they don't surprise us)

- The ESP32's 3.3 V signals might be too weak for the TB6600. If D acts weird, add a transistor.
- The motor code was written from the manual and hasn't been tested on a real drive yet. Expect a few rounds of debugging.
- A cube spinning at robot speed throws pieces hard. Keep your face out of the splash zone.
