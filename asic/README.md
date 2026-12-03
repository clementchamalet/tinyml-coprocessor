# Phase 3: SkyWater 130 nm ASIC

`config.json` sets up the LibreLane/OpenLane hardening of the compact 8 → 4 → 2
top, validated beforehand with Verilator and Yosys. The target is
`sky130A / sky130_fd_sc_hd` with a 40 ns clock (25 MHz), a conservative
placement density, CTS, OpenROAD timing repair, Magic DRC, Netgen LVS and
KLayout DRC.

## Running the flow

The Docker daemon must be running and the OSIC image must include the
SkyWater PDK:

```bash
make -C asic harden
```

The reference run used `hpretl/iic-osic-tools` under the tag
`tinyml_compact6`. It produced the GDS, LEF, DEF and sign-off reports in
`asic/runs/tinyml_compact6/`. The checked summary is in
[`ASIC_RUN_SUMMARY.md`](ASIC_RUN_SUMMARY.md).

The current top is a functional validation top with an 89-bit MMIO bus. The
`tinyml_compact6` run closes post-route timing at 40 ns with a PASS
manufacturability verdict. The max-slew and max-cap warnings are kept in the
summary for traceability; they do not affect setup/hold, DRC or LVS.
