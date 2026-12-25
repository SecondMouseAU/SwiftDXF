import Foundation

extension DXF {
    /// Dimensions rebuilt from the loose pieces of a drawing: value texts, dimension lines,
    /// extension lines, and the marks at the ends of a dimension line.
    ///
    /// Made by ``Drawing/rebuildingDimensions(_:)``. A drawing from a Jw_cad export, a vector PDF
    /// or a scan holds a dimension as separate pieces, with nothing that says which belong
    /// together or at what scale they were drawn. The rebuild starts from each value text, finds
    /// the dimension line beside it and the ends it spans, and infers the scale from the values
    /// against the drawn lengths. It is an inference: every dimension says what it was built from,
    /// and a value text it could not explain is a warning when a dimension line is beside it or a
    /// dimension was rebuilt on its layer.
    ///
    /// A linear dimension's ``Dimension/defPoint2`` and ``Dimension/defPoint3`` are out along its
    /// extension lines, as far from the dimension line as their far ends: where the measured
    /// feature is, less any gap the drawing leaves. An end keeps its arrow point, on the dimension
    /// line, where no extension line square to the dimension line reaches more than the value
    /// text's height from it, where it is not clear which side the line comes from, or where its
    /// far end is at another dimension line. Both keep theirs where moving them would change what
    /// they measure. The README lists the conditions and their limits. ``Dimension/defPoint`` and
    /// ``Dimension/measurement`` are the dimension line's either way. A diameter or radius has its
    /// two definition points as a `DIMENSION` does.
    public struct DimensionRebuild: Sendable {
        /// The rebuilt dimensions, in the order of their value texts in the drawing.
        ///
        /// Each has ``Dimension/rebuilt`` set, its text as written in ``Dimension/textOverride``,
        /// the length the geometry gives in ``Dimension/measurement``, and the scale as
        /// ``DimensionStyle/Variables/linearScale``, so that
        /// ``Drawing/displayedMeasurement(of:)`` is the value the text states.
        public var dimensions: [Dimension]
        /// The scale found for each layer group that has value texts, and what supports it.
        public var scales: [ScaleEstimate]
        /// What the rebuild could not do, or did that deserves a second look.
        public var warnings: [Warning]

        public init(
            dimensions: [Dimension] = [], scales: [ScaleEstimate] = [], warnings: [Warning] = []
        ) {
            self.dimensions = dimensions
            self.scales = scales
            self.warnings = warnings
        }

        /// What the rebuild may be told.
        public struct Options: Equatable, Sendable {
            /// A scale to use for every layer group, instead of inferring one.
            ///
            /// The real value per drawn unit, so `80` for a drawing at 1:80. Anything but a
            /// positive number is none.
            public var scale: Double?
            /// How far apart two pieces may be and still meet, in drawing units.
            ///
            /// A length may differ from the stated value by twice that, times the scale, as well as
            /// by the rounding of the value. `nil`, a number that is not positive, and one above
            /// 1e12 take 3% of the height of the value texts.
            public var tolerance: Double?
            /// Which pieces may belong to a value text.
            public var pieceLayers: PieceLayers
            /// How the drawing writes numbers, or `nil` to read a comma every way it can be read.
            ///
            /// A Jw_cad export writes `10,439` for ten thousand four hundred and thirty-nine: say
            /// ``DimensionText/NumberConvention/commaSeparatesThousands`` and it is read as 10439
            /// and never as 10.439, whatever the geometry would bear out. `nil` reads `1,829` as
            /// 1.829 and as 1829 and lets the geometry choose, which is right while the scale is
            /// not in doubt and a guess where it is.
            public var numbers: DimensionText.NumberConvention?

            /// The layers the pieces of one dimension are on.
            public enum PieceLayers: Equatable, Sendable {
                /// The layer of the value text, as for an exploded dimension, a Jw_cad export, and
                /// a PDF, which has one layer.
                case sameAsText
                /// Any layer.
                case any
            }

            public init(
                scale: Double? = nil, tolerance: Double? = nil,
                pieceLayers: PieceLayers = .sameAsText,
                numbers: DimensionText.NumberConvention? = nil
            ) {
                self.scale = scale
                self.tolerance = tolerance
                self.pieceLayers = pieceLayers
                self.numbers = numbers
            }
        }

        /// The scale of one layer group: the one that explains the most values.
        public struct ScaleEstimate: Equatable, Sendable {
            /// The layer group: the group of a Jw_cad layer name (`0` for `0-E`), otherwise the
            /// layer name.
            public var group: String
            /// The real value per drawn unit, `80` for a drawing at 1:80.
            public var scale: Double
            /// The value texts this scale explains.
            ///
            /// Only a value that is ten units of its last place counts: `5` fits many scales.
            public var supporting: Int
            /// The value texts of the group that have a dimension line beside them and that count,
            /// but that this scale does not explain.
            public var contradicting: Int

            public init(group: String, scale: Double, supporting: Int, contradicting: Int) {
                self.group = group
                self.scale = scale
                self.supporting = supporting
                self.contradicting = contradicting
            }
        }

        /// Why a value text was not rebuilt.
        public enum Reason: Equatable, Sendable {
            /// No dimension line, circle or arc at the stated distance.
            case noMatch
            /// Too few values in its layer group to infer a scale.
            case noScale
            /// An angle, which is not rebuilt.
            case angular
            /// A unit other than millimetres.
            case unit
            /// More than one number in the text.
            case severalNumbers
            /// A number written in a way that is not read, such as `1.2.3`.
            case unreadable
        }

        /// What the rebuild could not do, or did that deserves a second look.
        public enum Warning: Equatable, Sendable, CustomStringConvertible {
            /// A value text that no dimension explains.
            case valueNotExplained(text: String, identity: Identity, reason: Reason)
            /// The layer groups do not agree on the scale. Each keeps its own; none is averaged.
            case scalesDisagree([ScaleEstimate])
            /// A diameter or radius symbol that the geometry does not bear out, or a radius symbol
            /// on a straight dimension. The dimension is the kind the geometry gives.
            case symbolDisagrees(text: String, identity: Identity, geometry: DimensionType)

            public var description: String {
                switch self {
                case .valueNotExplained(let text, let identity, let reason):
                    return "value \(text) (\(identity)) is not explained: \(reason)"
                case .scalesDisagree(let scales):
                    let list = scales.map { "\($0.group): 1:\($0.scale)" }.joined(separator: ", ")
                    return "the layer groups disagree on the scale (\(list))"
                case .symbolDisagrees(let text, let identity, let geometry):
                    return "the symbol of \(text) (\(identity)) disagrees with its geometry, "
                        + "a \(geometry) dimension"
                }
            }
        }

        /// The drawing with the rebuilt dimensions added after its entities.
        ///
        /// The pieces they were built from stay, and each dimension's ``Dimension/rebuilt`` names
        /// them. The new entities have identities `REBUILT:n`, numbered on from any the drawing
        /// already holds, and the drawing's other parallel arrays are kept.
        public func applied(to drawing: Drawing) -> Drawing {
            var out = drawing
            let identities = drawing.identities.count == drawing.entities.count
            let lineTypes = drawing.entityLineTypes.count == drawing.entities.count
            let scales = drawing.entityLineTypeScales.count == drawing.entities.count
            let texts = drawing.textContents.count == drawing.entities.count
            let before = drawing.entities.count
            var newIdentities = (0..<before).map { drawing.identity(ofEntityAt: $0) }
            out.entities = drawing.entities + dimensions.map { .dimension($0) }
            let held =
                newIdentities.compactMap {
                    $0.locator.hasPrefix("REBUILT:")
                        ? Int($0.locator.dropFirst("REBUILT:".count)) : nil
                }.max().map { $0 + 1 } ?? 0
            for n in dimensions.indices {
                newIdentities.append(Identity(locator: "REBUILT:\(held + n)"))
            }
            if identities { out.identities = newIdentities }
            if lineTypes {
                out.entityLineTypes = drawing.entityLineTypes + dimensions.map { _ in nil }
            }
            if scales {
                out.entityLineTypeScales =
                    drawing.entityLineTypeScales + dimensions.map { _ in nil }
            }
            if texts { out.textContents = drawing.textContents + dimensions.map { _ in nil } }
            out.counts.dimension += dimensions.count
            return out
        }
    }
}

extension DXF.Dimension {
    /// What a dimension was rebuilt from; see ``DXF/DimensionRebuild``.
    public struct Rebuilt: Equatable, Sendable {
        /// The identities of the entities it was built from, each once: the value text, then
        /// copies of it stored at the same place, then, for a linear dimension, the dimension line
        /// pieces, extension lines and end marks in the order they come in the drawing, or, for a
        /// diameter or radius, its line and then the circle or arc.
        ///
        /// Read ``roles`` for what each is: the order says only that the value text is first.
        public var pieces: [DXF.Identity]
        /// What each of ``pieces`` is to the dimension: `roles[i]` is the role of `pieces[i]`.
        ///
        /// The rebuilder chose each piece as one of these, so a role is not worked out again from
        /// the geometry. A `Rebuilt` made by ``DXF/Drawing/rebuildingDimensions(_:)`` has as many
        /// roles as pieces; one made with ``init(pieces:scale:roles:)`` and no roles has none.
        /// The initializer does not check that the counts agree: pair the two only when they do.
        public var roles: [Role]
        /// The real value per drawn unit the value was explained at.
        public var scale: Double

        /// What a piece is to the dimension rebuilt from it.
        ///
        /// The cases are named as SwiftJWW's `RecoveredDimension.Role` names them, ``valueText``,
        /// ``valueTextCopy``, ``dimensionLine`` and ``extensionLine``, with ``endMark`` for its
        /// `arrowPoint`. ``circle`` has none there, since a JWW's dimensions are rebuilt as linear
        /// only. The rules that choose the pieces differ; see the README.
        public enum Role: String, Sendable, Hashable, CaseIterable {
            /// The value text.
            case valueText
            /// A copy of the value text, stored again at the same place.
            case valueTextCopy
            /// A line along the dimension line, or for a diameter or radius the line across the
            /// circle or from its centre.
            case dimensionLine
            /// A line that meets the dimension line at an end, at more than about 17 degrees to it,
            /// and is not part of an end mark.
            case extensionLine
            /// A mark at an end of the dimension line: a `POINT`, a dot, an arrowhead or a tick,
            /// of one entity or several.
            case endMark
            /// The circle or arc a diameter or radius measures.
            case circle
        }

        public init(pieces: [DXF.Identity], scale: Double, roles: [Role] = []) {
            self.pieces = pieces
            self.scale = scale
            self.roles = roles
        }
    }
}
