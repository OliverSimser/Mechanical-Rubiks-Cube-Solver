#include "five_face_solver.h"
#include <Arduino.h>
#include <esp_heap_caps.h>
#include <esp_timer.h>
#include <string.h>

namespace {

// Quarter turns in Kociemba's cubie convention, faces U R F D L B.
const uint8_t BCP[6][8] = {
  {3, 0, 1, 2, 4, 5, 6, 7}, {4, 1, 2, 0, 7, 5, 6, 3}, {1, 5, 2, 3, 0, 4, 6, 7},
  {0, 1, 2, 3, 5, 6, 7, 4}, {0, 2, 6, 3, 4, 1, 5, 7}, {0, 1, 3, 7, 4, 5, 2, 6}};
const uint8_t BCO[6][8] = {
  {0, 0, 0, 0, 0, 0, 0, 0}, {2, 0, 0, 1, 1, 0, 0, 2}, {1, 2, 0, 0, 2, 1, 0, 0},
  {0, 0, 0, 0, 0, 0, 0, 0}, {0, 1, 2, 0, 0, 2, 1, 0}, {0, 0, 1, 2, 0, 0, 2, 1}};
const uint8_t BEP[6][12] = {
  {3, 0, 1, 2, 4, 5, 6, 7, 8, 9, 10, 11}, {8, 1, 2, 3, 11, 5, 6, 7, 4, 9, 10, 0},
  {0, 9, 2, 3, 4, 8, 6, 7, 1, 5, 10, 11}, {0, 1, 2, 3, 5, 6, 7, 4, 8, 9, 10, 11},
  {0, 1, 10, 3, 4, 5, 9, 7, 8, 2, 6, 11}, {0, 1, 2, 11, 4, 5, 6, 10, 8, 9, 3, 7}};
const uint8_t BEO[6][12] = {
  {0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0}, {0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0},
  {0, 1, 0, 0, 0, 1, 0, 0, 1, 1, 0, 0}, {0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0},
  {0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0}, {0, 0, 0, 1, 0, 0, 0, 1, 0, 0, 1, 1}};

const uint32_t N_TWIST = 2187, N_FLIP = 2048, N_SLICE = 495, N_PERM8 = 40320, N_SP = 24;
const uint8_t EMPTY = 0xFF;
const int MAX_LEN = 40;

CubieCube MOVES[18];
bool G1[18];                       // moves that keep a phase-2 cube in phase 2
uint16_t C[13][13];
int SLICE_SOLVED;
bool movesReady = false;

uint8_t p1Moves[18], p2Moves[18];
int n1Moves = 0, n2Moves = 0;
uint16_t *twistMove, *flipMove, *sliceMove;   // [coord * 18 + move]
uint16_t *cornMove, *ud8Move;                 // [coord * n2Moves + phase-2 slot]
uint8_t spMove[N_SP][18];                     // [coord][phase-2 slot]
uint8_t *pTS, *pFS, *pCS, *pES;               // pruning tables: fewest moves to the phase goal
volatile bool tablesReady = false;
volatile int *progressOut = nullptr;

// keeps the core-0 idle task (and its watchdog) alive during long loops
void maybeYield() {
  static uint32_t last = 0;
  uint32_t now = millis();
  if (now - last >= 50) { last = now; vTaskDelay(1); }
}

void report(int pct) { if (progressOut) *progressOut = pct; }

int twist(const CubieCube &c) { int t = 0; for (int i = 0; i < 7; i++) t = 3 * t + c.co[i]; return t; }
int flip(const CubieCube &c) { int f = 0; for (int i = 0; i < 11; i++) f = 2 * f + c.eo[i]; return f; }

void setTwist(CubieCube &c, int t) {
  int s = 0;
  for (int i = 6; i >= 0; i--) { c.co[i] = t % 3; t /= 3; s += c.co[i]; }
  c.co[7] = (3 - s % 3) % 3;
}

void setFlip(CubieCube &c, int f) {
  int s = 0;
  for (int i = 10; i >= 0; i--) { c.eo[i] = f & 1; f >>= 1; s += c.eo[i]; }
  c.eo[11] = s & 1;
}

int slice(const CubieCube &c) {   // which 4 positions hold the FR FL BL BR edges, order ignored
  int r = 0, k = 0;
  for (int j = 0; j < 12; j++) if (c.ep[j] >= 8) { k++; r += C[j][k]; }
  return r;
}

void setSlice(CubieCube &c, int r) {
  bool in[12] = {false};
  for (int k = 4; k >= 1; k--) {
    int p = k - 1;
    while (p + 1 < 12 && C[p + 1][k] <= r) p++;
    in[p] = true;
    r -= C[p][k];
  }
  int s = 8, o = 0;
  for (int j = 0; j < 12; j++) c.ep[j] = in[j] ? s++ : o++;
}

int rankPerm(const uint8_t *a, int n) {
  int r = 0;
  for (int i = 0; i < n; i++) {
    int smaller = 0;
    for (int j = i + 1; j < n; j++) if (a[j] < a[i]) smaller++;
    r = r * (n - i) + smaller;
  }
  return r;
}

void unrankPerm(int r, uint8_t *a, int n, int base) {
  int d[12];
  for (int i = n - 1; i >= 0; i--) { d[i] = r % (n - i); r /= (n - i); }
  uint8_t avail[12];
  for (int i = 0; i < n; i++) avail[i] = base + i;
  int count = n;
  for (int i = 0; i < n; i++) {
    a[i] = avail[d[i]];
    memmove(avail + d[i], avail + d[i] + 1, count - d[i] - 1);
    count--;
  }
}

template <typename T> T *psram(size_t n) {
  return (T *)heap_caps_malloc(n * sizeof(T), MALLOC_CAP_SPIRAM | MALLOC_CAP_8BIT);
}

// Breadth-first fill; switches to a backward search once the table is half full (much faster).
template <typename F>
void prune(uint8_t *t, uint32_t n1, uint32_t n2, uint32_t solvedIndex, int nMoves, F next, int pLo, int pHi) {
  const uint32_t total = n1 * n2;
  memset(t, EMPTY, total);
  t[solvedIndex] = 0;
  uint32_t filled = 1;
  for (uint8_t depth = 0; filled < total; depth++) {
    bool backward = filled > total / 2;
    uint32_t added = 0;
    for (uint32_t i = 0; i < total; i++) {
      if ((i & 0xFFF) == 0) maybeYield();
      if (backward) {
        if (t[i] != EMPTY) continue;
        uint32_t a = i / n2, b = i % n2;
        for (int k = 0; k < nMoves; k++)
          if (t[next(a, b, k)] == depth) { t[i] = depth + 1; added++; break; }
      } else {
        if (t[i] != depth) continue;
        uint32_t a = i / n2, b = i % n2;
        for (int k = 0; k < nMoves; k++) {
          uint32_t j = next(a, b, k);
          if (t[j] == EMPTY) { t[j] = depth + 1; added++; }
        }
      }
    }
    if (added == 0) break;
    filled += added;
    report(pLo + (int)((uint64_t)(pHi - pLo) * filled / total));
  }
  report(pHi);
}

// ---------- search ----------
CubieCube startCube;
uint8_t sol[64], bestSeq[64];
int best;
bool found;
uint32_t nodes;
int64_t deadline, hardDeadline;

inline bool blocked(int m, int last) {   // same face twice, or opposite faces in both orders
  if (last < 0) return false;
  int f = m / 3, lf = last / 3;
  return f == lf || (f % 3 == lf % 3 && f < lf);
}

inline int p1Bound(int t, int f, int s) {
  int a = pTS[t * N_SLICE + s], b = pFS[f * N_SLICE + s];
  return a > b ? a : b;
}

inline int p2Bound(int c, int e, int s) {
  int a = pCS[c * N_SP + s], b = pES[e * N_SP + s];
  return a > b ? a : b;
}

bool timeUp() {
  if ((++nodes & 0xFFF) != 0) return false;
  maybeYield();
  int64_t now = esp_timer_get_time();
  return (found && now > deadline) || now > hardDeadline;
}

bool phase2(int c, int e, int s, int togo, int n, int last) {
  if (togo == 0) return c == 0 && e == 0 && s == 0;
  for (int k = 0; k < n2Moves; k++) {
    int m = p2Moves[k];
    if (blocked(m, last)) continue;
    int c2 = cornMove[c * n2Moves + k], e2 = ud8Move[e * n2Moves + k], s2 = spMove[s][k];
    if (p2Bound(c2, e2, s2) > togo - 1) continue;
    sol[n] = m;
    if (phase2(c2, e2, s2, togo - 1, n + 1, m)) return true;
  }
  return false;
}

void phase2Start(int n1) {
  int maxd = best - 1 - n1;
  if (maxd < 0) return;
  CubieCube c = startCube;
  for (int i = 0; i < n1; i++) c.multiply(MOVES[sol[i]]);
  int corn = rankPerm(c.cp, 8), ud = rankPerm(c.ep, 8), sp = rankPerm(c.ep + 8, 4);
  int last = n1 > 0 ? sol[n1 - 1] : -1;
  for (int d2 = p2Bound(corn, ud, sp); d2 <= maxd; d2++) {
    if (phase2(corn, ud, sp, d2, n1, last)) {
      best = n1 + d2;
      memcpy(bestSeq, sol, best);
      found = true;
      return;
    }
  }
}

bool phase1(int t, int f, int s, int togo, int n, int last) {
  if (timeUp()) return true;
  if (togo == 0) {
    if (t == 0 && f == 0 && s == SLICE_SOLVED && (n == 0 || !G1[last])) phase2Start(n);
    return false;
  }
  for (int i = 0; i < n1Moves; i++) {
    int m = p1Moves[i];
    if (blocked(m, last)) continue;
    int t2 = twistMove[t * 18 + m], f2 = flipMove[f * 18 + m], s2 = sliceMove[s * 18 + m];
    if (p1Bound(t2, f2, s2) > togo - 1) continue;
    sol[n] = m;
    if (phase1(t2, f2, s2, togo - 1, n + 1, m)) return true;
  }
  return false;
}

}  // namespace

// ---------- CubieCube ----------
void CubieCube::reset() {
  for (int i = 0; i < 8; i++) { cp[i] = i; co[i] = 0; }
  for (int i = 0; i < 12; i++) { ep[i] = i; eo[i] = 0; }
}

void CubieCube::multiply(const CubieCube &b) {
  uint8_t ncp[8], nco[8], nep[12], neo[12];
  for (int i = 0; i < 8; i++) { ncp[i] = cp[b.cp[i]]; nco[i] = (co[b.cp[i]] + b.co[i]) % 3; }
  for (int i = 0; i < 12; i++) { nep[i] = ep[b.ep[i]]; neo[i] = (eo[b.ep[i]] + b.eo[i]) & 1; }
  memcpy(cp, ncp, 8); memcpy(co, nco, 8); memcpy(ep, nep, 12); memcpy(eo, neo, 12);
}

bool CubieCube::solved() const {
  for (int i = 0; i < 8; i++) if (cp[i] != i || co[i] != 0) return false;
  for (int i = 0; i < 12; i++) if (ep[i] != i || eo[i] != 0) return false;
  return true;
}

// ---------- public ----------
void Solver::init() {
  if (movesReady) return;
  for (int n = 0; n < 13; n++) {
    C[n][0] = 1;
    for (int k = 1; k <= n; k++) C[n][k] = C[n - 1][k - 1] + (k <= n - 1 ? C[n - 1][k] : 0);
  }
  for (int f = 0; f < 6; f++) {
    CubieCube q;
    memcpy(q.cp, BCP[f], 8); memcpy(q.co, BCO[f], 8); memcpy(q.ep, BEP[f], 12); memcpy(q.eo, BEO[f], 12);
    CubieCube acc;
    for (int k = 0; k < 3; k++) { acc.multiply(q); MOVES[3 * f + k] = acc; }
  }
  for (int m = 0; m < 18; m++) G1[m] = (m / 3 == 0 || m / 3 == 3 || m % 3 == 1);
  SLICE_SOLVED = slice(CubieCube());
  movesReady = true;
}

const CubieCube &Solver::moveCube(int m) { return MOVES[m]; }

bool Solver::ready() { return tablesReady; }

bool Solver::begin(bool useD, volatile int *progress) {
  init();
  progressOut = progress;
  report(0);
  n1Moves = n2Moves = 0;
  for (int m = 0; m < 18; m++) {
    if (!useD && m / 3 == 3) continue;
    p1Moves[n1Moves++] = m;
    if (G1[m]) p2Moves[n2Moves++] = m;
  }

  twistMove = psram<uint16_t>(N_TWIST * 18);
  flipMove = psram<uint16_t>(N_FLIP * 18);
  sliceMove = psram<uint16_t>(N_SLICE * 18);
  cornMove = psram<uint16_t>(N_PERM8 * n2Moves);
  ud8Move = psram<uint16_t>(N_PERM8 * n2Moves);
  pTS = psram<uint8_t>(N_TWIST * N_SLICE);
  pFS = psram<uint8_t>(N_FLIP * N_SLICE);
  pCS = psram<uint8_t>(N_PERM8 * N_SP);
  pES = psram<uint8_t>(N_PERM8 * N_SP);
  if (!twistMove || !flipMove || !sliceMove || !cornMove || !ud8Move || !pTS || !pFS || !pCS || !pES) return false;

  // phase-1 move tables (all 18 moves, small)
  for (uint32_t i = 0; i < N_TWIST; i++) for (int m = 0; m < 18; m++) {
    CubieCube x; setTwist(x, i); x.multiply(MOVES[m]); twistMove[i * 18 + m] = twist(x);
  }
  for (uint32_t i = 0; i < N_FLIP; i++) for (int m = 0; m < 18; m++) {
    CubieCube x; setFlip(x, i); x.multiply(MOVES[m]); flipMove[i * 18 + m] = flip(x);
  }
  for (uint32_t i = 0; i < N_SLICE; i++) for (int m = 0; m < 18; m++) {
    CubieCube x; setSlice(x, i); x.multiply(MOVES[m]); sliceMove[i * 18 + m] = slice(x);
  }
  report(3);

  // phase-2 move tables (phase-2 moves only)
  for (uint32_t i = 0; i < N_PERM8; i++) {
    if ((i & 0xFF) == 0) { maybeYield(); report(3 + 7 * i / N_PERM8); }
    CubieCube x, y;
    unrankPerm(i, x.cp, 8, 0);
    unrankPerm(i, y.ep, 8, 0);
    for (int k = 0; k < n2Moves; k++) {
      CubieCube a = x, b = y;
      a.multiply(MOVES[p2Moves[k]]);
      b.multiply(MOVES[p2Moves[k]]);
      cornMove[i * n2Moves + k] = rankPerm(a.cp, 8);
      ud8Move[i * n2Moves + k] = rankPerm(b.ep, 8);
    }
  }
  for (uint32_t i = 0; i < N_SP; i++) {
    CubieCube x;
    unrankPerm(i, x.ep + 8, 4, 8);
    for (int k = 0; k < n2Moves; k++) {
      CubieCube a = x;
      a.multiply(MOVES[p2Moves[k]]);
      spMove[i][k] = rankPerm(a.ep + 8, 4);
    }
  }
  report(10);

  prune(pTS, N_TWIST, N_SLICE, SLICE_SOLVED, n1Moves,
        [](uint32_t a, uint32_t b, int k) { int m = p1Moves[k]; return (uint32_t)twistMove[a * 18 + m] * N_SLICE + sliceMove[b * 18 + m]; },
        10, 35);
  prune(pFS, N_FLIP, N_SLICE, SLICE_SOLVED, n1Moves,
        [](uint32_t a, uint32_t b, int k) { int m = p1Moves[k]; return (uint32_t)flipMove[a * 18 + m] * N_SLICE + sliceMove[b * 18 + m]; },
        35, 60);
  prune(pCS, N_PERM8, N_SP, 0, n2Moves,
        [](uint32_t a, uint32_t b, int k) { return (uint32_t)cornMove[a * n2Moves + k] * N_SP + spMove[b][k]; },
        60, 80);
  prune(pES, N_PERM8, N_SP, 0, n2Moves,
        [](uint32_t a, uint32_t b, int k) { return (uint32_t)ud8Move[a * n2Moves + k] * N_SP + spMove[b][k]; },
        80, 100);

  tablesReady = true;
  return true;
}

int Solver::solve(const CubieCube &c, uint32_t timeMs, uint8_t *out, int maxLen) {
  if (!tablesReady) return -1;
  if (c.solved()) return 0;
  startCube = c;
  best = MAX_LEN;
  found = false;
  nodes = 0;
  int64_t now = esp_timer_get_time();
  deadline = now + (int64_t)timeMs * 1000;
  hardDeadline = now + 30000000LL;   // give up after 30 s if there's no solution at all (impossible state)
  int t = twist(c), f = flip(c), s = slice(c);
  for (int d1 = p1Bound(t, f, s); d1 < best; d1++)
    if (phase1(t, f, s, d1, 0, -1)) break;
  if (!found || best > maxLen) return -1;
  memcpy(out, bestSeq, best);
  return best;
}
