import pdf.Color
import pdf.Document
import pdf.Layout
import pdf.Pdf
import pdf.RocFont
import pdf.Scene

## Path line styles and fill rules (ISO 32000-2:2020, §8.4.3 and §8.5.3) in
## each place that takes a drawing: a figure, a decoration, a custom panel,
## and a region backdrop. `scripts/check_path_styles.py` reads the operators.
## The 2/20 pair is the linear scale pair.
PathStyles :: [].{
	Error : [Disagrees(Str), InvalidScale, Rejected]
	Stats : { bytes : List(U8), work : List(U64) }

	evidence : U64 -> Try(Stats, Error)
	evidence = |count| {
		if count == 0 or count > 100 {
			return Err(InvalidScale)
		}
		{ prepared, report } = Pdf.prepare_with_report(document(count), { options: options }) ? |_| Rejected
		bytes = Pdf.to_bytes_prepared(prepared) ? |_| Rejected
		Ok({ bytes, work: [count, report.facts.pages.len(), rejected_dashes(count)?, bytes.len()] })
	}
}

rejected_dashes : U64 -> Try(U64, PathStyles.Error)
rejected_dashes = |count| {
	zero = (count % 1).to_i64_wrap()
	invalid : List(Scene.AuthorDash)
	invalid = [
		{ lengths: [] },
		{ lengths: [Layout.Unit.points(3 + zero), -1] },
		{ lengths: [3, 2], phase: Layout.Unit.points(-1 + zero) },
		{ lengths: [0, Layout.Unit.points(zero)] },
	]
	var $rejections = 0
	for dash in invalid {
		mark = Scene.Drawing.empty.rectangle({ bounds: Layout.rect({ x: 0, y: 0, width: 40, height: 10 }), color: ink }).path({ path: line(2, 38), style: { ..Scene.solid_stroke(ink, 1), dash: AuthorDashed(dash) } })
		region = Pdf.region({ height: 20, backdrop: Backdrop(mark) })
		body = Pdf.document({ contents: [Pdf.paragraph("Body")], language: "en-AU", title: "Dash rejection" })
		placed = [
			(Pdf.figure({ drawing: mark, alt: "A mark", caption: Pdf.no_caption }), "contents[1].drawing.commands[1]"),
			(Pdf.decoration({ drawing: mark }), "contents[1].drawing.commands[1]"),
			(Pdf.custom_block({ contents: [Pdf.paragraph("Panel")], name: "Panel", panel: mark, size: { width: 100, height: 40 } }), "contents[1].panel.commands[1]"),
		]
		for (block, path) in placed {
			doc = Pdf.document({ contents: [Pdf.paragraph("Lead"), block, Pdf.paragraph("Body")], language: "en-AU", title: "Dash rejection" })
			if !rejects(doc, path) {
				return Err(Disagrees(path))
			}
			$rejections = $rejections + 1
		}
		if !rejects(body.with_page_templates(templates(region)), "templates.first.header.backdrop.commands[1]") {
			return Err(Disagrees("backdrop"))
		}
		$rejections = $rejections + 1
	}
	Ok($rejections)
}

rejects : Document, Str -> Bool
rejects = |doc, path| match Pdf.to_bytes_with(doc, options) {
	Err(InvalidDocument({ diagnostics: [{ feature: Feature("drawing.dash"), details, .. }], truncation: Complete, .. })) => details == [path]
	_ => False
}

options : Pdf.Options
options = { fonts: Families(RocFont.families), profile: Archive }

ink : Color.SourceValue
ink = "#1D3557"

line : I64, I64 -> Scene.AuthorPath
line = |from, to| Scene.PathBuilder.start.move_to(Layout.point({ x: from, y: 2 })).line_to(Layout.point({ x: to, y: 2 })).finish()

dashed : Scene.AuthorPathStyle
dashed = { ..Scene.solid_stroke(ink, 0.75), cap: RoundCap, dash: AuthorDashed({ lengths: [2.25, 1.5] }), join: RoundJoin }

## An inner square removed from an outer one by the even-odd rule, whatever
## the direction of either.
ring : I64 -> Scene.AuthorPath
ring = |x| Scene.PathBuilder.start.rectangle(Layout.rect({ x, y: 8, width: 24, height: 24 })).rectangle(Layout.rect({ x: x + 6, y: 14, width: 12, height: 12 })).finish()

frame : I64, I64 -> Scene.AuthorPath
frame = |width, height| Scene.PathBuilder.start.rectangle(Layout.rect({ x: 1, y: 1, width: width - 2, height: height - 2 })).finish()

plan : Scene.Drawing
plan = Scene.Drawing.empty
	.path({ path: frame(120, 40), style: dashed })
	.path({ path: ring(10), style: { ..Scene.solid_fill(ink), fill_rule: EvenOdd } })
	.path({ path: ring(50), style: { fill: AuthorSolidFill("#D8E2DC"), fill_rule: EvenOdd, stroke: AuthorSolidStroke({ color: ink, width: 1 }) } })

templates : Pdf.Region -> { continuation : Pdf.PageTemplate, first : Pdf.FirstPageTemplate }
templates = |header| { continuation: Pdf.page_template({ gap: 12, header }), first: Pdf.first_page_template({ gap: 12, header }) }

document : U64 -> Document
document = |count| {
	header = Pdf.region({ height: 6, backdrop: Backdrop(Scene.Drawing.empty.path({ path: line(1, 440), style: { ..Scene.solid_stroke(ink, 1), cap: ProjectingSquareCap, dash: AuthorDashed({ lengths: [4, 2, 1], phase: 1 }), join: BevelJoin } })) })
	var $contents = List.with_capacity(4 * count)
	var $index = 0
	while $index < count {
		number = ($index + 1).to_str()
		$contents = $contents
			.append(Pdf.decoration({ drawing: Scene.Drawing.empty.path({ path: line(1, 440), style: dashed }) }))
			.append(Pdf.paragraph("Plan ${number}"))
			.append(Pdf.figure({ drawing: plan, alt: "Plan ${number}: two square rings in a dashed frame.", caption: Pdf.no_caption }))
			.append(Pdf.custom_block({ contents: [Pdf.paragraph("Note ${number}")], inset: 8, name: "Note", panel: Scene.Drawing.empty.path({ path: frame(200, 40), style: dashed }), size: { width: 200, height: 40 } }))
		$index = $index + 1
	}
	Pdf.document({ contents: $contents, language: "en-AU", title: "Path styles", page_templates: Templates(templates(header)) })
}
