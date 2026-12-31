// MRCS 2.0 main controller – Freenove ESP32-S3 WROOM (N8R8).
//  - Starts up assuming the machine's cube is solved.
//  - Flash mode (flashMode = true, set by the LCD/joystick menu later): mirrors every smart-cube move on the
//    machine and updates the machine's cube state after every move.
//  - Long press on the joystick (push the stick in): ends flash mode and solves the machine's cube with the 5-face
//    two-phase solver (U R F L B servos only; D on the stepper is only used for mirroring).
// Faces: U R F L B on the A6-400RS servos (one RS485 bus, Modbus RTU, stations 1-5), D on the old NEMA17 via a TB6600.
// Arduino IDE: board "ESP32S3 Dev Module", PSRAM "OPI PSRAM", Flash Size "8MB". Library: AccelStepper.
// five_face_solver.h / .cpp must sit in this sketch folder.
//
// Before the first run, on each drive's keypad: C0A.00 = station number (F=1, R=2, B=3, L=4, U=5), leave
// C0A.01 = 7 (115200) and C0A.02 = 0 (8N1). Everything else is set by this sketch at start-up (not saved to EEPROM).

#include <Arduino.h>
#include <BLEDevice.h>
#include <AccelStepper.h>
#include <deque>
#include "five_face_solver.h"

// ---------- must match the cube firmware ----------
static BLEUUID SERVICE_UUID("6e1a0001-6d72-4373-8a5e-4d52435343ff");
static BLEUUID MOVE_UUID("6e1a0002-6d72-4373-8a5e-4d52435343ff");
static BLEUUID CMD_UUID("6e1a0003-6d72-4373-8a5e-4d52435343ff");

// ---------- pins (clean GPIOs on the Freenove ESP32-S3 WROOM N8R8; 35-37 are taken by the PSRAM) ----------
const int D_STEP_PIN = 1, D_DIR_PIN = 2, D_ENABLE_PIN = 14;   // to PUL+, DIR+, ENA+ (PUL-/DIR-/ENA- to GND)
const int RS485_TX_PIN = 41, RS485_RX_PIN = 42;               // ESP32 TX -> module RXD/DI, ESP32 RX <- module TXD/RO
const int JOY_SW_PIN = 6;                                     // joystick SW (push the stick in), other side to GND
const int JOY_X_PIN = 4, JOY_Y_PIN = 5;                       // joystick VRx / VRy for the menu; power the module from 3.3 V

// ---------- behaviour ----------
const uint32_t SOLVE_HOLD_MS = 800;    // button must be held this long to count as a real solve press
const uint32_t SOLVE_TIME_MS = 1500;   // solver search time; longer gives slightly shorter solutions
const bool SOLVER_USES_D = false;      // false = 5-face solver
const size_t HISTORY_MAX = 2000;

// Set by the LCD/joystick menu. true = mirror the smart cube's moves on the machine.
volatile bool flashMode = false;

// ---------- servo drives: start slow and safe, shorten while testing (serial: fast / slow / gap / speed / accel) ----------
const uint8_t SERVO_ADDR[6] = {5, 2, 1, 0, 4, 3};    // motor number (Modbus station) per face U R F D L B; D has no servo
// Seen from the front: 1 = front, blue (F); 2 = left, red (R); 3 = back, green (B); 4 = right, orange (L); 5 = bottom, yellow (U)
const int8_t SERVO_SIGN[6] = {1, 1, 1, 0, 1, 1};     // flip to -1 if that face turns the wrong way
const int32_t COUNTS_PER_QUARTER = 2500;              // drive default C00.02 = 10000 counts per motor turn
uint16_t servoRpm = 300;                              // C11.08 planning speed
uint16_t servoAccelMs = 100;                          // C11.0A / C11.0C: time to go 0 -> 1000 rpm
uint32_t turnGapMs = 400;                             // pause after every move before the next one starts
uint16_t servoTorque = 1000;                          // 0.1 % of rated (1.27 N·m): 1000 = 1.27 N·m, max ~1570 = 2 N·m
uint16_t servoStiffness = 12;                         // C00.05: how hard the drive holds position (drive default 12)
uint16_t servoSpeedFf = 0;                            // C01.14, 0.1 %: the drive pushes ahead of the move
const uint32_t MOVE_TIMEOUT_MS = 1500;                // on top of the expected move time
const uint8_t COIN_BIT = 1;                           // U40.05 bit of DO2 (default: position reached); reads 0 when reached
const int32_t POS_TOLERANCE = 20;                     // counts (0.7°) from the target to count a move as done

// ---------- D stepper (slow on purpose: it only mirrors scrambles) ----------
const long D_STEPS_PER_QUARTER = 400;      // 200 full steps × 8 microsteps / 4: set the TB6600 DIPs to 1/8 step
const float D_MAX_SPEED = 2000;            // steps/s = 75 rpm
const float D_ACCEL = 8000;                // steps/s²: a quarter turn takes about 0.45 s
const uint32_t D_SETTLE_MS = 150;          // extra rest after D stops, before the turn gap
const int D_CLOCKWISE_SIGN = 1;            // flip to -1 if D turns the wrong way
AccelStepper dMotor(AccelStepper::DRIVER, D_STEP_PIN, D_DIR_PIN);

// ---------- cube state ----------
const char FACES[] = "URFDLB";
struct Move { uint8_t face; uint8_t quarters; };   // quarters 1 = clockwise, 2 = half, 3 = counter-clockwise
inline int solverIndex(const Move &m) { return 3 * m.face + m.quarters - 1; }

enum class Mode { IDLE, FLASH, SOLVING };
Mode mode = Mode::IDLE;
CubieCube machineState;          // the machine's cube, updated as each move starts
std::deque<Move> pending;        // received but not started yet
std::deque<Move> history;        // moves mirrored since the last solve
bool inSync = true;              // false once a cube move was lost; machineState itself is still exact

enum class Motion { IDLE, D_TURN, SERVO_TURN, GAP };
Motion motion = Motion::IDLE;
uint32_t phaseUntil = 0, moveStartedAt = 0, moveExpectedMs = 0;
int servoFace = -1;
int32_t servoTarget = 0;
bool driveReady[6] = {false};

// ---------- solver (runs on core 0 so the motors on core 1 never stutter) ----------
struct SolveJob { CubieCube cube; uint32_t id; };
struct SolveResult { int8_t len; uint8_t moves[40]; uint32_t ms; uint32_t id; };
QueueHandle_t solveJobs, solveResults;
volatile int tableProgress = 0;
volatile bool solverFailed = false;
bool awaitingSolution = false;
uint32_t solveId = 0;
CubieCube solveTarget;

void solverTask(void *) {
  uint32_t t0 = millis();
  if (!Solver::begin(SOLVER_USES_D, &tableProgress)) {
    solverFailed = true;
    Serial.println("Solver: not enough PSRAM (set Tools > PSRAM > OPI PSRAM)");
    vTaskDelete(nullptr);
  }
  Serial.printf("Solver ready (tables built in %.1f s)\n", (millis() - t0) / 1000.0);
  SolveJob job;
  for (;;) {
    if (xQueueReceive(solveJobs, &job, portMAX_DELAY) != pdTRUE) continue;
    SolveResult r;
    uint32_t s0 = millis();
    r.len = Solver::solve(job.cube, SOLVE_TIME_MS, r.moves, sizeof(r.moves));
    r.ms = millis() - s0;
    r.id = job.id;
    xQueueSend(solveResults, &r, portMAX_DELAY);
  }
}

// ---------- BLE client ----------
BLEAdvertisedDevice *cubeDevice = nullptr;
BLEClient *client = nullptr;
BLERemoteCharacteristic *cmdChr = nullptr;
volatile bool doConnect = false, connected = false;
QueueHandle_t rxQueue;
struct Msg { char text[32]; };
int32_t lastSeq = 0;
bool seqKnown = false;

class AdvCB : public BLEAdvertisedDeviceCallbacks {
  void onResult(BLEAdvertisedDevice dev) override {
    if (!doConnect && dev.haveServiceUUID() && dev.isAdvertisingService(SERVICE_UUID)) {
      BLEDevice::getScan()->stop();
      delete cubeDevice;
      cubeDevice = new BLEAdvertisedDevice(dev);
      doConnect = true;
    }
  }
};

void scanDone(BLEScanResults) {}   // a scan with a callback runs in the background instead of blocking loop()

class ClientCB : public BLEClientCallbacks {
  void onConnect(BLEClient *) override {}
  void onDisconnect(BLEClient *) override { connected = false; }
};

void notifyCB(BLERemoteCharacteristic *, uint8_t *data, size_t len, bool) {
  Msg m;
  size_t n = min(len, sizeof(m.text) - 1);
  memcpy(m.text, data, n);
  m.text[n] = 0;
  xQueueSend(rxQueue, &m, 0);
}

bool connectToCube() {
  if (!client) {
    client = BLEDevice::createClient();
    client->setClientCallbacks(new ClientCB());
  }
  if (!client->connect(cubeDevice)) return false;
  BLERemoteService *svc = client->getService(SERVICE_UUID);
  if (!svc) { client->disconnect(); return false; }
  BLERemoteCharacteristic *moveChr = svc->getCharacteristic(MOVE_UUID);
  cmdChr = svc->getCharacteristic(CMD_UUID);
  if (!moveChr || !cmdChr || !moveChr->canNotify()) { client->disconnect(); return false; }
  moveChr->registerForNotify(notifyCB);
  seqKnown = false;              // the cube's counter carries on from before; take the next number as the start
  connected = true;
  Serial.println("Cube connected");
  return true;
}

void sendCommand(const char *cmd) {
  if (connected && cmdChr) cmdChr->writeValue((uint8_t *)cmd, strlen(cmd), true);
}

void markOutOfSync(const char *why) {
  if (!inSync) return;
  inSync = false;
  Serial.printf("WARNING: %s - the machine no longer mirrors the hand cube "
                "(its own state is still known, so solving still works)\n", why);
}

// ---------- Modbus RTU to the A6-RS drives (manual chapter 9) ----------
// Register address = (group << 8) | offset, both hex: C11.06 -> 0x1106. 32-bit values go low word first (C0A.06 = 0).
namespace Reg {
const uint16_t STORE = 0x0A05;                        // C0A.05: 0 = Modbus writes are not saved to EEPROM
const uint16_t CONTROL_MODE = 0x0000;                 // C00.00: 0 = position mode
const uint16_t POS_SOURCE = 0x0300;                   // C03.00: 1 = internal position planning
const uint16_t TORQUE_POS = 0x0343, TORQUE_NEG = 0x0344;   // C03.43 / C03.44 internal torque limits, 0.1 %
const uint16_t STIFFNESS = 0x0005;                    // C00.05
const uint16_t FF_SOURCE = 0x0113, FF_GAIN = 0x0114;  // C01.13 speed feedforward on/off, C01.14 amount (0.1 %)
const uint16_t SON_LOGIC = 0x0411;                    // C04.11: DI5 (S-ON) logic; 1 = active with nothing wired
const uint16_t DI6_FUNC = 0x0414, DI6_LOGIC = 0x0415; // C04.14 / C04.15: DI6 = 19 (position planning trigger)
const uint16_t PLAN_MODE = 0x1100, PLAN_REL = 0x1101; // C11.00 = 3 (PP mode: one move per trigger), C11.01 = 1 relative
const uint16_t DISP = 0x1106, SPEED = 0x1108, ACCEL = 0x110A, DECEL = 0x110C, WAIT_TIME = 0x110E;   // C11.06..C11.0E
const uint16_t DO_STATUS = 0x4005, BUS_V = 0x4006;    // U40.05 DO status, U40.06 bus voltage (0.1 V)
const uint16_t POSITION = 0x4016;                     // U40.16 absolute position feedback (counts, 32-bit)
const uint16_t STATUS = 0x410A;                       // U41.0A: 0 not ready, 1 ready, 2 running, 3 fault
}
const uint32_t MB_TIMEOUT_MS = 20;
const uint32_t TRIGGER_HOLD_MS = 5;   // how long the trigger input is held active

uint16_t crc16(const uint8_t *d, size_t n) {
  uint16_t crc = 0xFFFF;
  while (n--) {
    crc ^= *d++;
    for (int i = 0; i < 8; i++) crc = (crc & 1) ? (crc >> 1) ^ 0xA001 : crc >> 1;
  }
  return crc;
}

bool mbTransact(uint8_t *req, size_t reqLen, uint8_t *resp, size_t respLen) {
  uint16_t c = crc16(req, reqLen - 2);
  req[reqLen - 2] = c & 0xFF;
  req[reqLen - 1] = c >> 8;
  while (Serial1.available()) Serial1.read();
  Serial1.write(req, reqLen);
  Serial1.flush();
  size_t got = 0;
  uint32_t t0 = millis();
  while (got < respLen && millis() - t0 < MB_TIMEOUT_MS) {
    if (!Serial1.available()) continue;
    resp[got++] = Serial1.read();
    if (got == 2 && (resp[1] & 0x80)) respLen = 8;   // error frame: cmd | 0x80 + 4-byte error code
  }
  if (got < respLen || resp[0] != req[0] || resp[1] != req[1]) return false;
  c = crc16(resp, got - 2);
  return resp[got - 2] == (c & 0xFF) && resp[got - 1] == (c >> 8);
}

bool mbWrite16(uint8_t addr, uint16_t reg, uint16_t val) {
  uint8_t q[8] = {addr, 0x06, uint8_t(reg >> 8), uint8_t(reg), uint8_t(val >> 8), uint8_t(val)}, r[8];
  for (int i = 0; i < 3; i++) if (mbTransact(q, 8, r, 8)) return true;
  return false;
}

bool mbWrite32(uint8_t addr, uint16_t reg, int32_t val) {
  uint16_t lo = uint32_t(val) & 0xFFFF, hi = uint32_t(val) >> 16;
  uint8_t q[13] = {addr, 0x10, uint8_t(reg >> 8), uint8_t(reg), 0, 2, 4,
                   uint8_t(lo >> 8), uint8_t(lo), uint8_t(hi >> 8), uint8_t(hi)}, r[8];
  for (int i = 0; i < 3; i++) if (mbTransact(q, 13, r, 8)) return true;
  return false;
}

bool mbRead16(uint8_t addr, uint16_t reg, uint16_t &val, int tries = 3) {
  uint8_t q[8] = {addr, 0x03, uint8_t(reg >> 8), uint8_t(reg), 0, 1}, r[7];
  for (int i = 0; i < tries; i++) {
    if (mbTransact(q, 8, r, 7) && r[2] == 2) { val = (r[3] << 8) | r[4]; return true; }
  }
  return false;
}

bool mbRead32(uint8_t addr, uint16_t reg, int32_t &val, int tries = 3) {
  uint8_t q[8] = {addr, 0x03, uint8_t(reg >> 8), uint8_t(reg), 0, 2}, r[9];
  for (int i = 0; i < tries; i++) {
    if (mbTransact(q, 8, r, 9) && r[2] == 4) {
      val = int32_t(uint32_t((r[5] << 8) | r[6]) << 16 | ((r[3] << 8) | r[4]));   // low word first
      return true;
    }
  }
  return false;
}

bool setProfile(uint8_t a) {
  return mbWrite16(a, Reg::SPEED, servoRpm) && mbWrite32(a, Reg::ACCEL, servoAccelMs)
      && mbWrite32(a, Reg::DECEL, servoAccelMs) && mbWrite32(a, Reg::WAIT_TIME, 0)
      && mbWrite16(a, Reg::TORQUE_POS, servoTorque) && mbWrite16(a, Reg::TORQUE_NEG, servoTorque)
      && mbWrite16(a, Reg::STIFFNESS, servoStiffness)
      && mbWrite16(a, Reg::FF_GAIN, servoSpeedFf) && mbWrite16(a, Reg::FF_SOURCE, servoSpeedFf ? 1 : 0);
}

// Puts one drive into "PP mode": every rising edge on DI6 runs one relative move of C11.06 counts.
// DI6/DI5 are never wired; flipping their logic setting over Modbus makes them active or inactive.
bool configureDrive(int face) {
  uint8_t a = SERVO_ADDR[face];
  uint16_t st;
  if (!mbRead16(a, Reg::STATUS, st, 1)) return false;
  bool ok = mbWrite16(a, Reg::STORE, 0)
         && mbWrite16(a, Reg::SON_LOGIC, 0)              // servo off while the "at stop" parameters change
         && mbWrite16(a, Reg::CONTROL_MODE, 0)
         && mbWrite16(a, Reg::POS_SOURCE, 1)
         && mbWrite16(a, Reg::PLAN_MODE, 3)
         && mbWrite16(a, Reg::PLAN_REL, 1)
         && mbWrite16(a, Reg::DI6_LOGIC, 0)
         && mbWrite16(a, Reg::DI6_FUNC, 19)
         && setProfile(a)
         && mbWrite16(a, Reg::SON_LOGIC, 1);              // servo on: holds its position from now on
  Serial.printf("Drive %c (station %u): %s\n", FACES[face], a, ok ? "ready" : "CONFIG FAILED");
  return ok;
}

void configureMissingDrives() {
  for (int f = 0; f < 6; f++) if (SERVO_ADDR[f] && !driveReady[f]) driveReady[f] = configureDrive(f);
}

void setServos(bool on) {
  for (int f = 0; f < 6; f++) if (driveReady[f]) mbWrite16(SERVO_ADDR[f], Reg::SON_LOGIC, on ? 1 : 0);
  Serial.println(on ? "Servos on (holding)" : "Servos off: faces can be turned by hand");
}

uint32_t expectedMoveMs(int quarters) {
  float rev = (quarters == 2 ? 0.5f : 0.25f);
  float v = servoRpm / 60.0f;                                  // rev/s
  float a = (1000.0f / 60.0f) / (servoAccelMs / 1000.0f);      // rev/s²: accel time is quoted for 0 -> 1000 rpm
  float t = (rev >= v * v / a) ? rev / v + v / a : 2 * sqrtf(rev / a);
  return uint32_t(t * 1000) + 10;
}

void printDrives() {
  for (int f = 0; f < 6; f++) {
    if (!SERVO_ADDR[f]) continue;
    uint16_t st = 0, bus = 0, dout = 0;
    int32_t pos = 0;
    bool ok = mbRead16(SERVO_ADDR[f], Reg::STATUS, st) && mbRead16(SERVO_ADDR[f], Reg::BUS_V, bus)
           && mbRead16(SERVO_ADDR[f], Reg::DO_STATUS, dout) && mbRead32(SERVO_ADDR[f], Reg::POSITION, pos);
    if (ok) Serial.printf("%c station %u: %s, status %u (2 = running), bus %.1f V, DO 0x%02X, position %ld\n", FACES[f],
                          SERVO_ADDR[f], driveReady[f] ? "configured" : "NOT configured", st, bus / 10.0, dout, (long)pos);
    else Serial.printf("%c station %u: no answer\n", FACES[f], SERVO_ADDR[f]);
  }
}

// ---------- motion ----------
void motionFault(const char *why) {
  Serial.printf("ERROR: %s - motion stopped, the machine's cube state may be off. Fix it, line the cube up, "
                "then type 'solved'.\n", why);
  pending.clear();
  motion = Motion::IDLE;
  flashMode = false;
  if (mode != Mode::IDLE) mode = Mode::IDLE;
}

bool servoStart(int face, int quarters) {
  int q = quarters == 3 ? -1 : quarters;
  int32_t counts = int32_t(q) * COUNTS_PER_QUARTER * SERVO_SIGN[face];
  if (!driveReady[face]) {
    Serial.printf("servo %c %d (no drive: simulated)\n", FACES[face], quarters);
    return true;
  }
  uint8_t a = SERVO_ADDR[face];
  int32_t pos;
  if (!mbRead32(a, Reg::POSITION, pos)) return false;
  servoTarget = pos + counts;
  if (!mbWrite32(a, Reg::DISP, counts) || !mbWrite16(a, Reg::DI6_LOGIC, 1)) return false;
  delay(TRIGGER_HOLD_MS);
  return mbWrite16(a, Reg::DI6_LOGIC, 0);
}

bool servoReached(int face) {
  uint16_t dout;
  int32_t pos;
  return mbRead32(SERVO_ADDR[face], Reg::POSITION, pos, 1) && abs(pos - servoTarget) <= POS_TOLERANCE
      && mbRead16(SERVO_ADDR[face], Reg::DO_STATUS, dout, 1) && !(dout >> COIN_BIT & 1);
}

void startMove(const Move &m) {
  machineState.multiply(Solver::moveCube(solverIndex(m)));
  if (mode != Mode::SOLVING) {
    history.push_back(m);
    if (history.size() > HISTORY_MAX) history.pop_front();
  }
  moveStartedAt = millis();
  if (m.face == 3) {
    int q = m.quarters == 3 ? -1 : m.quarters;
    dMotor.move((long)q * D_STEPS_PER_QUARTER * D_CLOCKWISE_SIGN);
    motion = Motion::D_TURN;
    Serial.printf("stepper D %d\n", m.quarters);
  } else if (servoStart(m.face, m.quarters)) {
    servoFace = m.face;
    moveExpectedMs = expectedMoveMs(m.quarters);
    phaseUntil = moveStartedAt + moveExpectedMs;
    motion = Motion::SERVO_TURN;
  } else {
    static char why[48];
    snprintf(why, sizeof(why), "drive %c did not answer", FACES[m.face]);
    motionFault(why);
  }
}

void updateMotion() {
  dMotor.run();
  uint32_t now = millis();
  switch (motion) {
    case Motion::D_TURN:
      if (dMotor.distanceToGo() == 0) { motion = Motion::GAP; phaseUntil = now + D_SETTLE_MS + turnGapMs; }
      break;
    case Motion::SERVO_TURN: {
      static uint32_t lastPoll = 0;
      if ((int32_t)(now - phaseUntil) < 0 || now - lastPoll < 5) break;
      lastPoll = now;
      if (!driveReady[servoFace] || servoReached(servoFace)) { motion = Motion::GAP; phaseUntil = now + turnGapMs; }
      else if (now - moveStartedAt > moveExpectedMs + MOVE_TIMEOUT_MS) {
        static char why[48];
        snprintf(why, sizeof(why), "servo %c never reported 'position reached'", FACES[servoFace]);
        motionFault(why);
      }
      break;
    }
    case Motion::GAP:
      if ((int32_t)(now - phaseUntil) >= 0) motion = Motion::IDLE;
      break;
    case Motion::IDLE:
      if (!pending.empty()) {
        Move m = pending.front();
        pending.pop_front();
        startMove(m);
      }
      break;
  }
}

void enqueueMove(int face, int quarters) {
  // merge with a not-yet-started move on the same face, so a quick R then R' costs nothing
  if (!pending.empty() && pending.back().face == face) {
    int q = (pending.back().quarters + quarters) % 4;
    if (q == 0) pending.pop_back();
    else pending.back().quarters = q;
  } else {
    pending.push_back({(uint8_t)face, (uint8_t)quarters});
  }
}

const char *moveText(int face, int quarters) {
  static char buf[4];
  snprintf(buf, sizeof(buf), "%c%s", FACES[face], quarters == 2 ? "2" : quarters == 3 ? "'" : "");
  return buf;
}

// ---------- modes ----------
void requestSolve() {
  if (mode == Mode::SOLVING) return;
  flashMode = false;             // stop mirroring: moves made on the hand cube from now on are ignored
  mode = Mode::SOLVING;
  if (solverFailed) {
    Serial.println("Solver unavailable (no PSRAM)");
    mode = Mode::IDLE;
    return;
  }
  // solve the state the machine will be in once the queued moves are done, so solving overlaps them
  solveTarget = machineState;
  for (const Move &m : pending) solveTarget.multiply(Solver::moveCube(solverIndex(m)));
  if (solveTarget.solved()) {
    Serial.println("Already solved");
    awaitingSolution = false;
    return;
  }
  if (!Solver::ready()) Serial.printf("Solver tables loading (%d%%), will solve as soon as they're ready\n", tableProgress);
  SolveJob job{solveTarget, ++solveId};
  if (xQueueSend(solveJobs, &job, 0) != pdTRUE) {
    Serial.println("Solver still busy with the last request - try again in a moment");
    mode = Mode::IDLE;
    return;
  }
  awaitingSolution = true;
}

void handleSolveResult() {
  SolveResult r;
  if (xQueueReceive(solveResults, &r, 0) != pdTRUE) return;
  if (r.id != solveId || mode != Mode::SOLVING) return;   // result of a solve that was cancelled
  awaitingSolution = false;
  CubieCube check = solveTarget;
  for (int i = 0; i < r.len; i++) check.multiply(Solver::moveCube(r.moves[i]));
  if (r.len < 0 || !check.solved()) {
    Serial.println("ERROR: solver found no valid solution - nothing executed");
    mode = Mode::IDLE;
    return;
  }
  Serial.printf("Solution (%d moves, %u ms):", r.len, (unsigned)r.ms);
  for (int i = 0; i < r.len; i++) {
    int face = r.moves[i] / 3, quarters = r.moves[i] % 3 + 1;
    Serial.printf(" %s", moveText(face, quarters));
    enqueueMove(face, quarters);
  }
  Serial.println();
}

void finishSolveIfDone() {
  if (mode != Mode::SOLVING || awaitingSolution || motion != Motion::IDLE || !pending.empty()) return;
  if (machineState.solved()) Serial.println("Solved");
  else Serial.println("ERROR: machine state is not solved after the solve");
  history.clear();
  mode = Mode::IDLE;
}

void updateMode() {
  if (mode == Mode::SOLVING) {
    if (flashMode) { flashMode = false; Serial.println("Busy solving - flash mode stays off"); }
  } else if (flashMode && mode == Mode::IDLE) {
    mode = Mode::FLASH;
    inSync = true;
    Serial.println(connected ? "Flash mode ON - mirroring the cube" : "Flash mode ON - waiting for the cube to connect");
  } else if (!flashMode && mode == Mode::FLASH) {
    mode = Mode::IDLE;           // moves already queued still finish
    Serial.println("Flash mode OFF");
  }
}

void updateButton() {
  static bool wasDown = false, fired = false;
  static uint32_t downSince = 0;
  bool down = digitalRead(JOY_SW_PIN) == LOW;
  if (down && !wasDown) { downSince = millis(); fired = false; }
  if (down && !fired && millis() - downSince >= SOLVE_HOLD_MS) {
    fired = true;
    requestSolve();
  }
  wasDown = down;
}

// ---------- messages from the cube ----------
// "M <seq> <move>"  move   |  "? <seq> <face>"  face misread
// "S <mV> [LOW]"    status |  "R" reset done   |  "C <face>" calibrated   |  "P" pong
void handleMessage(const char *text) {
  char type = text[0];
  if (type == 'M' || type == '?') {
    long seq = 0;
    char arg[8] = {0};
    if (sscanf(text + 2, "%ld %7s", &seq, arg) != 2) return;
    bool gap = seqKnown && seq != lastSeq + 1;
    lastSeq = seq;
    seqKnown = true;
    if (mode != Mode::FLASH) return;   // only mirror while flash mode is on
    if (gap) markOutOfSync("missed cube message(s)");
    if (type == '?') { markOutOfSync("the cube misread a face"); return; }
    const char *p = strchr(FACES, arg[0]);
    if (!p) return;
    int quarters = arg[1] == '2' ? 2 : (arg[1] == '\'' ? 3 : 1);
    enqueueMove(p - FACES, quarters);
  } else if (type == 'R') {
    lastSeq = 0;
    seqKnown = true;
    Serial.println("Cube counters reset");
  } else if (type == 'S') {
    Serial.printf("cube battery: %s\n", text + 2);
  } else {
    Serial.println(text);
  }
}

// ---------- serial commands (for testing until the menu exists) ----------
void printState() {
  const char *names[] = {"IDLE", "FLASH", "SOLVING"};
  Serial.printf("mode %s, machine cube %s, %u queued, %s, cube %s, solver %s",
                names[(int)mode], machineState.solved() ? "solved" : "scrambled", (unsigned)pending.size(),
                inSync ? "in sync" : "OUT OF SYNC", connected ? "connected" : "not connected",
                solverFailed ? "FAILED" : Solver::ready() ? "ready" : "loading");
  if (!Solver::ready() && !solverFailed) Serial.printf(" %d%%", tableProgress);
  Serial.println();
}

void handleSerial() {
  if (!Serial.available()) return;
  String s = Serial.readStringUntil('\n');
  s.trim();
  if (s == "flash on") flashMode = true;
  else if (s == "flash off") flashMode = false;
  else if (s == "solve") requestSolve();
  else if (s == "state") printState();
  else if (s == "history") {
    for (const Move &mv : history) Serial.printf("%s ", moveText(mv.face, mv.quarters));
    Serial.printf("\n%u moves\n", (unsigned)history.size());
  } else if (s == "solved") {
    if (mode == Mode::SOLVING) { Serial.println("Busy solving"); return; }
    machineState.reset();
    pending.clear();
    history.clear();
    Serial.println("Machine cube marked as solved");
  }
  else if (s == "reset") sendCommand("RESET");
  else if (s == "cal") sendCommand("CAL");
  else if (s == "ping") sendCommand("PING");
  else if (s == "drives") printDrives();
  else if (s == "servos off") setServos(false);
  else if (s == "servos on") setServos(true);
  else if (s.startsWith("gap ")) { turnGapMs = s.substring(4).toInt(); Serial.printf("gap %lu ms\n", (unsigned long)turnGapMs); }
  else if (s == "fast" || s == "slow") {      // fast = the settings that gave 21 ms quarter turns in servo_90_test
    if (motion != Motion::IDLE || !pending.empty()) { Serial.println("Wait until the machine stops"); return; }
    bool fast = s == "fast", ok = true;
    servoRpm = fast ? 3000 : 300;
    servoAccelMs = fast ? 5 : 100;
    servoTorque = fast ? 1200 : 1000;
    servoStiffness = fast ? 22 : 12;
    servoSpeedFf = fast ? 700 : 0;
    for (int f = 0; f < 6; f++) if (driveReady[f] && !setProfile(SERVO_ADDR[f])) {
      ok = false;
      Serial.printf("Drive %c did not take the new settings\n", FACES[f]);
    }
    Serial.printf("%s settings%s, quarter turn about %lu ms, gap %lu ms\n", fast ? "FAST" : "gentle", ok ? "" : " NOT set everywhere: try again",
                  (unsigned long)expectedMoveMs(1), (unsigned long)turnGapMs);
  }
  else if (s.startsWith("speed ") || s.startsWith("accel ")) {
    if (motion != Motion::IDLE) { Serial.println("Wait until the machine stops"); return; }
    if (s[0] == 's') servoRpm = constrain(s.substring(6).toInt(), 10, 3000);
    else servoAccelMs = constrain(s.substring(6).toInt(), 5, 1000);
    for (int f = 0; f < 6; f++) if (driveReady[f]) setProfile(SERVO_ADDR[f]);
    Serial.printf("speed %u rpm, accel %u ms per 1000 rpm, quarter turn about %lu ms\n", servoRpm, servoAccelMs,
                  (unsigned long)expectedMoveMs(1));
  } else if (s.length() >= 1 && strchr(FACES, s[0]) && s.length() <= 2) {   // e.g. "R", "U'", "F2": one test move
    int q = s.length() == 1 ? 1 : s[1] == '2' ? 2 : s[1] == '\'' ? 3 : 0;
    if (q && mode != Mode::SOLVING) { enqueueMove(strchr(FACES, s[0]) - FACES, q); return; }
    Serial.println("Usage: R  R'  R2 (not while solving)");
  }
  else Serial.println("Commands: flash on, flash off, solve, state, history, solved, reset, cal, ping, drives, "
                      "servos on/off, fast, slow, gap <ms>, speed <rpm>, accel <ms>, or a move like R U' F2");
}

void setup() {
  Serial.begin(115200);
  Serial1.begin(115200, SERIAL_8N1, RS485_RX_PIN, RS485_TX_PIN);

  pinMode(D_ENABLE_PIN, OUTPUT);
  digitalWrite(D_ENABLE_PIN, LOW);
  dMotor.setMaxSpeed(D_MAX_SPEED);
  dMotor.setAcceleration(D_ACCEL);
  dMotor.setMinPulseWidth(5);
  pinMode(JOY_SW_PIN, INPUT_PULLUP);

  Solver::init();
  machineState.reset();          // power-up: the machine's cube is assumed solved
  solveJobs = xQueueCreate(1, sizeof(SolveJob));
  solveResults = xQueueCreate(1, sizeof(SolveResult));
  xTaskCreatePinnedToCore(solverTask, "solver", 16384, nullptr, 1, nullptr, 0);

  rxQueue = xQueueCreate(64, sizeof(Msg));
  BLEDevice::init("MRCS-Main");
  BLEScan *scan = BLEDevice::getScan();
  scan->setAdvertisedDeviceCallbacks(new AdvCB());
  scan->setActiveScan(true);
  configureMissingDrives();
  Serial.println("Type 'help' for the serial commands");
}

void loop() {
  static bool wasConnected = false;
  if (wasConnected && !connected) {
    Serial.println("Cube disconnected");
    if (mode == Mode::FLASH) markOutOfSync("the cube disconnected");
  }
  wasConnected = connected;

  if (!connected) {
    if (doConnect) {
      doConnect = false;
      if (!connectToCube()) Serial.println("Connect failed, retrying");
    } else {
      static uint32_t lastScan = 0;
      if (millis() - lastScan > 6000) {
        lastScan = millis();
        BLEDevice::getScan()->start(5, scanDone, false);
      }
    }
  }

  static uint32_t lastDriveTry = 0;
  if (motion == Motion::IDLE && pending.empty() && millis() - lastDriveTry > 3000) {
    lastDriveTry = millis();
    configureMissingDrives();   // drives that were off or still booting get set up as soon as they answer
  }

  static int lastShown = -1;
  if (!Solver::ready() && !solverFailed && tableProgress / 10 != lastShown) {
    lastShown = tableProgress / 10;
    Serial.printf("Solver tables %d%%\n", tableProgress);
  }

  Msg m;
  while (xQueueReceive(rxQueue, &m, 0) == pdTRUE) handleMessage(m.text);

  updateMode();
  updateButton();
  handleSolveResult();
  handleSerial();
  updateMotion();
  finishSolveIfDone();
}
