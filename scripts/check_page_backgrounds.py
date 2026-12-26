#!/usr/bin/env python3
"""Check that each template background is the first paint of its page."""

from __future__ import annotations

import argparse
from pathlib import Path
import re

from check_pdf_structure import ValidationError, require
from check_structure_semantics import Document, page_order
from pdf_layout import twin

ROOT = Path(__file__).resolve().parents[1]
SNAPSHOT = ROOT / "tests" / "page_templates" / "backgrounds_2.pdf"

# ISO 32000-2:2020, 14.8.2.2: the first marked content of a page is its
# Background artifact, from the page corner over the whole page.
ARTIFACT = re.compile(rb"/Artifact <</Type /([A-Za-z]+)[^\n]*BDC\n")
SHEET = re.compile(rb"1 0 0 1 (\S+ \S+) cm\n/\S+ cs\n(\S+ \S+ \S+) scn\n(\S+ \S+ \S+ \S+) re\nf\n")
FRONT = [b"1 1 0.8", b"0.8 1 1"]
SCOPE = [b"1 0.8 1", b"0.8 1 0.8"]


def validate_page_backgrounds_pdf(pdf: bytes, dimensions: dict[str, int]) -> None:
    document = Document(pdf)
    pages: list[int] = []
    page_order(document, int(document.get(document.root)["Pages"]), pages)
    colors = []
    for page in pages:
        content = document.stream(int(document.get(page)["Contents"]))
        kinds = ARTIFACT.findall(content)
        require(kinds.count(b"Background") == 1 and kinds[0] == b"Background", "a page does not have one background as its first artifact")
        first = ARTIFACT.search(content)
        require(first is not None and b"BDC" not in content[: first.start()], "page content comes before the background")
        sheet = SHEET.search(content)
        require(sheet is not None and sheet.start() > first.start(), "the background paints no sheet")
        require(sheet.group(1) == b"0 0" and sheet.group(3) == b"0 0 420 300", "the background does not start at the page corner and fill the page")
        colors.append(sheet.group(2))
    require(colors == FRONT + SCOPE * dimensions["scopes"], "a page has the background of another template")


def self_test() -> None:
    pdf = SNAPSHOT.read_bytes()
    dimensions = {"scopes": 2}
    validate_page_backgrounds_pdf(pdf, dimensions)
    for old, new in ((b"0.8 1 1 scn", b"0.8 1 0.8 scn"), (b"0 0 420 300 re", b"9 9 420 300 re"), (b"/Type /Background", b"/Type /Layout")):
        try:
            validate_page_backgrounds_pdf(twin(pdf, old, new), dimensions)
        except ValidationError:
            continue
        raise SystemExit(f"page-background checker accepted {new!r} for {old!r}")
    print("PASS page background checker self-test")


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("pdf", nargs="?", type=Path, default=SNAPSHOT)
    parser.add_argument("--scopes", type=int, default=2)
    parser.add_argument("--self-test", action="store_true")
    args = parser.parse_args()
    if args.self_test:
        self_test()
        return
    validate_page_backgrounds_pdf(args.pdf.read_bytes(), {"scopes": args.scopes})
    print(f"PASS page backgrounds: {args.pdf}")


if __name__ == "__main__":
    main()
