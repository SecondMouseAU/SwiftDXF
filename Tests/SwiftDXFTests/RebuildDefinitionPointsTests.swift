import Foundation
import Testing

@testable import SwiftDXF

/// Where a rebuilt linear dimension's definition points go: out along its extension lines, or the
/// arrow points where there is no extension line to follow (SwiftDXF#59).
///
/// Each test of an end that keeps its arrow point has an end that moves beside it, so that it
/// fails both without the move and without the condition it is about. The value texts are 2.5
/// high, so a length may be 0.075 out and an extension line may run 2.5 past its dimension line.
@Suite("Definition points of rebuilt dimensions")
struct RebuildDefinitionPointsTests {
    typealias Record = DXFBuilder.Record
    typealias Rebuild = RebuildDimensionsTests
    typealias Point = DXF.Point

    /// The one dimension of a line from `x = 0` to `x = 20` at `y = -10`, its value 1000 at 1:50,
    /// with `ends` as what is drawn at its ends.
    static func dimension(_ ends: [Record]) throws -> DXF.Dimension {
        let records =
            [Rebuild.line((0, -10), (20, -10))] + ends + [Rebuild.text("1000", 7, -9.5)]
        let (_, result) = try Rebuild.rebuild(records, .init(scale: 50))
        #expect(result.dimensions.count == 1)
        return try #require(result.dimensions.first)
    }

    /// An extension line at `x = 20` from a feature at `y = 0`, running 1 past the dimension line.
    static let right = Rebuild.line((20, 0), (20, -11))
    /// Where `right` puts the definition point of that end.
    static let moved = Point(20, 0)

    static func close(_ point: Point?, _ x: Double, _ y: Double) -> Bool {
        guard let point else { return false }
        return abs(point.x - x) < 1e-6 && abs(point.y - y) < 1e-6
    }

    // MARK: an end that moves

    @Test("each point is as far out as its own line, and the rest of the dimension is unchanged")
    func farEnds() throws {
        let dimension = try Self.dimension([
            Rebuild.line((0, -3), (0, -11)), Rebuild.line((20, 5), (20, -11)),
        ])
        #expect(dimension.defPoint2 == Point(0, -3))
        #expect(dimension.defPoint3 == Point(20, 5))
        #expect(dimension.defPoint == Point(20, -10))
        #expect(dimension.measurement == 20 && dimension.computedMeasurement == 20)
        #expect(dimension.kind == .linear && dimension.rotation == 0)
    }

    @Test(
        "the feature may be below, and the lines and the dimension line drawn either way round",
        arguments: [false, true])
    func below(reversed: Bool) throws {
        let line = reversed ? ((20.0, -10.0), (0.0, -10.0)) : ((0.0, -10.0), (20.0, -10.0))
        let (_, result) = try Rebuild.rebuild(
            [
                Rebuild.line(line.0, line.1), Rebuild.line((0, -9), (0, -18)),
                Rebuild.line((20, -22), (20, -9)), Rebuild.text("1000", 7, -9.5),
            ], .init(scale: 50))
        let dimension = try #require(result.dimensions.first)
        let points = [dimension.defPoint2, dimension.defPoint3]
        #expect(points.contains { Self.close($0, 0, -18) })
        #expect(points.contains { Self.close($0, 20, -22) })
        #expect(abs((dimension.computedMeasurement ?? 0) - 20) < 1e-9)
    }

    @Test("a vertical dimension's points go sideways, one line to each side")
    func vertical() throws {
        let (_, result) = try Rebuild.rebuild(
            [
                Rebuild.line((0, 0), (0, 20)), Rebuild.line((8, 0), (-1, 0)),
                Rebuild.line((-9, 20), (1, 20)), Rebuild.text("1000", 1, 7, rotation: 90),
            ], .init(scale: 50))
        let dimension = try #require(result.dimensions.first)
        #expect(dimension.rotation == 90)
        #expect(Self.close(dimension.defPoint2, 8, 0))
        #expect(Self.close(dimension.defPoint3, -9, 20))
        #expect(abs((dimension.computedMeasurement ?? 0) - 20) < 1e-9)
    }

    @Test("a line shared by chained dimensions gives both the same point")
    func chain() throws {
        var records = Rebuild.chain(scale: 50, lengths: [20, 30])
        // The middle line reaches further than the other two.
        records[2] = Rebuild.line((20, 6), (20, -12))
        let (_, result) = try Rebuild.rebuild(records)
        try #require(result.dimensions.count == 2)
        let (first, second) = (result.dimensions[0], result.dimensions[1])
        #expect(first.defPoint2 == Point(0, 0) && first.defPoint3 == Point(20, 6))
        #expect(second.defPoint2 == Point(20, 6) && second.defPoint3 == Point(50, 0))
        #expect(first.measurement == 20 && second.measurement == 30)
        #expect(first.computedMeasurement == 20 && second.computedMeasurement == 30)
    }

    @Test("a line drawn with its dimension line, as one polyline, is an extension line")
    func polyline() throws {
        let (_, result) = try Rebuild.rebuild(
            [
                [
                    (0, "LWPOLYLINE"), (8, "0"), (90, "4"), (70, "0"), (10, "0"), (20, "0"),
                    (10, "0"), (20, "-10"), (10, "20"), (20, "-10"), (10, "20"), (20, "0"),
                ],
                Rebuild.text("1000", 7, -9.5),
            ], .init(scale: 50))
        let dimension = try #require(result.dimensions.first)
        #expect(dimension.defPoint2 == Point(0, 0) && dimension.defPoint3 == Point(20, 0))
    }

    @Test("a line square to within the tolerance is square, and its point is square to the end")
    func nearlySquare() throws {
        let dimension = try Self.dimension([Rebuild.line((0, -10), (0.05, 0)), Self.right])
        #expect(Self.close(dimension.defPoint2, 0, 0))
        #expect(dimension.defPoint3 == Self.moved)
    }

    @Test("a line shared with a dimension stacked beyond says nothing beside one that stops")
    func sharedBesideOwn() throws {
        let dimension = try Self.dimension([
            Rebuild.line((0, 0), (0, -20)), Rebuild.line((0, 0), (0, -11)), Self.right,
        ])
        #expect(dimension.defPoint2 == Point(0, 0))
        #expect(dimension.defPoint3 == Self.moved)
    }

    // MARK: an end that keeps its arrow point

    @Test("an end marked by a point alone keeps its arrow point")
    func markAlone() throws {
        let dimension = try Self.dimension([Rebuild.point(0, -10), Self.right])
        #expect(dimension.defPoint2 == Point(0, -10))
        #expect(dimension.defPoint3 == Self.moved)
    }

    @Test(
        "an oblique line is no extension line to follow",
        arguments: [6.0, 0.2])
    func oblique(across: Double) throws {
        let dimension = try Self.dimension([Rebuild.line((0, -10), (across, 0)), Self.right])
        #expect(dimension.defPoint2 == Point(0, -10))
        #expect(dimension.defPoint3 == Self.moved)
    }

    @Test("a line no longer than an overshoot is not followed, and one a little longer is")
    func shortLine() throws {
        let short = try Self.dimension([Rebuild.line((0, -10), (0, -7.5)), Self.right])
        #expect(short.defPoint2 == Point(0, -10))
        #expect(short.defPoint3 == Self.moved)
        let longer = try Self.dimension([Rebuild.line((0, -10), (0, -7)), Self.right])
        #expect(longer.defPoint2 == Point(0, -7))
    }

    @Test(
        "a line that crosses the dimension line, or two that leave it both ways, are ambiguous",
        arguments: [
            // One line, far both ways.
            [Rebuild.line((0, 0), (0, -20))],
            // The same in two pieces.
            [Rebuild.line((0, -10), (0, 0)), Rebuild.line((0, -10), (0, -20))],
            // A piece to the other side that is more than an overshoot, though much the shorter.
            [Rebuild.line((0, -10), (0, 0)), Rebuild.line((0, -10), (0, -13))],
        ])
    func crossing(lines: [Record]) throws {
        let dimension = try Self.dimension(lines + [Self.right])
        #expect(dimension.defPoint2 == Point(0, -10))
        #expect(dimension.defPoint3 == Self.moved)
    }

    @Test("a line that runs past by more than half as far as it comes is ambiguous")
    func aboutAsFarEachWay() throws {
        // 4 one way and 2.4 the other: an overshoot could be either.
        let dimension = try Self.dimension([Rebuild.line((0, -12.4), (0, -6)), Self.right])
        #expect(dimension.defPoint2 == Point(0, -10))
        #expect(dimension.defPoint3 == Self.moved)
    }

    @Test("a stroke of an end mark is no extension line, however square")
    func strokeOfAMark() throws {
        // Two strokes that make one mark centred on the end, the upper one square. The two taller
        // texts elsewhere make marks of this size small ones.
        let tall = [(100.0, 100.0), (130, 130)].map { x, y -> Record in
            var record = Rebuild.text("12", x, y)
            record[5] = (40, "6")
            return record
        }
        let records =
            [
                Rebuild.line((0, -10), (20, -10)), Rebuild.line((0, -10), (0, -6)),
                Rebuild.line((0, -10), (0.5, -14)), Self.right, Rebuild.text("1000", 7, -9.5),
            ] + tall
        let (dwg, result) = try Rebuild.rebuild(records, .init(scale: 50))
        let dimension = try #require(result.dimensions.first)
        let rebuilt = try #require(dimension.rebuilt)
        let stroke = try #require(rebuilt.pieces.firstIndex(of: dwg.identity(ofEntityAt: 1)))
        #expect(rebuilt.roles[stroke] == .endMark)
        #expect(dimension.defPoint2 == Point(0, -10))
        #expect(dimension.defPoint3 == Self.moved)
    }

    // MARK: other dimension lines

    /// An inner dimension from `x = 0` to `20` at `y = -10` and an outer one from `x = 0` to `40`
    /// at `y = -18`, with `ends` as what is drawn at their ends, and `outer` as the outer value.
    static func stacked(
        _ ends: [Record], outer: String = "2000", at x: Double = 27
    ) throws -> (inner: DXF.Dimension, result: DXF.DimensionRebuild) {
        let records =
            [Rebuild.line((0, -10), (20, -10)), Rebuild.line((0, -18), (40, -18))] + ends
            + [Rebuild.text("1000", 7, -9.5), Rebuild.text(outer, x, -17.5)]
        let (_, result) = try Rebuild.rebuild(records, .init(scale: 50))
        let inner = try #require(result.dimensions.first { $0.textOverride == "1000" })
        return (inner, result)
    }

    @Test("lines that pass an inner dimension line on the way to their feature are followed")
    func stackedClear() throws {
        let (inner, result) = try Self.stacked([
            Rebuild.line((0, 0), (0, -11)), Rebuild.line((20, 0), (20, -11)),
            Rebuild.line((0, 0), (0, -19)), Rebuild.line((40, 0), (40, -19)),
        ])
        let outer = try #require(result.dimensions.last)
        #expect(inner.defPoint2 == Point(0, 0) && inner.defPoint3 == Point(20, 0))
        #expect(outer.defPoint2 == Point(0, 0) && outer.defPoint3 == Point(40, 0))
    }

    @Test(
        "a line shared with a dimension stacked just beyond gives the inner end nothing",
        arguments: [
            // One line, with an overshoot past the outer dimension line.
            [Rebuild.line((0, -8), (0, -19))],
            // Without one.
            [Rebuild.line((0, -8), (0, -18))],
            // In two pieces, split at the inner dimension line.
            [Rebuild.line((0, -8), (0, -10)), Rebuild.line((0, -10), (0, -19))],
            // Drawn once for each dimension, overlapping.
            [Rebuild.line((0, -8), (0, -11)), Rebuild.line((0, -8), (0, -19))],
        ])
    func sharedClose(lines: [Record]) throws {
        // The feature at the left end is 2 above the inner dimension line, within the text height,
        // so the shared line runs further to the outer dimension than to its feature.
        let (inner, result) = try Self.stacked(
            lines + [Rebuild.line((20, 0), (20, -11)), Rebuild.line((40, 0), (40, -19))])
        let outer = try #require(result.dimensions.last)
        #expect(inner.defPoint2 == Point(0, -10))
        #expect(inner.defPoint3 == Self.moved)
        #expect(outer.defPoint3 == Point(40, 0))
    }

    @Test(
        "a value not rebuilt has a dimension line all the same",
        arguments: [
            // Unexplained, beside the outer line only.
            ("1700", 27.0),
            // Unexplained, and as near the inner line, along it, as a value can be.
            ("1700", 7.0),
            // Not rebuilt at all: another unit, an angle, more than one number.
            ("5m", 7.0), ("45\u{00B0}", 27.0), ("40\u{00B1}0.1", 27.0),
        ])
    func unrebuiltOuter(value: String, x: Double) throws {
        let (inner, result) = try Self.stacked(
            [
                Rebuild.line((0, -8), (0, -19)), Rebuild.line((20, 0), (20, -11)),
                Rebuild.line((40, 0), (40, -19)),
            ], outer: value, at: x)
        #expect(result.dimensions.count == 1)
        #expect(inner.defPoint2 == Point(0, -10))
        #expect(inner.defPoint3 == Self.moved)
    }

    @Test("the whole line of a value left unexplained counts, not only the part beside it")
    func unexplainedCrossed() throws {
        // A line across the outer dimension line at its middle, with the value on the far half.
        let (inner, result) = try Self.stacked(
            [
                Rebuild.line((0, -8), (0, -19)), Rebuild.line((20, 0), (20, -11)),
                Rebuild.line((20, -14), (20, -22)), Rebuild.line((40, 0), (40, -19)),
            ], outer: "1700")
        #expect(result.dimensions.count == 1)
        #expect(inner.defPoint2 == Point(0, -10))
        #expect(inner.defPoint3 == Self.moved)
    }

    @Test("how far out another dimension line is, is taken beside this end")
    func slopedFar() throws {
        // Where it passes this dimension's ends the sloped line is beyond the features, though
        // where it starts it is short of them.
        let (_, result) = try Rebuild.rebuild(
            [
                Rebuild.line((0, -10), (20, -10)), Rebuild.line((0, 0), (0, -11)), Self.right,
                Rebuild.text("1000", 7, -9.5), Rebuild.line((-120, -0.8), (40, 0.4)),
                Rebuild.point(-120, -0.8), Rebuild.point(40, 0.4), Rebuild.text("1700", -43, 0.3),
            ], .init(scale: 50))
        let dimension = try #require(result.dimensions.first)
        #expect(result.dimensions.count == 1)
        #expect(dimension.defPoint2 == Point(0, 0))
        #expect(dimension.defPoint3 == Self.moved)
    }

    @Test("a point goes no further than a line broken at another dimension line says")
    func brokenAtDimensionLine() throws {
        // The outer dimension's line at the left is the inner one's, then a piece of its own.
        let (inner, result) = try Self.stacked([
            Rebuild.line((0, 0), (0, -11)), Rebuild.line((0, -10), (0, -19)),
            Rebuild.line((20, 0), (20, -11)), Rebuild.line((40, 0), (40, -19)),
        ])
        let outer = try #require(result.dimensions.last)
        #expect(inner.defPoint3 == Self.moved)
        #expect(outer.defPoint2 == Point(0, -18))
        #expect(outer.defPoint3 == Point(40, 0))
    }

    @Test(
        "only a dimension line along this one, at the far end, holds a point back",
        arguments: [
            // Level with the feature, but not at this end.
            [
                Rebuild.line((100, -1), (120, -1)), Rebuild.point(100, -1),
                Rebuild.point(120, -1), Rebuild.text("1000", 107, -0.5),
            ],
            // The same on the other side of this end.
            [
                Rebuild.line((-120, -1), (-100, -1)), Rebuild.point(-120, -1),
                Rebuild.point(-100, -1), Rebuild.text("1000", -113, -0.5),
            ],
            // Level with the feature and ending just short of this end, from either side.
            [
                Rebuild.line((-30, 0), (-1, 0)), Rebuild.point(-30, 0), Rebuild.point(-1, 0),
                Rebuild.text("1450", -18, 0.5),
            ],
            [
                Rebuild.line((21, 0), (50, 0)), Rebuild.point(21, 0), Rebuild.point(50, 0),
                Rebuild.text("1450", 32, 0.5),
            ],
            // Slanted, as far out as the feature beside this end, and not along this one.
            [
                Rebuild.line((-20, -10), (5, 15)), Rebuild.point(-20, -10), Rebuild.point(5, 15),
                Rebuild.text("1768", -11.5, 1.5, rotation: 45),
            ],
            [
                Rebuild.line((0, 5), (20, 5)), Rebuild.point(0, 5), Rebuild.point(20, 5),
                Rebuild.text("1000", 7, 5.5),
            ],
            // Starting level with the feature, beside this end, but running across.
            [
                Rebuild.line((-6, 0), (-6, -20)), Rebuild.point(-6, 0), Rebuild.point(-6, -20),
                Rebuild.text("1000", -4.5, -13, rotation: 90),
            ],
        ])
    func otherLines(other: [Record]) throws {
        let own = [
            Rebuild.line((0, -10), (20, -10)), Rebuild.line((0, 0), (0, -11)), Self.right,
            Rebuild.text("1000", 7, -9.5),
        ]
        let (_, result) = try Rebuild.rebuild(own + other, .init(scale: 50))
        #expect(result.dimensions.count == 2)
        let dimension = try #require(result.dimensions.first)
        #expect(dimension.defPoint2 == Point(0, 0))
        #expect(dimension.defPoint3 == Self.moved)
    }

    // MARK: where moving would change what is measured

    /// A point `along` a line at 30 degrees and `off` it to the left.
    static func slanted(_ along: Double, _ off: Double) -> (Double, Double) {
        let angle = 30.0 * .pi / 180
        return (along * cos(angle) - off * sin(angle), along * sin(angle) + off * cos(angle))
    }

    /// A slanted dimension 20 long, its line at `off` 10, with extension lines back to `first` and
    /// `second`, or a point where one is `nil`.
    static func slantedDimension(first: Double?, second: Double?) throws -> DXF.Dimension {
        var records = [Rebuild.line(slanted(0, 10), slanted(20, 10))]
        for (along, end) in [(0.0, first), (20, second)] {
            if let end {
                records.append(Rebuild.line(slanted(along, 12), slanted(along, end)))
            } else {
                let at = slanted(along, 10)
                records.append(Rebuild.point(at.0, at.1))
            }
        }
        let text = slanted(7, 10.5)
        records.append(Rebuild.text("1000", text.0, text.1, rotation: 30))
        let (_, result) = try Rebuild.rebuild(records, .init(scale: 50))
        let dimension = try #require(result.dimensions.first)
        #expect(dimension.kind == .aligned)
        #expect(abs((dimension.measurement ?? 0) - 20) < 1e-6)
        #expect(abs((dimension.computedMeasurement ?? 0) - 20) < 1e-6)
        return dimension
    }

    static func isAt(_ point: Point?, _ along: Double, _ off: Double) -> Bool {
        let place = slanted(along, off)
        return close(point, place.0, place.1)
    }

    @Test("a slanted dimension's points move together when they go the same distance")
    func alignedTogether() throws {
        let dimension = try Self.slantedDimension(first: -2, second: -2)
        #expect(Self.isAt(dimension.defPoint2, 0, -2))
        #expect(Self.isAt(dimension.defPoint3, 20, -2))
        #expect(Self.isAt(dimension.defPoint, 20, 10))
    }

    @Test(
        "a slanted dimension keeps both arrow points when one would go further than the other",
        arguments: [4.0, nil])
    func alignedApart(second: Double?) throws {
        let dimension = try Self.slantedDimension(first: -2, second: second)
        #expect(Self.isAt(dimension.defPoint2, 0, 10))
        #expect(Self.isAt(dimension.defPoint3, 20, 10))
        // Lines of a length do move, so it is the difference that holds these back.
        let equal = try Self.slantedDimension(first: -2, second: -2)
        #expect(Self.isAt(equal.defPoint2, 0, -2))
    }

    @Test("a nearly horizontal dimension keeps both arrow points when moving would change it")
    func tilted() throws {
        // 200 long and 0.3 degrees off horizontal, so it is read as horizontal; a point 20 further
        // out than the other would then measure 0.1 differently.
        let angle = 0.3 * .pi / 180
        func at(_ along: Double, _ off: Double) -> (Double, Double) {
            (along * cos(angle) - off * sin(angle), along * sin(angle) + off * cos(angle))
        }
        func dimension(_ first: Double, _ second: Double) throws -> DXF.Dimension {
            let text = at(97, 0.5)
            let (_, result) = try Rebuild.rebuild(
                [
                    Rebuild.line(at(0, 0), at(200, 0)),
                    Rebuild.line(at(0, -1), at(0, first)),
                    Rebuild.line(at(200, -1), at(200, second)),
                    Rebuild.text("10000", text.0, text.1, rotation: 0.3),
                ], .init(scale: 50))
            return try #require(result.dimensions.first)
        }
        let kept = try dimension(10, 30)
        #expect(kept.rotation == 0)
        #expect(Self.close(kept.defPoint2, 0, 0))
        let end = at(200, 0)
        #expect(Self.close(kept.defPoint3, end.0, end.1))
        let moved = try dimension(10, 10)
        let (first, second) = (at(0, 10), at(200, 10))
        #expect(Self.close(moved.defPoint2, first.0, first.1))
        #expect(Self.close(moved.defPoint3, second.0, second.1))
    }
}
