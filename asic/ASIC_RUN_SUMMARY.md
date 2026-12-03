# ASIC hardening summary

Reference run: `tinyml_compact6`, LibreLane 3.1.0.dev1 in
`hpretl/iic-osic-tools:latest`, SkyWater `sky130A`, `sky130_fd_sc_hd`,
40 ns clock constraint (25 MHz).

## Results

| Check | Result |
|---|---:|
| Lint / Yosys synthesis | PASS, 0 errors, 0 latches |
| Post-route STA, setup | PASS, 0 violating paths |
| Post-route STA, hold | PASS, 0 violating paths |
| Worst setup slack | **+7.8018 ns** (corner max_ss_100C_1v60) |
| Worst hold slack | **+0.1076 ns** |
| Total negative slack, setup/hold | **0 / 0 ns** |
| Magic DRC | PASS, 0 errors |
| KLayout DRC | PASS, 0 errors |
| Antenna | PASS |
| Netgen LVS | PASS |
| Power grid | PASS, 0 violations |
| GDSII | Generated in `final/gds` |
| Die area | 188,848 µm², about 0.189 mm² |
| Core area | 174,013 µm² |
| Standard cells | 10,180 |
| Estimated power | 2.628 mW |

The full flow finished with a PASS manufacturability report for antenna, LVS
and DRC. LibreLane still reports signal-quality warnings from the multi-corner
analysis (1,144 max-slew and 1 max-cap in the aggregated metrics). They are not
setup/hold violations and did not block the DRC, LVS or manufacturability
verdicts.

A local run writes its final outputs to `asic/runs/tinyml_compact6/final/`:
GDSII, LEF, DEF, netlists, JSON metrics and a PNG render. The main reports are
`56-openroad-stapostpnr/summary.rpt`,
`77-misc-reportmanufacturability/manufacturability.rpt` and `flow.log`. Run
directories are not versioned.

## Iterations

Runs `tinyml_compact2` to `tinyml_compact5` were intermediate iterations.
`tinyml_compact6` is the reference run, after pipelining the INT8
post-processing of the hidden layer.
