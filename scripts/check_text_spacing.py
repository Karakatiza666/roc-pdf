#!/usr/bin/env python3
"""Compare the glyph positions of text styles with their letter spacing."""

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
SNAPSHOT = ROOT / "tests" / "rich_inline" / "text_spacing_2.pdf"

RUN = re.compile(rb"1 0 0 1 (\S+) (\S+) cm\n/\S+ cs\n[^\n]+ scn\n(BT\n0 Tr\n/(\S+) (\S+) Tf\n.*?ET\n)", re.DOTALL)
# The spacing of each text size, in thousandths of a point. At 16 pt the
# headings of level 1 and 2 alternate. At 10 pt strong text has its own.
TITLE, HEADING, BODY, FURNITURE = b"24", b"16", b"10", b"8"
TITLE_SPACING, WIDE, NONE, BODY_SPACING, STRONG, FURNITURE_SPACING = -750, 2000, 0, 250, 1000, 1500
RIGHT_EDGE = 260_000
CELL_PADDING = 4_000
# Thousandths of a point: the font widths have a step of 0.001 em, and a
# position a step of 0.001 pt.
ROUNDING = 13


class Run:
    def __init__(self, x: Fraction, y: Fraction, size: bytes, glyphs: list[tuple[int, Fraction]], advances: dict[int, int]) -> None:
        self.y, self.size, self.count = y, size, len(glyphs)
        self.cids = [cid for cid, _ in glyphs]
        nominal = [Fraction(advances[cid]) * int(size) for cid in self.cids]
        self.gaps = [after - before - width for (_, before), (_, after), width in zip(glyphs, glyphs[1:], nominal)]
        self.end = x + glyphs[-1][1] + nominal[-1]

    def spaced(self, spacing: int) -> bool:
        return all(abs(gap - spacing) <= ROUNDING for gap in self.gaps)


def runs(document: Document) -> list[Run]:
    pages: list[int] = []
    page_order(document, int(document.get(document.root)["Pages"]), pages)
    found = []
    for page in pages:
        record = document.get(page)
        fonts = record["Resources"]["Font"]
        content = document.stream(int(record["Contents"]))
        for x, y, text, font, size in RUN.findall(content):
            advances = widths(document, int(fonts[font.decode()]))
            glyphs = [(cid, position) for _, cid, position, _ in glyph_positions(text, {font: advances})]
            found.append(Run(Fraction(x.decode()) * 1000, Fraction(y.decode()), size, glyphs, advances))
    return found


def validate_text_spacing_pdf(pdf: bytes, dimensions: dict[str, int]) -> None:
    found = runs(Document(pdf))
    count = dimensions["count"]
    title = [run for run in found if run.size == TITLE]
    require(len(title) == 1 and title[0].spaced(TITLE_SPACING), "the title does not have its negative spacing")

    # Equal headings: level 1 has spacing and level 2 has none, so level 1
    # breaks after fewer characters.
    lines = [run for run in found if run.size == HEADING]
    wide = [run for run in lines if run.spaced(WIDE)]
    plain = [run for run in lines if run.spaced(NONE)]
    require(len(wide) + len(plain) == len(lines) and len(wide) >= 2 * count and len(plain) == 2 * count, f"heading lines: {len(wide)} spaced, {len(plain)} plain, {len(lines)} in all")
    require(wide[0].count < plain[0].count and wide[0].cids == plain[0].cids[: wide[0].count], "letter spacing did not move the line break of a heading")
    require(all(run.end <= RIGHT_EDGE for run in lines), "a heading line is wider than the page frame")

    body = [run for run in found if run.size == BODY]
    strong = [run for run in body if run.count > 1 and run.spaced(STRONG)]
    regular = [run for run in body if run.count == 1 or run.spaced(BODY_SPACING)]
    require(len(strong) == 2 * count and len(strong) + len(regular) == len(body), "a body run does not have the spacing of its style")

    # End cells keep the space after their last character, and line up.
    cells = [run for run in regular if abs(run.end + BODY_SPACING - (RIGHT_EDGE - CELL_PADDING)) <= ROUNDING]
    require(len(cells) == 3 * count, f"{len(cells)} table cells end at their column edge")

    # A furniture line ends at its last character.
    furniture = [run for run in found if run.size == FURNITURE and run.count > 2]
    require(len(furniture) == dimensions["pages"] and all(run.spaced(FURNITURE_SPACING) for run in furniture), "a header does not have its spacing")
    require(all(abs(run.end - RIGHT_EDGE) <= ROUNDING for run in furniture), "a header does not end at the page frame")
    numbers = [run for run in found if run.size == FURNITURE and run.count <= 2]
    require(len(numbers) == dimensions["pages"] and all(abs(run.end - 80_000) <= ROUNDING for run in numbers), "a page number does not end at its reserved width")


def self_test() -> None:
    pdf = SNAPSHOT.read_bytes()
    dimensions = {"count": 2, "pages": page_count(pdf)}
    validate_text_spacing_pdf(pdf, dimensions)
    try:
        validate_text_spacing_pdf(twin(pdf, b" 8 Tf\n[<", b" 8 Tf\n[-999 <"), dimensions)
    except ValidationError:
        print("PASS text spacing checker self-test")
    else:
        raise SystemExit("text-spacing checker accepted a moved header")


def page_count(pdf: bytes) -> int:
    document = Document(pdf)
    pages: list[int] = []
    page_order(document, int(document.get(document.root)["Pages"]), pages)
    return len(pages)


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("pdf", nargs="?", type=Path, default=SNAPSHOT)
    parser.add_argument("--count", type=int, default=2)
    parser.add_argument("--self-test", action="store_true")
    args = parser.parse_args()
    if args.self_test:
        self_test()
        return
    pdf = args.pdf.read_bytes()
    validate_text_spacing_pdf(pdf, {"count": args.count, "pages": page_count(pdf)})
    print(f"PASS text spacing: {args.pdf}")


if __name__ == "__main__":
    main()
