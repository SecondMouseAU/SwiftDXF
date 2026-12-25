---
type: component
title: Components index
resource: https://github.com/SecondMouseAU/SwiftDXF
tags: [index]
description: Public modules / API surfaces exposed by SwiftDXF.
timestamp: 2026-11-21
---

# Components

- **`SwiftDXF`** (library): `DXF.read(contentsOf:)` parses an ASCII DXF file into a `Sendable`
  drawing model: the DXF version, entity counts, and the model-space `DXF.Entity` cases
  (line, arc, circle, polyline, text, spline, tolerance, solid, …) with their layer, text decoded.
  `DXF.Dimension` carries rotation, style name and overrides, a computed measurement and
  `DimensionText` parts; `Drawing.identities` gives each entity its handle or position;
  `Drawing.dimensionStyles` is the `DIMSTYLE` table. Unmodelled entity types are tallied in
  `Drawing.skipped` / `skippedByLayer`. `Entity.typeName` names any case in the same spelling.
  `DXF.Spline.flattened(tolerance:)` turns a spline into polyline points.
- **Spline end tangents** (`Spline.swift`, `Reader+Entities.swift`, `Reader+Hatch.swift`,
  `Entity+Transform.swift`): `Spline.startTangent` and `endTangent` are groups 12/22/32 and
  13/23/33 of a `SPLINE`, and 12/22 and 13/23 of a `HATCH` spline edge, as written. Each is `nil`
  when absent, all zeros or not finite; `Spline.tangent(_:)` is the one place that rule is
  written, and the readers and the transform all go through it. `Spline.transformed(by:)` carries
  a spline through a `Transform` for both an entity and a hatch edge: points with `apply`,
  tangents with `applyVector` (the linear part, no offset, length not restored). Nothing in the
  package reads them: the fit-point flattening is still a uniform Catmull-Rom curve, so
  `flattened`, the curve fit and the contour layer are unchanged, and `dxfdump` does not print
  them (its digest is compared with `tools/oracle.py`, which does not either). They are for a
  consumer that interpolates the fit points (OCCTSwiftIO#137).
- **Header variables** (`HeaderVariable.swift`, `Reader+Header.swift`, `Drawing+Header.swift`,
  `HeaderScan.swift`): `Drawing.headerVariables` holds every variable of the `HEADER` section by
  name as a `DXF.HeaderVariable` (its group-coded values as written, with `value(code)`, `.integer`,
  `.real` and `point` to read them), built in one pass by `readHeaderVariables()`. The named
  properties are read from it: `version`, `codePage`, `insUnits`, `extMin`/`extMax`,
  `dimensionDefaults` (`$DIMDEC`, `$DIMZIN`, `$DIMLFAC`, `$DIMPOST`, `$DIMAUNIT`, `$DIMADEC`,
  `$DIMRND`) and
  `measurement`
  (`$MEASUREMENT`), `currentDimensionStyleName` (`$DIMSTYLE`, with `currentDimensionStyle` the
  record), `dimensionScale` (`$DIMSCALE`), `linearUnitFormat` (`$LUNITS`), `linearUnitPrecision`
  (`$LUPREC`). They are stored, like `insUnits`, so a hand-built `Drawing` sets them through `init`;
  they are not kept in step with the dictionary. `HeaderScan.swift` is the separate byte-level scan
  of `$ACADVER` and `$DWGCODEPAGE`, which runs before the file is decoded.
- **Extrusion** (`ObjectPlane.swift`, `Reader+Extrusion.swift`): an entity written in an object
  coordinate system with a `-z` normal is read as its world geometry (`Entity.transformed(by:)` with
  `ObjectPlane.mirror`; an `ELLIPSE` only reverses its parameter range). A normal that is not along z
  is read as written and reported as `Warning.extrusionNotApplied`. `tools/ocs_fixtures.py` builds
  the fixture and the `ezdxf.upright` reference values.
- **Block references** (`BlockReference.swift`, `BlockExpansion.swift`, `Transform.swift`,
  `Entity+Transform.swift`, `Reader+Blocks.swift`): `INSERT` is read into `Drawing.references` and
  `Block.references`. `DXF.read(_:options:)` with `ReadOptions(expandBlocks: true)` flattens every
  reference into the entities (nested blocks, scale, rotation, mirroring, arrays), with the
  references it came through in `Identity.via` and what it could not do in `Drawing.warnings`.
  `ReadOptions(skipPaperSpace:)` leaves out group-67 entities, which `Drawing.paperSpace` counts.
  `Drawing.expandingBlockReferences(limit:attributes:)` is the same expansion for a drawing already
  read: the non-mutating form (with the `-ing` name of `rebuildingDimensions(_:)`) of the internal mutating
  `expandBlockReferences(limit:attributes:)`, and the call `DXF.read` makes with the option, so the
  two cannot differ; its default `limit` is the one place the two million is written. Its
  warnings are appended to the returned drawing's `Drawing.warnings`, as the read option's are.
  The mutating method rebuilds the four arrays parallel to `entities` (`identities`,
  `entityLineTypes`, `entityLineTypeScales`, `textContents`) aside, and a drawing whose arrays do not line up with its
  entities keeps the positional answers for them. `ExpandingBlockReferencesTests` compares every
  stored property of the two routes.
- **Attributes** (`Attribute.swift`, `Reader+Attributes.swift`): the `ATTRIB`s that follow an
  `INSERT` with group 66 are `BlockReference.attributes` (tag, value as `TextContent`, position,
  height, rotation, layer, `AttributeFlags`, `Identity`), the `ATTDEF`s of a block are
  `Block.attributeDefinitions` (plus prompt and default); neither is in `skipped` any more. The
  reader slices a record by its `100` markers (`AcDbText`, `AcDbAttribute` or
  `AcDbAttributeDefinition`) and reads the R2018 embedded `MTEXT` after a `101` as the value.
  `ReadOptions(expandAttributes:)`, which implies `expandBlocks`, adds each visible attribute and
  each visible constant definition to the entities as `.text` (identity `via` names the reference). An attribute
  is already placed in its container's space, so expansion applies only the transform of the block
  it sits in, plus the array offset.
  `tools/attrib_oracle.py` (`--compare`) is the ezdxf reference for `dxfdump --attributes`, and
  `tools/attrib_fixtures.py` builds the fixtures.
- **Identity** (`Identity.swift`, `Block.swift`, `Tables.swift`): `Drawing.identities` holds a
  `DXF.Identity` (the file's handle plus a section-and-position locator) for each entity, index
  aligned with `entities`; `Drawing.blocks`, `layers`, `lineTypes` and `dimensionStyles` carry the
  records of `BLOCKS` and the tables with their handles. The reader that builds them is split into
  `Reader+Entities.swift`, `Reader+Sections.swift` and `Reader+Tables.swift`.
- **Hatch, leader, line types and layers** (`Hatch.swift`, `Leader.swift`, `Tables.swift`,
  `Drawing+LineTypes.swift`): `.hatch` carries the pattern name, solid flag and boundary paths
  (polyline and edge types); `.leader` the vertices, arrowhead and annotation handle. `Layer` and
  `LineType` carry the table fields, and `Drawing.effectiveLineType(ofEntityAt:)` resolves BYLAYER
  and BYBLOCK. A pattern's lengths are as written: `Drawing.lineTypeScale` is the header's
  `$LTSCALE`, `Drawing.entityLineTypeScales` and `Block.entityLineTypeScales` hold each entity's
  group 48 (parallel to `entities`, carried through block expansion unchanged by the reference),
  and `Drawing.effectiveLineTypeScale(ofEntityAt:)` is their product, each 1 when absent.
  `$CELTSCALE`, an `INSERT`'s group 48 and its geometric scale are not factors (README, *Hatches,
  leaders, line types and layers*). Read by `Reader+Hatch.swift` and `Reader+Tables.swift`.
- **Tolerances, solids, wipeouts and faces** (`Tolerance.swift`, `ToleranceFrame.swift`,
  `ToleranceText.swift`, `Solid.swift`, `Wipeout.swift`, `Face3D.swift`): `.tolerance` carries the
  insertion, direction, dimension style and string of a feature control frame, and
  `Tolerance.frames` reads the string into rows (`^J`) of boxes (`%%v`): the characteristic from the
  GDT-font letter (`gdt.shx`), two tolerance boxes with their diameter and material condition, and
  the datums in order; what it cannot map is kept as written (`.unrecognised`, `Frame.unread`).
  `.solid` is three or four corners in outline order (the file's third and fourth swapped, read in
  the object coordinate system), `.face3D` four corners with their z and the invisible edges, and
  `.wipeout` the clip boundary carried from image pixels into the world as `ezdxf` does, with its
  `clipType` (71), `isClipping` (280) and `isInverted` (290); a `SOLID` of R12 or earlier takes
  group 38 as the z of a corner that has none. The contour
  layer ignores all four with `Warning.ignoredEntities`. Read by `Reader+Tolerance.swift`,
  `Reader+Solid.swift` and `Reader+Wipeout.swift`; `tools/solid_fixtures.py` builds the fixtures and
  the `ezdxf` reference values.
- **Text** (`TextContent.swift`, `StackedText.swift`, `TextCodes.swift`, `CodePage.swift`,
  `Drawing+Text.swift`): the
  `string` of `.text` is the text as it reads. `Drawing.textContent(ofEntityAt:)` gives a
  `DXF.TextContent`: the string as written (`raw`), its `syntax` (`TEXT` or `MTEXT`), its `parts`
  and `plain` text, and its `stacks`. `%%c`, `%%d`, `%%p` and `%%nnn` are decoded in both, `%%nnn`
  through the drawing's `DXF.CodePage`
  (`Drawing.codePage`, from `$DWGCODEPAGE`), which also reads the bytes of a file that is not UTF-8,
  and `\M+nXXXX` through the multibyte page `n` names; in
  `MTEXT` the formatting codes and groups are removed and a `\S` stack is a `DXF.StackedText`
  (upper, lower, tolerance or fraction). `Drawing.textContents` and `Block.textContents` are
  parallel to the entities. `TextCodes` is the one scanner, shared with `DimensionText`;
  `tools/text_oracle.py` is the ezdxf reference for `dxfdump --texts`.
- **Dimensions** (`Dimension.swift`, `Dimension+Computed.swift`, `DimensionText.swift`,
  `DimensionStyleVariables.swift`, `Drawing+Dimensions.swift`): `Dimension` carries the stored
  `measurement` (nil when absent, zero or negative), `rotation`, `obliqueAngle`, `styleName`, the
  `blockName` (group 2) of the block holding the picture the file drew, which is in
  `Drawing.blocks` and not in `entities`, and the `styleOverrides` read from the `DSTYLE` extended
  data. `computedMeasurement` is the geometric value
  (a length, or degrees for an angular dimension: the angle on the side of its arc location);
  `Drawing.styleVariables(of:)` resolves overrides over the `DIMSTYLE` record, and
  `displayedMeasurement(of:)` applies `DIMLFAC` to a length and not to an angle. The style
  variables include `DIMAUNIT` and `DIMADEC` (`angleUnitCode`, `angleDecimalPlaces`, with
  `angleUnit: DXF.DimensionStyle.AngleUnit?` and `effectiveAngleDecimalPlaces`), which say what an
  angle is shown in, and `DIMRND` (`rounding`, group 45, as written, with `effectiveRounding` the
  step or `nil` for `0`, a negative or an unstated one): `0` is kept and not read as `nil`
  because `Variables.filling(from:)` takes the base's value for a `nil`, so an override of `0`
  could not turn a style's rounding off. Nothing in the package rounds with it. `DimensionText(_:angleUnit:)`, `Dimension.text(angleUnit:)` and
  `Drawing.text(of:)` read a typed `45°30'15"`, `50g` or `0.7854r` as degrees. `DimensionText`
  splits the override into measurement, number, angle, words, line-break and stack parts, with the
  codes decoded as in `MTEXT`; `NumberConvention.swift` says how the drawing writes a comma in a number (thousands
  separator, decimal mark, or neither), which `Dimension.text(numbers:)` and the rebuild's
  `Options(numbers:)` both take. Read by `Reader+Dimension.swift`.
- **Rebuilding dimensions** (`Sources/SwiftDXF/Rebuild/`): `Drawing.rebuildingDimensions(_:)`
  rebuilds `.dimension`s from loose pieces (`Drawing+RebuildDimensions.swift`), starting from each
  value text: `RebuildValue.swift` reads the number (a comma as a decimal mark or thousands
  separator, or as `Options(numbers:)` says), `RebuildPieces.swift` collects the texts, segments, circles and end marks,
  `RebuildLinear.swift` finds the spans of a dimension line beside a text, `RebuildRadial.swift`
  the diameters and radii, and the scale is inferred per layer group. A linear dimension's
  definition points are out along its extension lines where one is square to its end and runs to
  one side (`rise` in `RebuildLinear.swift`; the README lists the conditions). The result is a
  `DXF.DimensionRebuild` (dimensions with `Dimension.rebuilt` set, `ScaleEstimate`s, `Warning`s)
  that `applied(to:)` adds to the drawing; `dxfdump --rebuild` prints it, and
  `tools/rebuild_corpus.py` summarises a folder of drawings. `Dimension.rebuilt` (`Rebuilt`) names
  the `pieces` a dimension was built from, the value text first, and `roles` says what each is,
  index aligned: a `Rebuilt.Role` (`valueText`, `valueTextCopy`, `dimensionLine`, `extensionLine`,
  `endMark`, `circle`) that the rebuilder gives as it picks the piece. The cases are SwiftJWW's
  `RecoveredDimension.Role` (`endMark` is its `arrowPoint`; `circle` has no counterpart). A piece
  is carried as a `RebuildCandidate.Part` (entity and role) from `RebuildLinear.swift` and
  `RebuildRadial.swift` to `Drawing+RebuildDimensions.swift`, which makes the two arrays; an entity
  chosen for two roles has the first in `Role.precedence`.
- **Curve fit** (`CurveFit.swift`, `CurveFit+Fitting.swift`): `Entity.fitted(tolerance:source:)`,
  `Spline.fitted(tolerance:source:)` and `Drawing.fittedCurve(at:tolerance:)` turn one `SPLINE` or
  `ELLIPSE` into a `DXF.CurveFit` of `Contour.Segment` pieces (each stamped with the entity's
  `Identity`) plus the deviation achieved. It runs the contour layer's `SegmentExtractor`, so the
  two agree; `Contours/SplineRecognition.swift` recognises a spline that is exactly a line or arc.
- **Contour layer** (in `SwiftDXF`, `Sources/SwiftDXF/Contours/`): `drawing.contours(_:)` returns a
  `DXF.Contour.Result` of `Shape`s (a counter-clockwise outer `Loop` plus clockwise hole `Loop`s),
  leftover open `Chain`s and `Warning`s, in millimetres. `Segment` is a line or arc as chord plus
  bulge (never more than a half turn). Pieces: `SegmentExtractor` (entity to segments),
  `CurveFitter` (ellipse and spline to lines and arcs within `fitTolerance`; the circle through
  three points is `Circumcircle`), `ContourChainer`
  (grid-hash endpoint merge, loop tracing), `ContourNesting` with `LoopIndex` (even-odd island
  nesting). Pure Swift and OCCT-free: OCCT consumers belong in OCCTSwiftIO. Known limits are in the
  README (entities on a tilted plane are read as written, `INSERT` flattened only on request).
- **`dxfdump`** (executable): CLI that reads a `.dxf` and dumps its version, counts, and entities;
  `--contours` prints the contour summary as JSON; `--texts` prints each text string as it reads,
  with its stacks; `--rebuild [--scale N]` prints the dimensions rebuilt from loose pieces, the
  scales and the warnings; `--header` prints the header properties and every variable with its
  first value, for diffing against `tools/oracle.py --header` (`--against` runs `dxfdump` itself);
  `--expand`, `--expand-attributes` and `--skip-paper-space` read with those `ReadOptions`;
  `--attributes` prints the attributes and definitions, for `tools/attrib_oracle.py`. The digest has
  a `tolerances` list of the frame strings, and `tools/oracle_diff.py` compares it with
  `tools/oracle.py` over a list of drawings.
