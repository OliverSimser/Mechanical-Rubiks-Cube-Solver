// MRCS smart cube – one-side Hall sensor test (4 magnets, 2 x US1881, no Bluetooth).
// Prints A and B every time either one changes, and the turn once the side has come to rest.
// Same turn logic as cube_esp32s3_mini.ino. Serial Monitor: 115200 baud.
// Board: "ESP32S3 Dev Module", USB CDC On Boot: Enabled.
//
// Wiring (each US1881, looking at the marked face with the legs down, left to right: 1 = VDD, 2 = GND, 3 = OUT):
//   VDD -> 5V pin (the US1881 needs at least 3.5 V, so NOT the 3V3 pin)     GND -> GND
//   OUT of A -> GPIO1     OUT of B -> GPIO2     (open-drain outputs, pulled up to 3.3 V inside the ESP32)
//   Recommended: 100 nF between VDD and GND of each sensor.
// Marked faces point up, towards the magnets. Under test_base: 1 dot = pocket A, 2 dots = pocket B.
// Magnets go round the centre as N, S, N, S.
//
// What to expect: at rest A and B differ (0 1 or 1 0); while turning they are briefly equal.
//   clockwise          0 1 -> 1 1 -> 1 0 -> 0 0 -> 0 1     (A flips first)
//   counter-clockwise  0 1 -> 0 0 -> 1 0 -> 1 1 -> 0 1     (B flips first)
//
// Serial commands: r = zero the counters (side lined up), s = show the current state

#include <Arduino.h>

const uint8_t PIN_A = 1, PIN_B = 2;
const char FACE = 'U';
const int CLOCKWISE_SIGN = 1;           // set to -1 if clockwise turns print as U'
const uint32_t REST_MS = 150;           // the side must be still this long before a turn counts
const uint32_t STUCK_MS = 1000;         // resting with A = B this long gets a warning

// Position of each A,B state in the clockwise order (0,1) (1,1) (1,0) (0,0), indexed by A*2+B
const uint8_t ORDER_INDEX[4] = {3, 0, 2, 1};

uint8_t code;                // A*2+B
int32_t steps = 0;           // +1 per sensor flip clockwise, -1 counter-clockwise; a quarter turn = 2 steps
int32_t sent = 0;            // steps already reported as turns
uint32_t lastChange = 0;
bool unsure = false;         // both sensors changed at once: a state was missed
bool warned = false;
uint32_t turnCount = 0;

uint8_t readCode() { return digitalRead(PIN_A) * 2 + digitalRead(PIN_B); }

void printState(uint32_t now, const char *note) {
  Serial.printf("%8lu ms   A=%d B=%d   steps %+ld   %s\n", (unsigned long)now, code >> 1, code & 1, (long)steps, note);
}

void onChange(uint8_t newCode, uint32_t now) {
  bool aChanged = (newCode ^ code) & 2, bChanged = (newCode ^ code) & 1;
  uint8_t d = (ORDER_INDEX[newCode] - ORDER_INDEX[code] + 4) % 4;
  if (d == 1) steps += CLOCKWISE_SIGN;
  else if (d == 3) steps -= CLOCKWISE_SIGN;
  else unsure = true;
  code = newCode;
  lastChange = now;
  warned = false;
  printState(now, aChanged && bChanged ? "A and B flipped together (missed a state)" : aChanged ? "A flipped" : "B flipped");
}

void checkTurn(uint32_t now) {
  if (now - lastChange < REST_MS) return;
  bool linedUp = (code == 1 || code == 2);     // A != B
  if (!linedUp) {
    if (!warned && now - lastChange >= STUCK_MS) {
      warned = true;
      Serial.println("  .. resting with A = B: the side is part-way through a turn. If it is lined up, one sensor is "
                     "upside down, unpowered or not connected, or the magnets are not N S N S.");
    }
    return;
  }
  if (unsure) {
    Serial.println("  ?? a state was missed, so this turn is not counted");
    unsure = false;
    sent = steps;
    return;
  }
  int32_t delta = steps - sent;
  if (delta == 0 || (delta & 1)) return;       // back where it started, or not a whole quarter turn
  sent = steps;
  static const char *SUFFIX[4] = {"", "", "2", "'"};
  int quarters = ((delta / 2) % 4 + 4) % 4;    // 1 = clockwise, 2 = half, 3 = counter-clockwise
  if (quarters == 0) Serial.println("  == full circle, no move");
  else Serial.printf("  >> TURN %lu: %c%s\n", (unsigned long)++turnCount, FACE, SUFFIX[quarters]);
}

void resetCounters() {
  code = readCode();
  steps = sent = 0;
  turnCount = 0;
  unsure = warned = false;
  lastChange = millis();
}

void setup() {
  Serial.begin(115200);
  pinMode(PIN_A, INPUT_PULLUP);
  pinMode(PIN_B, INPUT_PULLUP);
  uint32_t t0 = millis();
  while (!Serial && millis() - t0 < 3000) delay(10);   // give the Serial Monitor time to connect
  resetCounters();
  Serial.println("\nMRCS one-side Hall test. Turn the side; r = reset, s = show state.");
  printState(millis(), "start");
}

void loop() {
  uint32_t now = millis();
  uint8_t c = readCode();
  if (c != code) {
    delayMicroseconds(50);                     // read again so a glitch, or one pin read a moment late, is not logged
    if (readCode() == c) onChange(c, now);
  }
  checkTurn(now);

  if (Serial.available()) {
    char k = Serial.read();
    if (k == 'r') { resetCounters(); printState(now, "reset"); }
    else if (k == 's') printState(now, "now");
  }
}
