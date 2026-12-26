import Fixture
import Anchors
import Overlaps
import LabelSpacing
import PathStyles

## The flow_figures family's typed cases and their dispatch, run by a fixture group app.
Cases :: [].{
	Case : [
		Report({ context : U64 }),
		Sections({ sections : U64 }),
		Labels({ count : U64 }),
		LabelFaces({ count : U64 }),
		AtomicNegatives({ context : U64 }),
		SpacedDecorations({ sections : U64 }),
		BoundDiagnostics({ context : U64 }),
		AnchoredFigures({ count : U64 }),
		AnchoredRejections,
		PathStyles({ count : U64 }),
		Overlaps({ sections : U64 }),
		LabelSpacing({ count : U64 }),
	]

	run : Case -> { bytes : List(U8), work : List(U64) }
	run = |case| {
		result = match case {
			Report({ context }) => Fixture.report(context)
			Sections({ sections }) => Fixture.sections(sections)
			Labels({ count }) => Fixture.labels(count)
			LabelFaces({ count }) => Fixture.label_faces(count)
			AtomicNegatives({ context }) => Fixture.atomic_negatives(context)
			SpacedDecorations({ sections }) => Fixture.spaced_decorations(sections)
			BoundDiagnostics({ context }) => Fixture.bound_diagnostics(context)
			AnchoredFigures({ count }) => return anchor_result(Anchors.evidence(count))
			AnchoredRejections => return anchor_result(Anchors.rejections({}))
			PathStyles({ count }) => return path_style_result(PathStyles.evidence(count))
			Overlaps({ sections }) => return overlap_result(Overlaps.evidence(sections))
			LabelSpacing({ count }) => return label_spacing_result(LabelSpacing.evidence(count))
		}
		match result {
			Ok(value) => value
			Err(_) => crash "CASE_EXECUTION_FAILED: flow_figures fixture rejected the typed case"
		}
	}
}

anchor_result : Try(Anchors.Stats, Anchors.Error) -> Anchors.Stats
anchor_result = |result| match result {
	Ok(value) => value
	Err(error) => crash "anchored-figure evidence disagrees: ${Str.inspect(error)}"
}

path_style_result : Try(PathStyles.Stats, PathStyles.Error) -> PathStyles.Stats
path_style_result = |result| match result {
	Ok(value) => value
	Err(error) => crash "path-style evidence disagrees: ${Str.inspect(error)}"
}

overlap_result : Try(Overlaps.Stats, Overlaps.Error) -> Overlaps.Stats
overlap_result = |result| match result {
	Ok(value) => value
	Err(error) => crash "decoration-overlap evidence disagrees: ${Str.inspect(error)}"
}

label_spacing_result : Try(LabelSpacing.Stats, LabelSpacing.Error) -> LabelSpacing.Stats
label_spacing_result = |result| match result {
	Ok(value) => value
	Err(error) => crash "label-spacing evidence disagrees: ${Str.inspect(error)}"
}
