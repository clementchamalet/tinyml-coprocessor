# Phase 4: Tang Nano 9K

The default target is the Tang Nano 9K (GW1NR-LV9QN88PC6/I5, 27 MHz clock).
The compact 8 → 4 → 2 core is driven through an SPI mode-0 bridge:

```text
write32 = 01 addr[15:0] data[31:0]
read32  = 02 addr[15:0] data[31:0] returned on MISO
```

MMIO addresses are listed in [`sim/README.md`](../sim/README.md).
`tangnano9k.cst` assigns pins 25 to 28 of header J5 to SCK, MOSI, MISO and CS.
Connect the MCU and FPGA grounds and check logic levels before wiring.

## RTL check

```bash
make -C fpga check
```

This runs a Yosys check of the top. It does not replace place and route. The
complete open-source flow is also available:

```bash
python -m pip install apycula
make -C fpga bitstream \
  NEXTPNR=/path/to/nextpnr-himbaechel
```

The reference build produced [tinyml_tangnano9k.fs](./tinyml_tangnano9k.fs),
with an estimated maximum frequency of 111.21 MHz for a 27 MHz constraint. It
uses about 30.5 % of the LUT4s, 17.1 % of the flip-flops and 4.7 % of the IOBs.
The build writes a detailed report to `fpga/build/nextpnr_report.json`; the
summary is in [`FPGA_BUILD_SUMMARY.md`](FPGA_BUILD_SUMMARY.md).

To program the board, install `openFPGALoader` and run:

```bash
openFPGALoader -b tangnano9k fpga/tinyml_tangnano9k.fs
```

The bitstream has not yet been tested on a physical board.
