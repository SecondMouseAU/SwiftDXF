import Foundation
import Testing

@testable import SwiftDXF

/// The line type scale: the header's `$LTSCALE`, an entity's own group 48, and their product.
@Suite("Line type scale")
struct LineTypeScaleTests {
    typealias B = DXFBuilder

    /// The text of `builder`, with `$LTSCALE` in its header when `global` is given.
    static func text(_ builder: DXFBuilder, global: String? = nil) throws -> String {
        var text = builder.text()
        if let global {
            let end = try #require(text.range(of: "0\nENDSEC\n"))
            text.insert(contentsOf: "9\n$LTSCALE\n40\n\(global)\n", at: end.lowerBound)
        }
        return text
    }

    /// `record` with a line type scale (group 48) of `scale`.
    static func scaled(_ record: B.Record, _ scale: String) -> B.Record {
        record + [(48, scale)]
    }

    @Test("the header's $LTSCALE is the drawing's line type scale")
    func headerScale() throws {
        let drawing = try DXF.read(text: Self.text(DXFBuilder(), global: " 2.5"))
        #expect(drawing.lineTypeScale == 2.5)
        #expect(drawing.headerVariables["$LTSCALE"]?.value(40)?.real == 2.5)
    }

    @Test("a header with no $LTSCALE, or one that is not a number, gives nil")
    func headerWithout() throws {
        #expect(try DXF.read(text: Self.text(DXFBuilder())).lineTypeScale == nil)
        #expect(try DXF.read(text: Self.text(DXFBuilder(), global: "wide")).lineTypeScale == nil)
        #expect(try DXF.read(text: RawDXF.entities([])).lineTypeScale == nil)
    }

    @Test("a fixture written by ezdxf has its $LTSCALE of 1")
    func fixtureScale() throws {
        let url = try #require(
            Bundle.module.url(
                forResource: "header_imperial", withExtension: "dxf", subdirectory: "Fixtures"))
        #expect(try DXF.read(contentsOf: url).lineTypeScale == 1)
    }

    @Test("an entity's group 48 is kept beside it, nil when absent")
    func entityScale() throws {
        var b = DXFBuilder()
        b.entities = [
            Self.scaled(B.line((0, 0), (1, 0)), "0.5"), B.line((0, 1), (1, 1)),
            Self.scaled(B.circle((0, 0), 1), " 4"), Self.scaled(B.line((0, 2), (1, 2)), "x"),
        ]
        let drawing = try DXF.read(text: Self.text(b))
        #expect(drawing.entityLineTypeScales == [0.5, nil, 4, nil])
        #expect(drawing.lineTypeScale(ofEntityAt: 0) == 0.5)
        #expect(drawing.lineTypeScale(ofEntityAt: 1) == nil)
        #expect(drawing.lineTypeScale(ofEntityAt: 99) == nil)
        #expect(drawing.lineTypeScale(ofEntityAt: -1) == nil)
    }

    @Test("the effective scale is $LTSCALE times the entity's, each 1 when absent")
    func effectiveScale() throws {
        var b = DXFBuilder()
        b.entities = [Self.scaled(B.line((0, 0), (1, 0)), "0.5"), B.line((0, 1), (1, 1))]
        let both = try DXF.read(text: Self.text(b, global: "20"))
        #expect(both.effectiveLineTypeScale(ofEntityAt: 0) == 10)
        #expect(both.effectiveLineTypeScale(ofEntityAt: 1) == 20)
        #expect(both.effectiveLineTypeScale(ofEntityAt: 99) == 20)
        let entityOnly = try DXF.read(text: Self.text(b))
        #expect(entityOnly.effectiveLineTypeScale(ofEntityAt: 0) == 0.5)
        #expect(entityOnly.effectiveLineTypeScale(ofEntityAt: 1) == 1)
    }

    @Test("$CELTSCALE is not part of the effective scale")
    func currentEntityScale() throws {
        var b = DXFBuilder()
        b.entities = [B.line((0, 0), (1, 0))]
        var text = try Self.text(b, global: "2")
        let end = try #require(text.range(of: "0\nENDSEC\n"))
        text.insert(contentsOf: "9\n$CELTSCALE\n40\n7.0\n", at: end.lowerBound)
        let drawing = try DXF.read(text: text)
        #expect(drawing.headerVariables["$CELTSCALE"]?.value(40)?.real == 7)
        #expect(drawing.entityLineTypeScales == [nil])
        #expect(drawing.effectiveLineTypeScale(ofEntityAt: 0) == 2)
    }

    @Test("group 48 is read from the common groups, not from a subclass that reuses the code")
    func subclassGroup() throws {
        let columns = RawDXF.record(
            "MTEXT",
            (100, "AcDbEntity"), (8, "0"), (100, "AcDbMText"), (10, "0"), (20, "0"), (40, "2.5"),
            (1, "text"), (48, "30.0"))
        let own = RawDXF.record(
            "MTEXT",
            (100, "AcDbEntity"), (8, "0"), (48, "0.25"), (100, "AcDbMText"), (10, "0"), (20, "0"),
            (40, "2.5"), (1, "text"), (48, "30.0"))
        let drawing = try DXF.read(text: RawDXF.entities([columns, own]))
        #expect(drawing.entityLineTypeScales == [nil, 0.25])
    }

    /// `LEAF` holds a scaled line and a plain one; `MID` holds a scaled line and `LEAF`, placed
    /// with a scale of its own.
    static func nested() -> DXFBuilder {
        var b = DXFBuilder()
        b.blocks = [
            (
                "LEAF", (0, 0),
                [Self.scaled(B.line((0, 0), (1, 0)), "0.5"), B.line((0, 1), (1, 1))]
            ),
            (
                "MID", (0, 0),
                [
                    Self.scaled(B.line((0, 0), (2, 0)), "3"),
                    Self.scaled(B.insert("LEAF", at: (1, 1), scale: (4, 4)), "100"),
                ]
            ),
        ]
        b.entities = [
            Self.scaled(B.insert("MID", at: (0, 0), scale: (2, 2)), "10"),
            Self.scaled(B.line((0, 0), (9, 9)), "6"),
            B.insert("LEAF", at: (5, 5)),
        ]
        return b
    }

    @Test("a block keeps the scale of each of its entities")
    func blockScales() throws {
        let drawing = try DXF.read(text: Self.text(Self.nested(), global: "2"))
        #expect(drawing.blocks.map(\.entityLineTypeScales) == [[0.5, nil], [3]])
        #expect(drawing.entityLineTypeScales == [6])
    }

    @Test("an expanded entity has its own scale, through nested references of any scale")
    func expandedScales() throws {
        let text = try Self.text(Self.nested(), global: "2")
        let read = try DXF.read(text: text, options: .init(expandBlocks: true))
        let expanded = try DXF.read(text: text).expandingBlockReferences()
        for drawing in [read, expanded] {
            // The line of model space, then MID (its line, then LEAF's two), then LEAF's two.
            #expect(drawing.entityLineTypeScales == [6, 3, 0.5, nil, 0.5, nil])
            #expect(drawing.entityLineTypeScales.count == drawing.entities.count)
            // Neither a reference's group 48 (10, 100) nor its scale (2, 4) is multiplied in.
            #expect(
                drawing.entities.indices.map { drawing.effectiveLineTypeScale(ofEntityAt: $0) }
                    == [12, 6, 1, 2, 1, 2])
        }
    }

    @Test("an attribute expanded into a text has no scale")
    func expandedAttribute() throws {
        var b = DXFBuilder()
        b.blocks = [("B", (0, 0), [Self.scaled(B.line((0, 0), (1, 0)), "0.5")])]
        b.entities = [
            B.insert("B", at: (0, 0)) + [(66, "1")],
            [
                (0, "ATTRIB"), (8, "0"), (10, "0.0"), (20, "0.0"), (30, "0.0"), (40, "2.5"),
                (1, "value"), (2, "TAG"), (70, "0"),
            ],
            [(0, "SEQEND"), (8, "0")],
        ]
        let drawing = try DXF.read(text: Self.text(b), options: .init(expandAttributes: true))
        #expect(drawing.entities.count == 2)
        #expect(drawing.entityLineTypeScales == [0.5, nil])
    }

    @Test("changing the entities clears the scales, and a stale array reads as absent")
    func cleared() {
        let point = DXF.Entity.point(at: .init(0, 0), layer: "0", color: 256)
        var drawing = DXF.Drawing(
            entities: [point], lineTypeScale: 4, entityLineTypeScales: [0.5])
        #expect(drawing.effectiveLineTypeScale(ofEntityAt: 0) == 2)
        drawing.entities.append(point)
        #expect(drawing.entityLineTypeScales.isEmpty)
        #expect(drawing.effectiveLineTypeScale(ofEntityAt: 0) == 4)
        drawing.entityLineTypeScales = [0.5]
        #expect(drawing.lineTypeScale(ofEntityAt: 0) == nil)

        var block = DXF.Block(
            name: "B", identity: .init(locator: "BLOCKS:0"), entities: [point],
            entityLineTypeScales: [0.5])
        #expect(block.entityLineTypeScales == [0.5])
        block.entities = []
        #expect(block.entityLineTypeScales.isEmpty)
    }

    @Test("a hand-built drawing whose scales do not line up expands with none for its own")
    func staleArrayExpanded() {
        let point = DXF.Entity.point(at: .init(0, 0), layer: "0", color: 256)
        let block = DXF.Block(
            name: "B", identity: .init(locator: "BLOCKS:0"), entities: [point],
            entityLineTypeScales: [0.5])
        var drawing = DXF.Drawing(
            entities: [point, point], blocks: [block],
            references: [
                DXF.BlockReference(name: "B", insertion: .init(0, 0), identity: .init(locator: "R"))
            ])
        drawing.entityLineTypeScales = [9]
        #expect(drawing.expandingBlockReferences().entityLineTypeScales == [nil, nil, 0.5])
    }

    @Test("rebuilt dimensions are added with no scale, and the others keep theirs")
    func rebuildKeepsScales() {
        let point = DXF.Entity.point(at: .init(0, 0), layer: "0", color: 256)
        let drawing = DXF.Drawing(entities: [point], entityLineTypeScales: [0.5])
        let rebuild = DXF.DimensionRebuild(dimensions: [
            DXF.Dimension(
                kind: .linear, measurement: 1, textOverride: nil, textPosition: .init(0, 0),
                defPoint: .init(0, 0), layer: "0", color: 256)
        ])
        let out = rebuild.applied(to: drawing)
        #expect(out.entities.count == 2)
        #expect(out.entityLineTypeScales == [0.5, nil])
    }
}
