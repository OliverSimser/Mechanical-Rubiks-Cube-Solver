// MRCS 2.0 – first 90 degree test of ONE A6-400RS servo over RS485 (Modbus RTU). No Bluetooth, no solver.
// Works on a regular ESP32 (board "ESP32 Dev Module") and on an ESP32-S3 ("ESP32S3 Dev Module").
// Serial Monitor: 115200 baud, line ending "New Line".
//
// Wiring (3.3 V RS485 module with automatic direction control):
//                       regular ESP32   ESP32-S3
//   module DI (or RXD)     GPIO32        GPIO41
//   module RO (or TXD)     GPIO33        GPIO42
//   module A+ -> drive CN3 pin 4,  B- -> pin 5,  GND -> pin 8
//
// The motor stays free until you type "on". It starts slow; get +90 and -90 working before speeding up.
// Commands: status, on, off, +90, -90
//   speed <rpm>    10-3000    (starts at 60)
//   accel <ms>     5-1000     time to go from 0 to 1000 rpm (starts at 200; lower = harder)
//   torque <%>     10-100     limit, % of the motor's rated torque (starts at 30)
//   repeat <n>     1-50       n times +90 then -90, and shows the highest bus voltage seen

#include <Arduino.h>

#if CONFIG_IDF_TARGET_ESP32S3
const int TX_PIN = 41, RX_PIN = 42;
#else
const int TX_PIN = 32, RX_PIN = 33;
#endif

const uint8_t STATION = 1;               // drive default (C0A.00)
const int32_t COUNTS_PER_QUARTER = 2500; // drive default C00.02 = 10000 per turn
const int32_t TOLERANCE = 20;            // counts, 0.7 degrees
uint16_t rpm = 60, accelMs = 200, torquePercent = 30;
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
    delay(3);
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

void turnOff() {
  servoOn = false;
  if (write16(0x0411, 0)) Serial.println("Motor off: the shaft is free");
  else Serial.println("COULD NOT SWITCH THE MOTOR OFF - switch off the 240 V");
}

bool setTorque() { return write16(0x0343, torquePercent * 10) && write16(0x0344, torquePercent * 10); }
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

// Returns true if the quarter turn arrived and the bus voltage stayed normal.
bool turn(int direction) {
  if (!servoOn) { Serial.println("Type 'on' first"); return false; }
  int32_t start, pos;
  if (!read32(0x4016, start)) { status(); turnOff(); return false; }
  int32_t target = start + direction * COUNTS_PER_QUARTER;
  bool ok = write32(0x1106, direction * COUNTS_PER_QUARTER) && write16(0x0415, 1);
  delay(10);
  ok = write16(0x0415, 0) && ok;
  if (!ok) { turnOff(); return false; }

  uint32_t t0 = millis(), limit = 15000UL / rpm + 2 * accelMs + 2000, arrived = 0;
  uint16_t bus;
  int settled = 0;
  pos = start;
  while (settled < 3 && millis() - t0 < limit) {
    if (!read32(0x4016, pos) || !read16(0x4006, bus)) { Serial.println("Lost contact during the move"); turnOff(); return false; }
    busMax = max(busMax, bus);
    if (bus > BUS_LIMIT) { Serial.printf("Bus voltage %.1f V is too high: stop faster runs, raise accel\n", bus / 10.0); turnOff(); return false; }
    settled = abs(pos - target) <= TOLERANCE ? settled + 1 : 0;
    if (settled == 1) arrived = millis() - t0;
  }
  Serial.printf("%s: turned %.2f degrees (wanted %d), about %lu ms, highest bus %.1f V\n", settled >= 3 ? "DONE" : "DID NOT ARRIVE",
                (pos - start) * 90.0 / COUNTS_PER_QUARTER, direction * 90,
                (unsigned long)arrived, busMax / 10.0);
  if (settled < 3) { status(); turnOff(); return false; }
  return true;
}

void setup() {
  Serial.begin(115200);
  Serial1.begin(115200, SERIAL_8N1, RX_PIN, TX_PIN);
  delay(1500);
  Serial.println("\nOne-servo 90 degree test. Commands: status, on, off, +90, -90, speed <rpm>, accel <ms>, torque <%>, repeat <n>");
  if (write16(0x0411, 0)) Serial.println("Motor off");
  status();
}

void loop() {
  if (!Serial.available()) return;
  String s = Serial.readStringUntil('\n');
  s.trim();
  if (s == "status") status();
  else if (s == "on") turnOn();
  else if (s == "off") turnOff();
  else if (s == "+90") { busMax = 0; turn(1); }
  else if (s == "-90") { busMax = 0; turn(-1); }
  else if (s.startsWith("speed ") || s.startsWith("accel ")) {
    int v = s.substring(6).toInt();
    if (s[0] == 's') rpm = constrain(v, 10, 3000);
    else accelMs = constrain(v, 5, 1000);
    if (servoOn && !setSpeed()) turnOff();
    Serial.printf("Speed limit %u rpm, accel %u ms per 1000 rpm\n", rpm, accelMs);
  } else if (s.startsWith("torque ")) {
    torquePercent = constrain(s.substring(7).toInt(), 10, 100);
    if (servoOn && !setTorque()) turnOff();
    Serial.printf("Torque limit %u %% of rated\n", torquePercent);
  } else if (s.startsWith("repeat ")) {
    int n = constrain(s.substring(7).toInt(), 1, 50);
    busMax = 0;
    for (int i = 0; i < n; i++) {
      if (Serial.available()) { Serial.println("Stopped"); break; }   // press Enter to stop
      if (!turn(1) || !turn(-1)) break;
    }
  } else if (s.length()) Serial.println("Commands: status, on, off, +90, -90, speed <rpm>, accel <ms>, torque <%>, repeat <n>");
}
