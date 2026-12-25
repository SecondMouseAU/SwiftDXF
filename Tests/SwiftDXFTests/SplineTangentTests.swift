import Foundation
import Testing

@testable import SwiftDXF

/// The start and end tangents of a `SPLINE` (groups 12 and 13) and of a `HATCH` spline edge.
@Suite("DXF spline tangents")
struct SplineTangentTests {

    /// A fit-point `SPLINE` through three points, followed by `tangents`.
    static func fitSpline(_ tangents: [(Int, String)] = []) -> DXFBuilder.Record {
        [
            (0, "SPLINE"), (8, "0"), (70, "8"), (71, "3"), (74, "3"),
            (11, "1"), (21, "1"), (31, "0"), (11, "3"), (21, "2"), (31, "0"),
            (11, "5"), (21, "1"), (31, "0"),
        ] + tangents
    }

    /// A `HATCH` with one spline edge through two fit points, followed by `tangents`.
    static func hatch(_ tangents: [(Int, String)]) -> DXFBuilder.Record {
        [
            (0, "HATCH"), (8, "0"), (2, "SOLID"), (70, "1"), (91, "1"), (92, "0"), (93, "1"),
            (72, "4"), (94, "3"), (73, "0"), (74, "0"), (95, "0"), (96, "0"), (97, "2"),
            (11, "1"), (21, "1"), (11, "5"), (21, "1"),
        ] + tangents + [(75, "0"), (76, "1"), (98, "0")]
    }

    static func splines(_ dwg: DXF.Drawing) -> [DXF.Spline] {
        dwg.entities.compactMap { entity -> DXF.Spline? in
            if case .spline(let s) = entity { return s } else { return nil }
        }
    }

    static func edgeSplines(_ dwg: DXF.Drawing) -> [DXF.Spline] {
        var out: [DXF.Spline] = []
        for case .hatch(let h) in dwg.entities {
            for path in h.paths {
                guard case .edges(let edges) = path.geometry else { continue }
                for case .spline(let s) in edges { out.append(s) }
            }
        }
        return out
    }

    static func read(_ records: [DXFBuilder.Record]) throws -> DXF.Drawing {
        var b = DXFBuilder()
        b.entities = records
        return try DXF.read(text: b.text())
    }

    static func close(_ a: DXF.Point?, _ b: DXF.Point) -> Bool {
        guard let a else { return false }
        return abs(a.x - b.x) < 1e-12 && abs(a.y - b.y) < 1e-12 && abs(a.z - b.z) < 1e-12
    }

    @Test("groups 12 and 13 are the start and end tangents, with their z")
    func readsBoth() throws {
        let record = Self.fitSpline([
            (12, "0.6"), (22, "0.8"), (32, "0"), (13, "0.5"), (23, "-1"), (33, "0.25"),
        ])
        let s = try #require(Self.splines(try Self.read([record])).first)
        #expect(s.startTangent == DXF.Point(0.6, 0.8, 0))
        #expect(s.endTangent == DXF.Point(0.5, -1, 0.25))
        #expect(s.fitPoints == [DXF.Point(1, 1), DXF.Point(3, 2), DXF.Point(5, 1)])
        #expect(s.controlPoints.isEmpty && s.degree == 3 && s.flags == 8)
    }

    @Test("a spline with no tangent groups has none, and equals one made without them")
    func absent() throws {
        let s = try #require(Self.splines(try Self.read([Self.fitSpline()])).first)
        #expect(s.startTangent == nil && s.endTangent == nil)
        let made = DXF.Spline(
            degree: 3, flags: 8,
            fitPoints: [DXF.Point(1, 1), DXF.Point(3, 2), DXF.Point(5, 1)])
        #expect(s == made)
    }

    @Test("one tangent can be written without the other, and y and z default to zero")
    func oneOnly() throws {
        let start = try #require(
            Self.splines(try Self.read([Self.fitSpline([(12, "1")])])).first)
        #expect(start.startTangent == DXF.Point(1, 0, 0) && start.endTangent == nil)
        let end = try #require(
            Self.splines(try Self.read([Self.fitSpline([(13, "0"), (23, "2")])])).first)
        #expect(end.startTangent == nil && end.endTangent == DXF.Point(0, 2, 0))
    }

    @Test("a tangent of all zeros, or one that is not finite, reads as none")
    func zeroIsNone() throws {
        let record = Self.fitSpline([
            (12, "0.0"), (22, "0.0"), (32, "0.0"), (13, "nan"), (23, "1"), (33, "0"),
        ])
        let s = try #require(Self.splines(try Self.read([record])).first)
        #expect(s.startTangent == nil && s.endTangent == nil)
    }

    @Test("the tangents do not change how a fit-point spline is flattened")
    func flatteningUnchanged() throws {
        let plain = try #require(Self.splines(try Self.read([Self.fitSpline()])).first)
        let withTangents = try #require(
            Self.splines(
                try Self.read([
                    Self.fitSpline([(12, "0"), (22, "1"), (32, "0"), (13, "0"), (23, "-1")])
                ])
            ).first)
        #expect(withTangents.startTangent != nil && withTangents.endTangent != nil)
        #expect(plain.flattened(tolerance: 0.01) == withTangents.flattened(tolerance: 0.01))
    }

    @Test("a block reference turns, scales and mirrors a tangent, and does not move it")
    func throughBlockReference() throws {
        var b = DXFBuilder()
        let tangents: [(Int, String)] = [
            (12, "1"), (22, "0"), (32, "0"), (13, "0.6"), (23, "0.8"), (33, "0"),
        ]
        b.blocks = [(name: "B", base: (1, 1), body: [Self.fitSpline(tangents)])]
        // A quarter turn, twice as wide, three times as tall and mirrored in y.
        b.entities = [DXFBuilder.insert("B", at: (10, 20), scale: (2, -3), rotation: 90)]
        let dwg = try DXF.read(text: b.text(), options: .init(expandBlocks: true))
        let s = try #require(Self.splines(dwg).first)

        // x' = 3 y + 7, y' = 2 x + 18, from R(90) S(2, -3) (p - base) + insertion.
        func placed(_ x: Double, _ y: Double) -> DXF.Point { DXF.Point(3 * y + 7, 2 * x + 18, 0) }
        #expect(s.fitPoints.count == 3)
        for (p, q) in zip(s.fitPoints, [placed(1, 1), placed(3, 2), placed(5, 1)]) {
            #expect(Self.close(p, q))
        }
        // The linear part alone: (x, y) to (3 y, 2 x). The lengths are not brought back to one.
        #expect(Self.close(s.startTangent, DXF.Point(0, 2, 0)))
        #expect(Self.close(s.endTangent, DXF.Point(2.4, 1.2, 0)))
        // The same thing said by the points: a step along the tangent before is a step along it
        // after.
        let step = placed(1 + 0.6, 1 + 0.8) - placed(1, 1)
        #expect(Self.close(s.endTangent, step))
    }

    @Test("a mirrored reference reverses the turn from one tangent to the other")
    func mirrorReversesTurn() throws {
        var b = DXFBuilder()
        let tangents: [(Int, String)] = [(12, "1"), (22, "0"), (13, "0"), (23, "1")]
        b.blocks = [(name: "B", base: (0, 0), body: [Self.fitSpline(tangents)])]
        b.entities = [
            DXFBuilder.insert("B", at: (0, 0), scale: (1, 1), rotation: 30),
            DXFBuilder.insert("B", at: (0, 0), scale: (-1, 1), rotation: 30),
        ]
        let dwg = try DXF.read(text: b.text(), options: .init(expandBlocks: true))
        let found = Self.splines(dwg)
        #expect(found.count == 2)
        func cross(_ s: DXF.Spline) -> Double? {
            guard let a = s.startTangent, let b = s.endTangent else { return nil }
            return a.x * b.y - a.y * b.x
        }
        if found.count == 2, let plain = cross(found[0]), let mirrored = cross(found[1]) {
            #expect(abs(plain - 1) < 1e-12)
            #expect(abs(mirrored + 1) < 1e-12)
        } else {
            Issue.record("a tangent was lost in the expansion")
        }
    }

    @Test("a reference with a zero scale leaves no tangent where it flattens one to nothing")
    func collapsedTangent() throws {
        var b = DXFBuilder()
        let tangents: [(Int, String)] = [(12, "1"), (22, "0"), (13, "0"), (23, "1")]
        b.blocks = [(name: "B", base: (0, 0), body: [Self.fitSpline(tangents)])]
        b.entities = [DXFBuilder.insert("B", at: (0, 0), scale: (0, 1))]
        let dwg = try DXF.read(text: b.text(), options: .init(expandBlocks: true))
        let s = try #require(Self.splines(dwg).first)
        #expect(s.startTangent == nil)
        #expect(Self.close(s.endTangent, DXF.Point(0, 1, 0)))
    }

    @Test("a hatch spline edge keeps its tangents, and the edge after it is still read")
    func hatchEdge() throws {
        let tangents: [(Int, String)] = [(12, "0"), (22, "1"), (13, "0"), (23, "-1")]
        var record = Self.hatch(tangents)
        // A second edge in the same path: a line back to the start.
        record[6] = (93, "2")
        let tail = record.count - 3
        record.insert(
            contentsOf: [(72, "1"), (10, "5"), (20, "1"), (11, "1"), (21, "1")], at: tail)
        let dwg = try Self.read([record])
        let s = try #require(Self.edgeSplines(dwg).first)
        #expect(s.startTangent == DXF.Point(0, 1, 0) && s.endTangent == DXF.Point(0, -1, 0))
        #expect(s.fitPoints == [DXF.Point(1, 1), DXF.Point(5, 1)])
        guard case .hatch(let h)? = dwg.entities.first,
            case .edges(let edges)? = h.paths.first?.geometry
        else {
            Issue.record("the hatch has no edge path")
            return
        }
        #expect(edges.count == 2)
        #expect(edges.last == .line(start: .init(5, 1), end: .init(1, 1)))

        let none = try #require(Self.edgeSplines(try Self.read([Self.hatch([])])).first)
        #expect(none.startTangent == nil && none.endTangent == nil)
        let zero = try #require(
            Self.edgeSplines(
                try Self.read([Self.hatch([(12, "0"), (22, "0"), (13, "1"), (23, "0")])])
            ).first)
        #expect(zero.startTangent == nil && zero.endTangent == DXF.Point(1, 0, 0))
    }

    @Test("a hatch in a mirrored reference has its edge's tangents mirrored")
    func hatchEdgeThroughBlockReference() throws {
        var b = DXFBuilder()
        b.blocks = [
            (
                name: "B", base: (0, 0),
                body: [Self.hatch([(12, "1"), (22, "2"), (13, "1"), (23, "-2")])]
            )
        ]
        b.entities = [DXFBuilder.insert("B", at: (50, 60), scale: (-1, 2))]
        let dwg = try DXF.read(text: b.text(), options: .init(expandBlocks: true))
        let s = try #require(Self.edgeSplines(dwg).first)
        #expect(Self.close(s.startTangent, DXF.Point(-1, 4, 0)))
        #expect(Self.close(s.endTangent, DXF.Point(-1, -4, 0)))
        #expect(s.fitPoints.first.map { Self.close($0, DXF.Point(49, 62, 0)) } == true)
    }
}
