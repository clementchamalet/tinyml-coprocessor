#!/usr/bin/env python3
"""Train and export the deterministic TinyML INT8 reference model.

The reference network is intentionally small and hardware-oriented:

    x[16] -> Dense(8, ReLU) -> Dense(4) -> argmax

The exported integer graph is:

    acc_h = dot(x_q, w1_q) + b1_q       (signed INT32)
    h_q   = requantize(acc_h)           (signed INT8, then ReLU)
    acc_o = dot(h_q, w2_q) + b2_q       (signed INT32)
    label = argmax(acc_o)

All rounding in the integer path is explicit and uses a fixed-point
requantization multiplier, so the same vectors can be consumed by the RTL
testbench in Phase 2.
"""

from __future__ import annotations

import argparse
import json
from pathlib import Path
from typing import Dict, Tuple

import numpy as np


INPUTS = 16
HIDDEN = 8
CLASSES = 4
QMAX = 127
MULT_SHIFT = 31
MULT_ROUND = 1 << (MULT_SHIFT - 1)


def generate_dataset(samples_per_class: int = 256, seed: int = 7) -> Tuple[np.ndarray, np.ndarray]:
    """Generate four repeatable vibration signatures.

    Each class is a different fundamental frequency. Amplitude, DC offset,
    phase, and noise vary per example, making this a useful small training
    problem while keeping the input representation close to an ADC window.
    """

    rng = np.random.default_rng(seed)
    t = np.arange(INPUTS, dtype=np.float32)
    examples = []
    labels = []

    for label in range(CLASSES):
        frequency = label + 1
        for _ in range(samples_per_class):
            phase = rng.uniform(-np.pi, np.pi)
            amplitude = rng.uniform(0.75, 1.15)
            offset = rng.uniform(-0.12, 0.12)
            signal = amplitude * np.sin(2.0 * np.pi * frequency * t / INPUTS + phase)
            harmonic = 0.12 * np.sin(2.0 * np.pi * 2 * frequency * t / INPUTS + phase / 2.0)
            noise = rng.normal(0.0, 0.045, size=INPUTS)
            examples.append(signal + harmonic + offset + noise)
            labels.append(label)

    x = np.asarray(examples, dtype=np.float32)
    y = np.asarray(labels, dtype=np.int64)
    order = rng.permutation(len(y))
    return x[order], y[order]


def split_dataset(x: np.ndarray, y: np.ndarray, train_fraction: float = 0.75):
    """Make a deterministic, class-balanced train/test split."""

    train_indices = []
    test_indices = []
    for label in range(CLASSES):
        indices = np.flatnonzero(y == label)
        cut = int(len(indices) * train_fraction)
        train_indices.extend(indices[:cut])
        test_indices.extend(indices[cut:])

    return (
        x[np.asarray(train_indices)],
        y[np.asarray(train_indices)],
        x[np.asarray(test_indices)],
        y[np.asarray(test_indices)],
    )


def relu(x: np.ndarray) -> np.ndarray:
    return np.maximum(x, 0.0)


def train_float(x: np.ndarray, y: np.ndarray, epochs: int = 700, seed: int = 11):
    """Train the tiny MLP with deterministic full-batch gradient descent."""

    rng = np.random.default_rng(seed)
    w1 = (rng.standard_normal((INPUTS, HIDDEN)).astype(np.float32) * 0.20)
    b1 = np.zeros(HIDDEN, dtype=np.float32)
    w2 = (rng.standard_normal((HIDDEN, CLASSES)).astype(np.float32) * 0.20)
    b2 = np.zeros(CLASSES, dtype=np.float32)
    learning_rate = 0.08

    one_hot = np.eye(CLASSES, dtype=np.float32)[y]
    for _ in range(epochs):
        z1 = x @ w1 + b1
        h = relu(z1)
        logits = h @ w2 + b2
        logits -= logits.max(axis=1, keepdims=True)
        probabilities = np.exp(logits)
        probabilities /= probabilities.sum(axis=1, keepdims=True)

        d_logits = (probabilities - one_hot) / len(x)
        d_w2 = h.T @ d_logits
        d_b2 = d_logits.sum(axis=0)
        d_h = d_logits @ w2.T
        d_z1 = d_h * (z1 > 0.0)
        d_w1 = x.T @ d_z1
        d_b1 = d_z1.sum(axis=0)

        w1 -= learning_rate * d_w1
        b1 -= learning_rate * d_b1
        w2 -= learning_rate * d_w2
        b2 -= learning_rate * d_b2

    return {"w1": w1, "b1": b1, "w2": w2, "b2": b2}


def float_predict(parameters: Dict[str, np.ndarray], x: np.ndarray) -> np.ndarray:
    hidden = relu(x @ parameters["w1"] + parameters["b1"])
    return np.argmax(hidden @ parameters["w2"] + parameters["b2"], axis=1)


def quant_scale(values: np.ndarray) -> float:
    peak = float(np.max(np.abs(values)))
    return max(peak / QMAX, 1.0 / QMAX)


def quantize(values: np.ndarray, scale: float) -> np.ndarray:
    return np.clip(np.rint(values / scale), -128, QMAX).astype(np.int8)


def fixed_multiplier(real_ratio: float) -> int:
    return int(np.clip(np.rint(real_ratio * (1 << MULT_SHIFT)), 1, (1 << 31) - 1))


def requantize(accumulator: np.ndarray, multiplier: int) -> np.ndarray:
    """Signed round-to-nearest, half-away-from-zero fixed-point multiply."""

    acc = np.asarray(accumulator, dtype=np.int64)
    magnitude = np.abs(acc) * int(multiplier)
    rounded = (magnitude + MULT_ROUND) >> MULT_SHIFT
    return np.where(acc < 0, -rounded, rounded).astype(np.int64)


def quantize_model(parameters: Dict[str, np.ndarray], x_train: np.ndarray):
    """Quantize parameters and calibrate the hidden activation scale."""

    x_scale = quant_scale(x_train)
    w1_scale = quant_scale(parameters["w1"])
    w2_scale = quant_scale(parameters["w2"])
    x_q = quantize(x_train, x_scale).astype(np.int64)
    w1_q = quantize(parameters["w1"], w1_scale).astype(np.int64)
    w2_q = quantize(parameters["w2"], w2_scale).astype(np.int64)
    b1_q = np.rint(parameters["b1"] / (x_scale * w1_scale)).astype(np.int64)

    acc_h = x_q @ w1_q + b1_q
    hidden_float = relu(acc_h.astype(np.float32) * (x_scale * w1_scale))
    h_scale = quant_scale(hidden_float)
    h_multiplier = fixed_multiplier((x_scale * w1_scale) / h_scale)

    hidden_q = requantize(acc_h, h_multiplier)
    hidden_q = np.clip(np.maximum(hidden_q, 0), 0, QMAX)
    b2_q = np.rint(parameters["b2"] / (h_scale * w2_scale)).astype(np.int64)

    quantized = {
        "x_scale": x_scale,
        "w1_scale": w1_scale,
        "h_scale": h_scale,
        "w2_scale": w2_scale,
        "w1_q": w1_q.astype(np.int8),
        "b1_q": b1_q.astype(np.int32),
        "w2_q": w2_q.astype(np.int8),
        "b2_q": b2_q.astype(np.int32),
        "hidden_multiplier": h_multiplier,
        "hidden_shift": MULT_SHIFT,
    }
    return quantized


def integer_predict(model: Dict[str, object], x: np.ndarray):
    x_q = quantize(x, float(model["x_scale"])).astype(np.int64)
    acc_h = x_q @ model["w1_q"].astype(np.int64) + model["b1_q"].astype(np.int64)
    hidden_q = requantize(acc_h, int(model["hidden_multiplier"]))
    hidden_q = np.clip(np.maximum(hidden_q, 0), 0, QMAX)
    acc_o = hidden_q @ model["w2_q"].astype(np.int64) + model["b2_q"].astype(np.int64)
    return np.argmax(acc_o, axis=1).astype(np.int64), hidden_q.astype(np.int8), acc_o.astype(np.int32)


def write_hex(path: Path, array: np.ndarray, width: int):
    """Write one signed two's-complement value per line, row-major."""

    values = np.asarray(array).reshape(-1)
    mask = (1 << width) - 1
    with path.open("w", encoding="ascii") as handle:
        for value in values:
            handle.write(f"{int(value) & mask:0{width // 4}X}\n")


def export_artifacts(out_dir: Path, x_test: np.ndarray, y_test: np.ndarray, model: Dict[str, object]):
    out_dir.mkdir(parents=True, exist_ok=True)
    labels, hidden_q, logits_q = integer_predict(model, x_test)

    metadata = {
        "architecture": f"Dense({INPUTS}, {HIDDEN}, ReLU) -> Dense({HIDDEN}, {CLASSES}) -> argmax",
        "input_shape": [INPUTS],
        "hidden_shape": [HIDDEN],
        "output_shape": [CLASSES],
        "quantization": "signed INT8 symmetric weights/activations, INT32 bias and accumulators",
        "rounding": "signed round-to-nearest, half-away-from-zero",
        "layout": {
            "w1_q": "row-major [input][hidden]",
            "w2_q": "row-major [hidden][class]",
            "vectors": "row-major [sample][feature]",
        },
        "scales": {
            "x": float(model["x_scale"]),
            "w1": float(model["w1_scale"]),
            "hidden": float(model["h_scale"]),
            "w2": float(model["w2_scale"]),
        },
        "hidden_requant_multiplier": int(model["hidden_multiplier"]),
        "hidden_requant_shift": int(model["hidden_shift"]),
        "num_test_samples": int(len(x_test)),
    }
    (out_dir / "model_params.json").write_text(json.dumps(metadata, indent=2) + "\n", encoding="utf-8")
    np.savez(
        out_dir / "golden.npz",
        x=x_test.astype(np.float32),
        x_q=quantize(x_test, float(model["x_scale"])),
        y=y_test.astype(np.int64),
        w1_q=model["w1_q"],
        b1_q=model["b1_q"],
        w2_q=model["w2_q"],
        b2_q=model["b2_q"],
        hidden_q=hidden_q,
        logits_q=logits_q,
        predicted=labels,
    )
    write_hex(out_dir / "weights_w1.hex", model["w1_q"], 8)
    write_hex(out_dir / "bias_w1.hex", model["b1_q"], 32)
    write_hex(out_dir / "weights_w2.hex", model["w2_q"], 8)
    write_hex(out_dir / "bias_w2.hex", model["b2_q"], 32)
    write_hex(out_dir / "input_vectors.hex", quantize(x_test, float(model["x_scale"])), 8)
    write_hex(out_dir / "expected_logits.hex", logits_q, 32)
    (out_dir / "expected_labels.txt").write_text("".join(f"{int(v)}\n" for v in labels), encoding="ascii")
    return labels


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--out", type=Path, default=Path(__file__).parent / "artifacts")
    parser.add_argument("--samples-per-class", type=int, default=256)
    args = parser.parse_args()

    x, y = generate_dataset(samples_per_class=args.samples_per_class)
    x_train, y_train, x_test, y_test = split_dataset(x, y)
    parameters = train_float(x_train, y_train)
    quantized = quantize_model(parameters, x_train)

    float_accuracy = float(np.mean(float_predict(parameters, x_test) == y_test))
    predicted, _, _ = integer_predict(quantized, x_test)
    integer_accuracy = float(np.mean(predicted == y_test))
    export_artifacts(args.out, x_test, y_test, quantized)

    print(f"train samples: {len(x_train)}, test samples: {len(x_test)}")
    print(f"float accuracy: {float_accuracy:.3f}")
    print(f"integer accuracy: {integer_accuracy:.3f}")
    print(f"artifacts: {args.out}")


if __name__ == "__main__":
    main()
