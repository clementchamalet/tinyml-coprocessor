# FPGA build summary

## Results

- Target: Tang Nano 9K, `GW1NR-LV9QN88PC6/I5`
- Synthesis: Yosys `synth_gowin`, 0 CHECK issues
- Place and route: `nextpnr-himbaechel` + Apycula, PASS
- Constrained frequency: 27 MHz
- Estimated maximum frequency: 111.21 MHz
- LUT4: 2,638 / 8,640 (about 30.5 %)
- DFF: 1,108 / 6,480 (about 17.1 %)
- IOB: 13 / 276 (about 4.7 %)
- ALU: 654 / 6,480 (about 10.1 %)
- MULT18x18: 4 / 20 (20 %)
- Bitstream: `fpga/tinyml_tangnano9k.fs`
- SHA-256: `d5afadb9d0c75e710edaa39e5ba85a73b4b555d87e2631413c18d965951b7611`

The critical path of the INT8 post-processing was pipelined over two extra
cycles per hidden neuron. The MMIO and SPI/IRQ tests remain bit-exact after
this change.

The bitstream was unpacked with Apycula to check that it is readable. It has
not yet been programmed on a physical Tang Nano 9K with `openFPGALoader`.
