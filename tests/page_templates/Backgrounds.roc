import pdf.Color
import pdf.Document
import pdf.Layout
import pdf.Pdf
import pdf.RocFont
import pdf.Scene

## Template backgrounds (ISO 32000-2:2020, §14.8.2.2) on the first page, a
## later page, and the opening and later pages of page scopes, each with its
## own color, under a header with a backdrop. `scripts/check_page_backgrounds.py`
## reads the paint order. The 2/20 pair is the linear scale pair.
Backgrounds :: [].{
	Error : [Accepted(Str), InvalidScale, Rejected]
	Stats : { bytes : List(U8), work : List(U64) }

	evidence : U64 -> Try(Stats, Error)
	evidence = |scopes| {
		if scopes == 0 or scopes > 100 {
			return Err(InvalidScale)
		}
		{ prepared, report } = Pdf.prepare_with_report(document(scopes), { options: options }) ? |_| Rejected
		bytes = Pdf.to_bytes_prepared(prepared) ? |_| Rejected
		Ok({ bytes, work: [scopes, report.facts.pages.len(), rejections(scopes)?, bytes.len()] })
	}
}

rejections : U64 -> Try(U64, Backgrounds.Error)
rejections = |scopes| {
	extra = (scopes % 1).to_i64_wrap()
	plain = Pdf.page_template({})
	sheet = |width, height| Scene.Drawing.empty.rectangle({ bounds: Layout.rect({ x: 0, y: 0, width: width + extra, height }), color: "#FFFFCC" })
	label = sheet(420, 300).text({ align: Start, color: "#000000", origin: Layout.point({ x: 10, y: 10 }), size: 9, text: "Draft" })
	first = |drawing| paragraphs(1).with_page_templates({ continuation: plain, first: Pdf.first_page_template({ background: Backdrop(drawing) }) })
	next = |drawing| paragraphs(1).with_page_templates({ continuation: Pdf.page_template({ background: Backdrop(drawing) }), first: Pdf.first_page_template({}) })
	scoped = |drawing| Pdf.document({ contents: [Pdf.page_scope({ page_templates: Templates({ opening: Pdf.page_template({ background: Backdrop(drawing) }), continuation: plain }) }, [Pdf.paragraph("Scoped")])], language: "en-AU", title: "Background rejection" })
	examined = [
		(first(sheet(421, 300)), "layout.template_region_overflow", "templates.first.background"),
		(first(sheet(420, 301)), "layout.template_region_overflow", "templates.first.background"),
		(next(sheet(421, 300)), "layout.template_region_overflow", "templates.continuation.background"),
		(scoped(sheet(420, 301)), "layout.template_region_overflow", "contents[0].page_templates.opening.background"),
		(first(label), "layout.furniture_drawing", "templates.first.background"),
		(first(Scene.Drawing.empty), "layout.furniture_drawing", "templates.first.background"),
	]
	for (doc, feature, path) in examined {
		rejected = match Pdf.to_bytes_with(doc, options) {
			Err(InvalidDocument({ diagnostics: [{ feature: Feature(found), details, .. }], truncation: Complete, .. })) => found == feature and details == [path]
			_ => False
		}
		if !rejected {
			return Err(Accepted(path))
		}
	}
	Ok(examined.len())
}

options : Pdf.Options
options = { fonts: Families(RocFont.families), page_size: Custom({ width: 420, height: 300 }), profile: Archive }

paragraphs : U64 -> Document
paragraphs = |count| Pdf.document({ contents: List.repeat(Pdf.paragraph("A line on the page."), count), language: "en-AU", title: "Background rejection" })

## A sheet of the whole page with a band on its left edge.
paper : Color.SourceValue -> Pdf.Backdrop
paper = |color| Backdrop(
	Scene.Drawing.empty
		.rectangle({ bounds: Layout.rect({ x: 0, y: 0, width: 420, height: 300 }), color })
		.rectangle({ bounds: Layout.rect({ x: 0, y: 0, width: 12, height: 300 }), color: "#1D3557" }),
)

document : U64 -> Document
document = |scopes| {
	header = Pdf.region({ height: 20, start: [Pdf.furniture_text([Pdf.text("Page "), Pdf.page_number(Decimal)])], backdrop: Backdrop(Scene.Drawing.empty.rectangle({ bounds: Layout.rect({ x: 0, y: 0, width: 270, height: 1 }), color: "#000000" })) })
	template = |color| Pdf.page_template({ background: paper(color), gap: 8, header })
	pair = |name| [Pdf.paragraph("${name}, first page"), Pdf.page_break, Pdf.paragraph("${name}, second page")]
	var $contents = pair("Front matter")
	var $scope = 0
	while $scope < scopes {
		$contents = $contents.append(Pdf.page_scope({ page_templates: Templates({ opening: template("#FFCCFF"), continuation: template("#CCFFCC") }) }, pair("Chapter ${($scope + 1).to_str()}")))
		$scope = $scope + 1
	}
	Pdf.document({
		contents: $contents,
		language: "en-AU",
		title: "Page backgrounds",
		page_templates: Templates({ continuation: template("#CCFFFF"), first: Pdf.first_page_template({ background: paper("#FFFFCC"), gap: 8, header }) }),
	})
}
