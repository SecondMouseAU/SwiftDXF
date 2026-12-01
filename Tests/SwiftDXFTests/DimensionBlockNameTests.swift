import Foundation
import Testing

@testable import SwiftDXF

/// The name of the block a DIMENSION draws itself with (group 2), and the block it names.
///
/// `Fixtures/dimensions.dxf` and `Fixtures/ocs.dxf` are written by `ezdxf`, whose
/// `Dimension.dxf.geometry` is group 2 and which names its blocks `*D1`, `*D2` and so on.
@Suite("Dimension block name")
struct DimensionBlockNameTests {
    typealias B = DXFBuilder

    /// A linear DIMENSION record that names `block` in group 2 when given one.
    ///
    /// With `markers` it is written as R2000 and later write it, in subclasses; without, as R12
    /// does.
    static func dimension(
        block: String?, layer: String = "0", at x: Double = 0, markers: Bool = false
    ) -> B.Record {
        var r: B.Record = [(0, "DIMENSION")]
        if markers { r += [(100, "AcDbEntity")] }
        r.append((8, layer))
        if markers { r += [(100, "AcDbDimension")] }
        if let block { r.append((2, block)) }
        r += [
            (3, "STD"), (70, "0"), (10, "\(x + 8)"), (20, "0"), (11, "\(x + 4)"), (21, "1"),
        ]
        if markers { r += [(100, "AcDbAlignedDimension")] }
        r += [(13, "\(x)"), (23, "0"), (14, "\(x + 8)"), (24, "0")]
        if markers { r += [(100, "AcDbRotatedDimension")] }
        return r
    }

    /// The extension lines and text a dimension block would hold.
    static func picture() -> [B.Record] {
        [B.line((0, 0), (0, 1)), B.line((8, 0), (8, 1)), B.text("8")]
    }

    static func blockNames(_ dwg: DXF.Drawing) -> [String?] {
        DimensionTests.dimensions(dwg).map(\.blockName)
    }

    // MARK: Reading group 2

    @Test(
        "group 2 is the block name, in an R12 record and in an R2000 one, and absent gives nil",
        arguments: [("AC1009", false), ("AC1015", true), ("AC1032", true)])
    func readsGroup2(_ file: (version: String, markers: Bool)) throws {
        var b = DXFBuilder()
        b.version = file.version
        b.entities = [
            Self.dimension(block: "*D1", markers: file.markers),
            Self.dimension(block: nil, markers: file.markers),
        ]
        let dwg = try DXF.read(text: b.text())
        #expect(Self.blockNames(dwg) == ["*D1", nil])
    }

    @Test("a name is trimmed like a block's own name, kept as written, and an empty one is nil")
    func trimmedAndEmpty() throws {
        var b = DXFBuilder()
        b.entities = [
            Self.dimension(block: "  _D_1 "), Self.dimension(block: ""),
            Self.dimension(block: "   "), Self.dimension(block: "*d2"),
        ]
        let dwg = try DXF.read(text: b.text())
        #expect(Self.blockNames(dwg) == ["_D_1", nil, nil, "*d2"])
    }

    @Test("a dimension is built without a block name unless it is given one")
    func initialiser() {
        let plain = DXF.Dimension(
            kind: .linear, measurement: nil, textOverride: nil, textPosition: .init(0, 0, 0),
            defPoint: .init(1, 0, 0), layer: "0", color: 256)
        #expect(plain.blockName == nil)
        var named = plain
        named.blockName = "*D3"
        #expect(named.blockName == "*D3")
    }

    // MARK: The block it names

    @Test("the block a dimension names is in the blocks, and its picture is not in the entities")
    func blockHoldsThePicture() throws {
        var b = DXFBuilder()
        b.blocks = [("*D1", (0, 0), Self.picture())]
        b.entities = [Self.dimension(block: "*D1")]
        for expand in [false, true] {
            let dwg = try DXF.read(text: b.text(), options: .init(expandBlocks: expand))
            let dim = try #require(DimensionTests.dimensions(dwg).first)
            let block = try #require(dwg.blocks.first { $0.name == dim.blockName })
            #expect(block.entities.count == 3)
            // Model space holds the dimension and nothing of its picture.
            #expect(dwg.entities.count == 1)
            #expect(dwg.counts.line == 0 && dwg.counts.text == 0)
        }
    }

    @Test("ezdxf's dimensions each name the block it wrote for them")
    func fixtureDimensions() throws {
        let dwg = try DimensionTests.fixture()
        let dims = DimensionTests.dimensions(dwg)
        #expect(dims.count == 11)
        // ezdxf numbers its dimension blocks from 1 in the order it renders the dimensions.
        #expect(dims.map(\.blockName) == (1...11).map { "*D\($0)" })
        for dim in dims {
            guard let block = dwg.blocks.first(where: { $0.name == dim.blockName }) else {
                Issue.record("no block \(dim.blockName ?? "nil")")
                continue
            }
            #expect(!block.entities.isEmpty, "\(block.name) is empty")
        }
    }

    @Test("a dimension on a -z plane keeps its block name when its points are carried to the world")
    func extrusionKeepsName() throws {
        let dwg = try ExtrusionTests.fixture()
        // ezdxf rendered only the second of the three, the rotated linear dimension.
        #expect(Self.blockNames(dwg) == [nil, "*D1", nil])
        let rotated = try #require(DimensionTests.dimensions(dwg).dropFirst().first)
        #expect(ExtrusionTests.close(rotated.rotation ?? 0, 150, tolerance: 1e-6))
    }

    // MARK: Carried through a block

    @Test("a dimension read inside a block definition has its name")
    func insideABlock() throws {
        var b = DXFBuilder()
        b.blocks = [
            ("*D1", (0, 0), Self.picture()), ("PART", (0, 0), [Self.dimension(block: "*D1")]),
        ]
        b.entities = [B.insert("PART", at: (100, 0), handle: "A1")]
        let kept = try DXF.read(text: b.text())
        let part = try #require(kept.blocks.first { $0.name == "PART" })
        guard case .dimension(let inside)? = part.entities.first else {
            Issue.record("PART holds no dimension")
            return
        }
        #expect(inside.blockName == "*D1")
    }

    @Test("an expanded copy of a dimension keeps the name, and the block it names does not move")
    func expansionKeepsName() throws {
        var b = DXFBuilder()
        b.blocks = [
            ("*D1", (0, 0), Self.picture()),
            ("PART", (0, 0), [Self.dimension(block: "*D1")]),
        ]
        b.entities = [
            B.insert(
                "PART", at: (100, 0), scale: (2, 2), rotation: 90, layer: "L1", handle: "A1",
                array: (columns: 2, rows: 1, dx: 50, dy: 0))
        ]
        let dwg = try DXF.read(text: b.text(), options: .init(expandBlocks: true))
        let dims = DimensionTests.dimensions(dwg)
        // One copy per column, each moved, recoloured to the reference's layer, and still named.
        #expect(Self.blockNames(dwg) == ["*D1", "*D1"])
        #expect(dims.map(\.layer) == ["L1", "L1"])
        if let first = dims.first {
            // The dimension line point (8, 0) doubled, turned a quarter and moved to (100, 0).
            #expect(ExtrusionTests.close(first.defPoint, 100, 16))
        }
        // The expansion renamed nothing: the block is as the file has it, where it was drawn.
        let block = try #require(dwg.blocks.first { $0.name == "*D1" })
        #expect(dwg.blocks.map(\.name).sorted() == ["*D1", "PART"])
        guard case .line(let from, let to, _, _) = block.entities[0] else {
            Issue.record("*D1 does not start with a line")
            return
        }
        #expect(ExtrusionTests.close(from, 0, 0) && ExtrusionTests.close(to, 0, 1))
    }

    @Test("a dimension reached through two references keeps its name")
    func nestedExpansion() throws {
        var b = DXFBuilder()
        b.blocks = [
            ("*D1", (0, 0), Self.picture()),
            ("INNER", (0, 0), [Self.dimension(block: "*D1")]),
            ("OUTER", (0, 0), [B.insert("INNER", at: (10, 0), handle: "B1")]),
        ]
        b.entities = [B.insert("OUTER", at: (100, 0), handle: "A1")]
        let dwg = try DXF.read(text: b.text(), options: .init(expandBlocks: true))
        #expect(Self.blockNames(dwg) == ["*D1"])
        let id = try #require(dwg.identities.first)
        #expect(id.via == ["A1", "B1"] && id.blocks == ["OUTER", "INNER"])
    }

    @Test("a rebuilt dimension names no block, as no file drew it")
    func rebuiltHasNone() throws {
        var b = DXFBuilder()
        b.entities = RebuildDimensionsTests.chain(scale: 1, lengths: [20, 30])
        let rebuild = try DXF.read(text: b.text()).rebuildingDimensions()
        #expect(!rebuild.dimensions.isEmpty)
        for dim in rebuild.dimensions {
            #expect(dim.rebuilt != nil)
            #expect(dim.blockName == nil)
        }
    }

    // MARK: A real drawing

    @Test(
        "every dimension of a real drawing names a block the drawing holds",
        .enabled(if: ProcessInfo.processInfo.environment["DXF_DIMENSION_BLOCK_FILE"] != nil))
    func realDrawing() throws {
        let path = try #require(ProcessInfo.processInfo.environment["DXF_DIMENSION_BLOCK_FILE"])
        let dwg = try DXF.read(contentsOf: URL(fileURLWithPath: path))
        let dims = DimensionTests.dimensions(dwg)
        #expect(!dims.isEmpty)
        for dim in dims {
            guard let name = dim.blockName else {
                Issue.record("a dimension has no block name")
                continue
            }
            guard let block = dwg.blocks.first(where: { $0.name == name }) else {
                Issue.record("no block \(name)")
                continue
            }
            #expect(!block.entities.isEmpty, "\(name) is empty")
        }
        print("real drawing: \(dims.count) dimensions, \(dims.compactMap(\.blockName))")
    }
}
