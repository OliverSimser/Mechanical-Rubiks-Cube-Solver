// MRCS smart cube – firmware for the ESP32-S3 Super Mini inside the core.
// Reads 12 US1881 Hall latches (2 per face), turns them into face moves, sends moves over BLE.
// Board: "ESP32S3 Dev Module" in Arduino IDE (esp32 core 2.x or 3.x). USB CDC On Boot: Enabled.

#include <Arduino.h>
#include <BLEDevice.h>
#include <BLEServer.h>
#include <BLE2902.h>
#include <Preferences.h>
#include <deque>
#include "soc/gpio_reg.h"
#include "soc/soc.h"

// ---------- wiring ----------
// GPIO1-13 are the free pins on the Super Mini. GPIO3 is a strapping pin, so it is left for battery sensing.
// Each pair is {A, B} as in diagram 2: A at 112.5°, B at -22.5° under that face's centre.
static const uint8_t FACE_PINS[6][2] = {
  {1, 2},    // U
  {4, 5},    // R
  {6, 7},    // F
  {8, 9},    // D
  {10, 11},  // L
  {12, 13},  // B
};
static const char FACE_NAME[6] = {'U', 'R', 'F', 'D', 'L', 'B'};
static const int BATTERY_PIN = 3;              // VBAT through a 100k/100k divider; -1 if not fitted
static const uint32_t REST_MS = 150;           // face must be still this long before a move counts
static const uint32_t STATUS_PERIOD_MS = 5000;
static const uint16_t LOW_BATTERY_MV = 3600;   // US1881 is only rated down to 3.5 V

// ---------- BLE ----------
#define SERVICE_UUID "6e1a0001-6d72-4373-8a5e-4d52435343ff"
#define MOVE_UUID    "6e1a0002-6d72-4373-8a5e-4d52435343ff"
#define CMD_UUID     "6e1a0003-6d72-4373-8a5e-4d52435343ff"

BLECharacteristic *moveChar = nullptr;
volatile bool bleConnected = false;
char pendingCommand[16] = "";                 // written by the BLE task, read by loop(); no heap use inside the lock
portMUX_TYPE cmdMux = portMUX_INITIALIZER_UNLOCKED;
std::deque<String> outbox;
uint32_t seqNo = 0;

class ServerCB : public BLEServerCallbacks {
  void onConnect(BLEServer *) override { bleConnected = true; }
  void onDisconnect(BLEServer *) override {
    bleConnected = false;
    BLEDevice::startAdvertising();
  }
};

class CmdCB : public BLECharacteristicCallbacks {
  void onWrite(BLECharacteristic *c) override {
    String s = String(c->getValue().c_str());
    s.trim();
    portENTER_CRITICAL(&cmdMux);
    strncpy(pendingCommand, s.c_str(), sizeof(pendingCommand) - 1);
    pendingCommand[sizeof(pendingCommand) - 1] = 0;
    portEXIT_CRITICAL(&cmdMux);
  }
};

void queueMessage(const String &msg) {
  if (outbox.size() >= 256) outbox.pop_front();
  outbox.push_back(msg);
  Serial.println(msg);
}

// ---------- edge capture ----------
struct Edge { uint32_t pins; uint32_t ms; };
static const uint16_t RING = 256;
volatile Edge ring[RING];
volatile uint16_t ringHead = 0;
volatile bool ringOverflow = false;
volatile uint16_t ringTail = 0;

void IRAM_ATTR onEdge() {
  uint16_t next = (ringHead + 1) % RING;
  if (next == ringTail) { ringOverflow = true; return; }
  ring[ringHead].pins = REG_READ(GPIO_IN_REG);   // all of GPIO0-31 at the same instant
  ring[ringHead].ms = millis();
  ringHead = next;
}

// ---------- per-face turn logic (section 4 of the design) ----------
// A,B states in the order one turning direction passes through: (0,1) (0,0) (1,0) (1,1)
static const uint8_t ORDER_INDEX[4] = {1, 0, 2, 3};   // indexed by A*2+B

struct Face {
  uint8_t code;        // A*2+B
  int32_t steps;       // +1 / -1 per sensor flip
  int32_t sent;        // steps already reported as moves
  uint32_t lastChange;
  bool unsure;
  int8_t sign;         // +1 or -1 so that clockwise is positive (set by calibration)
  bool calibrating;
};
Face faces[6];
Preferences prefs;
bool calibrating = false;

uint8_t readCode(uint32_t pins, int f) {
  uint8_t a = (pins >> FACE_PINS[f][0]) & 1;
  uint8_t b = (pins >> FACE_PINS[f][1]) & 1;
  return a * 2 + b;
}

void processEdge(uint32_t pins, uint32_t ms) {
  for (int f = 0; f < 6; f++) {
    uint8_t code = readCode(pins, f);
    Face &fc = faces[f];
    if (code == fc.code) continue;
    uint8_t d = (ORDER_INDEX[code] - ORDER_INDEX[fc.code] + 4) % 4;
    if (d == 1) fc.steps++;
    else if (d == 3) fc.steps--;
    else fc.unsure = true;                     // both sensors changed at once: a state was skipped
    fc.code = code;
    fc.lastChange = ms;
  }
}

void sendMove(int f, int quarters) {
  static const char *SUFFIX[4] = {"", "", "2", "'"};
  String move = String(FACE_NAME[f]) + SUFFIX[quarters];
  queueMessage("M " + String(++seqNo) + " " + move);
}

void checkFaces(uint32_t now) {
  for (int f = 0; f < 6; f++) {
    Face &fc = faces[f];
    bool resting = now - fc.lastChange >= REST_MS;
    bool atPosition = (fc.code == 1 || fc.code == 2);   // A != B means the face is lined up
    if (!resting || !atPosition) continue;

    if (fc.unsure) {
      queueMessage("? " + String(++seqNo) + " " + String(FACE_NAME[f]));
      fc.unsure = false;
      fc.sent = fc.steps;
      continue;
    }
    int32_t delta = fc.steps - fc.sent;
    if (delta == 0 || (delta & 1)) continue;

    if (fc.calibrating) {
      fc.sign = delta > 0 ? 1 : -1;              // the user just turned this face clockwise
      fc.calibrating = false;
      fc.sent = fc.steps;
      prefs.putChar((String("sign") + FACE_NAME[f]).c_str(), fc.sign);
      queueMessage("C " + String(FACE_NAME[f]));
      continue;
    }
    int quarters = ((delta / 2) * fc.sign % 4 + 4) % 4;
    fc.sent = fc.steps;
    if (quarters != 0) sendMove(f, quarters);
  }
}

void resetFaces(uint32_t now) {
  uint32_t pins = REG_READ(GPIO_IN_REG);
  for (int f = 0; f < 6; f++) {
    faces[f].code = readCode(pins, f);
    faces[f].steps = faces[f].sent = 0;
    faces[f].lastChange = now;
    faces[f].unsure = false;
  }
  seqNo = 0;
}

void handleCommand(const String &cmd) {
  if (cmd == "RESET") {                      // cube is solved and lined up; start counting from here
    resetFaces(millis());
    outbox.clear();
    queueMessage("R");
  } else if (cmd == "CAL") {                 // next completed turn on each face is taken as clockwise
    for (int f = 0; f < 6; f++) { faces[f].calibrating = true; faces[f].sent = faces[f].steps; }
    queueMessage("C start");
  } else if (cmd == "PING") {
    queueMessage("P");
  }
}

uint16_t batteryMv() {
  if (BATTERY_PIN < 0) return 0;
  return analogReadMilliVolts(BATTERY_PIN) * 2;
}

void setup() {
  Serial.begin(115200);
  setCpuFrequencyMhz(80);                    // plenty for 12 inputs + BLE, roughly halves the current

  prefs.begin("mrcs-cube", false);
  for (int f = 0; f < 6; f++) {
    pinMode(FACE_PINS[f][0], INPUT_PULLUP);  // US1881 output is open-drain
    pinMode(FACE_PINS[f][1], INPUT_PULLUP);
    faces[f].sign = prefs.getChar((String("sign") + FACE_NAME[f]).c_str(), 1);
    faces[f].calibrating = false;
  }
  delay(20);
  resetFaces(millis());
  for (int f = 0; f < 6; f++) {
    attachInterrupt(digitalPinToInterrupt(FACE_PINS[f][0]), onEdge, CHANGE);
    attachInterrupt(digitalPinToInterrupt(FACE_PINS[f][1]), onEdge, CHANGE);
  }

  BLEDevice::init("MRCS-Cube");
  BLEServer *server = BLEDevice::createServer();
  server->setCallbacks(new ServerCB());
  BLEService *svc = server->createService(SERVICE_UUID);
  moveChar = svc->createCharacteristic(MOVE_UUID, BLECharacteristic::PROPERTY_NOTIFY | BLECharacteristic::PROPERTY_READ);
  moveChar->addDescriptor(new BLE2902());
  BLECharacteristic *cmdChar = svc->createCharacteristic(CMD_UUID, BLECharacteristic::PROPERTY_WRITE);
  cmdChar->setCallbacks(new CmdCB());
  svc->start();
  BLEAdvertising *adv = BLEDevice::getAdvertising();
  adv->addServiceUUID(SERVICE_UUID);
  adv->setScanResponse(true);
  BLEDevice::startAdvertising();
  Serial.println("MRCS cube ready");
}

void loop() {
  uint32_t now = millis();

  while (ringTail != ringHead) {
    uint32_t pins = ring[ringTail].pins, ms = ring[ringTail].ms;
    ringTail = (ringTail + 1) % RING;
    processEdge(pins, ms);
  }
  if (ringOverflow) {                        // edges were lost, so every face is unknown until it rests
    ringOverflow = false;
    for (int f = 0; f < 6; f++) faces[f].unsure = true;
  }
  checkFaces(now);

  char cmd[sizeof(pendingCommand)];
  portENTER_CRITICAL(&cmdMux);
  memcpy(cmd, pendingCommand, sizeof(cmd));
  pendingCommand[0] = 0;
  portEXIT_CRITICAL(&cmdMux);
  if (cmd[0]) handleCommand(String(cmd));

  static uint32_t lastStatus = 0;
  if (now - lastStatus >= STATUS_PERIOD_MS) {
    lastStatus = now;
    uint16_t mv = batteryMv();
    queueMessage("S " + String(mv) + (mv && mv < LOW_BATTERY_MV ? " LOW" : ""));
  }

  static uint32_t lastSend = 0;
  if (bleConnected && !outbox.empty() && now - lastSend >= 5) {
    lastSend = now;
    String &msg = outbox.front();
    moveChar->setValue((uint8_t *)msg.c_str(), msg.length());
    moveChar->notify();
    outbox.pop_front();
  }
  delay(1);
}
