// How data/models.bin is laid out: Kit_File, the vertices, then the indices of each.

Kit_Mesh :: struct {
    first_vertex: s32;
    first_index, count: u32;    // count of indices
    pivot: Vector3;             // of a part that moves
}

// The whole model twice, fine and coarse, and its moving part twice, if it has one
Kit_Model :: struct { mesh: [4] Kit_Mesh; }

Kit_File :: struct {
    magic: u32;
    vertices, indices: u32;
    models: [MODELS] Kit_Model;
}
kit_head: Kit_File;

// What a vertex is made of, beyond the kinds in shapes.jai: these take a color from the ship.
TINT_WOOD  :: 7;
TINT_METAL :: 8;
