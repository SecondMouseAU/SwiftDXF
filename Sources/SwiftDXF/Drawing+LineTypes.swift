extension DXF.Drawing {
    /// The layer record called `name`, compared case-insensitively.
    public func layer(named name: String) -> DXF.Layer? {
        layers.first(named: name)
    }

    /// The line type record called `name`, compared case-insensitively.
    public func lineType(named name: String) -> DXF.LineType? {
        lineTypes.first(named: name)
    }

    /// The line type name written on the entity at `index` (group 6), or `nil` when it has none.
    public func lineTypeName(ofEntityAt index: Int) -> String? {
        guard entityLineTypes.count == entities.count, entityLineTypes.indices.contains(index)
        else { return nil }
        return entityLineTypes[index]
    }

    /// The name of the line type the entity at `index` is drawn with.
    ///
    /// An entity with no line type, or `BYLAYER`, takes its layer's. `BYBLOCK` is `Continuous` for
    /// model-space entities, which have no block to take it from. A named type is returned with
    /// the spelling of the `LTYPE` table when the table has it. Use ``lineType(named:)`` for the
    /// dash pattern.
    public func effectiveLineType(ofEntityAt index: Int) -> String {
        guard index >= 0, index < entities.count else { return Self.continuous }
        let written = lineTypeName(ofEntityAt: index)
        let name: String
        switch written?.uppercased() {
        case nil, "BYLAYER":
            name = layer(named: entities[index].layer)?.lineTypeName ?? Self.continuous
        case "BYBLOCK":
            name = Self.continuous
        default:
            name = written ?? Self.continuous
        }
        return lineType(named: name)?.name ?? name
    }

    /// The line type scale written on the entity at `index` (group 48), or `nil` when it has none.
    public func lineTypeScale(ofEntityAt index: Int) -> Double? {
        guard entityLineTypeScales.count == entities.count,
            entityLineTypeScales.indices.contains(index)
        else { return nil }
        return entityLineTypeScales[index]
    }

    /// The factor that takes a ``DXF/LineType/pattern`` to the lengths drawn for the entity at
    /// `index`: ``lineTypeScale`` times the entity's own scale, each 1 when the file has none.
    ///
    /// An entity that came out of a block reference has the scale written on it in the block;
    /// neither the reference's own group 48 nor its geometric scale is multiplied in.
    public func effectiveLineTypeScale(ofEntityAt index: Int) -> Double {
        (lineTypeScale ?? 1) * (lineTypeScale(ofEntityAt: index) ?? 1)
    }

    /// Whether the entity at `index` is on a layer that is on and not frozen.
    ///
    /// An entity on a layer missing from the layer table counts as visible.
    public func isVisible(entityAt index: Int) -> Bool {
        guard index >= 0, index < entities.count else { return false }
        return layer(named: entities[index].layer)?.isVisible ?? true
    }

    private static let continuous = "Continuous"
}
