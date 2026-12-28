// MRCS 2.0 – 90 degree test of ONE or TWO A6-400RS servos over RS485 (Modbus RTU). No Bluetooth, no solver.
// Works on a regular ESP32 (board "ESP32 Dev Module") and on an ESP32-S3 ("ESP32S3 Dev Module").
// Serial Monitor: 115200 baud, line ending "New Line".
//
// Wiring (3.3 V RS485 module with automatic direction control):
//                       regular ESP32   ESP32-S3
//   module DI (or RXD)     GPIO33        GPIO41
//   module RO (or TXD)     GPIO32        GPIO42
//   module A+ -> motor 1's drive CN3 pin 4,  B- -> pin 5,  GND -> pin 8
//   second drive: a normal straight ethernet cable from drive 1's CN4 to drive 2's CN3
//
// EACH DRIVE NEEDS ITS OWN NUMBER. New drives are all number 1, and then both motors obey the same command.
// Once only: plug the ESP32's cable straight into the second drive's CN3 (link cable out), type "setid 2", then
// put the cables back. The drive remembers it.
//
// Put the motor number in front: "1 trace", "2 stiff 15". Each motor keeps its own settings.
// The motors stay free until you type "1 on" or "2 on". Get +90 and -90 working before speeding up.
//   <m> on, off, status, +90, -90
//   <m> speed <rpm>    10-3000    (starts at 60)
//   <m> accel <ms>     3-1000     time to go from 0 to 1000 rpm (starts at 200; lower = harder)
//   <m> torque <%>     10-150     limit, % of the motor's rated torque (starts at 30)
//   <m> stiff <n>      1-22       how hard the drive holds position (drive default 12); go back down if it buzzes
//   <m> ff <%>         0-100      speed feedforward (starts at 0); lower it if trace goes past 90
//   <m> tff <%>        0-50       torque feedforward (starts at 0)
//   <m> trace          one +90 that also lists the angle over time
//   <m> repeat <n>     1-50       n times +90 then -90, and shows the lowest and highest bus voltage seen
//   <m> fast                      yesterday's fastest settings: torque 100, speed 3000, accel 5, stiff 22, ff 70
//   <m> slow                      back to the gentle starting settings
//   <m> set0                      saves the present angle as 0 (motor off, line the cube up by hand). Kept after power-off.
//   <m> zero                      turns slowly, the short way round, to that 0
// "both" in front does it for both motors: "both on", "both fast", "both zero". With both trace, both repeat <n>,
// both +90 and both -90 the two motors turn at the same time (the second starts about 3 ms after the first).
// Without a number:
//   off            switches BOTH motors off
//   status         shows both
//   setid <1|2>    gives a drive its number; only ONE drive may be connected
//   scan           looks for drives on both pin orders, all speeds and numbers 1-5, and keeps the pins and speed
//   blink          sends data for 10 s: a data LED on the RS485 module should flicker
//   loop           checks the ESP32 alone: first join the TX and RX pins with one wire, module unplugged

#include <Arduino.h>
#include <Preferences.h>

#if CONFIG_IDF_TARGET_ESP32S3
int TX_PIN = 41, RX_PIN = 42;
#else
int TX_PIN = 33, RX_PIN = 32;   // order that worked with our module (found with scan)
#endif

const int32_t COUNTS_PER_QUARTER = 2500; // drive default C00.02 = 10000 per turn
const int32_t TOLERANCE = 20;            // counts, 0.7 degrees
const uint16_t BUS_LIMIT = 3800;         // 0.1 V: stop here; normal is about 3400 (240 V x 1.41)

struct Motor {
  uint8_t station;                       // drive parameter C0A.00
  uint16_t rpm = 60, accelMs = 200, torquePercent = 30, stiffness = 12;
  uint16_t speedFf = 0, torqueFf = 0;    // feedforward, %: the drive pushes ahead of the move instead of catching up
  uint16_t busMin = 0xFFFF, busMax = 0;  // bus voltage range read since the last command, 0.1 V
  bool on = false;
  float lastMs = 0, lastOver = 0;        // last turn: time to within 0.7 deg, and overshoot in degrees
  int32_t start = 0, pos = 0;            // the turn in progress
  uint32_t t0 = 0;
  float prevMs = 0, prevErr = 0, maxDeg = 0;
  int settled = 0;
  explicit Motor(uint8_t s) : station(s) {}
};
Motor motors[2] = {Motor(1), Motor(2)};
Motor *m = &motors[0];                   // the motor the current command is for

Preferences prefs;                       // keeps each motor's 0 in the ESP32

uint16_t crc16(const uint8_t *d, size_t n) {
  uint16_t crc = 0xFFFF;
  while (n--) {
    crc ^= *d++;
    for (int i = 0; i < 8; i++) crc = (crc & 1) ? (crc >> 1) ^ 0xA001 : crc >> 1;
  }
  return crc;
}

// Fills in the CRC, sends the request and checks the answer. Tries 3 times.
bool transact(uint8_t *q, size_t qLen, uint8_t *r, size_t rLen) {
  uint16_t c = crc16(q, qLen - 2);
  q[qLen - 2] = c & 0xFF;
  q[qLen - 1] = c >> 8;
  for (int attempt = 0; attempt < 3; attempt++) {
    delay(1);
    while (Serial1.available()) Serial1.read();
    Serial1.write(q, qLen);
    Serial1.flush();
    size_t got = 0;
    uint32_t t0 = millis();
    while (got < rLen && millis() - t0 < 50) if (Serial1.available()) r[got++] = Serial1.read();
    if (got == rLen && r[0] == q[0] && r[1] == q[1] && crc16(r, rLen - 2) == (r[rLen - 2] | r[rLen - 1] << 8)) return true;
  }
  return false;
}

bool write16(uint16_t reg, uint16_t v) {
  uint8_t q[8] = {m->station, 0x06, uint8_t(reg >> 8), uint8_t(reg), uint8_t(v >> 8), uint8_t(v)}, r[8];
  bool ok = transact(q, 8, r, 8);
  if (!ok) Serial.printf("  motor %u: no valid answer writing register %04X\n", m->station, reg);
  return ok;
}

bool write32(uint16_t reg, int32_t v) {   // low word first
  uint32_t u = v;
  uint8_t q[13] = {m->station, 0x10, uint8_t(reg >> 8), uint8_t(reg), 0, 2, 4,
                   uint8_t(u >> 8), uint8_t(u), uint8_t(u >> 24), uint8_t(u >> 16)}, r[8];
  bool ok = transact(q, 13, r, 8);
  if (!ok) Serial.printf("  motor %u: no valid answer writing register %04X\n", m->station, reg);
  return ok;
}

bool read16(uint16_t reg, uint16_t &v) {
  uint8_t q[8] = {m->station, 0x03, uint8_t(reg >> 8), uint8_t(reg), 0, 1}, r[7];
  if (!transact(q, 8, r, 7)) return false;
  v = r[3] << 8 | r[4];
  return true;
}

bool read32(uint16_t reg, int32_t &v) {   // low word first
  uint8_t q[8] = {m->station, 0x03, uint8_t(reg >> 8), uint8_t(reg), 0, 2}, r[9];
  if (!transact(q, 8, r, 9)) return false;
  v = int32_t(uint32_t(r[5]) << 24 | uint32_t(r[6]) << 16 | uint32_t(r[3]) << 8 | r[4]);
  return true;
}

void status() {
  static const char *NAMES[] = {"not ready", "ready", "running (holding)", "FAULT - read the code on the drive"};
  uint16_t st, bus, dout;
  int32_t pos;
  if (read16(0x410A, st) && read16(0x4006, bus) && read16(0x4005, dout) && read32(0x4016, pos))
    Serial.printf("Motor %u: %s, bus %.1f V, position %ld, outputs 0x%04X\n", m->station, st < 4 ? NAMES[st] : "?", bus / 10.0, (long)pos, dout);
  else
    Serial.printf("Motor %u: no answer. Is its drive powered, plugged in, and set to number %u (setid)?\n", m->station, m->station);
}

bool answers(Motor &other) {
  Motor *before = m;
  uint16_t st;
  m = &other;
  bool ok = read16(0x410A, st);
  m = before;
  return ok;
}

// Two drives with the same number both obey, and it looks like one from here.
void warnIfAlone() {
  Motor &other = motors[m == &motors[0] ? 1 : 0];
  if (!answers(other))
    Serial.printf("NOTE: motor %u does not answer. If its drive is connected, it may also be number %u, and then BOTH\n"
                  "      motors move together. Keep clear of both, and see 'setid' at the top of the sketch.\n", other.station, m->station);
}

void openPort(int tx, int rx, uint32_t baud) {
  Serial1.end();
  pinMode(tx, INPUT);
  pinMode(rx, INPUT);
  Serial1.begin(baud, SERIAL_8N1, rx, tx);
  delay(5);
}

void blink() {
  Serial.println("Sending for 10 s - watch the LEDs on the RS485 module");
  uint8_t zeros[64] = {0};
  for (int i = 0; i < 20; i++) {
    for (int k = 0; k < 40; k++) Serial1.write(zeros, sizeof(zeros));   // about 220 ms of data
    Serial1.flush();
    delay(280);
  }
  while (Serial1.available()) Serial1.read();
  Serial.println("Finished");
}

void loopTest() {
  while (Serial1.available()) Serial1.read();
  Serial1.print("MRCS");
  Serial1.flush();
  delay(20);
  String got;
  while (Serial1.available()) got += (char)Serial1.read();
  Serial.println(got == "MRCS" ? "ESP32 pins OK" : "Nothing came back: check that the wire joins the TX and RX pins");
}

void scan() {
  static const uint32_t BAUDS[] = {115200, 57600, 38400, 19200, 9600, 4800, 2400};
  const int p1 = TX_PIN, p2 = RX_PIN;
  int noise = 0, found = 0;
  Serial.println("Scanning, up to 15 s...");
  for (int swap = 0; swap < 2; swap++) {
    int tx = swap ? p2 : p1, rx = swap ? p1 : p2;
    for (uint32_t baud : BAUDS) {
      openPort(tx, rx, baud);
      for (uint8_t station = 1; station <= 5; station++) {
        uint8_t q[8] = {station, 0x03, 0x41, 0x0A, 0, 1}, r[32];   // read the drive state
        uint16_t c = crc16(q, 6);
        q[6] = c & 0xFF;
        q[7] = c >> 8;
        while (Serial1.available()) Serial1.read();
        Serial1.write(q, 8);
        Serial1.flush();
        size_t got = 0;
        uint32_t t0 = millis();
        while (got < sizeof(r) && millis() - t0 < 30 + 100000 / baud) if (Serial1.available()) r[got++] = Serial1.read();
        for (size_t i = 0; i + 7 <= got; i++) {                    // the module may echo our own bytes first
          if (r[i] == station && r[i + 1] == 3 && r[i + 2] == 2 && crc16(r + i, 5) == (r[i + 5] | r[i + 6] << 8)) {
            TX_PIN = tx;
            RX_PIN = rx;
            Serial.printf("FOUND a drive: number %u, TX = GPIO%d, RX = GPIO%d, %lu baud\n", station, tx, rx, (unsigned long)baud);
            found++;
            break;
          }
        }
        if (got && !found) {
          noise++;
          if (noise <= 6) {
            Serial.printf("  TX GPIO%d, %lu baud, station %u: %u bytes but no valid answer:", tx, (unsigned long)baud, station, (unsigned)got);
            for (size_t i = 0; i < got && i < 12; i++) Serial.printf(" %02X", r[i]);
            Serial.println();
          }
        }
      }
      if (found) {                       // keep these pins and this speed
        if (found == 1) Serial.println("Only one number answered. If two drives are connected, they share it: see 'setid'.");
        return;
      }
    }
  }
  openPort(p1, p2, 115200);
  Serial.println(noise ? "Drive not found, but something was received (see above)" : "Drive not found: complete silence");
}

void turnOff() {
  m->on = false;
  if (write16(0x0411, 0)) Serial.printf("Motor %u off: the shaft is free\n", m->station);
  else Serial.printf("COULD NOT SWITCH MOTOR %u OFF - if it is connected, switch off the 240 V\n", m->station);
}

// Gives the only connected drive its number and stores it in the drive.
void setId(uint8_t id) {
  Motor drive(0);
  int found = 0;
  for (uint8_t station = 1; station <= 5; station++) {
    Motor probe(station);
    if (answers(probe)) { drive.station = station; found++; }
  }
  if (found != 1) {
    Serial.println(found ? "More than one drive is connected. Plug the ESP32 into just the one you want to number."
                         : "No drive answers. Check its power and cable, or try 'scan'.");
    return;
  }
  Motor *before = m;
  m = &drive;
  uint16_t v = 0;
  bool ok = write16(0x0411, 0) && write16(0x0A05, 1);   // motor off; store what is written next
  if (ok) {
    uint8_t q[8] = {drive.station, 0x06, 0x0A, 0x00, 0, id}, r[8];
    transact(q, 8, r, 8);                // the answer may already come from the new number, so check by reading
    delay(200);
    drive.station = id;
    ok = read16(0x0A00, v) && v == id && write16(0x0A05, 0);
  }
  m = before;
  if (ok) Serial.printf("This drive is now motor %u. Switch it off and on once, then check with 'status'.\n", id);
  else Serial.println("Setting the number FAILED - set C0A.00 on the drive's keypad instead");
}

bool setTorque() { return write16(0x0343, m->torquePercent * 10) && write16(0x0344, m->torquePercent * 10); }
bool setStiffness() { return write16(0x0005, m->stiffness); }   // C00.05
bool setFeedforward() {
  return write16(0x0114, m->speedFf * 10) && write16(0x0113, m->speedFf ? 1 : 0)     // C01.14 amount, C01.13 source
      && write16(0x0117, m->torqueFf * 10) && write16(0x0116, m->torqueFf ? 1 : 0);  // C01.17 amount, C01.16 source
}
bool setSpeed() { return write16(0x1108, m->rpm) && write32(0x110A, m->accelMs) && write32(0x110C, m->accelMs); }

void turnOn() {
  warnIfAlone();
  bool ok = write16(0x0A05, 0)            // do not save any of this in the drive's memory
         && write16(0x0411, 0)            // motor off while changing settings
         && write16(0x0000, 0)            // position mode
         && write16(0x0300, 1)            // use the drive's own move planner
         && write16(0x1100, 3)            // one move per trigger
         && write16(0x1101, 1)            // relative moves
         && write16(0x0415, 0)            // trigger inactive
         && write16(0x0414, 19)           // DI6 = move trigger (nothing is wired to it)
         && setTorque()
         && setStiffness()
         && setFeedforward()
         && setSpeed()
         && write32(0x110E, 0)
         && write16(0x0411, 1);           // motor on
  if (!ok) { Serial.println("Setup failed"); turnOff(); return; }
  delay(300);
  uint16_t st = 0;
  m->on = read16(0x410A, st) && st == 2;
  Serial.printf(m->on ? "Motor %u ON: the shaft is held. Keep clear.\n" : "Motor %u did not switch on\n", m->station);
  if (!m->on) { status(); turnOff(); }
}

bool readBus() {
  uint16_t bus;
  if (!read16(0x4006, bus)) return false;
  m->busMin = min(m->busMin, bus);
  m->busMax = max(m->busMax, bus);
  return true;
}

void offAll(Motor **list, int n) {
  for (int i = 0; i < n; i++) { m = list[i]; turnOff(); }
}

// One quarter turn of the n motors in the list, started together. Returns true if all arrived and nothing looked wrong.
bool turn(Motor **list, int n, int direction, bool trace = false) {
  static float traceMs[80], traceDeg[80];
  static uint8_t traceMotor[80];
  const float DEG = 90.0 / COUNTS_PER_QUARTER, WINDOW = TOLERANCE * DEG;
  float limit = 0;
  for (int i = 0; i < n; i++) {
    m = list[i];
    if (!m->on) { Serial.printf("Type '%u on' first\n", m->station); return false; }
    if (!read32(0x4016, m->start) || !write32(0x1106, direction * COUNTS_PER_QUARTER)) { status(); offAll(list, n); return false; }
    m->prevMs = m->lastMs = m->maxDeg = 0;
    m->prevErr = 90;
    m->settled = 0;
    limit = max(limit, 15000.0f / m->rpm + 2 * m->accelMs + 2000);
  }
  for (int i = 0; i < n; i++) {
    m = list[i];
    if (!write16(0x0415, 1)) { offAll(list, n); return false; }
    m->t0 = micros() - 2000;             // the drive got the trigger about 2 ms before its answer reached us
  }

  static int turnCount = 0;
  int points = 0, reads = turnCount++ % 6, waiting = n;   // reads the bus at a different moment in each turn
  float ms = 0;
  while (waiting && ms < limit) {
    waiting = 0;
    for (int i = 0; i < n; i++) {
      m = list[i];
      ms = (micros() - m->t0) / 1000.0 + 2;   // the position is sampled about 2 ms after we start asking
      if (!read32(0x4016, m->pos) || (!trace && ++reads % 3 == 0 && !readBus())) {
        Serial.printf("Motor %u: lost contact during the move\n", m->station);
        offAll(list, n);
        return false;
      }
      float deg = (m->pos - m->start) * DEG * direction, err = fabsf(90 - deg);
      if (trace && points < 80) { traceMotor[points] = m->station; traceMs[points] = ms; traceDeg[points++] = deg; }
      m->maxDeg = max(m->maxDeg, deg);
      if (m->busMax > BUS_LIMIT || deg > 110 || deg < -20) {
        Motor *bad = m;
        offAll(list, n);
        Serial.printf("Motor %u STOPPED: angle %.1f deg, bus %.1f V. Go back to gentler settings.\n", bad->station, deg, bad->busMax / 10.0);
        return false;
      }
      if (err <= WINDOW) {
        // estimate when it crossed into the window, between the previous reading and this one
        if (m->settled == 0) m->lastMs = m->prevErr > err ? m->prevMs + (ms - m->prevMs) * (m->prevErr - WINDOW) / (m->prevErr - err) : ms;
        m->settled++;
      } else m->settled = 0;
      m->prevMs = ms;
      m->prevErr = err;
      if (m->settled < 3) waiting++;
    }
  }
  bool ok = true;
  for (int i = 0; i < n; i++) {
    m = list[i];
    ok = write16(0x0415, 0) && readBus() && ok;   // trigger back to inactive, ready for the next turn
  }
  delay(150);                            // let them finish settling, then measure the angle
  for (int i = 0; i < points; i++) {
    if (n > 1) Serial.printf("  motor %u", traceMotor[i]);
    Serial.printf("  %5.1f ms  %6.2f deg\n", traceMs[i], traceDeg[i]);
  }
  for (int i = 0; i < n; i++) {
    m = list[i];
    ok = read32(0x4016, m->pos) && readBus() && m->settled >= 3 && ok;
    m->lastOver = max(0.0f, m->maxDeg - 90);
    Serial.printf("Motor %u %s: turned %.2f degrees (wanted %d), within 0.7 deg after about %.0f ms, overshoot %.2f deg, bus %.1f to %.1f V\n",
                  m->station, m->settled >= 3 ? "DONE" : "DID NOT ARRIVE", (m->pos - m->start) * DEG, direction * 90, m->lastMs, m->lastOver,
                  m->busMin / 10.0, m->busMax / 10.0);
  }
  if (!ok) {
    for (int i = 0; i < n; i++) { m = list[i]; status(); }
    offAll(list, n);
  }
  return ok;
}

void clearBus(Motor **list, int n) {
  for (int i = 0; i < n; i++) { list[i]->busMin = 0xFFFF; list[i]->busMax = 0; }
}

void repeatTurns(Motor **list, int n, int times) {
  float sum[2] = {0, 0}, slowest[2] = {0, 0}, over[2] = {0, 0};
  uint16_t idle[2] = {0, 0};
  int count = 0;
  clearBus(list, n);
  for (int i = 0; i < n; i++) { m = list[i]; readBus(); idle[i] = m->busMax; }
  for (int k = 0; k < 2 * times; k++) {
    if (k % 2 == 0 && Serial.available()) { Serial.println("Stopped"); break; }   // press Enter to stop
    if (!turn(list, n, k % 2 ? -1 : 1)) break;
    count++;
    for (int i = 0; i < n; i++) {
      sum[i] += list[i]->lastMs;
      slowest[i] = max(slowest[i], list[i]->lastMs);
      over[i] = max(over[i], list[i]->lastOver);
    }
  }
  if (count) for (int i = 0; i < n; i++) {
    m = list[i];
    Serial.printf("SUMMARY motor %u, %d turns: average %.1f ms, slowest %.1f ms, worst overshoot %.2f deg   "
                  "[stiff %u, accel %u, torque %u, ff %u, tff %u]\n"
                  "        power: bus %.1f V at rest, lowest %.1f V, highest %.1f V\n",
                  m->station, count, sum[i] / count, slowest[i], over[i], m->stiffness, m->accelMs, m->torquePercent, m->speedFf, m->torqueFf,
                  idle[i] / 10.0, m->busMin / 10.0, m->busMax / 10.0);
  }
}

// ---------- 0 degrees: the angle inside one motor turn, which the encoder still knows after a power-off ----------
const char *zeroKey() { return m->station == 1 ? "zero1" : "zero2"; }

void setZero() {
  uint16_t a;
  if (!read16(0x4009, a)) { status(); return; }                 // U40.09, 0.01 degrees
  if (prefs.putInt(zeroKey(), a)) Serial.printf("Motor %u: this angle is now 0 (encoder %.2f deg). Saved.\n", m->station, a / 100.0);
  else Serial.println("Could not save the angle in the ESP32");
}

// Degrees from 0, between -180 and 180
bool readFromZero(int zero, float &deg) {
  uint16_t a;
  if (!read16(0x4009, a)) return false;
  int d = ((int(a) - zero) % 36000 + 36000) % 36000;
  deg = (d > 18000 ? d - 36000 : d) / 100.0;
  return true;
}

void goToZero() {
  static int sign[2] = {1, 1};           // whether the encoder angle grows with the position; found out by moving
  int &sg = sign[m->station - 1], zero = prefs.getInt(zeroKey(), -1);
  float deg, before;
  if (zero < 0) { Serial.printf("Motor %u has no 0 yet: with the motor off, line the cube up by hand and type '%u set0'\n", m->station, m->station); return; }
  if (!m->on) { Serial.printf("Type '%u on' first\n", m->station); return; }
  bool ok = write16(0x1108, 60) && write32(0x110A, 200) && write32(0x110C, 200) && readFromZero(zero, deg);   // slowly
  for (int attempt = 0; ok && attempt < 3 && fabsf(deg) > 0.3; attempt++) {
    before = deg;
    int32_t from, pos, dist = lroundf(-deg * sg * COUNTS_PER_QUARTER / 90);
    ok = read32(0x4016, from) && write32(0x1106, dist) && write16(0x0415, 1);
    uint32_t t = millis();
    for (int near = 0; ok && near < 3 && millis() - t < 3000;) {
      ok = read32(0x4016, pos);
      near = abs(pos - from - dist) <= TOLERANCE ? near + 1 : 0;
    }
    delay(200);
    ok = write16(0x0415, 0) && readFromZero(zero, deg) && ok;
    if (ok && fabsf(deg) > fabsf(before) + 0.5) sg = -sg;        // went the wrong way: turn back on the next attempt
  }
  if (!ok || !setSpeed()) { status(); turnOff(); return; }       // setSpeed puts the chosen speed back
  Serial.printf("Motor %u: %s, %.2f deg from 0\n", m->station, fabsf(deg) <= 1 ? "AT ZERO" : "DID NOT REACH ZERO", deg);
}

void preset(bool fast) {
  m->rpm = fast ? 3000 : 60;
  m->accelMs = fast ? 5 : 200;
  m->torquePercent = fast ? 100 : 30;
  m->stiffness = fast ? 22 : 12;
  m->speedFf = fast ? 70 : 0;
  m->torqueFf = 0;
  if (m->on && !(setSpeed() && setTorque() && setStiffness() && setFeedforward())) { turnOff(); return; }
  Serial.printf("Motor %u: %s settings (torque %u, speed %u, accel %u, stiff %u, ff %u)\n", m->station, fast ? "FAST" : "gentle",
                m->torquePercent, m->rpm, m->accelMs, m->stiffness, m->speedFf);
}

void help() {
  Serial.println("Motor number first, for example '1 trace' or '2 stiff 15':\n"
                 "  on, off, status, +90, -90, trace, repeat <n>, speed <rpm>, accel <ms>, torque <%>, stiff <n>, ff <%>, tff <%>,\n"
                 "  fast, slow (all settings at once), set0 (this angle is 0), zero (go to 0)\n"
                 "'both' first does it for both, for example 'both on', 'both fast'. Turning together: both trace, both repeat <n>, both +90, both -90\n"
                 "Without a number: off (both), status (both), setid <1|2>, scan, blink, loop");
}

void setup() {
  Serial.begin(115200);
  Serial1.begin(115200, SERIAL_8N1, RX_PIN, TX_PIN);
  prefs.begin("mrcs-servo");
  delay(1500);
  Serial.println("\nTwo-servo 90 degree test");
  help();
  bool found[2];
  for (int i = 0; i < 2; i++) {
    m = &motors[i];
    found[i] = answers(*m);
    if (found[i]) turnOff();
    status();
  }
  if (found[0] != found[1]) { m = &motors[found[0] ? 0 : 1]; warnIfAlone(); }
}

// Commands that turn the listed motors together. Returns false if s is another command.
bool turnCommand(const String &s, Motor **list, int n) {
  if (s.startsWith("repeat ")) { repeatTurns(list, n, constrain(s.substring(7).toInt(), 1, 50)); return true; }
  if (s != "+90" && s != "-90" && s != "trace") return false;
  clearBus(list, n);
  turn(list, n, s == "-90" ? -1 : 1, s == "trace");
  return true;
}

// Commands for the motor m points at
void motorCommand(const String &s) {
  if (s == "status") status();
  else if (s == "on") turnOn();
  else if (s == "off") turnOff();
  else if (s == "set0") setZero();
  else if (s == "zero") goToZero();
  else if (s == "fast" || s == "slow") preset(s == "fast");
  else if (s.startsWith("stiff ")) {
    m->stiffness = constrain(s.substring(6).toInt(), 1, 22);
    if (m->on && !setStiffness()) turnOff();
    Serial.printf("Motor %u: stiffness %u\n", m->station, m->stiffness);
  } else if (s.startsWith("ff ") || s.startsWith("tff ")) {
    if (s[0] == 'f') m->speedFf = constrain(s.substring(3).toInt(), 0, 100);
    else m->torqueFf = constrain(s.substring(4).toInt(), 0, 50);
    if (m->on && !setFeedforward()) turnOff();
    Serial.printf("Motor %u: feedforward speed %u %%, torque %u %%\n", m->station, m->speedFf, m->torqueFf);
  } else if (s.startsWith("speed ") || s.startsWith("accel ")) {
    int v = s.substring(6).toInt();
    if (s[0] == 's') m->rpm = constrain(v, 10, 3000);
    else m->accelMs = constrain(v, 3, 1000);
    if (m->on && !setSpeed()) turnOff();
    Serial.printf("Motor %u: speed limit %u rpm, accel %u ms per 1000 rpm\n", m->station, m->rpm, m->accelMs);
  } else if (s.startsWith("torque ")) {
    m->torquePercent = constrain(s.substring(7).toInt(), 10, 150);
    if (m->on && !setTorque()) turnOff();
    Serial.printf("Motor %u: torque limit %u %% of rated\n", m->station, m->torquePercent);
  } else help();
}

void loop() {
  if (!Serial.available()) return;
  String s = Serial.readStringUntil('\n');
  s.trim();
  if (!s.length()) return;
  bool wholeBus = s == "scan" || s == "blink" || s == "loop" || s.startsWith("setid ");
  if ((s[0] == '1' || s[0] == '2') && s[1] == ' ') {
    m = &motors[s[0] - '1'];
    s = s.substring(2);
    s.trim();
    Motor *one[1] = {m};
    if (!turnCommand(s, one, 1)) motorCommand(s);
  }
  else if (s.startsWith("both ")) {
    s = s.substring(5);
    s.trim();
    Motor *two[2] = {&motors[0], &motors[1]};
    if (!turnCommand(s, two, 2)) for (Motor *each : two) { m = each; motorCommand(s); }
  }
  else if (s == "off" || s == "status") {
    for (Motor &each : motors) { m = &each; motorCommand(s); }
  }
  else if (wholeBus && (motors[0].on || motors[1].on)) Serial.println("Type 'off' first");
  else if (s == "scan") scan();
  else if (s == "blink") blink();
  else if (s == "loop") loopTest();
  else if (s == "setid 1" || s == "setid 2") setId(s[6] - '0');
  else help();
}
