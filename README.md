## Mechanical-Rubiks-Cube-Solver V1.0
The MRCS V1.0 is a physical machine that uses 6 stepper motors, 6 TB6600 H-bridges, 3d printed parts (using Fusion 360 and Cura), and an Arduino UNO to solve the cube.
The user will enter the mixed state of the cube into the cube solving Java program I made, and the code analyses and outputs a series of turns that will solve the cube. Arduino IDE code is used to drive the
motors and execute the turns for the cube given by the Java program. Short video of the physcial machine:


https://github.com/user-attachments/assets/c77bcb20-35f0-4dd6-b9fd-799a8f2aeda7


In this repository you can find:
-Cube solving Java program/code (src folder)
-Video explaining the Java code
-Arduino IDE code to drive motors of the MRCS and execute given moves
-3D printing/design photos
-Block diagram of MRCS

## Mechanical-Rubiks-Cube-Solver V2.0
The MRCS V2.0 ..

# MRCS smart cube – 3D viewer

## Viewing the 3D model on another computer

Clone or download the repo, then in the `SmartCubeDesign` folder run:

```
python -m http.server 8000
```

and open http://localhost:8000/viewer.html.
Click the **MRCS 2.0 machine** tab at the top right to see the full machine (or open http://localhost:8000/viewer.html#machine).

That computer needs Python and an internet connection, because the 3D library loads online.

 Built by Oliver Simser and Garry Zaugg





