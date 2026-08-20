#!/usr/bin/env python3
"""Assert that control-sized shader cutouts contain real local color variation."""

from __future__ import annotations

import sys
from pathlib import Path

from PIL import Image


BUTTON_WIDTH = 170
BUTTON_HEIGHT = 38


def grayscale(path: Path) -> Image.Image:
    return Image.open(path).convert("L")


def classify_windows(image: Image.Image, splits: tuple[float, ...]) -> tuple[int, int, int, float]:
    pixels = image.load()
    width, height = image.size
    total = solid = missing = 0
    worst_share = 0.0

    # Exercise control-sized windows throughout the same screen-space field
    # that production carves up with its shared mask.
    for y in range(24, height - BUTTON_HEIGHT, 82):
        for x in range(24, width - BUTTON_WIDTH, 184):
            counts = [0] * (len(splits) + 1)
            for py in range(y, y + BUTTON_HEIGHT):
                for px in range(x, x + BUTTON_WIDTH):
                    value = pixels[px, py] / 255.0
                    band = next((index for index, split in enumerate(splits) if value < split), len(splits))
                    counts[band] += 1

            samples = BUTTON_WIDTH * BUTTON_HEIGHT
            shares = [count / samples for count in counts]
            dominant = max(shares)
            worst_share = max(worst_share, dominant)
            total += 1
            solid += dominant >= 0.90
            missing += sum(share >= 0.03 for share in shares) < 2

    return total, solid, missing, worst_share


def main() -> int:
    if len(sys.argv) < 3:
        print("usage: fluid-distribution-analyze.py STAGE5.png STAGE7.png...", file=sys.stderr)
        return 2

    stage5 = grayscale(Path(sys.argv[1]))
    stage5_values = list(stage5.get_flattened_data())
    middle_share = sum(8 < value < 247 for value in stage5_values) / len(stage5_values)

    selected_total = selected_solid = selected_missing = 0
    hover_total = hover_solid = hover_missing = 0
    selected_worst = hover_worst = 0.0

    for raw_path in sys.argv[2:]:
        stage7 = grayscale(Path(raw_path))
        result = classify_windows(stage7, (0.05, 0.075, 0.5375))
        selected_total += result[0]
        selected_solid += result[1]
        selected_missing += result[2]
        selected_worst = max(selected_worst, result[3])

        result = classify_windows(stage7, (0.70, 0.85))
        hover_total += result[0]
        hover_solid += result[1]
        hover_missing += result[2]
        hover_worst = max(hover_worst, result[3])

    selected_solid_share = selected_solid / selected_total
    selected_missing_share = selected_missing / selected_total
    hover_solid_share = hover_solid / hover_total
    hover_missing_share = hover_missing / hover_total

    print(
        "fluid-distribution: "
        f"continuous-field={middle_share:.3f}; "
        f"selected solid={selected_solid_share:.3f} missing={selected_missing_share:.3f} worst={selected_worst:.3f}; "
        f"hover solid={hover_solid_share:.3f} missing={hover_missing_share:.3f} worst={hover_worst:.3f}"
    )

    failures: list[str] = []
    if middle_share < 0.25:
        failures.append("equalized field collapsed into flat recoloring zones")
    if selected_solid_share > 0.05 or hover_solid_share > 0.05:
        failures.append("too many control-sized windows are at least 90% one palette band")
    if selected_missing_share > 0.35 or hover_missing_share > 0.35:
        failures.append("too many control-sized windows lack a second readable palette band")

    if failures:
        for failure in failures:
            print(f"fluid-distribution: {failure}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
