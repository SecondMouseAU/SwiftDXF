import Foundation
import Testing

@testable import SwiftDXF

/// `DIMRND`: group 45 of a `DIMSTYLE` record and of a dimension's overrides, and `$DIMRND`.
@Suite("DXF dimension rounding")
struct DimensionRoundingTests {

    /// A `DIMSTYLE` table of records named with their group 45, or without one for `nil`.
    static func styles(_ records: [(String, String?)]) -> [String] {
        [
            RawDXF.table(
                "DIMSTYLE",
                records.map { name, rounding in
                    var tags: [(Int, String)] = [(2, name), (271, "2")]
                    if let rounding { tags.append((45, rounding)) }
                    return RawDXF.record("DIMSTYLE", tags)
                })
        ]
    }

    /// `DSTYLE` extended data that states `DIMRND` as `value`.
    static func override(_ value: String) -> [(Int, String)] {
        [
            (1001, "ACAD"), (1000, "DSTYLE"), (1002, "{"), (1070, "45"), (1040, value),
            (1002, "}"),
        ]
    }

    static func dimension(_ dwg: DXF.Drawing) throws -> DXF.Dimension {
        try #require(DimensionTests.dimensions(dwg).first)
    }

    @Test("group 45 of a DIMSTYLE record is its rounding, and a record without it states none")
    func styleRecord() throws {
        let dwg = try AngleUnitTests.inline(
            tables: Self.styles([("STD", "5"), ("FINE", "0.25"), ("OFF", "0.0"), ("BLANK", nil)]))
        func variables(_ name: String) -> DXF.DimensionStyle.Variables? {
            dwg.dimensionStyles.first { $0.name == name }?.variables
        }
        #expect(variables("STD")?.rounding == 5 && variables("STD")?.effectiveRounding == 5)
        #expect(variables("FINE")?.rounding == 0.25)
        // Zero is a stated value: it is kept, and the step it gives is none.
        let off = try #require(variables("OFF"))
        #expect(off.rounding == 0 && off.effectiveRounding == nil)
        let blank = try #require(variables("BLANK"))
        #expect(blank.rounding == nil && blank.effectiveRounding == nil)
        // The other variables of the record are read as before.
        #expect(variables("STD")?.decimalPlaces == 2)
        // The dimension names STD and has no override.
        let dim = try Self.dimension(dwg)
        #expect(dim.styleOverrides == .init())
        #expect(dwg.styleVariables(of: dim).rounding == 5)
    }

    @Test("a dimension's override states its rounding, as a 1040 or a 1070 value")
    func dimensionOverride() throws {
        let real = try Self.dimension(try AngleUnitTests.inline(extra: Self.override("0.5")))
        #expect(real.styleOverrides == .init(rounding: 0.5))
        let whole: [(Int, String)] = [
            (1001, "ACAD"), (1000, "DSTYLE"), (1002, "{"), (1070, "45"), (1070, "10"),
            (1070, "271"), (1070, "1"), (1002, "}"),
        ]
        let integer = try Self.dimension(try AngleUnitTests.inline(extra: whole))
        #expect(integer.styleOverrides == .init(decimalPlaces: 1, rounding: 10))
        // A value that is not a number states nothing.
        let bad = try Self.dimension(try AngleUnitTests.inline(extra: Self.override("five")))
        #expect(bad.styleOverrides.rounding == nil)
    }

    @Test("$DIMRND is the header's rounding, in dimensionDefaults and still in headerVariables")
    func header() throws {
        let dwg = try AngleUnitTests.inline(header: ["9\n$DIMRND\n40\n2.5", "9\n$DIMDEC\n70\n1"])
        #expect(dwg.dimensionDefaults == .init(decimalPlaces: 1, rounding: 2.5))
        #expect(dwg.headerVariables["$DIMRND"]?.value(40)?.real == 2.5)
        let none = try AngleUnitTests.inline(header: ["9\n$DIMDEC\n70\n1"])
        #expect(none.dimensionDefaults.rounding == nil)
        // Written in the wrong group, it is not read as the rounding.
        let wrong = try AngleUnitTests.inline(header: ["9\n$DIMRND\n70\n5"])
        #expect(wrong.dimensionDefaults.rounding == nil)
        #expect(wrong.headerVariables["$DIMRND"]?.value(70)?.integer == 5)
    }

    @Test("the override wins over the record, and the header is never the style's value")
    func mergeOrder() throws {
        let tables = Self.styles([("STD", "5"), ("BLANK", nil)])
        let header = ["9\n$DIMRND\n40\n100"]

        // Override over record.
        let both = try AngleUnitTests.inline(
            extra: Self.override("0.5"), tables: tables, header: header)
        #expect(both.styleVariables(of: try Self.dimension(both)).rounding == 0.5)

        // An override of zero turns the record's rounding off: it is not taken for unstated.
        let off = try AngleUnitTests.inline(
            extra: Self.override("0.0"), tables: tables, header: header)
        let resolved = off.styleVariables(of: try Self.dimension(off))
        #expect(resolved.rounding == 0 && resolved.effectiveRounding == nil)

        // No override: the record's.
        let record = try AngleUnitTests.inline(tables: tables, header: header)
        #expect(record.styleVariables(of: try Self.dimension(record)).rounding == 5)

        // An override of something else leaves the record's rounding in force.
        let other: [(Int, String)] = [
            (1001, "ACAD"), (1000, "DSTYLE"), (1002, "{"), (1070, "271"), (1070, "4"),
            (1002, "}"),
        ]
        let kept = try AngleUnitTests.inline(extra: other, tables: tables, header: header)
        let keptVariables = kept.styleVariables(of: try Self.dimension(kept))
        #expect(keptVariables.rounding == 5 && keptVariables.decimalPlaces == 4)

        // Neither states it: nil, and the header's 100 is not used.
        let blank = try AngleUnitTests.inline(tables: tables, header: header, style: "BLANK")
        #expect(blank.styleVariables(of: try Self.dimension(blank)).rounding == nil)
        #expect(blank.dimensionDefaults.rounding == 100)

        // A style the drawing does not hold: the override alone.
        let missing = try AngleUnitTests.inline(
            extra: Self.override("2"), header: header, style: "NOSUCH")
        #expect(missing.styleVariables(of: try Self.dimension(missing)).rounding == 2)
    }

    @Test("filling takes the rounding from the base only where it is not stated")
    func filling() {
        typealias Variables = DXF.DimensionStyle.Variables
        let base = Variables(decimalPlaces: 3, rounding: 5)
        #expect(Variables().filling(from: base).rounding == 5)
        #expect(Variables(rounding: 0).filling(from: base).rounding == 0)
        #expect(
            Variables(rounding: 1).filling(from: base) == Variables(decimalPlaces: 3, rounding: 1))
        #expect(Variables(rounding: 1).filling(from: Variables()).rounding == 1)
    }

    @Test("the effective rounding is the step when it is positive and finite, else none")
    func effective() {
        typealias Variables = DXF.DimensionStyle.Variables
        #expect(Variables(rounding: 5).effectiveRounding == 5)
        #expect(Variables(rounding: 0.125).effectiveRounding == 0.125)
        #expect(Variables(rounding: 0).effectiveRounding == nil)
        #expect(Variables(rounding: -1).effectiveRounding == nil)
        #expect(Variables(rounding: .infinity).effectiveRounding == nil)
        #expect(Variables(rounding: .nan).effectiveRounding == nil)
        #expect(Variables().effectiveRounding == nil)
    }

    @Test("ezdxf's fixture states a rounding of zero in every style and in the header")
    func fixture() throws {
        let dwg = try DimensionTests.fixture()
        #expect(!dwg.dimensionStyles.isEmpty)
        #expect(dwg.dimensionStyles.allSatisfy { $0.variables.rounding == 0 })
        #expect(dwg.dimensionDefaults.rounding == 0)
        for d in DimensionTests.dimensions(dwg) {
            #expect(dwg.styleVariables(of: d).effectiveRounding == nil)
        }
    }
}
