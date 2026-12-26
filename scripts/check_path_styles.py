#!/usr/bin/env python3
"""Check authored line styles and fill rules in the painted page content."""

from __future__ import annotations

import argparse
from pathlib import Path
import re

from check_pdf_structure import ValidationError, require
from check_structure_semantics import Document, page_order
from pdf_layout import twin

ROOT = Path(__file__).resolve().parents[1]
SNAPSHOT = ROOT / "tests" / "flow_figures" / "path_styles_2.pdf"

# ISO 32000-2:2020, 8.4.3: width, cap, join, miter limit and dash precede the
# path; 8.5.3: the painting operator carries the fill rule.
STROKE = re.compile(rb"([0-9.]+) w\n([0-9]) J\n([0-9]) j\n[0-9.]+ M\n(\[[^\]]*\] [0-9.]+ d)\n")
EVEN_ODD = re.compile(rb"^(f\*|B\*)$", re.M)

DASHED = (b"0.75", b"1", b"1", b"[2.25 1.5] 0 d")
SOLID = (b"1", b"0", b"0", b"[] 0 d")
BACKDROP = (b"1", b"2", b"2", b"[4 2 1] 1 d")


def validate_path_styles_pdf(pdf: bytes, dimensions: dict[str, int]) -> None:
    document = Document(pdf)
    pages: list[int] = []
    page_order(document, int(document.get(document.root)["Pages"]), pages)
    strokes: list[tuple[bytes, ...]] = []
    fills: list[bytes] = []
    for page in pages:
        content = document.stream(int(document.get(page)["Contents"]))
        found = STROKE.findall(content)
        require(found[:1] == [BACKDROP], "the page does not start with its dashed backdrop")
        strokes.extend(found[1:])
        fills.extend(EVEN_ODD.findall(content))
    count = dimensions["sections"]
    require(strokes.count(DASHED) == 3 * count, "a figure, decoration or panel lost its dashed style")
    require(strokes.count(SOLID) == count, "a solid stroke after a dashed one kept the dash")
    require(len(strokes) == 4 * count, "an unexpected stroke style was painted")
    require(sorted(fills) == [b"B*"] * count + [b"f*"] * count, "an even-odd ring changed its fill rule")


def self_test() -> None:
    pdf = SNAPSHOT.read_bytes()
    dimensions = {"sections": 2}
    validate_path_styles_pdf(pdf, dimensions)
    for old, new in ((b"[2.25 1.5] 0 d", b"[] 0 d"), (b"\nf*\n", b"\nf\n"), (b"\n1 J\n", b"\n0 J\n")):
        try:
            validate_path_styles_pdf(twin(pdf, old, new), dimensions)
        except ValidationError:
            continue
        raise SystemExit(f"path-style checker accepted {new!r} for {old!r}")
    print("PASS path style checker self-test")


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("pdf", nargs="?", type=Path, default=SNAPSHOT)
    parser.add_argument("--sections", type=int, default=2)
    parser.add_argument("--self-test", action="store_true")
    args = parser.parse_args()
    if args.self_test:
        self_test()
        return
    validate_path_styles_pdf(args.pdf.read_bytes(), {"sections": args.sections})
    print(f"PASS path styles: {args.pdf}")


if __name__ == "__main__":
    main()
