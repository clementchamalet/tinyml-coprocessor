# Phase 1: INT8 TinyML model

The reference model classifies vibration windows:

```text
16 INT8 ADC samples
        │
Dense 16 × 8 + INT32 bias → ReLU → INT8 requantization
        │
Dense 8 × 4 + INT32 bias → argmax
```

The four classes correspond to different fundamental frequencies (1 to 4
cycles per window). The dataset is synthetic and deterministic, with random
phase, amplitude, DC offset and noise, so classification can be tested
realistically before connecting a real sensor.

The whole graph reduces to two GEMV operations. It therefore maps onto an RTL
core made of a reused INT8 MAC, a local weight buffer and an activation stream.
Accumulators and biases are signed 32-bit values.

## Quantization

Quantization is symmetric and signed:

```text
real ≈ scale × q,       q = clip(round(real / scale), -128, 127)
```

Weights and activations are INT8. Biases are quantized in accumulator units:
`bias_scale = activation_scale × weight_scale`. The first layer output uses a
fixed Q31 multiplier exported in `model_params.json`. The code explicitly
defines signed rounding as "nearest, half away from zero", which the RTL
testbench reproduces.

## Generating the vectors

From the repository root:

```bash
python3 -m venv .venv
source .venv/bin/activate
python -m pip install -r requirements.txt
python model/train_quantize_export.py
```

Vectors are written to `model/artifacts/`:

- `golden.npz`: dataset, quantized tensors, expected logits and labels;
- `model_params.json`: dimensions, scales and Q31 multiplier;
- `weights_*.hex`, `bias_*.hex`: memory images that load directly in RTL;
- `input_vectors.hex`, `expected_logits.hex`, `expected_labels.txt`: golden
  vectors for the co-simulation.

`train_compact_export.py` produces the compact 8 → 4 → 2 variant in
`model/artifacts_compact/`, and `export_c_header.py` turns it into
`mcu_demo/model_data.h`.

The generator deliberately depends only on NumPy. PyTorch or TFLite could later
replace the synthetic dataset with a keyword-spotting model or a calibration
based on real sensor data.
