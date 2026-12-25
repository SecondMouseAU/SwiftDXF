extension DXF {
    /// A block definition from the `BLOCKS` section.
    ///
    /// The block's own entities are read, and its `ATTDEF`s are ``attributeDefinitions``.
    /// `INSERT` references to a block are read too, and expanded into the drawing when
    /// ``ReadOptions/expandBlocks`` is set. Every drawing also holds the built-in blocks such as
    /// `*Model_Space` and the anonymous `*D` blocks that carry the drawn form of a dimension. A
    /// dimension names its own in ``Dimension/blockName``.
    public struct Block: Sendable {
        public var name: String
        public var identity: Identity
        /// The block's base point (group 10), `0, 0, 0` when absent.
        public var basePoint: Point
        /// Changing this clears ``identities``, ``entityLineTypes``, ``entityLineTypeScales`` and
        /// ``textContents``, which would no longer line up.
        public var entities: [Entity] {
            didSet {
                identities = []
                entityLineTypes = []
                entityLineTypeScales = []
                textContents = []
            }
        }
        /// One identity per entry in ``entities``, in the same order.
        public var identities: [Identity]
        /// One line type name (group 6, as written) per entry in ``entities``, `nil` when absent.
        public var entityLineTypes: [String?]
        /// One line type scale (group 48, as written) per entry in ``entities``, `nil` when absent.
        public var entityLineTypeScales: [Double?]
        /// One decoded string per entry in ``entities``, `nil` for an entity that is not text or
        /// whose string was not read from a file.
        public var textContents: [TextContent?]
        /// The `INSERT`s inside the block, which an expansion carries through with the block.
        public var references: [BlockReference]
        /// The `ATTDEF`s of the block, in file order: the attributes a reference to it can carry.
        public var attributeDefinitions: [AttributeDefinition]
        /// Entities of unmodelled types inside the block, by type then layer. `INSERT` is not
        /// counted, as ``references`` holds it, nor `ATTDEF`, as ``attributeDefinitions`` does.
        public var skippedByLayer: [String: [String: Int]]

        public init(
            name: String, identity: Identity, basePoint: Point = .init(0, 0, 0),
            entities: [Entity] = [], identities: [Identity] = [], entityLineTypes: [String?] = [],
            textContents: [TextContent?] = [], references: [BlockReference] = [],
            skippedByLayer: [String: [String: Int]] = [:],
            attributeDefinitions: [AttributeDefinition] = [], entityLineTypeScales: [Double?] = []
        ) {
            self.name = name
            self.identity = identity
            self.basePoint = basePoint
            self.entities = entities
            self.identities = identities
            self.entityLineTypes = entityLineTypes
            self.textContents = textContents
            self.references = references
            self.skippedByLayer = skippedByLayer
            self.attributeDefinitions = attributeDefinitions
            self.entityLineTypeScales = entityLineTypeScales
        }

        /// The block's handle (group 5), or `nil` when the file has none.
        public var handle: String? { identity.handle }
    }
}
