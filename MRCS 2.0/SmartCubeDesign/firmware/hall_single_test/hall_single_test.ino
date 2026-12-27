// MRCS smart cube - test for ONE US1881 Hall sensor on GPIO1.
// Prints a line and changes the board's LED every time the sensor switches.
// Board: "ESP32S3 Dev Module", USB CDC On Boot: Enabled. Serial Monitor: 115200 baud.
//
// Wiring (writing on the sensor facing you, legs down):
//   left leg -> 5V      middle leg -> GND      right leg -> GPIO1
//
// The sensor remembers the last pole it saw:
//   south pole at the writing side -> SOUTH (pin LOW,  green LED)
//   north pole at the writing side -> NORTH (pin HIGH, blue LED)
// It keeps its state when the magnet goes away, so it only switches when the OTHER pole arrives.
//
// Serial commands: r = set the counter to 0, s = show the state now

#include <Arduino.h>

const uint8_t SENSOR_PIN = 13;
const uint8_t LED_PIN = 48;          // colour LED on most ESP32-S3 Super Minis; harmless if yours has none

int state;
uint32_t switches = 0;
uint32_t lastSwitch = 0;
bool hinted = false;

const char *poleName(int s) { return s == LOW ? "SOUTH" : "NORTH"; }

void showLed(int s) {
  if (s == LOW) rgbLedWrite(LED_PIN, 0, 25, 0);
  else rgbLedWrite(LED_PIN, 0, 0, 25);
}

void setup() {
  Serial.begin(115200);
  pinMode(SENSOR_PIN, INPUT_PULLUP);   // the sensor can only pull the pin low, so the ESP32 pulls it high
  delay(1500);                         // time for the USB serial port to connect
  state = digitalRead(SENSOR_PIN);
  lastSwitch = millis();
  showLed(state);
  Serial.println("\nOne-sensor test, GPIO1. Turn the magnets slowly.");
  Serial.printf("Start: %s\n", poleName(state));
}

void loop() {
  uint32_t now = millis();
  int s = digitalRead(SENSOR_PIN);

  if (s != state) {
    switches++;
    Serial.printf("SWITCH #%lu   %s -> %s   (%lu ms after the last one)\n", (unsigned long)switches,
                  poleName(state), poleName(s), (unsigned long)(now - lastSwitch));
    state = s;
    lastSwitch = now;
    showLed(state);
  }

  if (switches == 0 && !hinted && now > 20000) {
    hinted = true;
    Serial.println("No switch yet. Move the magnets closer, check they go N S N S, and check the 5V / GND / GPIO1 wires.");
  }

  if (Serial.available()) {
    char c = Serial.read();
    if (c == 'r') { switches = 0; Serial.println("Counter set to 0"); }
    if (c == 's') Serial.printf("Now: %s, %lu switches\n", poleName(state), (unsigned long)switches);
  }
}
