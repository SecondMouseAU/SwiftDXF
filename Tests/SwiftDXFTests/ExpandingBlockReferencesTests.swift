import Foundation
import Testing

@testable import SwiftDXF

/// Text that names every stored property of a value and sorts what has no order, so that two
/// values that are equal describe the same text.
///
/// `DXF.Drawing`, `Entity` and `Dimension` are not `Equatable`, and a drawing holds dictionaries,
/// whose printed order is not the same for two that are equal.
enum Described {
    static func of(_ value: Any) -> String {
        let mirror = Mirror(reflecting: value)
        // A number, a string and an enum case without a payload have no children to name.
        if mirror.children.isEmpty { return String(reflecting: value) }
        let parts = mirror.children.map { child -> String in
            let text = of(child.value)
            return child.label.map { "\($0): \(text)" } ?? text
        }
        switch mirror.displayStyle {
        case .dictionary, .set:
            return "\(type(of: value))[" + parts.sorted().joined(separator: ", ") + "]"
        default:
            return "\(type(of: value))(" + parts.joined(separator: ", ") + ")"
        }
    }
}

/// `DXF.Drawing.expandingBlockReferences(limit:attributes:)`: a drawing already read is expanded as
/// reading it with `ReadOptions.expandBlocks` expands it.
@Suite("Expanding the block references of a drawing already read")
struct ExpandingBlockReferencesTests {
    typealias B = DXFBuilder

    // MARK: comparing

    /// The stored properties, by name, in which `a` and `b` differ.
    ///
    /// Empty when they are the same drawing: every entity, and every array that runs parallel to
    /// them.
    static func differences(_ a: DXF.Drawing, _ b: DXF.Drawing) -> [String] {
        zip(Mirror(reflecting: a).children, Mirror(reflecting: b).children).compactMap {
            Described.of($0.value) == Described.of($1.value) ? nil : $0.label
        }
    }

    /// What differs between reading with the expansion options and reading with none and then
    /// expanding the result, for the one source `read` stands for.
    ///
    /// The option route sets `expandBlocks` too unless `blocksOption` is off, which leaves
    /// `expandAttributes` to expand on its own, as it does.
    static func differences(
        attributes: Bool, blocksOption: Bool = true,
        reading read: (DXF.ReadOptions) throws -> DXF.Drawing
    ) throws -> [String] {
        let option = try read(.init(expandBlocks: blocksOption, expandAttributes: attributes))
        let plain = try read(.init())
        let before = Described.of(plain)
        let expanded = plain.expandingBlockReferences(attributes: attributes)
        var out = differences(option, expanded)
        if Described.of(plain) != before { out.append("the drawing it was called on") }
        return out
    }

    static func differences(text: String, attributes: Bool) throws -> [String] {
        try differences(attributes: attributes) { try DXF.read(text: text, options: $0) }
    }

    /// Where a thread leaves what it made.
    final class Outcome<T>: @unchecked Sendable {
        var result: Result<T, Error>?
    }

    /// The result of `body`, run on a thread with a stack of 64 MB.
    static func onLargeStack<T>(_ body: @escaping () throws -> T) throws -> T {
        let outcome = Outcome<T>()
        let done = DispatchSemaphore(value: 0)
        let thread = Thread {
            outcome.result = Result { try body() }
            done.signal()
        }
        thread.stackSize = 64 << 20
        thread.start()
        done.wait()
        return try #require(outcome.result).get()
    }

    // MARK: sources

    /// Tilts a reference's extrusion, so its plane is not the drawing's.
    static func tilted(_ record: B.Record) -> B.Record {
        record + [(210, "1.0"), (220, "0.0"), (230, "0.0")]
    }

    /// Each kind of thing a block can carry and a reference can do to it: nested references, an
    /// array, a mirror, a non-uniform scale, `BYBLOCK`, a text, a dimension with a handle (so its
    /// identity reads `8E/31`), a skipped `TRACE`, a title block with its attributes.
    static func rich() -> DXFBuilder {
        var b = DXFBuilder()
        b.layers = [
            [(2, "PARTS"), (70, "0"), (62, "3"), (6, "HIDDEN")], [(2, "0"), (70, "0"), (62, "7")],
        ]
        var dimension = DimensionBlockNameTests.dimension(block: "*D1", layer: "0")
        dimension.insert((5, "31"), at: 1)
        let trace: B.Record = [(0, "TRACE"), (8, "0"), (10, "0"), (20, "0")]
        b.blocks = [
            (
                "LEAF", (1, 1),
                [
                    B.line((1, 1), (3, 1), handle: "C1"),
                    B.line((0, 0), (1, 0), layer: "0", handle: "C2", color: 0, lineType: "BYBLOCK"),
                    B.line((0, 5), (1, 5), layer: "KEEP", handle: "C3", color: 5, lineType: "DASH"),
                    B.text("T-1"), B.mtext("M-1", continued: ["a"]), B.arc((0, 0), 1, 0, 90),
                    B.circle((0, 0), 2), trace, dimension,
                ]
            ),
            (
                "MID", (0, 0),
                [
                    B.insert("LEAF", at: (5, 0), scale: (2, 2), rotation: 30, handle: "B1"),
                    B.line((0, 0), (0, 3), handle: "B2"),
                ]
            ),
            (
                "TITLE", (0, 0),
                [
                    B.line((0, 0), (10, 0)),
                    B.attdef("DWG_NO", prompt: "Number", value: "NO", at: (1, 1), handle: "D1"),
                    B.attdef(
                        "COMPANY", prompt: "Company", value: "ACME", at: (2, 2), handle: "D2",
                        flags: 2),
                ]
            ),
        ]
        var entities: [B.Record] = [
            B.insert("MID", at: (100, 0), layer: "PARTS", handle: "8E"),
            B.insert("LEAF", at: (0, 0), scale: (-1, 1), handle: "8F"),
            B.insert(
                "LEAF", at: (0, 40), handle: "8G", array: (columns: 2, rows: 2, dx: 10, dy: 20)),
            B.insert("LEAF", at: (0, 80), scale: (2, 1), handle: "8H"),
            B.line((0, 0), (9, 9), handle: "A5"), B.text("model text"),
        ]
        entities += B.insert(
            "TITLE", at: (10, 0),
            attributes: [
                B.attrib("DWG_NO", "D-1", at: (11, 1), handle: "A2"),
                B.attrib("SCALE", "1:2", at: (12, 1), handle: "A3", flags: 1),
            ], rotation: 90, handle: "9A")
        b.entities = entities
        return b
    }

    /// The fixtures of the repository, by name.
    static let fixtureNames: [String] =
        (Bundle.module.urls(forResourcesWithExtension: "dxf", subdirectory: "Fixtures") ?? [])
        .map { $0.deletingPathExtension().lastPathComponent }.sorted()

    static func fixtureURL(_ name: String) throws -> URL {
        try #require(
            Bundle.module.url(forResource: name, withExtension: "dxf", subdirectory: "Fixtures"))
    }

    // MARK: the same drawing

    @Test(
        "a hand-built file expands, once read, as reading it with the option expands it",
        arguments: [false, true])
    func handBuiltFile(attributes: Bool) throws {
        let text = Self.rich().text()
        #expect(try Self.differences(text: text, attributes: attributes) == [])

        // The drawing is not vacuous: the references placed their entities, and the dimension
        // in a block is where OCCTDesignLoop reads it, as `8E/31`.
        let plain = try DXF.read(text: text)
        let expanded = plain.expandingBlockReferences(attributes: attributes)
        #expect(plain.entities.count == 2 && plain.references.count == 5)
        #expect(expanded.entities.count > 30)
        #expect(expanded.identities.contains { $0.id == "8E/B1/31" })
        // LEAF is placed seven times (through MID, mirrored, four in the array, non-uniformly).
        #expect(expanded.counts.dimension == 7)
        #expect(expanded.skipped == ["TRACE": 7])
        // Two texts a placement and the one of model space, and with the attributes the visible
        // one of TITLE's reference and the constant of its block.
        #expect(expanded.counts.text == 7 * 2 + 1 + (attributes ? 2 : 0))
    }

    @Test("every parallel array and every stored property is compared")
    func comparesEveryProperty() {
        let labels = Mirror(reflecting: DXF.Drawing()).children.compactMap(\.label)
        for name in ["entities", "identities", "entityLineTypes", "textContents", "counts"] {
            #expect(labels.contains(name))
        }
        for name in ["skipped", "skippedByLayer", "references", "warnings", "paperSpace"] {
            #expect(labels.contains(name))
        }
        // A difference in a parallel array alone is found.
        var one = DXF.Drawing(entities: [.point(at: .init(0, 0), layer: "0", color: 256)])
        one.identities = [.init(locator: "ENTITIES:0")]
        var other = one
        other.identities = [.init(locator: "ENTITIES:1")]
        #expect(Self.differences(one, other) == ["identities"])
        other.identities = one.identities
        other.entityLineTypes = ["DASHED"]
        #expect(Self.differences(one, other) == ["entityLineTypes"])
    }

    @Test("expandAttributes alone expands, as attributes: true does")
    func attributesOptionAlone() throws {
        let text = Self.rich().text()
        #expect(
            try Self.differences(attributes: true, blocksOption: false) {
                try DXF.read(text: text, options: $0)
            } == [])
        let alone = try DXF.read(text: text, options: .init(expandAttributes: true))
        let both = try DXF.read(
            text: text, options: .init(expandBlocks: true, expandAttributes: true))
        #expect(alone.entities.count == both.entities.count && alone.entities.count > 30)
    }

    @Test("the fixtures expand as the option expands them", arguments: fixtureNames, [false, true])
    func fixtures(name: String, attributes: Bool) throws {
        let url = try Self.fixtureURL(name)
        let found = try Self.differences(attributes: attributes) {
            try DXF.read(contentsOf: url, options: $0)
        }
        #expect(found == [], "\(name)")
    }

    @Test("the fixtures that hold references place them")
    func fixturesPlaceReferences() throws {
        #expect(!Self.fixtureNames.isEmpty)
        for name in ["attributes", "attributes_array"] {
            let plain = try DXF.read(contentsOf: Self.fixtureURL(name))
            let expanded = plain.expandingBlockReferences(attributes: true)
            #expect(!plain.references.isEmpty, "\(name)")
            #expect(expanded.entities.count > plain.entities.count, "\(name)")
            #expect(expanded.counts.text > plain.counts.text, "\(name)")
        }
    }

    @Test(
        "a corpus drawing expands as the option expands it",
        arguments: CorpusOracleTests.expected.map(\.file), [false, true])
    func corpus(file: String, attributes: Bool) throws {
        let url = CorpusOracleTests.corpusDir.appendingPathComponent(file)
        // Only a file that cannot be read is a known issue (absent here, or refused by the
        // system). A comparison inside `withKnownIssue` that failed would be recorded as one
        // too, and the test would pass.
        guard let data = try? Data(contentsOf: url) else {
            withKnownIssue("\(file) not readable (set DXF_CORPUS to run)") {
                throw CancellationError()
            }
            return
        }
        let found = try Self.differences(attributes: attributes) {
            try DXF.read(data: data, options: $0)
        }
        #expect(found == [], "\(file)")
    }

    // MARK: the warnings

    /// A file for each thing an expansion reports.
    enum WarningCase: String, CaseIterable, Sendable, CustomTestStringConvertible {
        case missingBlock, blockCycle, nestingTooDeep, tiltedReference, nonUniformScale
        case sizeLimit

        var testDescription: String { rawValue }

        func builder() -> DXFBuilder {
            var b = DXFBuilder()
            switch self {
            case .missingBlock:
                b.blocks = [("B", (0, 0), [B.line((0, 0), (1, 0))])]
                b.entities = [
                    B.insert("GONE", at: (0, 0), handle: "A1"), B.insert("GONE", at: (1, 0)),
                    B.insert("B", at: (2, 0)),
                ]
            case .blockCycle:
                b.blocks = [
                    ("LOOP", (0, 0), [B.line((0, 0), (1, 0)), B.insert("LOOP", at: (1, 0))])
                ]
                b.entities = [B.insert("LOOP", at: (0, 0))]
            case .nestingTooDeep:
                var blocks: [(name: String, base: (Double, Double), body: [DXFBuilder.Record])] = [
                    ("N0", (0, 0), [B.line((0, 0), (1, 0))])
                ]
                for level in 1...34 {
                    blocks.append(("N\(level)", (0, 0), [B.insert("N\(level - 1)", at: (1, 0))]))
                }
                b.blocks = blocks
                b.entities = [B.insert("N34", at: (0, 0))]
            case .tiltedReference:
                b.blocks = [("B", (0, 0), [B.line((0, 0), (1, 0))])]
                b.entities = [ExpandingBlockReferencesTests.tilted(B.insert("B", at: (0, 0)))]
            case .nonUniformScale:
                let poly: DXFBuilder.Record = [
                    (0, "LWPOLYLINE"), (8, "0"), (70, "0"), (10, "0"), (20, "0"), (42, "1"),
                    (10, "2"), (20, "0"),
                ]
                b.blocks = [("B", (0, 0), [poly, B.line((0, 0), (1, 0))])]
                b.entities = [B.insert("B", at: (0, 0), scale: (2, 1))]
            case .sizeLimit:
                // The read option has the default limit of two million, so the file has to be
                // bigger than that: a block with an entity to keep, and an array of an empty one.
                b.blocks = [("ONE", (0, 0), [B.line((0, 0), (1, 0))]), ("EMPTY", (0, 0), [])]
                b.entities = [
                    B.insert("ONE", at: (0, 0)),
                    B.insert(
                        "EMPTY", at: (0, 0), array: (columns: 2_000, rows: 1_100, dx: 1, dy: 1)),
                ]
            }
            return b
        }

        /// What the read option reports for the file.
        var warning: DXF.Warning {
            switch self {
            case .missingBlock: return .missingBlock(name: "GONE", count: 2)
            case .blockCycle: return .blockCycle(name: "LOOP")
            case .nestingTooDeep: return .blockNestingTooDeep(name: "N2")
            case .tiltedReference: return .unsupportedExtrusion(count: 1)
            case .nonUniformScale: return .notTransformed(type: "POLYLINE", count: 1)
            case .sizeLimit: return .expansionTruncated(limit: 2_000_000)
            }
        }
    }

    /// Every case but the size limit, which takes a long time to reach and has a test of its own.
    static let quickCases = WarningCase.allCases.filter { $0 != .sizeLimit }

    @Test(
        "each warning of an expansion is in the drawing's warnings, as the option gives it",
        arguments: quickCases)
    func warnings(kind: WarningCase) throws {
        let text = kind.builder().text()
        // A debug build of the expansion takes about 15 KB of stack for each level of nesting
        // (the limit is 32), and a test runs on a thread of 512 KB.
        let (option, expanded) = try Self.onLargeStack {
            (
                try DXF.read(text: text, options: .init(expandBlocks: true)),
                try DXF.read(text: text).expandingBlockReferences()
            )
        }
        #expect(option.warnings.contains(kind.warning))
        #expect(expanded.warnings == option.warnings)
        #expect(Self.differences(option, expanded) == [])
    }

    @Test("a stop at the size limit is reported as the option reports it, at its two million")
    func sizeLimit() async throws {
        // Two million places to go through, which a debug build takes about twenty seconds for:
        // the two reads are made side by side.
        let text = WarningCase.sizeLimit.builder().text()
        async let option = Task.detached {
            try DXF.read(text: text, options: .init(expandBlocks: true))
        }
        .value
        async let expanded = Task.detached { try DXF.read(text: text).expandingBlockReferences() }
            .value
        let (read, after) = try await (option, expanded)
        #expect(read.warnings.contains(WarningCase.sizeLimit.warning))
        #expect(read.entities.count == 1)
        #expect(after.warnings == read.warnings)
        #expect(Self.differences(read, after) == [])
    }

    @Test("the warnings of the read come first, the expansion's after them, in the option's order")
    func readWarningsFirst() throws {
        var b = DXFBuilder()
        // A circle on a tilted plane is a warning of the read; the other two are the expansion's.
        let circle = ExpandingBlockReferencesTests.tilted(B.circle((0, 0), 1))
        b.blocks = [("B", (0, 0), [B.line((0, 0), (1, 0))])]
        b.entities = [
            circle, B.insert("GONE", at: (0, 0)),
            ExpandingBlockReferencesTests.tilted(B.insert("B", at: (0, 0))),
        ]
        let plain = try DXF.read(text: b.text())
        let expanded = plain.expandingBlockReferences()
        #expect(plain.warnings == [.extrusionNotApplied(type: "CIRCLE", count: 1)])
        #expect(
            Array(expanded.warnings.dropFirst(plain.warnings.count)) == [
                .missingBlock(name: "GONE", count: 1), .unsupportedExtrusion(count: 1),
            ])
        #expect(expanded.warnings.prefix(plain.warnings.count) == plain.warnings[...])
        let option = try DXF.read(text: b.text(), options: .init(expandBlocks: true))
        #expect(expanded.warnings == option.warnings)
    }

    @Test("a drawing with nothing to say about its references gains no warning")
    func noWarnings() throws {
        var b = DXFBuilder()
        b.blocks = [("B", (0, 0), [B.line((0, 0), (1, 0))])]
        b.entities = [B.insert("B", at: (0, 0))]
        let plain = try DXF.read(text: b.text())
        #expect(plain.expandingBlockReferences().warnings == plain.warnings)
        #expect(plain.warnings.isEmpty)
    }

    // MARK: the limit and the drawing it is called on

    @Test("the limit is the call's own: it stops where the internal expansion stops")
    func limit() throws {
        var b = DXFBuilder()
        b.blocks = [("B", (0, 0), [B.line((0, 0), (1, 0))])]
        b.entities = [B.insert("B", at: (0, 0), array: (columns: 100, rows: 100, dx: 1, dy: 1))]
        let plain = try DXF.read(text: b.text())
        let expanded = plain.expandingBlockReferences(limit: 50)
        var inPlace = plain
        inPlace.expandBlockReferences(limit: 50)
        #expect(Self.differences(expanded, inPlace) == [])
        #expect(expanded.warnings == [.expansionTruncated(limit: 50)])
        // One entity a placement, spent from 50: the 51st finds the budget empty.
        #expect(expanded.entities.count == 50)
        // The default is the read option's: this array is far under it.
        #expect(plain.expandingBlockReferences().entities.count == 10_000)
    }

    @Test("a reference the limit stopped before is not expanded, and is no longer in skipped")
    func stoppedReferenceLeavesSkipped() throws {
        var b = DXFBuilder()
        b.blocks = [("B", (0, 0), [B.line((0, 0), (1, 0))])]
        b.entities = [
            B.insert("B", at: (0, 0)), B.insert("B", at: (5, 0)), B.insert("GONE", at: (9, 0)),
        ]
        let plain = try DXF.read(text: b.text())
        #expect(plain.skipped == ["INSERT": 3])
        let stopped = plain.expandingBlockReferences(limit: 1)
        // The first spends the budget; the second is not reached, and the missing one is.
        #expect(stopped.entities.count == 1)
        #expect(stopped.skipped == ["INSERT": 1])
        #expect(
            stopped.warnings == [
                .missingBlock(name: "GONE", count: 1), .expansionTruncated(limit: 1),
            ])
        let none = plain.expandingBlockReferences(limit: 0)
        #expect(none.entities.isEmpty && none.skipped == ["INSERT": 1])
        #expect(none.warnings.contains(.expansionTruncated(limit: 0)))
    }

    @Test("a drawing expanded twice holds each entity twice, as the doc comment says")
    func expandedTwice() throws {
        var b = DXFBuilder()
        b.blocks = [("B", (0, 0), [B.line((0, 0), (1, 0))])]
        b.entities = [B.insert("B", at: (0, 0), handle: "A1")]
        let option = try DXF.read(text: b.text(), options: .init(expandBlocks: true))
        #expect(option.entities.count == 1)
        #expect(option.expandingBlockReferences().entities.count == 2)
        // Read without the option it is once.
        #expect(try DXF.read(text: b.text()).expandingBlockReferences().entities.count == 1)
    }

    @Test("the attributes are the call's choice, and a title block's stay on its reference")
    func attributesAreChosen() throws {
        let plain = try DXF.read(text: Self.rich().text())
        let without = plain.expandingBlockReferences()
        let with = plain.expandingBlockReferences(attributes: true)
        // The visible attribute of the reference and the constant one of its block; the
        // invisible one stays on the reference.
        let added = with.entities.dropFirst(without.entities.count).compactMap {
            entity -> String? in
            if case .text(_, _, _, let string, _, _) = entity { return string }
            return nil
        }
        #expect(Set(added) == ["D-1", "ACME"] && added.count == 2)
        #expect(with.entities.count == without.entities.count + 2)
        #expect(plain.references.last?.attributes.count == 2)
    }

    // MARK: a drawing that was not read

    @Test("a drawing built by hand keeps the positions it had and names what it expands")
    func builtByHand() {
        let hello = DXF.TextContent("hello", syntax: .text)
        let block = DXF.Block(
            name: "B", identity: .init(handle: "BB", locator: "BLOCKS:0"),
            entities: [
                .line(a: .init(0, 0), b: .init(1, 0), layer: "0", color: 256),
                .text(
                    at: .init(0, 0), height: 2, rotationDeg: 0, string: "hello", layer: "0",
                    color: 256),
            ], textContents: [nil, hello])
        let line = DXF.Entity.line(a: .init(5, 5), b: .init(6, 5), layer: "0", color: 256)
        let reference = DXF.BlockReference(
            name: "B", insertion: .init(10, 0), identity: .init(handle: "R1", locator: "ENTITIES:1")
        )
        let drawing = DXF.Drawing(
            entities: [line], skipped: ["INSERT": 1], blocks: [block], references: [reference])
        #expect(drawing.identities.isEmpty && drawing.textContents.isEmpty)

        let expanded = drawing.expandingBlockReferences()
        #expect(expanded.entities.count == 3)
        #expect(expanded.identities.count == 3 && expanded.entityLineTypes.count == 3)
        #expect(expanded.textContents.count == 3)
        // The entity that was there is named as it was, by its position.
        #expect(expanded.identity(ofEntityAt: 0) == drawing.identity(ofEntityAt: 0))
        #expect(expanded.identities[0] == .init(locator: "ENTITIES:0"))
        #expect(expanded.identities[1].id == "R1/BLOCKS:0/0")
        #expect(expanded.identities[2].via == ["R1"] && expanded.identities[2].blocks == ["B"])
        #expect(expanded.textContent(ofEntityAt: 0) == nil)
        #expect(expanded.textContent(ofEntityAt: 2)?.plain == "hello")
        #expect(expanded.lineTypeName(ofEntityAt: 1) == nil)
        #expect(expanded.skipped.isEmpty)
    }

    @Test("a reference built by hand with fewer than one row or column is placed once")
    func handBuiltArray() {
        let block = DXF.Block(
            name: "B", identity: .init(locator: "BLOCKS:0"),
            entities: [.point(at: .init(0, 0), layer: "0", color: 256)])
        for (columns, rows) in [(0, 0), (-3, 1), (1, -1), (Int.min, Int.min)] {
            let reference = DXF.BlockReference(
                name: "B", insertion: .init(0, 0), columns: columns, rows: rows,
                identity: .init(handle: "R", locator: "ENTITIES:0"))
            let drawing = DXF.Drawing(
                skipped: ["INSERT": 1], blocks: [block], references: [reference])
            let expanded = drawing.expandingBlockReferences()
            #expect(expanded.entities.count == 1, "\(columns) by \(rows)")
            #expect(expanded.identities.map(\.id) == ["R/BLOCKS:0/0"], "\(columns) by \(rows)")
            #expect(expanded.skipped.isEmpty && expanded.warnings.isEmpty)
        }
    }

    @Test("parallel arrays of the wrong length are taken as absent, not as stale entries")
    func staleArrays() {
        let block = DXF.Block(
            name: "B", identity: .init(locator: "BLOCKS:0"),
            entities: [.point(at: .init(0, 0), layer: "0", color: 256)])
        let drawing = DXF.Drawing(
            entities: [
                .point(at: .init(1, 0), layer: "0", color: 256),
                .point(at: .init(2, 0), layer: "0", color: 256),
            ], identities: [.init(handle: "ONLY", locator: "ENTITIES:0")],
            entityLineTypes: ["DASHED"], textContents: [], blocks: [block],
            references: [
                DXF.BlockReference(name: "B", insertion: .init(0, 0), identity: .init(locator: "R"))
            ])
        let expanded = drawing.expandingBlockReferences()
        #expect(expanded.entities.count == 3)
        #expect(expanded.identities.map(\.id) == ["ENTITIES:0", "ENTITIES:1", "R/BLOCKS:0/0"])
        #expect(expanded.entityLineTypes == [nil, nil, nil])
        #expect(expanded.textContents.count == 3)
    }
}
