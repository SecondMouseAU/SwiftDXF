extension DXF {
    /// An `INSERT`: a placement of a named ``Block``, possibly as a rectangular array.
    ///
    /// The values it carries, such as a title block's, are its ``attributes``.
    public struct BlockReference: Equatable, Sendable {
        public var name: String
        public var insertion: Point
        public var scaleX: Double
        public var scaleY: Double
        public var scaleZ: Double
        /// Rotation about the insertion point, in degrees (group 50).
        public var rotation: Double
        /// Array columns (group 70), at least 1.
        public var columns: Int
        /// Array rows (group 71), at least 1.
        public var rows: Int
        /// Distance between columns (group 44), along the rotated x axis.
        public var columnSpacing: Double
        /// Distance between rows (group 45), along the rotated y axis.
        public var rowSpacing: Double
        public var layer: String
        public var color: Int
        /// The line type as written (group 6), or `nil` for by-layer.
        public var lineType: String?
        /// The extrusion direction (groups 210, 220, 230), the normal of the plane the insertion
        /// point and rotation are written in. `(0, 0, -1)` mirrors the block's x axis.
        public var extrusion: Point
        public var identity: Identity
        /// The `ATTRIB`s the reference carries, in file order.
        ///
        /// Each is where the file drew it, in the coordinates of the space the reference is in; an
        /// array carries one set, not one per instance.
        public var attributes: [Attribute]

        public init(
            name: String, insertion: Point, scaleX: Double = 1, scaleY: Double = 1,
            scaleZ: Double = 1, rotation: Double = 0, columns: Int = 1, rows: Int = 1,
            columnSpacing: Double = 0, rowSpacing: Double = 0, layer: String = "0",
            color: Int = 256, lineType: String? = nil, extrusion: Point = Point(0, 0, 1),
            identity: Identity, attributes: [Attribute] = []
        ) {
            self.name = name
            self.insertion = insertion
            self.scaleX = scaleX
            self.scaleY = scaleY
            self.scaleZ = scaleZ
            self.rotation = rotation
            self.columns = columns
            self.rows = rows
            self.columnSpacing = columnSpacing
            self.rowSpacing = rowSpacing
            self.layer = layer
            self.color = color
            self.lineType = lineType
            self.extrusion = extrusion
            self.identity = identity
            self.attributes = attributes
        }
    }

    /// Settings for reading a DXF.
    public struct ReadOptions: Equatable, Sendable {
        /// Flatten every top-level `INSERT` into ``Drawing/entities``, with the reference
        /// recorded in each identity's ``Identity/via``.
        ///
        /// Off by default: a title block then stays out of the entities, and `INSERT` stays in
        /// ``Drawing/skipped``.
        ///
        /// A drawing already read is expanded with
        /// ``Drawing/expandingBlockReferences(limit:attributes:)``, which gives the same drawing.
        public var expandBlocks: Bool
        /// Leave out entities flagged as paper space (group 67).
        ///
        /// This is what `ezdxf`'s `modelspace()` does.
        ///
        /// Off by default, which reads them into ``Drawing/entities`` as this reader always has;
        /// ``Drawing/paperSpace`` counts them either way.
        public var skipPaperSpace: Bool
        /// Flatten the attributes the references carry into ``Drawing/entities``, as `TEXT`.
        ///
        /// This expands the blocks too, as ``expandBlocks`` does.
        ///
        /// Each visible ``Attribute`` becomes a `.text` whose identity names its reference in
        /// ``Identity/via`` and keeps the attribute's handle; an invisible one stays on the
        /// reference. A visible constant attribute (``AttributeFlags/constant``), which no
        /// reference carries, comes through from the block's definition; an invisible one stays
        /// out. They are the text AutoCAD draws for the reference. A `BYBLOCK` colour is the
        /// reference's.
        ///
        /// Off by default: the values are on ``BlockReference/attributes`` either way, and
        /// ``Drawing/entities`` then holds only what the blocks draw.
        public var expandAttributes: Bool

        public init(
            expandBlocks: Bool = false, skipPaperSpace: Bool = false, expandAttributes: Bool = false
        ) {
            self.expandBlocks = expandBlocks
            self.skipPaperSpace = skipPaperSpace
            self.expandAttributes = expandAttributes
        }
    }

    /// Something a reader did to a file that a consumer should not miss.
    public enum Warning: Equatable, Sendable, CustomStringConvertible {
        /// Entities of `type` written in an object coordinate system whose normal (the extrusion,
        /// groups 210, 220, 230) is not along z, which a planar entity cannot carry. They were read
        /// as if it were, so they sit where the file wrote them rather than where they are drawn.
        ///
        /// Counts every such entity of the model space and of the blocks.
        case extrusionNotApplied(type: String, count: Int)
        /// A reference names a block the file does not define.
        case missingBlock(name: String, count: Int)
        /// A block contains itself, directly or through other blocks; the inner reference was
        /// dropped.
        case blockCycle(name: String)
        /// Expansion stopped at the nesting limit.
        case blockNestingTooDeep(name: String)
        /// References whose extrusion is not along z, which a planar drawing cannot carry; they
        /// were expanded as if it were.
        case unsupportedExtrusion(count: Int)
        /// Expansion stopped after about `limit` entities, so some references are not expanded.
        case expansionTruncated(limit: Int)
        /// Entities dropped by an expansion because a non-uniform scale cannot carry them
        /// exactly, by entity type.
        case notTransformed(type: String, count: Int)

        public var description: String {
            switch self {
            case .extrusionNotApplied(let type, let count):
                return "\(count) \(type) entities have an extrusion not along z, read as if it were"
            case .missingBlock(let name, let count):
                return "\(count) references to missing block \(name)"
            case .blockCycle(let name): return "block \(name) contains itself"
            case .blockNestingTooDeep(let name): return "block \(name) nests too deeply"
            case .expansionTruncated(let limit):
                return "expansion stopped after about \(limit) entities"
            case .unsupportedExtrusion(let count):
                return "\(count) references with an extrusion not along z were expanded flat"
            case .notTransformed(let type, let count):
                return "\(count) \(type) entities not carried through a non-uniform scale"
            }
        }
    }
}
