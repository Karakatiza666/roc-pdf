import pdf.Color
import pdf.Document
import pdf.Layout
import pdf.Pdf
import pdf.RocFont
import pdf.Scene

## Letter spacing of drawing labels (ISO 32000-2:2020, §9.3.2) in a figure, a
## figure that the page scales to one half, and a custom panel: wider, none,
## and closer, each at the start and at the end of its line.
## `scripts/check_label_spacing.py` compares the glyph positions.
## The 2/20 pair is the linear scale pair.
LabelSpacing :: [].{
	Error : [Accepted(Str), InvalidScale, Rejected(Str)]
	Stats : { bytes : List(U8), work : List(U64) }

	evidence : U64 -> Try(Stats, Error)
	evidence = |count| {
		if count == 0 or count > 100 {
			return Err(InvalidScale)
		}
		{ prepared, report } = Pdf.prepare_with_report(document(count), { options: options }) ? |error| Rejected(Str.inspect(error))
		bytes = Pdf.to_bytes_prepared(prepared) ? |error| Rejected(Str.inspect(error))
		Ok({ bytes, work: [count, report.facts.pages.len(), rejections(count)?, bytes.len()] })
	}
}

rejections : U64 -> Try(U64, LabelSpacing.Error)
rejections = |count| {
	zero = (count % 1).to_i64_wrap()
	mark = |text, letter_spacing| sheet(100).text({ origin: Layout.point({ x: 4, y: 8 }), size: 10, text, letter_spacing })
	figure = |drawing| Pdf.figure({ drawing, alt: "A mark", caption: Pdf.no_caption })
	panel = |drawing| Pdf.custom_block({ contents: [Pdf.paragraph("Panel")], name: "Panel", panel: drawing, size: { width: 100, height: 60 } })
	examined = [
		("text.letter_spacing", figure(mark("Report", Layout.Unit.points(-20 + zero)))),
		("text.letter_spacing", panel(mark("Report", Layout.Unit.points(-20 + zero)))),
		("layout.drawing_label_bounds", figure(mark("Report", Layout.Unit.points(20 + zero)))),
		("document.figure_drawing", figure(mark("Report", Layout.Unit.points(2_000_000_000 + zero)))),
		("layout.custom_block_drawing", panel(mark("Report", Layout.Unit.points(-2_000_000_000 + zero)))),
	]
	for (feature, block) in examined {
		rejected = match Pdf.to_bytes_with(document_of([Pdf.paragraph("Lead"), block]), options) {
			Err(InvalidDocument({ diagnostics: [{ feature: Feature(found), details: ["contents[1]"], .. }], truncation: Complete, .. })) => found == feature
			_ => False
		}
		if !rejected {
			return Err(Accepted(feature))
		}
	}

	# One character has no space after it, so there is nothing to reject.
	_ = Pdf.to_bytes_with(document_of([Pdf.paragraph("Lead"), figure(mark("R", Layout.Unit.points(-20 + zero)))]), options) ? |error| Rejected(Str.inspect(error))
	Ok(examined.len() + 1)
}

options : Pdf.Options
options = {
	fonts: Families(RocFont.families),
	page_size: Custom({ width: 300, height: 400 }),
	profile: Archive,
	theme: { page_margin: { top: 40, bottom: 40, left: 40, right: 40 } },
}

document_of : List(Document.Block) -> Document
document_of = |contents| Pdf.document({ contents, language: "en-AU", title: "Label spacing" })

sheet : I64 -> Scene.Drawing
sheet = |width| {
	pale : Color.SourceValue
	pale = "#EEF2F7"
	Scene.Drawing.empty.rectangle({ bounds: Layout.rect({ x: 0, y: 0, width, height: 60 }), color: pale })
}

## Two labels for each spacing: from x 10, and to 10 before the right edge.
spaced_labels : I64, I64 -> Scene.Drawing
spaced_labels = |width, scale| {
	var $drawing = sheet(width)
	var $row = 0
	for spacing in [1, 0, -1] {
		label : Scene.Label
		label = { origin: Layout.point({ x: 10, y: 4 + 18 * $row }), size: Layout.Unit.points(10), text: "Bird count", letter_spacing: Layout.Unit.points(spacing * scale) }
		$drawing = $drawing
			.text(label)
			.text_in({ role: Strong, label: { ..label, align: End, origin: Layout.point({ x: width - 10, y: 4 + 18 * $row }) } })
		$row = $row + 1
	}
	$drawing
}

document : U64 -> Document
document = |count| {
	var $contents = List.with_capacity(3 * count)
	var $index = 0
	while $index < count {
		$contents = $contents
			.append(Pdf.figure({ drawing: spaced_labels(220, 1), alt: "Labels with three spacings", caption: Pdf.no_caption }))
			.append(Pdf.figure({ drawing: spaced_labels(440, 2), alt: "The labels at half size", caption: Pdf.no_caption, fit: ScaleToFit({ minimum_percent: 50 }) }))
			.append(Pdf.custom_block({ contents: [Pdf.paragraph("Panel")], name: "Panel", panel: spaced_labels(220, 1), size: { width: 220, height: 80 } }))
		$index = $index + 1
	}
	document_of($contents)
}
