// MRCS 2.0 – first 90 degree test of ONE A6-400RS servo over RS485 (Modbus RTU). No Bluetooth, no solver.
// Works on a regular ESP32 (board "ESP32 Dev Module") and on an ESP32-S3 ("ESP32S3 Dev Module").
// Serial Monitor: 115200 baud, line ending "New Line".
//
// Wiring (3.3 V RS485 module with automatic direction control):
//                       regular ESP32   ESP32-S3
//   module DI (or RXD)     GPIO33        GPIO41
//   module RO (or TXD)     GPIO32        GPIO42
//   module A+ -> drive CN3 pin 4,  B- -> pin 5,  GND -> pin 8
//
// The motor stays free until you type "on". It starts slow; get +90 and -90 working before speeding up.
// Commands: status, on, off, +90, -90
//   speed <rpm>    10-3000    (starts at 60)
//   accel <ms>     3-1000     time to go from 0 to 1000 rpm (starts at 200; lower = harder)
//   torque <%>     10-150     limit, % of the motor's rated torque (starts at 30)
//   stiff <n>      1-22       how hard the drive holds position (drive default 12); go back down if it buzzes
//   ff <%>         0-100      speed feedforward (starts at 0); lower it if trace goes past 90
//   tff <%>        0-50       torque feedforward (starts at 0)
//   trace          one +90 that also lists the angle over time
//   blink          sends data for 10 s: a data LED on the RS485 module should flicker
//   loop           checks the ESP32 alone: first join the TX and RX pins with one wire, module unplugged
//   scan           looks for the drive on both pin orders, all speeds and stations 1-5, and keeps what works
//   repeat <n>     1-50       n times +90 then -90, and shows the highest bus voltage seen

#include <Arduino.h>

#if CONFIG_IDF_TARGET_ESP32S3
int TX_PIN = 41, RX_PIN = 42;
#else
int TX_PIN = 33, RX_PIN = 32;   // order that worked with our module (found with scan)
#endif

uint8_t STATION = 1;                     // drive default (C0A.00); scan changes it if the drive answers elsewhere
const int32_t COUNTS_PER_QUARTER = 2500; // drive default C00.02 = 10000 per turn
const int32_t TOLERANCE = 20;            // counts, 0.7 degrees
uint16_t rpm = 60, accelMs = 200, torquePercent = 30, stiffness = 12;
uint16_t speedFf = 0, torqueFf = 0;      // feedforward, %: the drive pushes ahead of the move instead of catching up
const uint16_t BUS_LIMIT = 3800;         // 0.1 V: stop here; normal is about 3400 (240 V x 1.41)
uint16_t busMax = 0;                     // highest bus voltage read since the last command
bool servoOn = false;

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
  uint8_t q[8] = {STATION, 0x06, uint8_t(reg >> 8), uint8_t(reg), uint8_t(v >> 8), uint8_t(v)}, r[8];
  bool ok = transact(q, 8, r, 8);
  if (!ok) Serial.printf("  no valid answer writing register %04X\n", reg);
  return ok;
}

bool write32(uint16_t reg, int32_t v) {   // low word first
  uint32_t u = v;
  uint8_t q[13] = {STATION, 0x10, uint8_t(reg >> 8), uint8_t(reg), 0, 2, 4,
                   uint8_t(u >> 8), uint8_t(u), uint8_t(u >> 24), uint8_t(u >> 16)}, r[8];
  bool ok = transact(q, 13, r, 8);
  if (!ok) Serial.printf("  no valid answer writing register %04X\n", reg);
  return ok;
}

bool read16(uint16_t reg, uint16_t &v) {
  uint8_t q[8] = {STATION, 0x03, uint8_t(reg >> 8), uint8_t(reg), 0, 1}, r[7];
  if (!transact(q, 8, r, 7)) return false;
  v = r[3] << 8 | r[4];
  return true;
}

bool read32(uint16_t reg, int32_t &v) {   // low word first
  uint8_t q[8] = {STATION, 0x03, uint8_t(reg >> 8), uint8_t(reg), 0, 2}, r[9];
  if (!transact(q, 8, r, 9)) return false;
  v = int32_t(uint32_t(r[5]) << 24 | uint32_t(r[6]) << 16 | uint32_t(r[3]) << 8 | r[4]);
  return true;
}

void status() {
  static const char *NAMES[] = {"not ready", "ready", "running (holding)", "FAULT - read the code on the drive"};
  uint16_t st, bus, dout;
  int32_t pos;
  if (read16(0x410A, st) && read16(0x4006, bus) && read16(0x4005, dout) && read32(0x4016, pos))
    Serial.printf("Drive: %s, bus %.1f V, position %ld, outputs 0x%04X\n", st < 4 ? NAMES[st] : "?", bus / 10.0, (long)pos, dout);
  else
    Serial.println("No answer from the drive. Is it powered? Try swapping A+/B-, then swapping the DI/RO wires.");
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
  int noise = 0;
  Serial.println("Scanning, about 15 s...");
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
            STATION = station;
            Serial.printf("FOUND the drive: TX = GPIO%d, RX = GPIO%d, %lu baud, station %u\n", tx, rx, (unsigned long)baud, station);
            status();
            return;
          }
        }
        if (got) {
          noise++;
          if (noise <= 6) {
            Serial.printf("  TX GPIO%d, %lu baud, station %u: %u bytes but no valid answer:", tx, (unsigned long)baud, station, (unsigned)got);
            for (size_t i = 0; i < got && i < 12; i++) Serial.printf(" %02X", r[i]);
            Serial.println();
          }
        }
      }
    }
  }
  openPort(p1, p2, 115200);
  Serial.println(noise ? "Drive not found, but something was received (see above)" : "Drive not found: complete silence");
}

void turnOff() {
  servoOn = false;
  if (write16(0x0411, 0)) Serial.println("Motor off: the shaft is free");
  else Serial.println("COULD NOT SWITCH THE MOTOR OFF - switch off the 240 V");
}

bool setTorque() { return write16(0x0343, torquePercent * 10) && write16(0x0344, torquePercent * 10); }
bool setStiffness() { return write16(0x0005, stiffness); }   // C00.05
bool setFeedforward() {
  return write16(0x0114, speedFf * 10) && write16(0x0113, speedFf ? 1 : 0)     // C01.14 amount, C01.13 source
      && write16(0x0117, torqueFf * 10) && write16(0x0116, torqueFf ? 1 : 0);  // C01.17 amount, C01.16 source
}
bool setSpeed() { return write16(0x1108, rpm) && write32(0x110A, accelMs) && write32(0x110C, accelMs); }

void turnOn() {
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
  servoOn = read16(0x410A, st) && st == 2;
  Serial.println(servoOn ? "Motor ON: the shaft is held. Keep clear." : "The drive did not switch on");
  if (!servoOn) { status(); turnOff(); }
}

float lastMs = 0, lastOver = 0;          // result of the last turn: time to within 0.7 deg, and overshoot in degrees

// Returns true if the quarter turn arrived and nothing looked wrong.
bool turn(int direction, bool trace = false) {
  if (!servoOn) { Serial.println("Type 'on' first"); return false; }
  static float traceMs[60], traceDeg[60];
  const float DEG = 90.0 / COUNTS_PER_QUARTER;
  int32_t start, pos;
  if (!read32(0x4016, start)) { status(); turnOff(); return false; }
  bool ok = write32(0x1106, direction * COUNTS_PER_QUARTER) && write16(0x0415, 1);
  uint32_t t0 = micros() - 2000;         // the drive got the trigger about 2 ms before its answer reached us
  float limit = 15000.0 / rpm + 2 * accelMs + 2000, ms = 0, prevMs = 0, prevErr = 90, maxDeg = 0;
  lastMs = 0;
  delay(3);
  ok = write16(0x0415, 0) && ok;
  if (!ok) { turnOff(); return false; }

  int settled = 0, points = 0, reads = 0;
  while (settled < 3 && ms < limit) {
    ms = (micros() - t0) / 1000.0 + 2;   // the position is sampled about 2 ms after we start asking
    uint16_t bus = 0;
    if (!read32(0x4016, pos) || (!trace && ++reads % 4 == 0 && !read16(0x4006, bus))) {
      Serial.println("Lost contact during the move");
      turnOff();
      return false;
    }
    float deg = (pos - start) * DEG * direction, err = fabsf(90 - deg);
    if (trace && points < 60) { traceMs[points] = ms; traceDeg[points++] = deg; }
    maxDeg = max(maxDeg, deg);
    busMax = max(busMax, bus);
    if (bus > BUS_LIMIT || deg > 110 || deg < -20) {
      turnOff();
      Serial.printf("STOPPED: angle %.1f deg, bus %.1f V. Go back to gentler settings.\n", deg, busMax / 10.0);
      return false;
    }
    const float WINDOW = TOLERANCE * DEG;
    if (err <= WINDOW) {
      // estimate when it crossed into the window, between the previous reading and this one
      if (settled == 0) lastMs = prevErr > err ? prevMs + (ms - prevMs) * (prevErr - WINDOW) / (prevErr - err) : ms;
      settled++;
    } else settled = 0;
    prevMs = ms;
    prevErr = err;
  }
  if (settled >= 3) {                    // let it finish settling, then measure the angle
    delay(150);
    uint16_t bus;
    read32(0x4016, pos);
    if (read16(0x4006, bus)) busMax = max(busMax, bus);
  }
  lastOver = max(0.0f, maxDeg - 90);
  for (int i = 0; i < points; i++) Serial.printf("  %5.1f ms  %6.2f deg\n", traceMs[i], traceDeg[i]);
  Serial.printf("%s: turned %.2f degrees (wanted %d), within 0.7 deg after about %.0f ms, overshoot %.2f deg, highest bus %.1f V\n",
                settled >= 3 ? "DONE" : "DID NOT ARRIVE", (pos - start) * DEG, direction * 90, lastMs, lastOver, busMax / 10.0);
  if (settled < 3) { status(); turnOff(); return false; }
  return true;
}

void repeatTurns(int n) {
  float sum = 0, slowest = 0, over = 0;
  int count = 0;
  busMax = 0;
  for (int i = 0; i < 2 * n; i++) {
    if (i % 2 == 0 && Serial.available()) { Serial.println("Stopped"); break; }   // press Enter to stop
    if (!turn(i % 2 ? -1 : 1)) break;
    count++;
    sum += lastMs;
    slowest = max(slowest, lastMs);
    over = max(over, lastOver);
  }
  if (count) Serial.printf("SUMMARY of %d turns: average %.1f ms, slowest %.1f ms, worst overshoot %.2f deg   "
                           "[stiff %u, accel %u, torque %u, ff %u, tff %u]\n",
                           count, sum / count, slowest, over, stiffness, accelMs, torquePercent, speedFf, torqueFf);
}

void setup() {
  Serial.begin(115200);
  Serial1.begin(115200, SERIAL_8N1, RX_PIN, TX_PIN);
  delay(1500);
  Serial.println("\nOne-servo 90 degree test. Commands: status, on, off, +90, -90, speed <rpm>, accel <ms>, torque <%>, stiff <n>, ff <%>, tff <%>, repeat <n>, trace, scan, blink, loop");
  if (write16(0x0411, 0)) Serial.println("Motor off");
  status();
}

void loop() {
  if (!Serial.available()) return;
  String s = Serial.readStringUntil('\n');
  s.trim();
  if (s == "status") status();
  else if ((s == "scan" || s == "blink" || s == "loop") && servoOn) Serial.println("Type 'off' first");
  else if (s == "scan") scan();
  else if (s == "blink") blink();
  else if (s == "loop") loopTest();
  else if (s == "on") turnOn();
  else if (s == "off") turnOff();
  else if (s == "+90") { busMax = 0; turn(1); }
  else if (s == "-90") { busMax = 0; turn(-1); }
  else if (s == "trace") { busMax = 0; turn(1, true); }
  else if (s.startsWith("stiff ")) {
    stiffness = constrain(s.substring(6).toInt(), 1, 22);
    if (servoOn && !setStiffness()) turnOff();
    Serial.printf("Stiffness %u\n", stiffness);
  }
  else if (s.startsWith("ff ") || s.startsWith("tff ")) {
    if (s[0] == 'f') speedFf = constrain(s.substring(3).toInt(), 0, 100);
    else torqueFf = constrain(s.substring(4).toInt(), 0, 50);
    if (servoOn && !setFeedforward()) turnOff();
    Serial.printf("Feedforward: speed %u %%, torque %u %%\n", speedFf, torqueFf);
  }
  else if (s.startsWith("speed ") || s.startsWith("accel ")) {
    int v = s.substring(6).toInt();
    if (s[0] == 's') rpm = constrain(v, 10, 3000);
    else accelMs = constrain(v, 3, 1000);
    if (servoOn && !setSpeed()) turnOff();
    Serial.printf("Speed limit %u rpm, accel %u ms per 1000 rpm\n", rpm, accelMs);
  } else if (s.startsWith("torque ")) {
    torquePercent = constrain(s.substring(7).toInt(), 10, 150);
    if (servoOn && !setTorque()) turnOff();
    Serial.printf("Torque limit %u %% of rated\n", torquePercent);
  } else if (s.startsWith("repeat ")) {
    int n = constrain(s.substring(7).toInt(), 1, 50);
    repeatTurns(n);
  } else if (s.length()) Serial.println("Commands: status, on, off, +90, -90, speed <rpm>, accel <ms>, torque <%>, stiff <n>, ff <%>, tff <%>, repeat <n>, trace, scan, blink, loop");
}
