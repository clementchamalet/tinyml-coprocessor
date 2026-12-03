#!/usr/bin/env python3
"""Export the Tiny Tapeout-oriented 8 -> 4 -> 2 reference variant.

The algorithm and fixed-point rules are shared with train_quantize_export.py;
only the tensor dimensions and artifact directory are changed.
"""

from pathlib import Path

import train_quantize_export as reference


def main() -> None:
    reference.INPUTS = 8
    reference.HIDDEN = 4
    reference.CLASSES = 2

    x, y = reference.generate_dataset(samples_per_class=256, seed=17)
    x_train, y_train, x_test, y_test = reference.split_dataset(x, y)
    parameters = reference.train_float(x_train, y_train, epochs=700, seed=19)
    quantized = reference.quantize_model(parameters, x_train)
    float_accuracy = (reference.float_predict(parameters, x_test) == y_test).mean()
    integer_labels, _, _ = reference.integer_predict(quantized, x_test)
    integer_accuracy = (integer_labels == y_test).mean()

    out_dir = Path(__file__).parent / "artifacts_compact"
    reference.export_artifacts(out_dir, x_test, y_test, quantized)
    print(f"compact architecture: Dense(8, 4, ReLU) -> Dense(4, 2) -> argmax")
    print(f"train samples: {len(x_train)}, test samples: {len(x_test)}")
    print(f"float accuracy: {float_accuracy:.3f}")
    print(f"integer accuracy: {integer_accuracy:.3f}")
    print(f"artifacts: {out_dir}")


if __name__ == "__main__":
    main()
