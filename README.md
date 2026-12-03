# TinyML INT8 Coprocessor

A small hardware/software co-design project: a quantized neural network, the
RTL coprocessor that runs it, a bit-exact co-simulation, an ASIC hardened on
the SkyWater 130 nm open PDK, and an FPGA demonstration driven over SPI by an
ESP32.

![Final ASIC layout of the compact coprocessor on SkyWater sky130A](docs/layout.jpg)

*Routed layout of `top_tiny_tapeout` (0.189 mm², 10,180 standard cells),
metal 1 to metal 4, rendered from the final GDSII.*

## What it does

The reference model classifies 16-sample vibration windows into four classes:

```text
16 INT8 ADC samples
        │
Dense 16 × 8 + INT32 bias → ReLU → INT8 requantization
        │
Dense 8 × 4 + INT32 bias → argmax
```

The integer graph reduces to two matrix-vector products, so the hardware is a
single sequential INT8 MAC reused for both layers, with local weight and
activation buffers. A compact 8 → 4 → 2 variant sized for a
[Tiny Tapeout](https://tinytapeout.com)-class die is used for the ASIC and
FPGA targets.

## Status

| Phase | Content | Status |
|---|---|---|
| 1. Model | Deterministic NumPy training, INT8/INT32 integer path, NPZ/JSON/HEX golden vectors | Done |
| 2. RTL and co-simulation | INT8 MAC, buffers, Dense/ReLU/argmax core, MMIO interface, IRQ, SPI mode-0 bridge | Done: 256/256 (full) and 128/128 (compact) vectors bit-exact under Verilator |
| 3. ASIC | LibreLane flow on `sky130A` / `sky130_fd_sc_hd` at 25 MHz | Done: setup/hold, Magic and KLayout DRC, antenna, LVS and power grid all pass |
| 4. FPGA | Tang Nano 9K top, pin constraints, open-source bitstream, ESP32 host firmware | Bitstream built (Fmax ≈ 111 MHz for a 27 MHz constraint); not yet tested on a board |

Key ASIC results are in [asic/ASIC_RUN_SUMMARY.md](asic/ASIC_RUN_SUMMARY.md)
and FPGA results in [fpga/FPGA_BUILD_SUMMARY.md](fpga/FPGA_BUILD_SUMMARY.md).

## Repository layout

| Path | Content |
|---|---|
| [`model/`](model/README.md) | Reference model, quantization and golden-vector export |
| [`rtl/`](rtl) | Verilog sources of the coprocessor |
| [`sim/`](sim/README.md) | Cocotb + Verilator testbenches and the MMIO register map |
| [`asic/`](asic/README.md) | LibreLane configuration and ASIC run summary |
| [`fpga/`](fpga/README.md) | Tang Nano 9K top, constraints, build flow and bitstream |
| [`mcu_demo/`](mcu_demo/README.md) | ESP32 Arduino sketch that drives the FPGA over SPI |

## Requirements

| Phase | Main dependencies |
|---|---|
| Model | Python 3.10+, NumPy |
| RTL and simulation | Verilator 5+, Cocotb 2.x, GNU Make |
| ASIC | Docker, LibreLane/OpenLane 2, SkyWater `sky130A` PDK (bundled in `hpretl/iic-osic-tools`) |
| FPGA | Yosys, nextpnr-himbaechel, Apycula, openFPGALoader |
| MCU demo | Arduino CLI or Arduino IDE with ESP32 support |

## Quick start

Generate the reference model and golden vectors (NumPy only):

```bash
python3 -m venv .venv
source .venv/bin/activate
python -m pip install -r requirements.txt
python model/train_quantize_export.py
python model/train_compact_export.py
python model/export_c_header.py
```

Outputs are written to `model/artifacts/` (full model) and
`model/artifacts_compact/` (compact model used by the ASIC and FPGA). The
`golden.npz` file is the source of truth for the cycle-accurate testbench.

Run the RTL co-simulation:

```bash
python -m pip install -r requirements-dev.txt
make -C sim
make -C sim SIM_BUILD=sim_build_compact TOPLEVEL=top_tiny_tapeout GOLDEN_DIR=artifacts_compact
```

Harden the ASIC (requires Docker) and build the FPGA bitstream:

```bash
make -C asic harden
make -C fpga bitstream
```

Generated files (model artifacts, simulation builds, ASIC runs, FPGA build
directory) are not versioned.

## License

Released under the [Apache License 2.0](LICENSE).
