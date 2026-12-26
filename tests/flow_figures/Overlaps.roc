import pdf.Color
import pdf.Document
import pdf.Layout
import pdf.Pdf
import pdf.RocFont
import pdf.Scene

## Decorations that overlap the next block by more than their own height.
## Every second section has a band behind the second line of its heading: its
## space adds up to zero, so no text moves.
## `scripts/check_decoration_overlap.py` compares the band and the baselines.
## The 4/40 pair is the linear scale pair.
Overlaps :: [].{
	Error : [Accepted(Str), InvalidScale, Refused(Str), Rejected]
	Stats : { bytes : List(U8), work : List(U64) }

	evidence : U64 -> Try(Stats, Error)
	evidence = |sections| {
		if sections == 0 or sections > 100 {
			return Err(InvalidScale)
		}
		{ prepared, report } = Pdf.prepare_with_report(document(sections), { options: options }) ? |_| Rejected
		bytes = Pdf.to_bytes_prepared(prepared) ? |_| Rejected
		Ok({ bytes, work: [sections, report.facts.pages.len(), followed_blocks(sections)?, rejections(sections)?, bytes.len()] })
	}
}

## A band without height above each kind of block that starts a page unit.
followed_blocks : U64 -> Try(U64, Overlaps.Error)
followed_blocks = |sections| {
	zero = (sections % 1).to_i64_wrap()
	drop = Pdf.decoration({ drawing: band(100), above: 5, below: Layout.Unit.points(zero - 15) })
	blocks = [
		("paragraph", Pdf.paragraph("Body")),
		("list", Pdf.bullets(["First", "Second"])),
		("figure", Pdf.figure({ drawing: band(100), alt: "A band", caption: Pdf.caption("A band") })),
		("table", Pdf.table({ caption: Pdf.caption("Counts"), columns: [{ width: Content, align: Start }], header_rows: [Pdf.row([Pdf.header_cell(Column, [Pdf.text("Count")])])], body_rows: [Pdf.row([Pdf.cell([Pdf.text("12")])])] })),
		("custom block", Pdf.custom_block({ contents: [Pdf.paragraph("Panel")], name: "Panel", size: { width: 100, height: 40 } })),
		("source block", Pdf.source_block({ text: "a = 1\nb = 2" })),
		("callout", Pdf.callout({ name: "Note", contents: [Pdf.paragraph("Note")] })),
	]
	for (name, block) in blocks {
		_ = Pdf.to_bytes_with(document_of([Pdf.paragraph("Lead"), drop, drop, block]), options) ? |_| Refused(name)
	}
	Ok(blocks.len())
}

rejections : U64 -> Try(U64, Overlaps.Error)
rejections = |sections| {
	zero = (sections % 1).to_i64_wrap()
	examined = [(30, -41), (0, -11), (-1, 1)]
	for (above, below) in examined {
		result = Pdf.to_bytes_with(document_of([Pdf.decoration({ drawing: band(100), above: Layout.Unit.points(above + zero), below: Layout.Unit.points(below) }), Pdf.paragraph("Body")]), options)
		rejected = match result {
			Err(InvalidDocument({ diagnostics: [{ feature: Feature("layout.decoration_drawing"), details: ["contents[0]"], .. }], truncation: Complete, .. })) => True
			_ => False
		}
		if !rejected {
			return Err(Accepted("above ${above.to_str()}, below ${below.to_str()}"))
		}
	}
	Ok(examined.len())
}

options : Pdf.Options
options = {
	fonts: Families(RocFont.families),
	page_size: Custom({ width: 300, height: 400 }),
	profile: Archive,
	theme: { headings: { all: { size: 20, leading: 24 } }, page_margin: { top: 40, bottom: 40, left: 40, right: 40 } },
}

document_of : List(Document.Block) -> Document
document_of = |contents| Pdf.document({ contents, language: "en-AU", title: "Decoration overlap" })

## Ten points high.
band : I64 -> Scene.Drawing
band = |width| {
	yellow : Color.SourceValue
	yellow = "#FFFF99"
	Scene.Drawing.empty.rectangle({ bounds: Layout.rect({ x: 0, y: 0, width, height: 10 }), color: yellow })
}

document : U64 -> Document
document = |sections| {
	var $contents = List.with_capacity(3 * sections)
	var $section = 0
	while $section < sections {
		if $section % 2 == 0 {
			# Line two starts 24 below the heading top. The band starts 6 lower.
			$contents = $contents.append(Pdf.decoration({ drawing: band(120), above: 30, below: -40, layer: Behind }))
		}
		$contents = $contents
			.append(Pdf.heading(1, "Section ${($section + 1).to_str()} has a heading on two lines"))
			.append(Pdf.paragraph("The text after the heading."))
		$section = $section + 1
	}
	document_of($contents)
}
