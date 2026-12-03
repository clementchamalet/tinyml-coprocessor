#include <Arduino.h>
#include <SPI.h>
#include "model_data.h"

static constexpr int FPGA_CS = 5;
static constexpr int FPGA_IRQ = 4;
static constexpr int SENSOR_PIN = 34;
static constexpr uint32_t SPI_HZ = 1000000;

static void spi_transaction(uint8_t opcode, uint16_t addr,
                            uint32_t tx, uint32_t *rx) {
  SPI.beginTransaction(SPISettings(SPI_HZ, MSBFIRST, SPI_MODE0));
  digitalWrite(FPGA_CS, LOW);
  SPI.transfer(opcode);
  SPI.transfer16(addr);
  uint32_t value = 0;
  for (int shift = 24; shift >= 0; shift -= 8) {
    uint8_t out = (tx >> shift) & 0xff;
    value = (value << 8) | SPI.transfer(out);
  }
  digitalWrite(FPGA_CS, HIGH);
  SPI.endTransaction();
  if (rx) *rx = value;
}

static void write8(uint16_t addr, int8_t value) {
  spi_transaction(0x01, addr, (uint8_t)value, nullptr);
}

static void write32(uint16_t addr, int32_t value) {
  spi_transaction(0x01, addr, (uint32_t)value, nullptr);
}

static uint32_t read32(uint16_t addr) {
  uint32_t value = 0;
  spi_transaction(0x02, addr, 0, &value);
  return value;
}

static void load_model() {
  for (int i = 0; i < TINYML_INPUTS * TINYML_HIDDEN; ++i)
    write8(0x1000 + i, tinyml_w1[i]);
  for (int i = 0; i < TINYML_HIDDEN; ++i)
    write32(0x1100 + 4 * i, tinyml_b1[i]);
  for (int i = 0; i < TINYML_HIDDEN * TINYML_CLASSES; ++i)
    write8(0x1200 + i, tinyml_w2[i]);
  for (int i = 0; i < TINYML_CLASSES; ++i)
    write32(0x1300 + 4 * i, tinyml_b2[i]);
}

static int8_t quantize_sensor(int raw) {
  float normalized = (static_cast<float>(raw) - 2048.0f) / 2048.0f;
  int q = static_cast<int>(normalized / TINYML_INPUT_SCALE + (normalized >= 0 ? 0.5f : -0.5f));
  return static_cast<int8_t>(constrain(q, -128, 127));
}

static int run_window() {
  for (int i = 0; i < TINYML_INPUTS; ++i)
    write8(0x0100 + i, quantize_sensor(analogRead(SENSOR_PIN)));
  write32(0x0000, 1);

  // IRQ is latched in the FPGA wrapper; status polling is a robust fallback.
  uint32_t status = 1;
  uint32_t start = millis();
  while (digitalRead(FPGA_IRQ) == LOW && (millis() - start) < 1000) {
    status = read32(0x0004);
    if ((status & 1u) == 0) break;
    delay(1);
  }
  return static_cast<int>(read32(0x0008) & 0x3u);
}

void setup() {
  Serial.begin(115200);
  pinMode(FPGA_CS, OUTPUT);
  digitalWrite(FPGA_CS, HIGH);
  pinMode(FPGA_IRQ, INPUT);
  SPI.begin();
  delay(50);
  load_model();
  Serial.println("TinyML FPGA coprocessor ready");
}

void loop() {
  int label = run_window();
  Serial.printf("prediction=%d irq=%d\n", label, digitalRead(FPGA_IRQ));
  delay(100);
}
