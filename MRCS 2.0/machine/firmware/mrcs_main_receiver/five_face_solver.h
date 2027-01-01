// Kociemba two-phase solver for the ESP32-S3 (port of MRCS2_sim/FiveFaceSolver.java).
// With useD = false it never turns D, so U R F L B on the servos do the whole solve.
#pragma once
#include <stdint.h>

// Cube at cubie level. Corners URF UFL ULB UBR DFR DLF DBL DRB, edges UR UF UL UB DR DF DL DB FR FL BL BR.
struct CubieCube {
  uint8_t cp[8], co[8], ep[12], eo[12];
  CubieCube() { reset(); }
  void reset();
  void multiply(const CubieCube &b);   // apply b after this
  bool solved() const;
};

namespace Solver {
void init();                                     // builds the 18 move cubes; fast, call once in setup()
const CubieCube &moveCube(int m);                // m = 3 * face + k; faces U R F D L B; k 0 = cw, 1 = half, 2 = ccw
bool begin(bool useD, volatile int *progress);   // builds ~5.3 MB of tables in PSRAM; slow, run it in a task
bool ready();
// Writes the solution to out and returns its length, or -1 if no solution was found.
int solve(const CubieCube &c, uint32_t timeMs, uint8_t *out, int maxLen);
}
