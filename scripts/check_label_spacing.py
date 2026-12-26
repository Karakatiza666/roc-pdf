#!/usr/bin/env python3
"""Compare the glyph positions of labels with and without letter spacing."""

from __future__ import annotations

import argparse
from fractions import Fraction
from pathlib import Path
import re

from check_pdf_structure import ValidationError, require
from check_source_blocks import widths
from check_structure_semantics import Document, page_order
from pdf_layout import twin
from text_positions import glyph_positions

ROOT = Path(__file__).resolve().parents[1]
SNAPSHOT = ROOT / "tests" / "flow_figures" / "label_spacing_2.pdf"

# A label is a text object at 10 pt, or at 5 pt in the figure at half size.
LABEL = re.compile(rb"1 0 0 1 (\S+) \S+ cm\n/\S+ cs\n0 0 0 scn\n(BT\n0 Tr\n/(\S+) (10|5) Tf\n.*?ET\n)", re.DOTALL)
# Each drawing has the rows +1, 0, -1 pt, each with a start and an end label.
SPACINGS = (1000, 0, -1000)
# The page keeps thousandths of a point: one for the anchor and the glyph.
ROUNDING = Fraction(1)


def labels(document: Document) -> list[tuple[bytes, bytes, list[int], list[Fraction]]]:
    pages: list[int] = []
    page_order(document, int(document.get(document.root)["Pages"]), pages)
    found = []
    for page in pages:
        record = document.get(page)
        fonts = record["Resources"]["Font"]
        content = document.stream(int(record["Contents"]))
        for origin, text, font, size in LABEL.findall(content):
            glyphs = glyph_positions(text, {font: widths(document, int(fonts[font.decode()]))})
            start = Fraction(origin.decode()) * 1000
            found.append((font, size, [glyph[1] for glyph in glyphs], [start + glyph[2] for glyph in glyphs]))
    return found


def validate_label_spacing_pdf(pdf: bytes, dimensions: dict[str, int]) -> None:
    found = labels(Document(pdf))
    count = dimensions["count"]
    require(len(found) == 18 * count, f"the label count is {len(found)}")
    require(sum(size == b"5" for _, size, _, _ in found) == 6 * count, "the scaled figure is not at half size")
    # Rows of one drawing stay together, whatever the order of the drawings.
    for first in range(0, len(found), 6):
        drawing = found[first : first + 6]
        for side in (0, 1):
            _, size, plain_cids, plain = drawing[2 + side]
            gaps = len(plain) - 1
            require(gaps == 9, "a label does not have ten characters")
            for row, spacing in enumerate(SPACINGS):
                _, other_size, cids, positions = drawing[2 * row + side]
                require(other_size == size and cids == plain_cids, "letter spacing changed the characters of a label")
                # An end label moves left by the spacing of all its gaps.
                shift = -gaps * spacing if side else 0
                for index, (position, base) in enumerate(zip(positions, plain)):
                    expected = base + shift + index * spacing
                    require(abs(position - expected) <= ROUNDING, f"character {index} at spacing {spacing} is at {float(position)}, not {float(expected)}")


def self_test() -> None:
    pdf = SNAPSHOT.read_bytes()
    dimensions = {"count": 2}
    validate_label_spacing_pdf(pdf, dimensions)
    try:
        validate_label_spacing_pdf(twin(pdf, b" 10 Tf\n[<", b" 10 Tf\n[50 <"), dimensions)
    except ValidationError:
        print("PASS label spacing checker self-test")
    else:
        raise SystemExit("label-spacing checker accepted a moved character")


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("pdf", nargs="?", type=Path, default=SNAPSHOT)
    parser.add_argument("--count", type=int, default=2)
    parser.add_argument("--self-test", action="store_true")
    args = parser.parse_args()
    if args.self_test:
        self_test()
        return
    validate_label_spacing_pdf(args.pdf.read_bytes(), {"count": args.count})
    print(f"PASS label spacing: {args.pdf}")


if __name__ == "__main__":
    main()
