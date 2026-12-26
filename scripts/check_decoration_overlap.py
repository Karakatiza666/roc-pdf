#!/usr/bin/env python3
"""Check a band behind the second heading line, and that it moves no text."""

from __future__ import annotations

import argparse
from decimal import Decimal
from pathlib import Path
import re

from check_pdf_structure import ValidationError, require
from check_structure_semantics import Document, page_order
from pdf_layout import twin

ROOT = Path(__file__).resolve().parents[1]
SNAPSHOT = ROOT / "tests" / "flow_figures" / "overlap_4.pdf"

BAND = re.compile(rb"1 0 0 1 40 (\S+) cm\n/\S+ cs\n1 1 0\.6 scn\n0 (-\S+) 120 10 re\nf\n")
LINE = re.compile(rb"1 0 0 1 40 (\S+) cm\n/\S+ cs\n0 0 0 scn\nBT\n0 Tr\n/\S+ (\S+) Tf\n")
# Line two has its baseline 24 + 20 below the heading top. The band is from
# 30 to 40 below that top.
BAND_BOTTOM = 4


def number(value: bytes) -> Decimal:
    return Decimal(value.decode())


def validate_decoration_overlap_pdf(pdf: bytes, dimensions: dict[str, int]) -> None:
    document = Document(pdf)
    pages: list[int] = []
    page_order(document, int(document.get(document.root)["Pages"]), pages)
    heading = 0
    gaps: set[Decimal] = set()
    for page in pages:
        content = document.stream(int(document.get(page)["Contents"]))
        bands = [number(origin) + number(offset) for origin, offset in BAND.findall(content)]
        lines = [(number(y), size == b"20") for y, size in LINE.findall(content)]
        require(not bands or content.rindex(b" 120 10 re") < content.index(b"BT"), "a band paints over the text")
        expected = []
        for index, (y, large) in enumerate(lines):
            if not large or (index > 0 and lines[index - 1][1]):
                continue
            require(index + 1 < len(lines) and lines[index + 1] == (y - 24, True), "a heading does not have two lines")
            if index > 0:
                gaps.add(lines[index - 1][0] - y)
            if heading % 2 == 0:
                expected.append(y - 24 + BAND_BOTTOM)
            heading += 1
        require(bands == expected, f"the bands are not behind the second heading lines: {bands} != {expected}")
    require(heading == dimensions["sections"], "the heading count changed")
    require(len(gaps) == 1, f"a band moved its heading: {sorted(gaps)}")


def self_test() -> None:
    pdf = SNAPSHOT.read_bytes()
    dimensions = {"sections": 4}
    validate_decoration_overlap_pdf(pdf, dimensions)
    try:
        validate_decoration_overlap_pdf(twin(pdf, b" 120 10 re", b" 120 11 re"), dimensions)
    except ValidationError:
        print("PASS decoration overlap checker self-test")
    else:
        raise SystemExit("decoration-overlap checker accepted a missing band")


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("pdf", nargs="?", type=Path, default=SNAPSHOT)
    parser.add_argument("--sections", type=int, default=4)
    parser.add_argument("--self-test", action="store_true")
    args = parser.parse_args()
    if args.self_test:
        self_test()
        return
    validate_decoration_overlap_pdf(args.pdf.read_bytes(), {"sections": args.sections})
    print(f"PASS decoration overlap: {args.pdf}")


if __name__ == "__main__":
    main()
