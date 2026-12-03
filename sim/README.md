# Phase 2: RTL co-simulation

The `top_coprocessor` top level exposes a synchronous, single-cycle MMIO
interface:

| Address | Function |
|---:|---|
| `0x0000` | Write bit 0: start an inference |
| `0x0004` | Read status: bit 0 `busy`, bit 1 `done` |
| `0x0008` | Read the label `0..3` |
| `0x0100..0x010F` | Write the 16 INT8 activations |
| `0x1000..0x107F` | Write layer 1 weights, row-major |
| `0x1100..0x111C` | Write layer 1 biases, INT32 words |
| `0x1200..0x121F` | Write layer 2 weights, row-major |
| `0x1300..0x130C` | Write layer 2 biases, INT32 words |
| `0x2000..0x200C` | Read the INT32 logits |

For the compact 8 → 4 → 2 variant, the same ranges shrink to
`0x0100..0x0107`, `0x1000..0x101F`, `0x1100..0x110C`, `0x1200..0x1207` and
`0x1300..0x1304`.

`irq` pulses for one cycle when the argmax completes. The core performs one
multiplication per cycle and reuses the same accumulator for both layers.

## Running the simulation

Generate the Python artifacts first:

```bash
python model/train_quantize_export.py
python -m pip install -r requirements-dev.txt
make -C sim
```

The Makefile selects Verilator through Cocotb. The test loads the memories,
runs the 256 reference windows and compares labels and INT32 logits. For the
compact ASIC/FPGA topology:

```bash
python model/train_compact_export.py
make -C sim SIM_BUILD=sim_build_compact TOPLEVEL=top_tiny_tapeout GOLDEN_DIR=artifacts_compact
```

The FPGA wrapper adds the SPI mode-0 framing described in
[`fpga/README.md`](../fpga/README.md); `test_spi.py` exercises it, while the
MMIO core remains the reference for this co-simulation.
