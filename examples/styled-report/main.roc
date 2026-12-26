app [main!] {
	pdf: "../../package/main.roc",
	pf: platform "https://github.com/roc-lang/basic-cli/releases/download/0.29.0/9WyaGWRAjfxQYBS6Q1BkXR3F1mauDvLUzQDaQmLVAWWC.tar.zst",
}

import pdf.Color
import pdf.Document
import pdf.Layout
import pdf.Pdf
import pdf.RocFont
import pdf.Scene
import pdf.Theme
import pf.OsStr
import pf.Path
import pf.Stdout

## A yearly report with colored paper, spaced labels, dashed lines, and a
## mark behind the second line of its title. The garden is invented.
main! : List(OsStr) => Try({}, _)
main! = |_args| {
	options : Pdf.Options
	options = { fonts: Families(RocFont.families), profile: Archive, theme }
	bytes = Pdf.to_bytes_with(document, options) ? PdfFailed
	output : Path
	output = "styled-report.pdf"
	output.write_bytes!(bytes) ? WriteFailed
	Stdout.line!("Wrote styled-report.pdf") ? OutputFailed
	Ok({})
}

ink : Color.SourceValue
ink = "#23313A"

moss : Color.SourceValue
moss = "#5C7A4B"

straw : Color.SourceValue
straw = "#F2D272"

paper : Color.SourceValue
paper = "#FAF6EC"

quiet : Color.SourceValue
quiet = "#5D6A70"

theme : Theme
theme = {
	body: { color: ink, size: 11, leading: 17 },
	furniture: Own({ color: quiet, size: 8, leading: 11, letter_spacing: 0.4 }),
	headings: { all: { color: ink, size: 17, leading: 24, letter_spacing: -0.2 } },
	inline: { strong: { color: Themed(moss), letter_spacing: Own(1.6), scale: Percent(75) } },
	page_margin: { top: 64, bottom: 56, left: 56, right: 56 },
	table: { header_color: Themed(quiet), body_rule: Rule({ color: "#D9D2C0", width: 0.5 }) },
	title: { color: ink, size: 36, leading: 42, letter_spacing: -1 },
}

rectangle : I64, I64, I64, I64, Color.SourceValue, Scene.Drawing -> Scene.Drawing
rectangle = |x, y, width, height, color, drawing| drawing.rectangle({ bounds: Layout.rect({ x, y, width, height }), color })

line : I64, I64, I64 -> Scene.AuthorPath
line = |from, to, y| Scene.PathBuilder.start.move_to(Layout.point({ x: from, y })).line_to(Layout.point({ x: to, y })).finish()

## The background starts at the page corner, so its rule crosses the margins.
sheet : Scene.Drawing
sheet = rectangle(0, 0, 595, 842, paper, Scene.Drawing.empty)
	.path({ path: line(1, 594, 802), style: { ..Scene.solid_stroke(moss, 0.75), dash: AuthorDashed({ lengths: [6, 4] }) } })

footer = Pdf.region({ height: 12, start: [Pdf.furniture_text([Pdf.text("Willow Bank Bird Garden")])], end: [Pdf.furniture_text([Pdf.text("Page "), Pdf.page_number(Decimal), Pdf.text(" of "), Pdf.total_pages(Decimal)])] })

## The space above, the height, and the space below add up to zero: the band
## takes no space and lies behind the second line of the title.
title_mark : Document.Block
title_mark = Pdf.decoration({ drawing: rectangle(0, 0, 178, 14, straw, Scene.Drawing.empty), above: 62, below: -76, layer: Behind })

frame_style : Scene.AuthorPathStyle
frame_style = { ..Scene.solid_stroke(moss, 1), cap: RoundCap, dash: AuthorDashed({ lengths: [0.1, 3.5] }), join: RoundJoin }

## A square ring: the even-odd rule leaves its center open.
ring : I64, I64, Color.SourceValue, Scene.Drawing -> Scene.Drawing
ring = |x, y, color, drawing| drawing.path({
	path: Scene.PathBuilder.start.rectangle(Layout.rect({ x, y, width: 12, height: 12 })).rectangle(Layout.rect({ x: x + 3, y: y + 3, width: 6, height: 6 })).finish(),
	style: { ..Scene.solid_fill(color), fill_rule: EvenOdd },
})

## Birds counted in each season, one point high for each bird.
chart : Scene.Drawing
chart = {
	var $drawing = Scene.Drawing.empty.path({ path: Scene.PathBuilder.start.rectangle(Layout.rect({ x: 1, y: 1, width: 481, height: 188 })).finish(), style: frame_style })
	var $x = 28
	for (season, birds) in [("SPRING", 84), ("SUMMER", 112), ("AUTUMN", 67), ("WINTER", 41)] {
		$drawing = rectangle($x, 32, 72, birds, if (season == "SUMMER") straw else moss, $drawing)
			.text({ align: Center, color: quiet, letter_spacing: 1.4, origin: Layout.point({ x: $x + 36, y: 16 }), size: 8, text: season })
			.text({ align: Center, color: ink, letter_spacing: -0.3, origin: Layout.point({ x: $x + 36, y: 38 + birds }), size: 13, text: birds.to_str() })
		$x = $x + 86
	}
	ring(390, 132, straw, ring(390, 108, moss, $drawing))
		.text({ color: ink, origin: Layout.point({ x: 408, y: 135 }), size: 9, text: "Best season" })
		.text({ color: ink, origin: Layout.point({ x: 408, y: 111 }), size: 9, text: "Other" })
}

label : Str -> Document.Block
label = |text| Pdf.rich_paragraph([Pdf.strong([Pdf.text(text)])])

row : Str, Str, Str -> Pdf.Row
row = |name, before, now| Pdf.row([Pdf.header_cell(Row, [Pdf.text(name)]), Pdf.cell([Pdf.text(before)]), Pdf.cell([Pdf.text(now)])])

document : Document
document = Pdf.document({
	title: "The bird garden had its best year so far",
	language: "en-AU",
	contents: [
		label("YEARLY REPORT"),
		title_mark,
		Pdf.title("The bird garden had its best year so far"),
		Pdf.paragraph("Volunteers counted birds at the feeding tables on the first Sunday of each month. The numbers rose in all four seasons, and kingfishers stayed to nest for the first time."),
		Pdf.spacer(8),
		label("COUNT BY SEASON"),
		Pdf.figure({
			drawing: chart,
			alt: "Bar chart of birds counted: spring 84, summer 112, autumn 67, winter 41. Summer is the best season.",
			caption: Pdf.caption("Birds at the feeding tables, mean of three counts in each season."),
		}),
		Pdf.heading(1, "What changed"),
		Pdf.bullets(["A second pond opened in March.", "The hedge along the north path now flowers until June.", "Feeding tables stand further from the footpath."]),
		Pdf.page_break,
		label("SPECIES"),
		Pdf.heading(1, "Finches and wrens came back"),
		Pdf.table({
			caption: Pdf.caption("Nests found in each of two years"),
			columns: [{ width: Share(2), align: Start }, { width: Share(1), align: End }, { width: Share(1), align: End }],
			header_rows: [Pdf.row([Pdf.header_cell(Column, [Pdf.text("Species")]), Pdf.header_cell(Column, [Pdf.text("Last year")]), Pdf.header_cell(Column, [Pdf.text("This year")])])],
			body_rows: [row("Finch", "6", "14"), row("Wren", "3", "9"), row("Robin", "11", "12"), row("Kingfisher", "0", "1")],
		}),
		Pdf.spacer(8),
		label("NEXT YEAR"),
		Pdf.heading(1, "Three plans for the garden"),
		Pdf.bullets(["Plant reeds along the second pond.", "Count at dawn as well as at noon.", "Build a hide with room for ten visitors."]),
	],
	page_templates: Templates({
		first: Pdf.first_page_template({ background: Backdrop(sheet), footer, gap: 12 }),
		continuation: Pdf.page_template({ background: Backdrop(sheet), footer, gap: 12 }),
	}),
})
