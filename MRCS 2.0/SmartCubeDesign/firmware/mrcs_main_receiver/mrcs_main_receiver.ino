// MRCS 2.0 main controller – Freenove ESP32-S3 WROOM (N8R8).
//  - Starts up assuming the machine's cube is solved.
//  - Flash mode (flashMode = true, set by the LCD/joystick menu later): mirrors every smart-cube move on the
//    machine and updates the machine's cube state after every move.
//  - Long press on the joystick (push the stick in): ends flash mode and solves the machine's cube with the 5-face
//    two-phase solver (U R F L B servos only; D on the stepper is only used for mirroring).
// Faces: U R F L B on the A6 servos (RS485/Modbus), D on the old NEMA17 through a step/dir driver.
// Arduino IDE: board "ESP32S3 Dev Module", PSRAM "OPI PSRAM", Flash Size "8MB". Library: AccelStepper.
// five_face_solver.h / .cpp must sit in this sketch folder.

#include <Arduino.h>
#include <BLEDevice.h>
#include <AccelStepper.h>
#include <deque>
#include "five_face_solver.h"

// ---------- must match the cube firmware ----------
static BLEUUID SERVICE_UUID("6e1a0001-6d72-4373-8a5e-4d52435343ff");
static BLEUUID MOVE_UUID("6e1a0002-6d72-4373-8a5e-4d52435343ff");
static BLEUUID CMD_UUID("6e1a0003-6d72-4373-8a5e-4d52435343ff");

// ---------- pins (clean GPIOs on the Freenove ESP32-S3 WROOM board) ----------
const int D_STEP_PIN = 1, D_DIR_PIN = 2, D_ENABLE_PIN = 14;   // to PUL+, DIR+, ENA+ (PUL-/DIR-/ENA- to GND)
const int RS485_TX_PIN = 41, RS485_RX_PIN = 42;               // auto-direction TTL↔RS485 module
const int JOY_SW_PIN = 6;                                     // joystick SW (push the stick in), other side to GND
const int JOY_X_PIN = 4, JOY_Y_PIN = 5;                       // joystick VRx / VRy for the menu; power the module from 3.3 V

// ---------- behaviour ----------
const uint32_t SOLVE_HOLD_MS = 800;    // button must be held this long to count as a real solve press
const uint32_t SOLVE_TIME_MS = 1500;   // solver search time; longer gives slightly shorter solutions
const bool SOLVER_USES_D = false;      // false = 5-face solver
const size_t HISTORY_MAX = 2000;

// Set by the LCD/joystick menu. true = mirror the smart cube's moves on the machine.
volatile bool flashMode = false;

// ---------- D stepper ----------
const long D_STEPS_PER_QUARTER = 400;      // 200 full steps × 8 microsteps / 4; match the driver's DIP switches
const float D_MAX_SPEED = 8000;            // steps/s
const float D_ACCEL = 60000;               // steps/s²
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
bool busy = false;
uint32_t servoDoneAt = 0;

// ---------- solver (runs on core 0 so the motors on core 1 never stutter) ----------
struct SolveJob { CubieCube cube; };
struct SolveResult { int8_t len; uint8_t moves[40]; uint32_t ms; };
QueueHandle_t solveJobs, solveResults;
volatile int tableProgress = 0;
volatile bool solverFailed = false;
bool awaitingSolution = false;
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
    if (dev.haveServiceUUID() && dev.isAdvertisingService(SERVICE_UUID)) {
      BLEDevice::getScan()->stop();
      cubeDevice = new BLEAdvertisedDevice(dev);
      doConnect = true;
    }
  }
};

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
  client = BLEDevice::createClient();
  client->setClientCallbacks(new ClientCB());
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

// ---------- motion ----------
void servoTurn(int face, int quarters) {
  // Modbus write to the A6 drive for this face goes here (register map from the A6 manual).
  Serial.printf("servo %c %d\n", FACES[face], quarters);
  servoDoneAt = millis() + (quarters == 2 ? 20 : 15);
}

void startMove(const Move &m) {
  busy = true;
  machineState.multiply(Solver::moveCube(solverIndex(m)));
  if (mode != Mode::SOLVING) {
    history.push_back(m);
    if (history.size() > HISTORY_MAX) history.pop_front();
  }
  if (m.face == 3) {
    int q = m.quarters == 3 ? -1 : m.quarters;
    dMotor.move((long)q * D_STEPS_PER_QUARTER * D_CLOCKWISE_SIGN);
    Serial.printf("stepper D %d\n", m.quarters);
  } else {
    servoTurn(m.face, m.quarters);
  }
}

void updateMotion() {
  dMotor.run();
  if (busy) {
    bool dDone = dMotor.distanceToGo() == 0;
    bool servoDone = (int32_t)(millis() - servoDoneAt) >= 0;
    if (dDone && servoDone) busy = false;
  }
  if (!busy && !pending.empty()) {
    Move m = pending.front();
    pending.pop_front();
    startMove(m);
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
  SolveJob job{solveTarget};
  xQueueSend(solveJobs, &job, portMAX_DELAY);
  awaitingSolution = true;
}

void handleSolveResult() {
  SolveResult r;
  if (xQueueReceive(solveResults, &r, 0) != pdTRUE) return;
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
  if (mode != Mode::SOLVING || awaitingSolution || busy || !pending.empty()) return;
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
  else Serial.println("Commands: flash on, flash off, solve, state, history, solved, reset, cal, ping");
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
  Serial.println("Commands: flash on, flash off, solve, state, history, solved, reset, cal, ping");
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
        BLEDevice::getScan()->start(5, false);
      }
    }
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
