import Foundation

extension DXF {
    /// A way the pieces near a value text could be one dimension, before any scale is known.
    struct RebuildCandidate {
        enum Shape {
            /// A span of a dimension line, from the end at `start` to the end at `end`, measured
            /// along `unit` from `origin`.
            case linear(origin: Point2, unit: Point2, start: Double, end: Double)
            /// A diameter or radius: the two points of its definition (the centre and a point on
            /// the circle for a radius).
            case radial(kind: DimensionType, first: Point2, second: Point2)
        }

        /// An entity a dimension is built from and what it is to the dimension.
        struct Part {
            var entity: Int
            var role: DXF.Dimension.Rebuilt.Role

            /// `parts` with one part for each entity, in ascending order of entity.
            ///
            /// One entity can be chosen for more than one part: a polyline drawn as the dimension
            /// line and an extension line, or the strokes of an open arrowhead, which meet the
            /// dimension line and are also the mark at its end. It has the part that comes first in
            /// `Role.precedence`.
            static func resolving(_ parts: [Part]) -> [Part] {
                var chosen: [Int: DXF.Dimension.Rebuilt.Role] = [:]
                for part in parts {
                    if let held = chosen[part.entity], held.precedence <= part.role.precedence {
                        continue
                    }
                    chosen[part.entity] = part.role
                }
                return chosen.sorted { $0.key < $1.key }.map {
                    Part(entity: $0.key, role: $0.value)
                }
            }
        }

        var text: Int
        /// The length the geometry gives in drawing units.
        var length: Double
        /// How far the geometry is from the text: nearer wins when two explain the value.
        var cost: Double
        /// Names the geometry of a radial candidate, so two texts do not take the same one.
        var key: [Int]
        /// The entities the geometry is made of, each with the part the rebuilder took it for.
        var parts: [Part]
        var shape: Shape

        /// The ends of a span of a dimension line, or `nil` for a diameter or a radius.
        var span: (DXF.Point2, DXF.Point2)? {
            guard case .linear(let origin, let unit, let start, let end) = shape else { return nil }
            return (
                DXF.Point2(origin.x + unit.x * start, origin.y + unit.y * start),
                DXF.Point2(origin.x + unit.x * end, origin.y + unit.y * end)
            )
        }

        /// Whether `other` is the same geometry: the same span, or the same circle and line.
        func isSameGeometry(as other: RebuildCandidate, within tolerance: Double) -> Bool {
            if let a = span, let b = other.span {
                return (a.0.distance(to: b.0) <= tolerance && a.1.distance(to: b.1) <= tolerance)
                    || (a.0.distance(to: b.1) <= tolerance && a.1.distance(to: b.0) <= tolerance)
            }
            return span == nil && other.span == nil && key == other.key
        }
    }
}

extension DXF.Dimension.Rebuilt.Role {
    /// Where the part comes in the order that settles an entity chosen for more than one: the
    /// value text, its copies, then what is drawn as the dimension line, a mark at its end, an
    /// extension line, and the circle.
    ///
    /// The mark comes before the extension line because a stroke of an open arrowhead meets the
    /// dimension line as an extension line does, and is the arrowhead.
    var precedence: Int {
        switch self {
        case .valueText: return 0
        case .valueTextCopy: return 1
        case .dimensionLine: return 2
        case .endMark: return 3
        case .extensionLine: return 4
        case .circle: return 5
        }
    }
}
