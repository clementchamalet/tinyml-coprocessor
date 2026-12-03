# MCU host demo

`spi_demo.ino` targets an ESP32 running Arduino with a simple analog sensor on
`GPIO34`. It normalizes eight samples to INT8, loads the compact model
parameters over SPI, starts an inference and waits for the FPGA's latched IRQ.

Generate the C model first:

```bash
python model/export_c_header.py
```

Wire `SCK/MOSI/MISO/CS` on the ESP32 to the four FPGA header pins listed in
`fpga/tangnano9k.cst`, with a common ground and compatible logic levels.
