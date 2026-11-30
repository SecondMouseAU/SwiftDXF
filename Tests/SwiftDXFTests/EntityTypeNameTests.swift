import Foundation
import Testing

@testable import SwiftDXF

/// `DXF.Entity.typeName`: the DXF record type that names each case, spelled as the reader's own
/// counts and warnings spell it.
@Suite("Entity type names")
struct EntityTypeNameTests {
    /// One per case of `DXF.Entity`.
    ///
    /// None of the switches has a `default`. A case added to `DXF.Entity` stops this file compiling
    /// at `init(_:)` until it is added here, and then at `recordType` and `sample` until each says
    /// what the new case is called and how to build one.
    enum Kind: CaseIterable {
        case line
        case circle
        case arc
        case ellipse
        case point
        case text
        case polyline
        case dimension
        case spline
        case hatch
        case leader
        case tolerance
        case solid
        case wipeout
        case face3D

        init(_ entity: DXF.Entity) {
            switch entity {
            case .line: self = .line
            case .circle: self = .circle
            case .arc: self = .arc
            case .ellipse: self = .ellipse
            case .point: self = .point
            case .text: self = .text
            case .polyline: self = .polyline
            case .dimension: self = .dimension
            case .spline: self = .spline
            case .hatch: self = .hatch
            case .leader: self = .leader
            case .tolerance: self = .tolerance
            case .solid: self = .solid
            case .wipeout: self = .wipeout
            case .face3D: self = .face3D
            }
        }

        /// What the DXF reference calls the record this case is read from, written out here and
        /// not taken from the library.
        var recordType: String {
            switch self {
            case .line: return "LINE"
            case .circle: return "CIRCLE"
            case .arc: return "ARC"
            case .ellipse: return "ELLIPSE"
            case .point: return "POINT"
            case .text: return "TEXT"
            case .polyline: return "POLYLINE"
            case .dimension: return "DIMENSION"
            case .spline: return "SPLINE"
            case .hatch: return "HATCH"
            case .leader: return "LEADER"
            case .tolerance: return "TOLERANCE"
            case .solid: return "SOLID"
            case .wipeout: return "WIPEOUT"
            case .face3D: return "3DFACE"
            }
        }

        /// A value of this case, built by hand.
        var sample: DXF.Entity {
            let origin = DXF.Point(0, 0)
            switch self {
            case .line: return .line(a: origin, b: DXF.Point(1, 0), layer: "L", color: 1)
            case .circle: return .circle(center: origin, radius: 1, layer: "L", color: 1)
            case .arc:
                return .arc(
                    center: origin, radius: 1, startDeg: 0, endDeg: 90, layer: "L", color: 1)
            case .ellipse:
                return .ellipse(
                    center: origin, majorAxis: DXF.Point(2, 0), ratio: 0.5, startParam: 0,
                    endParam: 2 * .pi, layer: "L", color: 1)
            case .point: return .point(at: origin, layer: "L", color: 1)
            case .text:
                return .text(
                    at: origin, height: 1, rotationDeg: 0, string: "x", layer: "L", color: 1)
            case .polyline:
                return .polyline(
                    vertices: [DXF.PolyVertex(origin), DXF.PolyVertex(DXF.Point(1, 0))],
                    closed: false, layer: "L", color: 1)
            case .dimension:
                return .dimension(
                    DXF.Dimension(
                        kind: .linear, measurement: nil, textOverride: nil, textPosition: origin,
                        defPoint: origin, layer: "L", color: 1))
            case .spline: return .spline(DXF.Spline(degree: 3, layer: "L", color: 1))
            case .hatch:
                return .hatch(DXF.Hatch(patternName: "SOLID", isSolid: true, layer: "L", color: 1))
            case .leader: return .leader(DXF.Leader(vertices: [origin], layer: "L", color: 1))
            case .tolerance:
                return .tolerance(DXF.Tolerance(insertion: origin, text: "x", layer: "L", color: 1))
            case .solid: return .solid(DXF.Solid(corners: [origin], layer: "L", color: 1))
            case .wipeout: return .wipeout(DXF.Wipeout(boundary: [origin], layer: "L", color: 1))
            case .face3D: return .face3D(DXF.Face3D(corners: [origin], layer: "L", color: 1))
            }
        }
    }

    /// A record of `type` on layer `L`, flagged paper space when `paper` is set.
    static func record(_ type: String, paper: Bool = false) -> String {
        RawDXF.record(type, paper ? [(8, "L"), (67, "1")] : [(8, "L")])
    }

    @Test("every case of DXF.Entity is named after its record type")
    func everyCaseIsNamed() {
        #expect(Kind.allCases.count == 15)
        for kind in Kind.allCases {
            #expect(Kind(kind.sample) == kind)
            #expect(kind.sample.typeName == kind.recordType)
        }
        #expect(Set(Kind.allCases.map(\.recordType)).count == Kind.allCases.count)
    }

    @Test("a record of that name is the record the reader reads as that case")
    func theNameIsARecordTheReaderReads() throws {
        for kind in Kind.allCases {
            let dwg = try DXF.read(text: RawDXF.entities([Self.record(kind.recordType)]))
            #expect(dwg.skipped.isEmpty, "\(kind.recordType) was skipped")
            #expect(dwg.entities.count == 1, "\(kind.recordType) was not read")
            if let entity = dwg.entities.first {
                #expect(Kind(entity) == kind)
                #expect(entity.typeName == kind.recordType)
            }
        }
    }

    @Test("the record that names a case is counted under that name, as paperSpace shows")
    func theNameIsTheKeyTheReaderCountsUnder() throws {
        let text = RawDXF.entities(Kind.allCases.map { Self.record($0.recordType, paper: true) })
        let all = try DXF.read(text: text)
        // Paper space is counted by the record's type, the same string `skipped` is keyed by. The
        // two records that are not the one naming their case are in the next test.
        #expect(all.paperSpace.count == Kind.allCases.count)
        for kind in Kind.allCases {
            #expect(all.paperSpace[kind.recordType] == 1, "\(kind.recordType) is not a key")
        }
        #expect(Set(all.entities.map(\.typeName)) == Set(all.paperSpace.keys))

        let none = try DXF.read(text: text, options: .init(skipPaperSpace: true))
        #expect(none.entities.isEmpty && none.paperSpace == all.paperSpace)
    }

    @Test("a type the reader skips is keyed by its own name, and no entity has that name")
    func skippedKeysAreNotEntityNames() throws {
        var records = Kind.allCases.map { Self.record($0.recordType) }
        records.insert(Self.record("TRACE"), at: 3)
        let dwg = try DXF.read(text: RawDXF.entities(records))
        #expect(dwg.skipped == ["TRACE": 1] && dwg.skippedByLayer == ["TRACE": ["L": 1]])
        #expect(dwg.entities.count == Kind.allCases.count)
        #expect(!dwg.entities.map(\.typeName).contains("TRACE"))
    }

    @Test(
        "a record type the reader counts as written is not the name of its case: MTEXT, LWPOLYLINE")
    func countedAsWrittenNotAsNamed() throws {
        let text = RawDXF.entities([
            Self.record("MTEXT", paper: true), Self.record("LWPOLYLINE", paper: true),
        ])
        let dwg = try DXF.read(text: text)
        #expect(dwg.paperSpace == ["MTEXT": 1, "LWPOLYLINE": 1])
        #expect(dwg.entities.map(\.typeName) == ["TEXT", "POLYLINE"])
    }

    @Test("a case read from more than one record type has one name")
    func oneNameForTwoRecordTypes() throws {
        let dwg = try DXF.read(
            text: RawDXF.entities([
                Self.record("TEXT"), Self.record("MTEXT"), Self.record("POLYLINE"),
                Self.record("LWPOLYLINE"),
            ]))
        #expect(dwg.entities.map(\.typeName) == ["TEXT", "TEXT", "POLYLINE", "POLYLINE"])
        #expect(dwg.skipped.isEmpty)
    }

    @Test("the warnings that name an entity say what typeName says, except the extrusion one")
    func warningsSpellItAlike() throws {
        // A tilted LWPOLYLINE is warned about by the record as written; the entity is a polyline.
        let tilted = RawDXF.record(
            "LWPOLYLINE", (8, "L"), (210, "1"), (220, "0"), (230, "0"), (10, "0"), (20, "0"))
        let dwg = try DXF.read(text: RawDXF.entities([tilted]))
        #expect(dwg.warnings == [.extrusionNotApplied(type: "LWPOLYLINE", count: 1)])
        #expect(dwg.entities.map(\.typeName) == ["POLYLINE"])

        // The contour layer names what it ignores with typeName.
        let ignored: [Kind] = [.tolerance, .solid, .wipeout, .face3D]
        let result = try DXF.read(
            text: RawDXF.entities(ignored.map { Self.record($0.recordType) })
        ).contours()
        let named = result.warnings.compactMap { warning -> String? in
            if case .ignoredEntities(let type, _) = warning { return type }
            return nil
        }
        #expect(named.sorted() == ignored.map(\.recordType).sorted())
    }
}
