import pdf.Document
import pdf.Font
import pdf.Layout
import pdf.Pdf
import pdf.RocFont
import pdf.Theme

## Letter spacing of text styles (ISO 32000-2:2020, §9.3.2) in body text,
## title, headings, an inline role, table cells, and furniture. The heading
## levels 1 and 2 have equal text, size, and width, and only level 1 has
## spacing, so they must not share their line breaks. The first column has equal
## text with two spacings, so its cells must not share their widths. `references` adds page
## references, which lay the document out along their own path.
## `scripts/check_text_spacing.py` compares the glyph positions.
## The 2/20 pair is the linear scale pair.
TextSpacing :: [].{
	Error : [Accepted(Str), InvalidScale, Rejected(Str)]
	Stats : { bytes : List(U8), work : List(U64) }

	evidence : { count : U64, references : Bool } -> Try(Stats, Error)
	evidence = |{ count, references }| {
		if count == 0 or count > 100 {
			return Err(InvalidScale)
		}
		{ prepared, report } = Pdf.prepare_with_report(document(count, references), { options: options(theme) }) ? |error| Rejected(Str.inspect(error))
		bytes = Pdf.to_bytes_prepared(prepared) ? |error| Rejected(Str.inspect(error))
		Ok({ bytes, work: [count, report.facts.pages.len(), rejections(count, references)?, bytes.len()] })
	}
}

rejections : U64, Bool -> Try(U64, TextSpacing.Error)
rejections = |count, references| {
	zero = (count % 1).to_i64_wrap()
	close = Layout.Unit.points(-40 + zero)
	examined : List((Theme, Str))
	examined = [
		({ body: { letter_spacing: close } }, "theme.body.letter_spacing"),
		({ title: { letter_spacing: close } }, "theme.title.letter_spacing"),
		({ headings: { all: { letter_spacing: close } } }, "theme.headings.all.letter_spacing"),
		({ headings: { h1: Own({ letter_spacing: close }) } }, "theme.headings.h1.letter_spacing"),
		({ inline: { strong: { letter_spacing: Own(close) } } }, "theme.inline.strong.letter_spacing"),
		({ ..theme, furniture: Own({ size: 8, leading: 12, letter_spacing: close }) }, "theme.furniture.letter_spacing"),
		({ headings: { h6: Own({ letter_spacing: Layout.Unit.points(2_000_000 + zero) }) } }, "theme.headings.h6.letter_spacing"),
	]
	for (rejected_theme, path) in examined {
		match Pdf.to_bytes_with(document(1, references), options(rejected_theme)) {
			Err(InvalidDocument({ diagnostics: [{ feature: Feature("text.letter_spacing"), details, .. }], truncation: Complete, .. })) if details == [path] => {}
			_ => return Err(Accepted(path))
		}
	}

	# The advanced shaper has the same rule, and joined scripts take no spacing.
	match Pdf.to_bytes_with(document(1, False), options({ latin_shaping: InterLatin, body: { letter_spacing: close } })) {
		Err(InvalidDocument({ diagnostics: [{ feature: Feature("text.letter_spacing"), .. }], .. })) => {}
		_ => return Err(Accepted("InterLatin"))
	}
	_ = Pdf.to_bytes_with(document(1, False), options({ ..theme, latin_shaping: InterLatin })) ? |error| Rejected(Str.inspect(error))
	registered = Font.Registry.empty.register({ bytes: RocFont.inter_regular.bytes(), registration: { provision: BuiltIn, scripts: ["Latn"] }, limits: Font.ValidationLimits.default }) ? |_| Rejected("font")
	arabic = Pdf.Options.{ fonts: RegisteredWith({ registry: registered.registry, families: RocFont.families }), theme: { international_text: ArabicLatin, font_selection: Policy(registered.policy), body: { letter_spacing: Layout.Unit.points(1 + zero) } } }
	match Pdf.to_bytes_with(document(1, False), arabic) {
		Err(InvalidDocument({ diagnostics: [{ feature: Feature("text.letter_spacing"), details: ["theme.body.letter_spacing"], .. }], .. })) => {}
		_ => return Err(Accepted("ArabicLatin"))
	}
	Ok(examined.len() + 2)
}

options : Theme -> Pdf.Options
options = |selected| {
	fonts: Families(RocFont.families),
	page_size: Custom({ width: 300, height: 400 }),
	profile: Archive,
	theme: { ..selected, page_margin: { top: 40, bottom: 40, left: 40, right: 40 } },
}

theme : Theme
theme = {
	body: { size: 10, leading: 14, letter_spacing: 0.25 },
	furniture: Own({ size: 8, leading: 12, letter_spacing: 1.5 }),
	headings: { h1: Own({ size: 16, leading: 20, letter_spacing: 2 }), h2: Own({ size: 16, leading: 20 }) },
	inline: { strong: { letter_spacing: Own(1) } },
	title: { size: 24, leading: 28, letter_spacing: -0.75 },
}

document : U64, Bool -> Document
document = |count, references| {
	line = "Winter count of all small birds"
	number = |name, value| Pdf.row([Pdf.header_cell(Row, [name]), Pdf.cell([Pdf.text(value)])])
	var $contents = List.with_capacity(5 * count + 1).append(Pdf.title("Garden report"))
	var $index = 0
	while $index < count {
		$contents = $contents
			.append(if (references and $index == 0) Pdf.destination_heading({ level: 1, name: "count", text: line }) else Pdf.heading(1, line))
			.append(Pdf.heading(2, line))
			.append(Pdf.rich_paragraph([Pdf.text("Body text and "), Pdf.strong([Pdf.text("strong text")]), Pdf.text(" on one line.")]))
			.append(
				Pdf.table({
					caption: Pdf.caption("Birds seen"),
					columns: [{ width: Content, align: Start }, { width: Share(1), align: End }],
					header_rows: [Pdf.row([Pdf.header_cell(Column, [Pdf.text("Kind")]), Pdf.header_cell(Column, [Pdf.text("Number")])])],
					body_rows: [number(Pdf.text("Birds"), "7"), number(Pdf.strong([Pdf.text("Birds")]), "128")],
				}),
			)
		if references {
			$contents = $contents.append(Pdf.rich_paragraph([Pdf.text("See page "), Pdf.page_reference({ destination: "count", width: 24 }), Pdf.text(" again.")]))
		}
		$index = $index + 1
	}
	region = Pdf.region({ height: 14, start: [Pdf.furniture_text([Pdf.reserved_width({ width: 40, align: End, contents: [Pdf.page_number(Decimal)] })])], end: [Pdf.furniture_text([Pdf.text("Garden")])] })
	Pdf.document({ contents: $contents, language: "en-AU", title: "Text spacing" })
		.with_page_templates({ first: Pdf.first_page_template({ gap: 6, header: region }), continuation: Pdf.page_template({ gap: 6, header: region }) })
}
