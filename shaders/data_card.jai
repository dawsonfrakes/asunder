//
// What the scripts and the graphics card share.
//

Vertex :: struct {
    p: Vector3;
    c: u32;    // color, and glow in the last byte
    n: u32;    // the normal in three signed bytes, then what it is made of and how it sways
}

// What changes with every picture, beside what the engine tells shaders by itself
Look_Now :: struct {
    murk:  Vector4;    // the color of the weather around the eye, and how thick it is
    flash: float;      // of a wound
    drain: float;      // how far color goes away
    wide:  float;      // the size of the picture that the pages are drawn for
    high:  float;
    time:  float;
}
look_now: [1] Look_Now;  @Buffer

// Ships, tools and all else that is made anew for every picture. Behind the solid things comes what is seen through.
MOVING_MAX :: 400000;
moving_vertices: [MOVING_MAX] Vertex;  @Buffer

// The islands as they look from afar, one behind the other, and then the nearest ones in full
FAR_ROOM      :: 14000;      // the most for one from afar
FAR_VERTICES  :: 1700000;    // and for all of them
LAND_SLOTS    :: 10;         // islands there are in full
SLOT_ROOM     :: 170000;     // what does not fit is not drawn
LAND_VERTICES :: FAR_VERTICES + LAND_SLOTS*SLOT_ROOM;
// Behind them are ribs and planks of the ships, each in its own space. They stay until somebody builds or shoots at them.
HULL_VERTICES :: 700000;
land_vertices: [LAND_VERTICES + HULL_VERTICES] Vertex;  @Buffer

GRASS_TILES :: 170;
GRASS_EACH  :: 6300;
grass_vertices: [GRASS_TILES*GRASS_EACH] Vertex;  @Buffer

// What stands on the islands, see models.jai. Two indices are in each number.
MODEL_VERTICES :: 438041;
MODEL_INDICES  :: 843189;
model_vertices: [MODEL_VERTICES] Vertex;  @Buffer
model_indices:  [(MODEL_INDICES + 1)/2] u32;  @Buffer

Stand :: struct {
    at:    Vector3;
    scale: float;
    yaw:   float;
    tint:  u32;
    slope: Vector2;
    first_vertex: s32;    // of the model, in model_vertices
}
MAX_STANDS :: 24000;
stands: [MAX_STANDS] Stand;  @Buffer

// A model in any turn and size, like the parts of ships: three rows of a matrix. Hulls are placed the same way.
Fitting :: struct {
    x, y, z: Vector4;
    tint:    u32;         // the wood or metal that the player chose
    first_vertex: s32;    // of the model, in model_vertices
    unused:  [2] s32;
}
MAX_FITTINGS :: 8000;
fittings: [MAX_FITTINGS] Fitting;  @Buffer

// The pages: at.z says which paint is dyed, and n where it is in the picture
PAINT_MAX :: 120000;
paint_vertices: [PAINT_MAX] Vertex;  @Buffer

//
// People
//

BONES        :: 78;
PART_KINDS   :: 17;
MAX_PEOPLE   :: 64;                          // drawn at once
LAYERS_MAX   :: MAX_PEOPLE*4;                // whoever has clothes of several of the four is drawn up to 4 times
ROWS_EACH    :: BONES*3 + 2 + PART_KINDS;    // three rows of a matrix for each bone, then where it stands, the skin, and each part of the outfit
person_rows: [LAYERS_MAX*ROWS_EACH] Vector4;  @Buffer

Person_Vertex :: struct {
    at:    [2] u32;    // four numbers of 16 bits: from the middle of the body, 32767 being 1.28 m. Then its Outfit_Part
    face:  u32;
    along: u32;        // the tangent. The last says which side the bitangent is on
    uv:    u32;
    bones: u32;
    parts: u32;        // how much each bone pulls, of 255. All 0 for cloth
}
PERSON_VERTICES :: 98696;
PERSON_INDICES  :: 493848;
person_vertices: [PERSON_VERTICES] Person_Vertex;  @Buffer
person_indices:  [PERSON_INDICES] u32;  @Buffer

// Clothes. Each garment is a grid of points that the graphics card moves: they fall, catch the wind, hold on to each other and
// slide over the body. The packing has laid the grids and tied the corners of the meshes to them.
CLOTH_POINTS :: 256;    // for one person, in all garments together
CLOTH_SLOTS  :: 256;    // people whose clothes are remembered
POINT_ROWS   :: 5;      // for each point in cloth_rest
STATE_ROWS   :: 3;      // and in the moving state: place, speed, facing
BODY_SHAPES  :: 16;     // capsules the cloth cannot enter, three rows each
KIND_ROWS    :: CLOTH_POINTS*POINT_ROWS + BODY_SHAPES*3;
LEGS         :: 4;      // thighs and shins, kept behind the points of each person
FIRST_LEG    :: 4;      // among the capsules
SLOT_ROWS    :: CLOTH_POINTS*STATE_ROWS + LEGS*2;
cloth_rest: [4*KIND_ROWS] Vector4;  @Buffer
cloth:      [CLOTH_SLOTS*SLOT_ROWS] Vector4;  @Buffer

Wearer :: struct {
    row, slot, kind, steps: s32;
    at:     Vector3;    // where the person is; the points are kept relative to that
    step:   float;      // seconds
    moved:  Vector3;    // since the last picture
    fresh:  float;      // 1: forget how the cloth hung, and start from rest
    wind:   Vector3;    // in the world
    time:   float;
    floor:  float;      // the ground, relative to the person
}
wearers: [LAYERS_MAX] Wearer;  @Buffer

// Where the points are while they are worked on
Loom :: struct {
    here:  Vector4;    // w: 0 for a point that is sewn on, and -1 for one that is not used
    next:  Vector4;
    goal:  Vector4;    // where the body would have it. w: how many steps were done
    start: Vector3;    // before this picture
    from:  Vector3;    // before this step
    speed: Vector3;
}
loom: [LAYERS_MAX*CLOTH_POINTS] Loom;  @Buffer
