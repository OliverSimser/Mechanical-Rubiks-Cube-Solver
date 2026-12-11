// MRCS mimic machine – BLE receiver on the main Freenove ESP32-S3.
// Connects to the smart cube, receives its moves, merges quick undos, and drives the faces:
// U R F L B on the A6 servos (RS485/Modbus), D on the old NEMA17 through a step/dir driver.
// Libraries: AccelStepper (Mike McCauley). Board: "ESP32S3 Dev Module", esp32 core 2.x or 3.x.

#include <Arduino.h>
#include <BLEDevice.h>
#include <AccelStepper.h>
#include <deque>
#include <vector>

// ---------- must match the cube firmware ----------
static BLEUUID SERVICE_UUID("6e1a0001-6d72-4373-8a5e-4d52435343ff");
static BLEUUID MOVE_UUID("6e1a0002-6d72-4373-8a5e-4d52435343ff");
static BLEUUID CMD_UUID("6e1a0003-6d72-4373-8a5e-4d52435343ff");

// ---------- pins (clean GPIOs on the Freenove ESP32-S3 WROOM board) ----------
const int D_STEP_PIN = 1, D_DIR_PIN = 2, D_ENABLE_PIN = 14;   // to PUL+, DIR+, ENA+ (PUL-/DIR-/ENA- to GND)
const int RS485_TX_PIN = 41, RS485_RX_PIN = 42;               // auto-direction TTL↔RS485 module

// ---------- D stepper ----------
const long D_STEPS_PER_QUARTER = 400;      // 200 full steps × 8 microsteps / 4; match the driver's DIP switches
const float D_MAX_SPEED = 8000;            // steps/s
const float D_ACCEL = 60000;               // steps/s²
const int D_CLOCKWISE_SIGN = 1;            // flip to -1 if D turns the wrong way
AccelStepper dMotor(AccelStepper::DRIVER, D_STEP_PIN, D_DIR_PIN);

const char FACES[] = "URFDLB";
struct Move { int face; int quarters; };   // quarters 1 = clockwise, 2 = half, 3 = counter-clockwise

std::deque<Move> pending;                  // received but not started yet
std::vector<Move> history;                 // every move applied, for the solver later
bool busy = false;
uint32_t servoDoneAt = 0;

// ---------- BLE client ----------
BLEAdvertisedDevice *cubeDevice = nullptr;
BLEClient *client = nullptr;
BLERemoteCharacteristic *cmdChr = nullptr;
volatile bool doConnect = false, connected = false;
QueueHandle_t rxQueue;
struct Msg { char text[32]; };
int32_t lastSeq = 0;
bool stateValid = false;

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
  void onDisconnect(BLEClient *) override { connected = false; Serial.println("Cube disconnected"); }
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
  connected = true;
  Serial.println("Cube connected. Solve and line up the cube, then type 'reset'.");
  return true;
}

void sendCommand(const char *cmd) {
  if (connected && cmdChr) cmdChr->writeValue((uint8_t *)cmd, strlen(cmd), true);
}

// ---------- motion ----------
void servoTurn(int face, int quarters) {
  // Modbus write to the A6 drive for this face goes here (register map from the A6 manual).
  Serial.printf("servo %c %d\n", FACES[face], quarters);
  servoDoneAt = millis() + (quarters == 2 ? 20 : 15);
}

void startMove(const Move &m) {
  busy = true;
  history.push_back(m);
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
    pending.push_back({face, quarters});
  }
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
    if (seq != lastSeq + 1) {
      stateValid = false;
      Serial.printf("WARNING: missed %ld message(s); cube state unknown until next reset\n", seq - lastSeq - 1);
    }
    lastSeq = seq;
    if (type == '?') {
      stateValid = false;
      Serial.printf("WARNING: face %s misread; cube state unknown until next reset\n", arg);
      return;
    }
    const char *p = strchr(FACES, arg[0]);
    if (!p) return;
    int quarters = arg[1] == '2' ? 2 : (arg[1] == '\'' ? 3 : 1);
    enqueueMove(p - FACES, quarters);
  } else if (type == 'R') {
    lastSeq = 0;
    pending.clear();
    history.clear();
    stateValid = true;
    Serial.println("Reset: cube and machine both solved");
  } else if (type == 'S') {
    Serial.printf("cube battery: %s\n", text + 2);
  } else {
    Serial.println(text);
  }
}

void setup() {
  Serial.begin(115200);
  Serial1.begin(115200, SERIAL_8N1, RS485_RX_PIN, RS485_TX_PIN);

  pinMode(D_ENABLE_PIN, OUTPUT);
  digitalWrite(D_ENABLE_PIN, LOW);
  dMotor.setMaxSpeed(D_MAX_SPEED);
  dMotor.setAcceleration(D_ACCEL);
  dMotor.setMinPulseWidth(5);

  rxQueue = xQueueCreate(64, sizeof(Msg));
  BLEDevice::init("MRCS-Main");
  BLEScan *scan = BLEDevice::getScan();
  scan->setAdvertisedDeviceCallbacks(new AdvCB());
  scan->setActiveScan(true);
  Serial.println("Commands: reset, cal, ping, history");
}

void loop() {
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

  Msg m;
  while (xQueueReceive(rxQueue, &m, 0) == pdTRUE) handleMessage(m.text);

  if (Serial.available()) {
    String s = Serial.readStringUntil('\n');
    s.trim();
    if (s == "reset") sendCommand("RESET");
    else if (s == "cal") sendCommand("CAL");
    else if (s == "ping") sendCommand("PING");
    else if (s == "history") {
      for (auto &mv : history) Serial.printf("%c%s ", FACES[mv.face], mv.quarters == 2 ? "2" : mv.quarters == 3 ? "'" : "");
      Serial.printf("\n%u moves, state %s\n", (unsigned)history.size(), stateValid ? "valid" : "UNKNOWN");
    }
  }

  updateMotion();
}
