import Foundation
import Testing

@testable import SwiftDXF

/// What each piece of a rebuilt dimension is to it: the roles the rebuilder chose them for.
@Suite("Rebuilding dimensions, the role of each piece")
struct RebuildPieceRolesTests {
    typealias Rebuild = RebuildDimensionsTests
    typealias Record = DXFBuilder.Record
    typealias Role = DXF.Dimension.Rebuilt.Role

    /// The role of the entity at `index` in `rebuilt`, or `nil` when it is not one of its pieces.
    static func role(
        ofEntityAt index: Int, in rebuilt: DXF.Dimension.Rebuilt, of dwg: DXF.Drawing
    ) -> Role? {
        guard let at = rebuilt.pieces.firstIndex(of: dwg.identity(ofEntityAt: index)),
            rebuilt.roles.indices.contains(at)
        else { return nil }
        return rebuilt.roles[at]
    }

    /// The roles of `entities`, each looked up in `rebuilt`, in the order given.
    static func roles(
        of entities: [Int], in rebuilt: DXF.Dimension.Rebuilt, of dwg: DXF.Drawing
    ) -> [Role?] {
        entities.map { role(ofEntityAt: $0, in: rebuilt, of: dwg) }
    }

    /// What holds for every dimension that is rebuilt, whatever it is made of: a role for each
    /// piece, the value text first and alone, a dimension line, and a circle for a diameter or a
    /// radius and for no other.
    static func expectRoles(of result: DXF.DimensionRebuild) {
        for dimension in result.dimensions {
            guard let rebuilt = dimension.rebuilt else {
                Issue.record("a rebuilt dimension has no `rebuilt`")
                continue
            }
            #expect(rebuilt.roles.count == rebuilt.pieces.count)
            #expect(rebuilt.roles.first == .valueText)
            #expect(rebuilt.roles.filter { $0 == .valueText }.count == 1)
            #expect(rebuilt.roles.contains(.dimensionLine))
            let radial = dimension.kind == .diameter || dimension.kind == .radius
            #expect(rebuilt.roles.filter { $0 == .circle }.count == (radial ? 1 : 0))
        }
    }

    // MARK: a linear dimension

    @Test("a linear dimension has a role for each piece, and its pieces are as they were")
    func linearDimension() throws {
        // The chain's records are the dimension line (0), three extension lines (1 to 3), then the
        // texts (4 and 5).
        let (dwg, result) = try Rebuild.rebuild(Rebuild.chain(scale: 50, lengths: [20, 30]))
        #expect(result.dimensions.count == 2)
        let expected: [(pieces: [Int], roles: [Role])] = [
            ([4, 0, 1, 2], [.valueText, .dimensionLine, .extensionLine, .extensionLine]),
            ([5, 0, 2, 3], [.valueText, .dimensionLine, .extensionLine, .extensionLine]),
        ]
        for (dimension, want) in zip(result.dimensions, expected) {
            if let rebuilt = dimension.rebuilt {
                #expect(rebuilt.pieces == want.pieces.map { dwg.identity(ofEntityAt: $0) })
                #expect(rebuilt.roles == want.roles)
            } else {
                Issue.record("a rebuilt dimension has no `rebuilt`")
            }
        }
    }

    @Test(
        "the ends of a dimension line are extension lines, or end marks when they are marks",
        arguments: [
            (Rebuild.Ends.extensionLines, Role.extensionLine), (.points, .endMark),
            (.dots, .endMark), (.arrowheads, .endMark),
        ])
    func endsOfTheLine(ends: Rebuild.Ends, role: Role) throws {
        let (_, result) = try Rebuild.rebuild(
            Rebuild.chain(scale: 50, lengths: [20, 30, 15], ends: ends))
        #expect(result.dimensions.count == 3)
        for dimension in result.dimensions {
            if let rebuilt = dimension.rebuilt {
                #expect(rebuilt.roles == [.valueText, .dimensionLine, role, role])
                #expect(rebuilt.roles.count == rebuilt.pieces.count)
            } else {
                Issue.record("a rebuilt dimension has no `rebuilt`")
            }
        }
    }

    @Test("a dimension line broken around its text has a dimension line piece for each part")
    func brokenLine() throws {
        var records: [Record] = []
        for x in [0.0, 20, 50] { records.append(Rebuild.line((x, 0), (x, -12))) }
        records.append(Rebuild.line((0, -10), (7, -10)))
        records.append(Rebuild.line((13, -10), (20, -10)))
        records.append(Rebuild.line((20, -10), (32, -10)))
        records.append(Rebuild.line((38, -10), (50, -10)))
        records.append(Rebuild.text("1000", 7.0, -10.5))
        records.append(Rebuild.text("1500", 32.0, -10.5))
        let (dwg, result) = try Rebuild.rebuild(records)
        #expect(result.dimensions.count == 2)
        if let rebuilt = result.dimensions.first?.rebuilt {
            #expect(Self.role(ofEntityAt: 7, in: rebuilt, of: dwg) == .valueText)
            #expect(
                Self.roles(of: [3, 4], in: rebuilt, of: dwg) == [.dimensionLine, .dimensionLine])
            #expect(
                Self.roles(of: [0, 1], in: rebuilt, of: dwg) == [.extensionLine, .extensionLine])
            // The piece of the next span that touches the end of this one, which `pieces` has
            // always held, is a dimension line piece too.
            #expect(Self.role(ofEntityAt: 5, in: rebuilt, of: dwg) == .dimensionLine)
            #expect(Self.role(ofEntityAt: 2, in: rebuilt, of: dwg) == nil, "the far end")
            #expect(rebuilt.roles.count == rebuilt.pieces.count)
        } else {
            Issue.record("the first dimension has no `rebuilt`")
        }
    }

    @Test("a copy of the value text is a value text copy")
    func textCopy() throws {
        var records = Rebuild.chain(scale: 50, lengths: [20, 30])
        records.append(records[records.count - 2])
        let (dwg, result) = try Rebuild.rebuild(records)
        #expect(result.dimensions.count == 2)
        if let rebuilt = result.dimensions.first?.rebuilt {
            #expect(rebuilt.pieces.first == dwg.identity(ofEntityAt: 4))
            #expect(Self.role(ofEntityAt: 4, in: rebuilt, of: dwg) == .valueText)
            #expect(
                Self.role(ofEntityAt: records.count - 1, in: rebuilt, of: dwg) == .valueTextCopy)
            #expect(rebuilt.roles.prefix(2) == [.valueText, .valueTextCopy])
            #expect(rebuilt.roles.count == rebuilt.pieces.count)
        } else {
            Issue.record("the first dimension has no `rebuilt`")
        }
    }

    @Test("a vertical and an aligned dimension have the same roles")
    func verticalAndAligned() throws {
        let (dwg, vertical) = try Rebuild.rebuild([
            Rebuild.line((0, 0), (0, 20)), Rebuild.line((0, 20), (0, 50)),
            Rebuild.line((-2, 0), (8, 0)), Rebuild.line((-2, 20), (8, 20)),
            Rebuild.line((-2, 50), (8, 50)),
            Rebuild.text("1000", 1.0, 7.0, rotation: 90),
            Rebuild.text("1500", 1.0, 31.0, rotation: 90),
        ])
        #expect(vertical.dimensions.count == 2)
        if let rebuilt = vertical.dimensions.first?.rebuilt {
            #expect(Self.role(ofEntityAt: 5, in: rebuilt, of: dwg) == .valueText)
            #expect(Self.role(ofEntityAt: 0, in: rebuilt, of: dwg) == .dimensionLine)
            #expect(
                Self.roles(of: [2, 3], in: rebuilt, of: dwg) == [.extensionLine, .extensionLine])
        } else {
            Issue.record("the first dimension has no `rebuilt`")
        }
        let angle = 30.0 * .pi / 180
        let (c, s) = (cos(angle), sin(angle))
        func at(_ t: Double, _ offset: Double) -> (Double, Double) {
            (t * c - offset * s, t * s + offset * c)
        }
        var records: [Record] = [Rebuild.line(at(0, 10), at(50, 10))]
        for t in [0.0, 20, 50] { records.append(Rebuild.line(at(t, 12), at(t, -2))) }
        let center = at(10 - 3, 10.5)
        records.append(Rebuild.text("1000", center.0, center.1, rotation: 30))
        let (slanted, aligned) = try Rebuild.rebuild(records, .init(scale: 50))
        #expect(aligned.dimensions.map(\.kind) == [.aligned])
        if let rebuilt = aligned.dimensions.first?.rebuilt {
            #expect(rebuilt.roles == [.valueText, .dimensionLine, .extensionLine, .extensionLine])
            #expect(Self.role(ofEntityAt: 4, in: rebuilt, of: slanted) == .valueText)
        } else {
            Issue.record("the aligned dimension has no `rebuilt`")
        }
    }

    // MARK: one entity, more than one part

    @Test("one polyline drawn as the dimension line and the extension lines is the dimension line")
    func bracket() throws {
        // A single open polyline: down, across, up. Its edges are the dimension line and both
        // extension lines.
        let bracket: Record = [
            (0, "LWPOLYLINE"), (8, "0"), (90, "4"), (70, "0"),
            (10, "0"), (20, "0"), (10, "0"), (20, "-10"),
            (10, "20"), (20, "-10"), (10, "20"), (20, "0"),
        ]
        let (dwg, result) = try Rebuild.rebuild(
            [bracket, Rebuild.text("1000", 7.0, -10.5)], .init(scale: 50))
        #expect(result.dimensions.map(\.textOverride) == ["1000"])
        if let rebuilt = result.dimensions.first?.rebuilt {
            #expect(rebuilt.pieces == [1, 0].map { dwg.identity(ofEntityAt: $0) })
            #expect(rebuilt.roles == [.valueText, .dimensionLine])
        } else {
            Issue.record("the dimension has no `rebuilt`")
        }
    }

    @Test("a line across the dimension line is a tick, an end mark, only when it is small")
    func tickAcrossTheLine() throws {
        for (half, role) in [(1.0, Role.endMark), (5.0, .extensionLine)] {
            // The dimension line along y = -10 with a line at 45 degrees across it at each end.
            var records: [Record] = [Rebuild.line((0, -10), (20, -10))]
            for x in [0.0, 20] {
                records.append(Rebuild.line((x - half, -10 - half), (x + half, -10 + half)))
            }
            records.append(Rebuild.text("1000", 7.0, -10.5))
            let (_, result) = try Rebuild.rebuild(records, .init(scale: 50))
            #expect(result.dimensions.count == 1, "half length \(half)")
            if let rebuilt = result.dimensions.first?.rebuilt {
                #expect(
                    rebuilt.roles == [.valueText, .dimensionLine, role, role],
                    "half length \(half)")
            } else {
                Issue.record("the dimension has no `rebuilt`")
            }
        }
    }

    @Test("an entity chosen for two roles has the one that comes first, whichever was found first")
    func precedenceOfRoles() {
        typealias Part = DXF.RebuildCandidate.Part
        let order: [Role] = [
            .valueText, .valueTextCopy, .dimensionLine, .endMark, .extensionLine, .circle,
        ]
        for (i, first) in order.enumerated() {
            for second in order[i...] {
                let one = Part.resolving([
                    Part(entity: 7, role: first), Part(entity: 7, role: second),
                ])
                let other = Part.resolving([
                    Part(entity: 7, role: second), Part(entity: 7, role: first),
                ])
                #expect(one.map(\.role) == [first] && other.map(\.role) == [first])
            }
        }
        // One part for each entity, in ascending order of entity.
        let mixed = Part.resolving([
            Part(entity: 9, role: .extensionLine), Part(entity: 3, role: .endMark),
            Part(entity: 9, role: .dimensionLine), Part(entity: 3, role: .extensionLine),
        ])
        #expect(mixed.map(\.entity) == [3, 9] && mixed.map(\.role) == [.endMark, .dimensionLine])
    }

    @Test("the strokes of an open arrowhead at an end are end marks, the extension line is not")
    func openArrowheadStrokes() throws {
        // Extension lines at 0, 16 and 28 with an open arrowhead (two strokes at 45 degrees, each
        // meeting the dimension line at the tip) inside each end of each span.
        var records = Rebuild.chain(scale: 1, lengths: [16, 12])
        // chain: 0 the line, 1 to 3 the extension lines, 4 and 5 the texts.
        for (x, inward) in [(0.0, 1.0), (16, -1), (16, 1), (28, -1)] {
            records.append(Rebuild.line((x, -10), (x + inward, -9)))
            records.append(Rebuild.line((x, -10), (x + inward, -11)))
        }
        let (dwg, result) = try Rebuild.rebuild(records)
        #expect(result.dimensions.map(\.textOverride) == ["16", "12"])
        // Strokes: 6 and 7 at x = 0 (pointing in), 8 and 9 at x = 16 (pointing back), 10 and 11
        // at x = 16 (pointing on), 12 and 13 at x = 28.
        if let rebuilt = result.dimensions.first?.rebuilt {
            #expect(Self.role(ofEntityAt: 0, in: rebuilt, of: dwg) == .dimensionLine)
            #expect(
                Self.roles(of: [1, 2], in: rebuilt, of: dwg) == [.extensionLine, .extensionLine])
            #expect(Self.roles(of: [6, 7], in: rebuilt, of: dwg) == [.endMark, .endMark])
            #expect(Self.roles(of: [8, 9], in: rebuilt, of: dwg) == [.endMark, .endMark])
        } else {
            Issue.record("the first dimension has no `rebuilt`")
        }
        if let rebuilt = result.dimensions.last?.rebuilt {
            #expect(
                Self.roles(of: [2, 3], in: rebuilt, of: dwg) == [.extensionLine, .extensionLine])
            #expect(
                Self.roles(of: [10, 11, 12, 13], in: rebuilt, of: dwg)
                    == [.endMark, .endMark, .endMark, .endMark])
        } else {
            Issue.record("the second dimension has no `rebuilt`")
        }
    }

    // MARK: a diameter and a radius

    @Test("a diameter is its line and its circle, a radius the same")
    func diameterAndRadius() throws {
        // The records of each are the circle, the line and the text, in that order.
        let records: [Record] = [
            Rebuild.circle(0, 0, 10), Rebuild.line((-10, 0), (10, 0)),
            Rebuild.text("\u{2300}40", -3, 1),
            Rebuild.circle(0, 40, 10), Rebuild.line((0, 40), (10, 40)), Rebuild.text("R20", 3, 41),
        ]
        let (dwg, result) = try Rebuild.rebuild(records)
        #expect(result.dimensions.map(\.kind) == [.diameter, .radius])
        let expected: [[Int]] = [[2, 1, 0], [5, 4, 3]]
        for (dimension, entities) in zip(result.dimensions, expected) {
            if let rebuilt = dimension.rebuilt {
                #expect(rebuilt.pieces == entities.map { dwg.identity(ofEntityAt: $0) })
                #expect(rebuilt.roles == [.valueText, .dimensionLine, .circle])
            } else {
                Issue.record("a rebuilt dimension has no `rebuilt`")
            }
        }
    }

    @Test("the arc a radius is drawn from is the circle")
    func arcRadius() throws {
        let arc: Record = [
            (0, "ARC"), (8, "0"), (10, "0"), (20, "0"), (30, "0"), (40, "10"), (50, "0"),
            (51, "90"),
        ]
        let (dwg, result) = try Rebuild.rebuild(
            [arc, Rebuild.line((0, 0), (10, 0)), Rebuild.text("R20", 4, 0.5)], .init(scale: 2))
        #expect(result.dimensions.map(\.kind) == [.radius])
        if let rebuilt = result.dimensions.first?.rebuilt {
            #expect(rebuilt.pieces == [2, 1, 0].map { dwg.identity(ofEntityAt: $0) })
            #expect(rebuilt.roles == [.valueText, .dimensionLine, .circle])
        } else {
            Issue.record("the radius has no `rebuilt`")
        }
    }

    // MARK: what is carried

    @Test("the roles stay with the dimension when the rebuild is applied to the drawing")
    func applied() throws {
        let (dwg, result) = try Rebuild.rebuild(Rebuild.chain(scale: 50, lengths: [20, 30]))
        let added = result.applied(to: dwg)
        let kept: [DXF.Dimension.Rebuilt] = added.entities.compactMap {
            if case .dimension(let dimension) = $0 { return dimension.rebuilt }
            return nil
        }
        #expect(kept == result.dimensions.compactMap(\.rebuilt))
        #expect(kept.count == 2 && kept.allSatisfy { $0.roles.count == $0.pieces.count })
    }

    @Test("a Rebuilt made as before, with no roles, has none")
    func builtWithoutRoles() {
        let rebuilt = DXF.Dimension.Rebuilt(pieces: [DXF.Identity(locator: "ENTITIES:0")], scale: 1)
        #expect(rebuilt.roles.isEmpty && rebuilt.pieces.count == 1 && rebuilt.scale == 1)
    }

    @Test("the names of the roles are the ones SwiftJWW's Role has, where it has them")
    func names() {
        #expect(
            Role.allCases.map(\.rawValue) == [
                "valueText", "valueTextCopy", "dimensionLine", "extensionLine", "endMark",
                "circle",
            ])
    }

    @Test("every role is given to a piece by some rebuild")
    func everyRoleIsGiven() throws {
        var withCopy = Rebuild.chain(scale: 50, lengths: [20, 30])
        withCopy.append(withCopy[withCopy.count - 2])
        let drawings: [(records: [Record], scale: Double)] = [
            (withCopy, 50),
            (Rebuild.chain(scale: 50, lengths: [20, 30], ends: .points), 50),
            (
                [
                    Rebuild.circle(0, 0, 10), Rebuild.line((-10, 0), (10, 0)),
                    Rebuild.text("40", -3, 1),
                ], 2
            ),
        ]
        var given = Set<Role>()
        for (records, scale) in drawings {
            let (_, result) = try Rebuild.rebuild(records, .init(scale: scale))
            for dimension in result.dimensions { given.formUnion(dimension.rebuilt?.roles ?? []) }
        }
        #expect(given == Set(Role.allCases))
    }
}
