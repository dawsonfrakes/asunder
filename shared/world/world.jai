
// The shards: floating islands built from one number. The grid that is drawn is
// the grid that is collided with, so nobody floats above or sinks into the ground.
SHARDS          :: 200;
CELLS           :: 72;
SIDE            :: CELLS + 1;
GROWN           :: 40;    // trees, spires and ruins
CHESTS          :: 6;     // and after them the chests. The first is a large one
CANISTERS       :: 5;     // of fuel
FRUIT           :: 6;     // bushes with berries
FOUND           :: CHESTS + CANISTERS + FRUIT;
PROPS_PER_SHARD :: GROWN + FOUND;
MOST_PIECES          :: 6;     // the most that a tree, a spire or a ruin breaks into
MAX_PROPS       :: SHARDS*PROPS_PER_SHARD;
WORLD_FLOOR     :: -260.0;    // below this the storm takes you

Prop_Kind :: enum u8 {
    NONE;
    SPIRE;
    TREE;
    RUIN;
    CHEST;    // stuff: 1 for a large one
    FUEL;
    BERRIES;  // only what hangs on the bush, which is one of the rocks
}

// Something that can be salvaged: one model, and lumps of ore on it.
Prop :: struct {
    #as using placed: Placed;
    kind: Prop_Kind;
    stuff, stuff2: u8;    // which materials it gives
    height: float;
    first_piece: s32;     // the solids it breaks into. They lie about when it is gone
    pieces: s32;
}

// What stands on the land, as the shapes that are both drawn (land_art.jai) and bumped into.
// There is one list, so nothing is solid that cannot be seen, and nothing seen is hollow.
// Each island has its own part of the list, so that several can be built at the same time.
ROOM_SOLIDS :: 6500;
ROOM_ROCKS  :: 760;
MAX_SOLIDS  :: SHARDS*ROOM_SOLIDS;
MAX_ROCKS   :: SHARDS*ROOM_ROCKS;

Solid_Kind :: enum u8 {
    LIMB;
    LUMP;
    EGG;
    BOX;
}

Look_As :: enum u8 {
    TREE;
    ROCK;
    ORE;
    STONE;
}

// a ball around it
Solid :: struct {
    kind: Solid_Kind;
    look: Look_As;
    seed: u32;

    a, b: Vector3;

    // LIMB: from a to b, ra to rb thick. LUMP: middle a, half sizes b, ra rough. EGG: the same,
    // but smooth. BOX: middle a, half sizes b. All but limbs are turned by yaw.
    ra, rb, yaw: float;

    mid: Vector3;
    size: float;
}

// The outline of an island. No region has the same twice.
Form :: enum u8 {
    HILL;        // round and rolling, like home
    RIDGE;       // long and narrow, and high at one end
    TWINS;       // two islands and the neck between them
    MESA;        // a table with sheer sides on a lower skirt
    CRESCENT;
    HORN;        // one steep peak in the middle
    RING;        // the sky shows through its middle
    SHELVES;     // three floors, one above another
    BOWL;        // a hollow behind a high rim
    PILLAR;      // small above and very deep below
    STAR;        // capes, and bays between them
    RIFT;        // split through the middle
}

// The color of its turf and leaves
Look_Of_Land :: enum u8 { MEADOW; GOLD; MOSS; HEATH; AUTUMN; PALE; DUSK; ASH; }

// What stands on it
Cover :: enum u8 { MIXED; WOOD; MEADOW; BARE; TOWN; }

Shard :: struct {
    center: Vector3;
    radius, depth: float;
    form: Form;
    look: Look_Of_Land;
    cover: Cover;
    way: float;      // which way the form points
    rough: float;    // how high its hills are
    seed: u32;

    cell: float;
    first_rock, rocks: s32;
    builds: s32;                  // the first of the rocks: the spawn tower, then the buildings
    first_bank, banks: s32;       // the last of the rocks: the knowledge banks
    first_solid, solids: s32;

    top, bottom: [SIDE*SIDE] float;    // heights relative to center.y. Solid where top>bottom
}

ISLAND_NAMES :: string.[    // the first is where everybody begins. Two lines to a region
    "Harrow Lea", "Wickfield", "Thornmere", "Pale Orchard",
        "Tumbledown", "Sparrow Green", "The Milestone", "Finch Common",
    "Gullrest", "Old Tamsin", "Sundown Croft",
        "Long Shadow", "Amberley", "The Last Gate",
    "Mossgate", "The Anvil", "Larkspur Down", "Bramblecote",
        "Ling Hollow", "The Piper's Seat", "Grousemoor", "Purple Hob",
    "Hollow Crown", "Brackenholt", "Sister Fen",
        "Ivy Throne", "The Wet Wood", "Lichgate",
    "Lark's Rise", "Clover Hatch", "The Green Lady",
        "High Meadow", "Songless", "The Kite String",
    "Kettle Rise", "Embermoor", "Copperbough", "Tanner's Rest",
        "Acorn Hall", "Rustwater", "The Maple Crown", "Bonfire Hill",
    "Sheafstone", "The Threshing Floor", "Miller's Drift",
        "Flail and Sickle", "Granger's Loaf", "Goldacre",
    "Curlwater", "The Old Frond", "Adder's Cradle",
        "Snailback", "The Dripping Stair", "Bracken Deep",
    "Evensong", "The Blue Hour", "Candlewick", "Owlstair",
        "Compline", "The Bat Loft", "Dimlight", "Nightingale Row",
    "Saltless Shore", "First Frost", "Whitcombe",
        "The White Hare", "Rimestone", "Shiverwell",
    "Widow's Table", "Sorrow Down", "The Bent Bell",
        "Cairn of Crows", "The Weeping Stile", "Black Ling",
    "Fallow Teeth", "Red Tithe", "Hearthless", "The Burnt Mill",
        "Coalbright", "The Warm Stones", "Foxfire", "Tinder Hollow",
    "Goosewing", "Honeyfall", "Pantry Rock",
        "Cider Press", "Butterwell", "The Cheese Stone",
    "The Black Mirror", "Moth Hollow", "Starling's End",
        "Obsidian Cove", "The Drowned Star", "Inkwell",
    "Plum Abbey", "Quietstone", "The Mauve Steps", "Regent's Fall",
        "Amethyst Gate", "Lady Lavender", "The Dye Works", "Thistlecrown",
    "Vixen Tor", "Rowan Gate", "The Kindling",
        "The Red Burrow", "Brushtail", "Russet Lamp",
    "Swanlight", "Ghost Harbour", "The Chalk Hand",
        "Foam Rock", "The Pale Rider", "Gannet's Rest",
    "High Cinder", "Marrow Keep", "The Smelter's Grave", "Soot Hallow",
        "The Grate", "Ember's End", "Scoria", "The Iron Lung",
    "Icebound Mary", "The Cold Shoulder", "Glasswater",
        "Frostbite", "The Frozen Bell", "Snowblind",
    "Lantern Shelf", "Raven's Purse", "Nobody's Watch",
        "The Unlit Lamp", "Blackwater Loft", "Midwinter",
    "Ashen Stair", "The Long Tooth", "Brimstone Row", "Hob's Oven",
        "The Ash Garden", "Pumice Quay", "Old Furnace", "The Burnt Letter",
    "Thirst", "The Silent Quire", "Rattlebone",
        "The Cracked Bell", "Dustsong", "Hymn Rock",
    "Eelgrass", "The Sunken Choir", "Toadstool Reach",
        "Lilypad Throne", "The Sodden Arch", "Newt's Landing",
    "Bellfounder", "The Veil", "Nettlebed",
        "The Empty Chair", "Weaver's Sorrow", "Blackveil",
    "Firebrick", "The Red Throat", "Potter's Ruin", "Slagfall",
        "The Glaze", "Claypit", "Cracked Urn", "The Bellows",
    "Harvest Moon", "Crimson Lamb", "The Butcher's Leaf",
        "The Red Orchard", "Sanguine", "Hangman's Maple",
    "Last Hearth", "The Going Down", "Dimsey",
        "The Snuffed Candle", "Dusk's Door", "Gloaming",
    "Strawman", "Chaff Hill", "The Empty Granary",
        "Scarecrow's Hat", "The Dry Well", "Winnow",
    "Rib of Heaven", "Ivory Landing", "The Dead Reckoner", "Splinterfield",
        "The Jawbone", "Knucklestone", "White Steeple", "The Ossuary",
    "Barrow Gale", "The Undertaker", "Coldharrow",
        "The Howling Door", "Cinder Cairn", "The Unmarked",
];


Land :: struct {
    seed: u32;
    shards: [SHARDS] Shard;
    props: [MAX_PROPS] Prop;
    solids: [MAX_SOLIDS] Solid;

    // Buildings, cliffs, hanging rock, boulders and bushes: what cannot be salvaged
    rocks: [MAX_ROCKS] Placed;

    towers: [REGIONS.count] Tower;
}

// The dead come back at the foot of the nearest one. There is one in every region, on its first island.
Tower :: struct {
    shard: int;
    at:    Vector3;
    yaw:   float;    // its front is towards -z
}

mix32 :: (a: u32) -> u32 {
    x := a;
    x ^= x >> 16;
    x = cast,no_check(u32)(cast(u64)x*0x7feb352d & 0xffffffff);

    x ^= x >> 15;
    x = cast,no_check(u32)(cast(u64)x*0x846ca68b & 0xffffffff);
    x ^= x >> 16;
    return x;
}

Dice :: struct { state: u32; }

roll :: (d: *Dice) -> float {
    d.state = cast,trunc(u32)(cast(u64)d.state + 0x9e3779b9);
    return cast(float)(mix32(d.state) >> 8)/cast(float)16777216.0;
}

between :: (d: *Dice, a: float, b: float) -> float { return a + (b - a)*roll(d); }

height_of :: (h: u32) -> float { return cast(float)(h >> 8)/8388608.0 - 1; }

floor_int :: (x: float) -> s32 {
    i := cast(s32)x;
    if cast(float)i > x  i -= 1;
    return i;
}

noise :: (x: float, z: float, seed: u32) -> float {
    ix := floor_int(x);
    iz := floor_int(z);
    fx := x - ix;
    fz := z - iz;

    u := fx*fx*(3 - 2*fx);
    v := fz*fz*(3 - 2*fz);

    // What the four corners have in common is mixed once
    s    := mix32(seed);
    near := mix32((cast,trunc(u32)iz) ^ s);
    far  := mix32((cast,trunc(u32)(iz + 1)) ^ s);
    left, right := cast,trunc(u32)ix, cast,trunc(u32)(ix + 1);
    a := height_of(mix32(left  ^ near));
    b := height_of(mix32(right ^ near));
    c := height_of(mix32(left  ^ far));
    d := height_of(mix32(right ^ far));

    return (a + (b - a)*u)*(1 - v) + (c + (d - c)*u)*v;
}

clamp01 :: (x: float) -> float { return ifx x < 0 then 0.0 else ifx x > 1 then 1.0 else x; }

smooth01 :: (x: float) -> float {
    t := clamp01(x);
    return t*t*(3 - 2*t);
}

// How far inside the outline a place is, 1 at the heart of it and below 0 outside, and how much higher
// than the rest it is there, as a share of the radius
outline :: (s: *Shard, x: float, z: float) -> inside: float, lift: float {
    n := 0.20*noise(x/s.radius*2.1, z/s.radius*2.1, s.seed)
       + 0.07*noise(x/s.radius*6, z/s.radius*6, s.seed + 1);
    c, d := cos(s.way), sin(s.way);
    u := (x*c + z*d)/s.radius;
    v := (z*c - x*d)/s.radius;
    r := sqrt(u*u + v*v);
    away :: (u: float, v: float) -> float { return sqrt(u*u + v*v); }

    if #complete s.form == {
        case .HILL;
            return 1 - r + n, 0;
        case .RIDGE;
            t := (1 - away(u/1.08, v/0.46))*0.7 + n*0.7;
            return t, 0.36*smooth01((u + 0.7)/1.5)*(1 - smooth01(abs(v + n*0.3)/0.34));
        case .TWINS;
            a := 1.15 - away(u + 0.52, v)/0.46;
            b := 1.15 - away(u - 0.62, v)/0.36;
            neck := (0.17 - abs(v + 0.10*sin(u*5)))*3 - max(abs(u) - 0.7, 0.0)*6;
            t := max(max(a*0.8, b*0.7) + n*0.8, neck + n*0.4);
            return t, 0.16*smooth01((u - 0.15)/0.5);
        case .MESA;
            return 1 - r + n, 0.27*smooth01((0.60 - r + n*0.7)*9) + 0.07*smooth01((0.30 - r + n)*10);
        case .CRESCENT;
            bay := (away(u - 0.52, v) - 0.56)*1.5;
            return min(1 - r, bay) + n*0.6, 0.14*smooth01((-u - 0.1)/0.7);
        case .HORN;
            k := clamp01(1 - r/0.52 + n*0.5);
            return 1 - r + n, 0.44*k*k*(3 - 2*k);
        case .RING;
            return 0.36 - abs(r - 0.66)*1.25 + n*0.5, 0.10*smooth01(sin(atan2(v, u)*3 + s.way)*2);
        case .SHELVES;
            floor := (u + 1)*1.5 + n*1.2;
            low   := cast(float)floor_int(floor);
            return 1 - r + n, 0.135*clampf(low + smooth01((floor - low)*7), 0, 3);
        case .BOWL;
            rim := smooth01((r - 0.34 + n*0.5)*5);
            // One way in on foot
            if u < 0  rim *= smooth01((abs(v) - 0.10)*9);
            return 1 - r + n, 0.19*rim;
        case .PILLAR;
            return 1 - r + n*0.6, 0;
        case .STAR;
            cape := 0.66 + 0.36*cos(atan2(v, u)*5);
            return (1 - r/cape)*0.8 + 0.08 + n*0.7, 0;
        case .RIFT;
            split := (abs(v + 0.11*sin(u*4.2) + n*0.35) - 0.065)*4;
            return min(1 - r + n, split), ifx v > 0 then 0.10 else 0.0;
    }
    return 0, 0;
}

shard_shape :: (s: *Shard, seed: u32) {
    s.cell = s.radius*2.5/CELLS;
    s.seed = seed;

    for j: 0..SIDE-1  for i: 0..SIDE-1 {
        x := (i - CELLS*0.5)*s.cell;
        z := (j - CELLS*0.5)*s.cell;
        t, lift := outline(s, x, z);
        if t < 0 {    // about half of it is air
            s.top[j*SIDE+i]    = t*s.radius*0.8;
            s.bottom[j*SIDE+i] = -t*s.radius*0.8;
            continue;
        }

        k := smooth01(t*4.5);
        hills := (s.radius*0.10*noise(x/48, z/48, seed + 2) + 3.2*noise(x/19, z/19, seed + 3))*s.rough;

        // terraces to climb
        step := smooth01((noise(x/70, z/70, seed + 4) - 0.05)*6)*s.radius*0.09*min(s.rough, 1.0);

        top := k*(3 + hills + step + lift*s.radius);

        // Sheer sides, then a hanging belly, with ledges where the harder beds of rock lie.
        cut := s.depth*(0.40*smooth01(t*6) + 0.60*clamp01(t)*(0.8 + 0.5*t))*(
            1 + 0.30*noise(x/26, z/26, seed + 5)
            + 0.25*noise(x/s.radius*3, z/s.radius*3, seed + 6));

        bed := cut/8;
        low := cast(float)floor_int(bed);
        cut += (8*(low + smooth01((bed - low)*2.4 - 0.7)) - cut)*0.55;

        bottom := -cut - 5*k;

        s.top[j*SIDE+i] = top;
        s.bottom[j*SIDE+i] = bottom;
    }
}

shard_heights :: (s: *Shard, x: float, z: float) -> inside: bool, top: float, bottom: float,
    tdx: float, tdz: float, bdx: float, bdz: float {

    gx := x/s.cell + CELLS*0.5;
    gz := z/s.cell + CELLS*0.5;

    if !(gx >= 0 && gz >= 0 && gx < CELLS && gz < CELLS)  return false, 0, 0, 0, 0, 0, 0;
    i := cast(int)gx;
    j := cast(int)gz;
    fx := gx - i;
    fz := gz - j;
    n := j*SIDE + i;

    // The same two triangles that shard_mesh draws, split where fx+fz=1.
    tri :: (h: *float, n: int, fx: float, fz: float) -> float, float, float {
        a := h[n];
        b := h[n+1];
        c := h[n+SIDE];
        d := h[n+SIDE+1];

        y, dx, dz: float;

        if fx + fz <= 1 {
            dx = b - a;
            dz = c - a;
            y = a + dx*fx + dz*fz;
        } else {
            dx = d - c;
            dz = d - b;
            y = d - dx*(1 - fx) - dz*(1 - fz);
        }

        return y, dx, dz;
    }

    ty, tx, tz := tri(s.top.data, n, fx, fz);
    by, bx, bz := tri(s.bottom.data, n, fx, fz);

    q := 1/s.cell;
    return true, ty, by, tx*q, tz*q, bx*q, bz*q;
}

// of the first island
shard_top :: (x: float, z: float) -> float {
    inside, top := shard_heights(*land.shards[0], x, z);
    return top;
}

// Signed distance to the ground, roughly, and which way is out.
shard_probe :: (s: *Shard, p: Vector3) -> distance: float, normal: Vector3 {
    q := p - s.center;
    if q.y > s.radius*0.5 + 40 || q.y < -s.depth*1.6 - 40  return 1000, .{0, 1, 0};
    inside, top, bottom, tdx, tdz, bdx, bdz := shard_heights(s, q.x, q.z);
    if !inside  return 1000, .{0, 1, 0};
    a := 1/sqrt(1 + tdx*tdx + tdz*tdz);
    b := 1/sqrt(1 + bdx*bdx + bdz*bdz);

    da := (q.y - top)*a;
    db := (bottom - q.y)*b;

    if da > db  return da, .{-tdx*a, a, -tdz*a};
    return db, .{bdx*b, -b, bdz*b};
}

land_probe :: (land: *Land, p: Vector3) -> distance: float, normal: Vector3 {
    best := 1000.0;
    n := Vector3.{0, 1, 0};

    for * s: land.shards {
        dx := p.x - s.center.x;
        dz := p.z - s.center.z;
        reach := s.radius*1.8;

        if dx*dx + dz*dz > reach*reach  continue;
        d, m := shard_probe(s, p);

        if d < best {
            best = d;
            n = m;
        }
    }

    return best, n;
}

next_stone :: (on: *Shard) -> s32 { return on.first_solid + on.solids; }

add_solid :: (land: *Land, on: *Shard, s: Solid) {
    if on.solids >= ROOM_SOLIDS  return;
    k := *land.solids[next_stone(on)];
    on.solids += 1;
    k.* = s;

    if s.kind == {
        case .LIMB;
            k.mid = (s.a + s.b)*0.5;
            k.size = vlen(s.b - s.a)*0.5 + max(s.ra, s.rb);
        case .LUMP;
            k.mid = s.a;
            k.size = max(s.b.x, max(s.b.y, s.b.z))*(1 + s.ra);
        case .EGG;
            k.mid = s.a;
            k.size = max(s.b.x, max(s.b.y, s.b.z));
        case .BOX;
            k.mid = s.a;
            k.size = vlen(s.b);
    }
}

// How far out a lump's skin is in some direction, as a share of its size. The mesh is drawn with
// the same.
lump_skin :: (d: Vector3, rough: float, seed: u32) -> float {
    return 1 + rough*noise(d.x*1.7 + d.y*2.3 + 11, d.z*1.7 - d.y*1.9 + 5, seed);
}

// How many corners a lump is drawn with, around and up. It is solid with exactly those.
LUMP_AROUND :: 6;
LUMP_UP     :: 5;

// One corner of a lump's mesh, from its middle and before its yaw.
lump_corner :: (s: *Solid, i: int, j: int, around: int, up: int) -> Vector3 {
    v := (cast(float)j/(up - 1) - 0.5)*PI;
    r := ifx j == 0 || j == up - 1 then 0.0 else cos(v);
    u := i*TAU/around;
    d := Vector3.{cos(u)*r, sin(v), sin(u)*r};
    k := lump_skin(d, s.ra, s.seed);
    return .{d.x*s.b.x*k, d.y*s.b.y*k, d.z*s.b.z*k};
}

// The flat face of the mesh that lies in the direction of q. Its corners are counted outward.
lump_face :: (s: *Solid, q: Vector3, e: Vector3, l: float) -> at: Vector3, normal: Vector3,
    found: bool {
    around, up := LUMP_AROUND, LUMP_UP;
    turn := atan2(e.z, e.x)/TAU;
    turn -= floor_int(turn);
    i := min(cast(int)(turn*around), around - 1);
    n := (i + 1) % around;
    guess := (asin(max(-1.0, min(e.y/l, 1.0)))/PI + 0.5)*(up - 1);
    middle := max(0, min(cast(int)guess, up - 2));

    // The edges are straight where the angles curve, so it may be a row further on.
    for try: 0..up*2 {
        j := middle + ifx try & 1 then (try + 1)/2 else -try/2;
        if j < 0 || j > up - 2  continue;
        a := lump_corner(s, i, j,     around, up);
        b := lump_corner(s, n, j,     around, up);
        d := lump_corner(s, i, j + 1, around, up);
        f := lump_corner(s, n, j + 1, around, up);
        if in_cone(a, b, f, q)  return a, face_normal(a, b, f), true;
        if in_cone(a, f, d, q)  return a, face_normal(a, f, d), true;
    }
    return .{}, .{}, false;
}

face_normal :: (a: Vector3, b: Vector3, c: Vector3) -> Vector3 {
    n := unit(cross(b - a, c - a));
    return ifx dot(n, a) < 0 then n*-1 else n;
}

// Whether the line from the origin through q goes through the triangle.
in_cone :: (a: Vector3, b: Vector3, c: Vector3, q: Vector3) -> bool {
    x := dot(cross(a, b), q);
    y := dot(cross(b, c), q);
    z := dot(cross(c, a), q);
    if x == 0 && y == 0 && z == 0  return false;
    return (x >= 0 && y >= 0 && z >= 0) || (x <= 0 && y <= 0 && z <= 0);
}

//
// What stands on an island
//

FIRST_TREE  :: Model.[.CEDAR_1, .HEMLOCK_1, .CHESTNUT_1, .ELM_1, .BIRCH_1, .ASH_1, .OAK_1, .PALM_1];    // by the wood it gives
RUINS       :: Model.[.TOWER_1, .TOWER_2, .ARCH_1, .WALL_1, .WALL_2];
RUIN_HEIGHT :: float.[12, 11, 9, 5, 4.7];

one_of :: (first: Model, count: int, d: *Dice) -> Model {
    return xx (cast(int)first + min(cast(int)(roll(d)*count), count - 1));
}

prop_dice :: (i: int) -> Dice {
    return .{cast(u32)(shard_of(i)*GROWN + i % PROPS_PER_SHARD)*7 + 3};
}

prop_solids :: (land: *Land, i: int) {
    p := *land.props[i];
    s := *land.shards[shard_of(i)];
    d := prop_dice(i);

    if #complete p.kind == {
        case .NONE;  return;
        case .TREE;
            p.model = one_of(FIRST_TREE[p.stuff], 3, *d);
            p.scale = p.height/14;
            add_model_solids(land, s, p, .TREE);
        case .SPIRE;
            p.model = one_of(.SPIRE_1, 3, *d);
            p.scale = p.height/15;
            add_model_solids(land, s, p, .ROCK);
            add_ore(land, s, p, 9, 0.06, 0.55, *d);
        case .RUIN;
            which := min(cast(int)(roll(*d)*RUINS.count), RUINS.count - 1);
            p.model  = RUINS[which];
            p.scale  = 0.80 + 0.35*roll(*d);
            p.height = RUIN_HEIGHT[which]*p.scale;
            add_model_solids(land, s, p, .STONE);
            add_ore(land, s, p, 5, 0.04, 0.35, *d);
        case .CHEST;
            h := CHEST_HALF[p.stuff];
            p.first = next_stone(s);
            add_solid(land, s, .{kind = .BOX, look = .TREE, a = p.at + .{0, h.y, 0}, b = h, yaw = p.yaw});
            p.solids = next_stone(s) - p.first;
        case .FUEL;
            p.first = next_stone(s);
            add_solid(land, s, .{kind = .LIMB, look = .STONE, a = p.at + .{0, 0.34, 0},
                b = p.at + .{0, 0.66, 0}, ra = 0.33, rb = 0.33});
            p.solids = next_stone(s) - p.first;
        case .BERRIES;    // nothing to bump into
            p.mid  = p.at + .{0, 0.5, 0};
            p.size = p.scale*1.2;
            return;
    }
    p.mid, p.size = ball_around(land, p.first, p.solids);
}

// What it leaves when it is broken: a tree its logs, in a row where it fell, and rock its lumps.
prop_pieces :: (land: *Land, i: int) {
    p := *land.props[i];
    s := *land.shards[shard_of(i)];
    d := Dice.{mix32(cast(u32)i*7919 + 13)};
    p.first_piece = next_stone(s);
    way := roll(*d)*TAU;
    foot := p.at - s.center;

    // The ground there, or beside the foot where the island ends
    ground :: (s: *Shard, x: float, z: float, foot: Vector3) -> Vector3 {
        inside, top, bottom := shard_heights(s, x, z);
        if inside && abs(top - foot.y) < 5  return s.center + .{x, top, z};
        return s.center + foot + .{0, 0.4, 0};
    }

    if p.kind == .TREE {
        n    := clamp(cast(int)(p.height/3), 3, MOST_PIECES);
        long := 1.0 + p.height*0.035;
        f    := Vector3.{cos(way), 0, sin(way)};
        for 0..n-1 {
            thick := (0.17 + 0.012*p.height)*(1 - 0.07*it);
            off := 1.0 + (long + 0.35)*it;
            mid := foot + f*off + Vector3.{-f.z, 0, f.x}*between(*d, -0.5, 0.5);
            a   := way + between(*d, -0.35, 0.35);
            along := Vector3.{cos(a), 0, sin(a)}*(long*0.5);
            p0 := ground(s, mid.x - along.x, mid.z - along.z, foot - along) + .{0, thick*0.85, 0};
            p1 := ground(s, mid.x + along.x, mid.z + along.z, foot + along) + .{0, thick*0.85, 0};
            if shard_probe(s, (p0 + p1)*0.5) > 1.6 {    // across a gap: beside the foot then
                p0 = s.center + foot - along + .{0, 0.4, 0};
                p1 = s.center + foot + along + .{0, 0.4, 0};
            }
            add_solid(land, s, .{kind = .LIMB, look = .TREE, a = p0, b = p1, ra = thick, rb = thick*0.93});
        }
    } else {
        n := ifx p.kind == .RUIN then 5 else clamp(3 + cast(int)(p.height/8), 4, MOST_PIECES);
        for 0..n-1 {
            a := way + it*TAU/n + between(*d, -0.3, 0.3);
            r := between(*d, 0.7, 1.5) + p.scale*0.7;
            w := between(*d, 0.30, 0.44) + min(p.height, 20.0)*0.008;
            at := ground(s, foot.x + cos(a)*r, foot.z + sin(a)*r, foot);
            add_solid(land, s, .{kind = .LUMP, look = .ORE, a = at + .{0, w*0.55, 0}, b = .{w, w*0.85, w},
                ra = 0.35, yaw = a, seed = cast(u32)i*8 + cast(u32)it});
        }
    }
    p.pieces = next_stone(s) - p.first_piece;
}

// Lumps of the metal it gives, half sunk into its sides
add_ore :: (land: *Land, s: *Shard, p: *Prop, count: int, low: float, high: float, d: *Dice) {
    p.mid, p.size = ball_around(land, p.first, p.solids);
    bare := p.solids;
    for 1..count {
        a  := roll(d)*TAU;
        w  := (0.22 + 0.14*roll(d))*(0.7 + 0.5*p.scale);
        at := p.at + .{cos(a), 0, sin(a)}*p.size + .{0, p.height*(low + (high - low)*roll(d)), 0};
        inward := Vector3.{-cos(a), 0, -sin(a)};

        // In from the side until it meets the stone. A door lets it through to nothing.
        gone  := 0.0;
        there := false;
        while gone < p.size {
            away := 1000.0;
            for p.first..p.first+bare-1  away = min(away, solid_probe(*land.solids[it], at));
            if away < 0.03 { there = true; break; }
            step := max(away*0.8, 0.03);
            at += inward*step;
            gone += step;
        }
        if !there  continue;
        add_solid(land, s, .{kind = .LUMP, look = .ORE, a = at, b = .{w, w*1.3, w}, ra = 0.5, yaw = a,
            seed = (cast(u32)p.first)*16 + cast(u32)it});
    }
    p.solids = next_stone(s) - p.first;
}

add_rock :: (land: *Land, s: *Shard, model: Model, at: Vector3, yaw: float, scale: float,
    hollow := false, look := Look_As.ROCK) -> *Placed {
    if s.rocks >= ROOM_ROCKS - (ifx model == .BANK then 0 else MOST_BANKS)  return null;
    p := *land.rocks[s.first_rock + s.rocks];
    s.rocks += 1;
    p.* = .{model = model, at = at, yaw = yaw, scale = scale, tint = land_tint(s, look)};
    if hollow { p.tint = land_tint(s, .TREE); p.mid = at; p.size = scale; return p; }
    add_model_solids(land, s, p, look);
    p.mid, p.size = ball_around(land, p.first, p.solids);
    return p;
}

// What color a model takes on on an island. The last byte tells the shader which look it is, by
// steps of LOOK_STEP below 255: the turf on a rock goes by it, and with any but the first only the
// leaves of a tree take on the color.
LOOK_STEP :: 20;

LEAF_TONES :: Vector3.[.{1, 1, 1}, .{0.80, 0.68, 0.24}, .{0.26, 0.56, 0.46}, .{0.62, 0.42, 0.60},
    .{0.84, 0.36, 0.17}, .{0.80, 0.72, 0.80}, .{0.32, 0.45, 0.72}, .{0.52, 0.30, 0.25}];
ROCK_TONES :: Vector3.[.{1, 1, 1}, .{1, 0.90, 0.80}, .{0.86, 0.95, 0.93}, .{0.96, 0.86, 1},
    .{1, 0.88, 0.82}, .{1, 0.98, 1}, .{0.80, 0.84, 1}, .{0.66, 0.60, 0.62}];

land_tint :: (s: *Shard, as: Look_As) -> u32 {
    if as == .STONE  return 0xffff_ffff;
    c := ifx as == .TREE then LEAF_TONES[s.look] else ROCK_TONES[s.look];
    b :: (x: float) -> u32 { return cast(u32)(x*255 + 0.5); }
    return b(c.x) | (b(c.y) << 8) | (b(c.z) << 16) | ((255 - cast(u32)s.look*LOOK_STEP) << 24);
}

// Cliffs all along the rim, broken rock hanging under them and under the belly, and boulders and
// bushes on top.
shard_rocks :: (land: *Land, i: int) {
    s := *land.shards[i];
    d := Dice.{mix32(s.seed + 71)};
    size := s.radius/70;

    // The rim runs where the rock is this thick. It is looked for between any two corners of the
    // grid, whatever the outline is. The second time round fills the gaps that the first left.
    THICK :: 4.5;
    deep :: (s: *Shard, i: int, j: int) -> float {
        n := clamp(j, 0, SIDE - 1)*SIDE + clamp(i, 0, SIDE - 1);
        return s.top[n] - s.bottom[n];
    }
    stands: [ROOM_ROCKS] Vector2 = ---;
    count := 0;
    for round: 0..1  for j: 1..CELLS-1  for i: 1..CELLS-1  for side: 0..1 {
        a := deep(s, i, j) - THICK;
        b := ifx side then deep(s, i, j + 1) - THICK else deep(s, i + 1, j) - THICK;
        if (a < 0) == (b < 0)  continue;
        f := a/(a - b);
        x := (i - CELLS*0.5 + ifx side then 0.0 else f)*s.cell;
        z := (j - CELLS*0.5 + ifx side then f else 0.0)*s.cell;

        k := between(*d, 1.0, 1.5)*(0.75 + 0.25*min(size, 2.0));
        apart := k*ifx round then 3.3 else 4.7;
        free := count < stands.count;
        for 0..count-1 {
            g := stands[it] - Vector2.{x, z};
            if g.x*g.x + g.y*g.y < apart*apart { free = false; break; }
        }
        if !free  continue;
        stands[count] = .{x, z};
        count += 1;

        // They face the way it gets thinner.
        out := unit(Vector3.{deep(s, i-2, j) - deep(s, i+2, j), 0, deep(s, i, j-2) - deep(s, i, j+2)});
        yaw := atan2(out.z, out.x) - PI*0.5;
        inside, top := shard_heights(s, x, z);
        at := s.center + .{x, top, z};
        tall := 8.6*k;
        add_rock(land, s, one_of(.CLIFF_1, 4, *d), at - .{0, tall + between(*d, -0.4, 1.8), 0}, yaw, k);
        add_rock(land, s, one_of(.HANG_1, 3, *d), at - out*(1.6*k) - .{0, tall*0.86, 0},
            roll(*d)*TAU, k*between(*d, 0.75, 1.4));
    }

    for 1..cast(int)(26*size) {
        a := roll(*d)*TAU;
        r := sqrt(roll(*d))*s.radius*0.80;
        x := cos(a)*r;
        z := sin(a)*r;
        inside, top, bottom := shard_heights(s, x, z);
        if !inside || top - bottom < 16  continue;
        k   := between(*d, 1.0, 2.6);
        yaw := roll(*d)*TAU;

        // Deep enough that its flat top is inside all the way round
        for 0..5 {
            u := it*TAU/6;
            in, up, under := shard_heights(s, x + cos(u)*2.2*k, z + sin(u)*2.2*k);
            if in  bottom = max(bottom, under);
        }
        if bottom + 1 > top - 3  continue;
        add_rock(land, s, one_of(.HANG_1, 3, *d), s.center + .{x, bottom + 1, z}, yaw, k);
    }

    for 1..cast(int)(90*size) {
        a := roll(*d)*TAU;
        r := sqrt(roll(*d))*s.radius*0.95;
        x := cos(a)*r;
        z := sin(a)*r;
        yaw := roll(*d)*TAU;
        big := roll(*d);
        inside, top, bottom, dx, dz := shard_heights(s, x, z);
        steep := dx*dx + dz*dz;
        if !inside || top - bottom < 4 || steep > 0.6 || (i == 0 && r < 9)  continue;
        if near_build(land, s, x, z, 1.5)  continue;
        at := s.center + .{x, top, z};
        if it % 5 < 2 {
            w := 0.35 + 1.5*big*big*big;
            add_rock(land, s, one_of(.BOULDER_1, 3, *d), at - .{0, 0.12*w, 0}, yaw, w);
        } else
            add_rock(land, s, one_of(.BUSH_1, 3, *d), at, yaw, 0.7 + 0.7*big, hollow = true);
    }
}

// Distance to one solid, and which way is out.
solid_probe :: (s: *Solid, at: Vector3) -> distance: float, normal: Vector3 {
    if s.kind == {
        case .LIMB;
            d := s.b - s.a;
            k := clamp01(dot(at - s.a, d)/max(dot(d, d), 0.0001));
            g := at - s.a - d*k;
            l := vlen(g);
            return l - (s.ra + (s.rb - s.ra)*k), ifx l > 0.0001 then g*(1/l) else .{0, 1, 0};
        case .LUMP;
            q := at - s.a;
            cy := cos(s.yaw);
            sy := sin(s.yaw);
            e := Vector3.{(q.x*cy + q.z*sy)/s.b.x, q.y/s.b.y, (q.z*cy - q.x*sy)/s.b.z};
            l := vlen(e);
            if l < 0.001  return -min(s.b.x, min(s.b.y, s.b.z))*0.5, .{0, 1, 0};

            // Near its skin the mesh itself counts.
            if l > 0.3 && (l - 1 - s.ra)*min(s.b.x, min(s.b.y, s.b.z)) < 1 {
                p := Vector3.{q.x*cy + q.z*sy, q.y, q.z*cy - q.x*sy};
                on, out, found := lump_face(s, p, e, l);
                if found
                    return dot(p - on, out), .{out.x*cy - out.z*sy, out.y, out.x*sy + out.z*cy};
            }

            skin := lump_skin(e*(1/l), s.ra, s.seed)*0.96;
            g := Vector3.{e.x/s.b.x, e.y/s.b.y, e.z/s.b.z};
            m := vlen(g);
            n := g*(1/m);
            return (l - skin)*l/m, .{n.x*cy - n.z*sy, n.y, n.x*sy + n.z*cy};
        case .EGG;
            q := spun(at - s.a, -s.yaw);
            e := Vector3.{q.x/s.b.x, q.y/s.b.y, q.z/s.b.z};
            l := vlen(e);
            if l < 0.001  return -min(s.b.x, min(s.b.y, s.b.z)), .{0, 1, 0};
            g := Vector3.{e.x/s.b.x, e.y/s.b.y, e.z/s.b.z};
            m := vlen(g);
            return (l - 1)*l/m, spun(g*(1/m), s.yaw);
        case .BOX;
            q := spun(at - s.a, -s.yaw);
            o := Vector3.{abs(q.x) - s.b.x, abs(q.y) - s.b.y, abs(q.z) - s.b.z};
            way := Vector3.{ifx q.x < 0 then -1.0 else 1.0, ifx q.y < 0 then -1.0 else 1.0,
                ifx q.z < 0 then -1.0 else 1.0};
            if o.x <= 0 && o.y <= 0 && o.z <= 0 {    // inside: out by the nearest face
                if o.y >= o.x && o.y >= o.z  return o.y, .{0, way.y, 0};
                if o.x >= o.z                return o.x, spun(.{way.x, 0, 0}, s.yaw);
                return o.z, spun(.{0, 0, way.z}, s.yaw);
            }
            g := Vector3.{max(o.x, 0.0)*way.x, max(o.y, 0.0)*way.y, max(o.z, 0.0)*way.z};
            l := vlen(g);
            return l, spun(g*(1/l), s.yaw);
    }

    return 100000, .{0, 1, 0};
}

shard_of :: (prop: int) -> int { return prop/PROPS_PER_SHARD; }

// Leans the foot of a tree or a spire to the ground under its roots, and sinks it where the ground
// falls away from under them all the same, as on a hilltop.
root_prop :: (s: *Shard, p: *Prop) {
    ROOTS :: float.[0.18, 0.20, 0.28, 0.16];    // how far they go, of the height, by the wood
    r := p.height*ifx p.kind == .TREE then ROOTS[p.stuff] else 0.17;
    x := p.at.x - s.center.x;
    z := p.at.z - s.center.z;
    here := p.at.y - s.center.y + 0.4;

    AROUND :: 8;
    under: [AROUND] float;
    for * under {
        a := it_index*TAU/AROUND;
        inside, top := shard_heights(s, x + cos(a)*r, z + sin(a)*r);
        it.* = ifx inside then top - here else 0.0;
        p.slope.x += (it.*)*cos(a)*2/(AROUND*r);
        p.slope.y += (it.*)*sin(a)*2/(AROUND*r);
    }
    gap := 0.0;
    for under {
        a := it_index*TAU/AROUND;
        gap = max(gap, (p.slope.x*cos(a) + p.slope.y*sin(a))*r - it);
    }
    p.at.y -= min(gap, 0.08*p.height);
}

//
// Spawn towers
//

TOWER_FOOT  :: 3.4;     // how far it reaches from its middle
TOWER_FRONT :: 4.6;     // where people wake

tower_on :: (land: *Land, shard: int) -> *Tower {
    for * land.towers  if it.shard == shard  return it;
    return null;
}

// Whether a place is within `more` metres of a building or of the ground in front of the spawn tower
near_build :: (land: *Land, s: *Shard, x: float, z: float, more: float) -> bool {
    for s.first_rock..s.first_rock+s.builds-1 {
        p := *land.rocks[it];
        g := p.at - s.center - .{x, 0, z};
        far := build_foot(p) + more;
        if g.x*g.x + g.z*g.z < far*far  return true;
    }
    return false;
}

build_foot :: (p: *Placed) -> float {
    if p.model == .SPAWN_TOWER  return TOWER_FRONT + 2;
    for BUILDS  if it.model == p.model  return it.foot*p.scale;
    return 0;
}

// On the most level spot near the middle, and at home within sight of where new people start
place_tower :: (land: *Land, i: int) {
    t := tower_on(land, i);
    if !t  return;
    s := *land.shards[i];
    d := Dice.{mix32(s.seed + 4391)};
    best := 1.0e10;
    for 1..300 {
        a := roll(*d)*TAU;
        r := ifx i == 0 then between(*d, 17, 25) else sqrt(roll(*d))*s.radius*0.75;
        x, z := cos(a)*r, sin(a)*r;
        inside, top := shard_heights(s, x, z);
        if !inside  continue;
        rough, sum := 0.0;
        for k: 0..11 {
            b   := k*TAU/12;
            out := ifx k & 1 then TOWER_FOOT else TOWER_FRONT + 1.5;
            in, up, under := shard_heights(s, x + cos(b)*out, z + sin(b)*out);
            rough = max(rough, ifx in && up - under > 6 then abs(up - top) else 1000.0);
            sum  += up/12;
        }
        if rough >= best  continue;
        best  = rough;
        t.at  = s.center + .{x, (sum + top)*0.5, z};
        t.yaw = atan2(-x, z);    // facing the middle of the island
    }
    add_rock(land, s, .SPAWN_TOWER, t.at + .{0, PAVED, 0}, t.yaw, 1, look = .STONE);
    s.builds = 1;
}

//
// What the old sky people built. It is what one knows an island by from afar.
//

Build :: struct {
    model: Model;
    foot:  float;    // from its middle to its farthest corner
    hero:  bool;     // tall enough to be the one that the others stand around
}

PAVED :: 0.08;    // metres that they stand above the level ground. In its plane the paving would flicker

BUILDS :: Build.[
    .{.WATCHTOWER, 5.7, true},  .{.LANTERN,  9.0, true},  .{.CAPTOWER, 7.0, true},
    .{.COLOSSUS,   6.5, true},  .{.HALL,    10.0, true},  .{.GATE,     7.5, false},
    .{.TERRACE,    6.2, false}, .{.BRIDGE,  13.0, false}, .{.SHRINE,   8.5, false},
    .{.STUMPS,     7.5, false}, .{.BASTION, 10.0, false}, .{.STAIR,    7.5, false},
];

// Levels the ground for something that stands at x, z, but not under what stands there already
level_ground :: (land: *Land, s: *Shard, x: float, z: float, foot: float, high: float) {
    soft := foot*0.6 + s.cell;
    flat := foot + s.cell*0.8;
    for j: 0..SIDE-1  for i: 0..SIDE-1 {
        px := (i - CELLS*0.5)*s.cell;
        pz := (j - CELLS*0.5)*s.cell;
        far := sqrt((px - x)*(px - x) + (pz - z)*(pz - z));
        n   := j*SIDE + i;
        if far > flat + soft || s.top[n] <= s.bottom[n] || near_build(land, s, px, pz, s.cell)  continue;
        k := 1 - smooth01((far - flat)/soft);
        s.top[n] += (high - s.top[n])*k;
    }
}

// Finds a place for one with a foot this wide, `apart` or a little more from another, or anywhere
build_site :: (land: *Land, s: *Shard, d: *Dice, foot: float, by: *Placed) -> found: bool,
    x: float, z: float, high: float {
    best := 7.0;
    found := false;
    x, z, high := 0.0;
    for try: 1..ifx by then 40 else 140 {
        a := roll(d)*TAU;
        r := sqrt(roll(d))*s.radius*0.8;
        px, pz := cos(a)*r, sin(a)*r;
        if by {
            r  = foot + build_foot(by) + between(d, 2, 14);
            px = by.at.x - s.center.x + cos(a)*r;
            pz = by.at.z - s.center.z + sin(a)*r;
        }
        inside, top := shard_heights(s, px, pz);
        if !inside || near_build(land, s, px, pz, foot + 1.5)  continue;
        rough, sum := 0.0;
        for k: 0..15 {
            b   := k*TAU/8;
            out := foot*ifx k < 8 then 1.1 else 0.55;
            in, up, under := shard_heights(s, px + cos(b)*out, pz + sin(b)*out);
            rough = max(rough, ifx in && up - under > 7 then abs(up - top) else 1000.0);
            sum  += up/16;
        }
        // The first of them likes to stand high.
        if !by  rough -= clampf(top, 0, 40)*0.12;
        if rough >= best  continue;
        best  = rough;
        found = true;
        x, z, high = px, pz, sum;
    }
    return found, x, z, high;
}

place_builds :: (land: *Land, i: int) {
    s := *land.shards[i];
    d := Dice.{mix32(s.seed + 9103)};
    luck := roll(*d);
    many := 0;
    if i  if #complete s.cover == {
        case .TOWN;    many = 5 + cast(int)(s.radius/28);
        case .MIXED;   many = ifx luck < 0.55 then 2 + cast(int)(luck*5) else 0;
        case .WOOD;    many = ifx luck < 0.40 then 1 else 0;
        case .MEADOW;  many = ifx luck < 0.70 then 1 else 0;
        case .BARE;    many = ifx luck < 0.45 then 2 else 0;
    }

    hero: *Placed;
    yaw := roll(*d)*TAU;
    for n: 0..many-1 {
        pick := BUILDS[min(cast(int)(roll(*d)*BUILDS.count), BUILDS.count - 1)];
        while !hero && !pick.hero  pick = BUILDS[min(cast(int)(roll(*d)*BUILDS.count), BUILDS.count - 1)];

        // Not two of the same beside each other if it can be helped
        again := false;
        for s.first_rock..s.first_rock+s.builds-1  if land.rocks[it].model == pick.model  again = true;
        if again && hero && roll(*d) < 0.75  continue;

        scale := between(*d, 0.92, 1.18);
        found, x, z, high := build_site(land, s, *d, pick.foot*scale, hero);
        if !found { if !hero  return; continue; }
        level_ground(land, s, x, z, pick.foot*scale, high);

        // They keep to the streets of their town, more or less.
        turned := yaw + cast(float)cast(int)(roll(*d)*4)*PI*0.5 + between(*d, -0.12, 0.12);
        p := add_rock(land, s, pick.model, s.center + .{x, high + PAVED, z}, turned, scale, look = .STONE);
        s.builds += 1;
        if !hero  hero = p;
    }
}

// Where somebody stands who wakes at it. Several do not stand in one another.
tower_stand :: (t: *Tower, who: int) -> Vector3 {
    s := *land.shards[t.shard];
    a := t.yaw + ((who % 5) - 2)*0.24;
    p := t.at - s.center + Vector3.{sin(a), 0, -cos(a)}*(TOWER_FRONT + (who/5)*1.1);
    inside, top := shard_heights(s, p.x, p.z);
    return s.center + .{p.x, top + 1.2, p.z};
}

// The island that a point of rock belongs to: the one it is over the middle of the most
island_at :: (p: Vector3) -> int {
    best := 0;
    near := 1.0e20;
    for * land.shards {
        l := vlen(p - it.center)/it.radius;
        if l < near { near = l; best = it_index; }
    }
    return best;
}

// Open, level ground on an island, half a body above it
open_ground :: (shard: int) -> Vector3 {
    s := *land.shards[shard];
    best := -1.0e9;
    out  := s.center + .{0, s.radius, 0};
    for 0..399 {
        a := it*2.4;
        r := sqrt(it/400.0)*s.radius*0.8;
        x, z := cos(a)*r, sin(a)*r;
        inside, top, bottom, dx, dz := shard_heights(s, x, z);
        if !inside || top - bottom < 4  continue;
        spot := s.center + .{x, top + 0.9, z};
        room := 9.0;
        if near_build(*land, s, x, z, 2)  continue;
        for * land.props  if it.kind != .NONE && shard_of(it_index) == shard
            room = min(room, vlen(Vector3.{it.mid.x - spot.x, 0, it.mid.z - spot.z}));
        good := room - (abs(dx) + abs(dz))*12;
        if good > best { best = good; out = spot; }
    }
    return out;
}

nearest_tower :: (from: Vector3) -> *Tower {
    best := *land.towers[0];
    near := 1.0e20;
    for * land.towers {
        g := it.at - from;
        l := g.x*g.x + g.z*g.z;    // a body may have fallen a long way
        if l < near { near = l; best = it; }
    }
    return best;
}

// How often a metal of each rarity lies on an island, by the zone
METAL_ODDS :: ([4] float).[
    .[0.56, 0.38, 0.06, 0.00],
    .[0.34, 0.40, 0.21, 0.05],
    .[0.18, 0.29, 0.36, 0.17],
    .[0.10, 0.20, 0.36, 0.34],
];

throw_wood :: (d: *Dice) -> int { return min(cast(int)(roll(d)*FIRST_METAL), FIRST_METAL - 1); }

throw_metal :: (d: *Dice, zone: int) -> int {
    k := roll(d);
    rarity := Rarity.COMMON;
    for METAL_ODDS[zone] {
        if it > 0  rarity = xx it_index;
        k -= it;
        if k < 0  break;
    }
    many := 0;
    for MATERIALS  if it.metal && it.rarity == rarity  many += 1;
    left := min(cast(int)(roll(d)*many), many - 1);
    for MATERIALS  if it.metal && it.rarity == rarity {
        if !left  return it_index;
        left -= 1;
    }
    return IRON;
}

build_shard :: (land: *Land, i: int) {
    s := *land.shards[i];
    seed := mix32(land.seed + cast(u32)i*977 + 13);

    shard_shape(s, seed);
    place_tower(land, i);
    place_builds(land, i);
    d := Dice.{seed + 5};
    g := mix32(seed + 99);

    // Each island has two woods and two metals of its own.
    from  := Dice.{g + 1};
    zone  := zone_of(i);
    woods, metals: [2] int;
    woods[0]  = throw_wood(*from);
    woods[1]  = (woods[0] + 1 + throw_wood(*from) % (FIRST_METAL - 1)) % FIRST_METAL;
    metals[0] = throw_metal(*from, zone);
    metals[1] = metals[0];
    for 1..20  if metals[1] == metals[0]  metals[1] = throw_metal(*from, zone);
    if i == 0 {
        woods  = .[CEDAR, ELM];
        metals = .[IRON, COPPER];
    }

    // of everything: how many of the places are used, trees, and trees and spires
    COVERS :: Vector3.[.{1, 0.60, 0.85}, .{1, 0.86, 0.95}, .{0.55, 0.62, 0.84}, .{0.85, 0.14, 0.88},
        .{0.90, 0.52, 0.74}];
    cover := COVERS[s.cover];

    for k: 0..GROWN-1 {
        p := *land.props[i*PROPS_PER_SHARD+k];
        p.* = .{};
        if roll(*d) > cover.x  continue;

        // Some outlines leave little ground, so it looks more than once.
        x, z, top, yaw: float;
        ok := false;
        for try: 1..4 {
            a := roll(*d)*TAU;
            r := sqrt(roll(*d))*s.radius*0.86;
            yaw = roll(*d)*TAU;
            x = cos(a)*r;
            z = sin(a)*r;
            inside, up, bottom, dx, dz := shard_heights(s, x, z);
            top = up;
            ok = inside && up - bottom > 8 && dx*dx + dz*dz < 0.5 && (i || r > 26)
                && !near_build(land, s, x, z, 3.5);
            if ok  break;
        }
        pick := roll(*d);
        size := roll(*d);
        if !ok  continue;

        p.at   = s.center + .{x, top - 0.4, z};
        p.yaw  = yaw;
        p.tint = 0xffffffff;

        if pick < cover.y {
            p.kind = .TREE;
            p.height = 9 + size*11;
        } else if pick < cover.z {
            p.kind = .SPIRE;
            p.height = 5 + size*size*26;
        } else  p.kind = .RUIN;
        p.tint = land_tint(s, ifx p.kind == .TREE then Look_As.TREE else ifx p.kind == .SPIRE then .ROCK else .STONE);
        if p.kind != .RUIN  root_prop(s, p);

        other := ifx mix32(seed + cast(u32)k*13)%10 < 4 then 1 else 0;
        p.stuff = xx (ifx p.kind == .TREE then woods[other] else metals[other]);
        if p.kind == .RUIN  p.stuff2 = xx woods[other];
    }
}

CHEST_HALF :: Vector3.[.{0.42, 0.31, 0.28}, .{0.62, 0.43, 0.40}];

// Level ground with nothing over it
flat_spot :: (land: *Land, i: int, d: *Dice) -> found: bool, at: Vector3, yaw: float {
    s := *land.shards[i];
    for 1..30 {
        a := roll(d)*TAU;
        r := sqrt(roll(d))*s.radius*0.88;
        yaw := roll(d)*TAU;
        x, z := cos(a)*r, sin(a)*r;
        inside, top, bottom, dx, dz := shard_heights(s, x, z);
        if !inside || top - bottom < 4 || dx*dx + dz*dz > 0.10 || (i == 0 && r < 14)  continue;
        at := s.center + .{x, top - 0.05, z};
        if open_above(land, i, at + .{0, 0.6, 0})  return true, at, yaw;
    }
    return false, .{}, 0;
}

// An island too small or too rough gets fewer.
place_finds :: (land: *Land, i: int) {
    d := Dice.{mix32(land.seed + cast(u32)i*3571 + 77)};
    first := i*PROPS_PER_SHARD + GROWN;
    for k: 0..CHESTS+CANISTERS-1 {
        if k == CHESTS  for first..first+CHESTS-1
            if land.props[it].kind != .NONE  prop_solids(land, it);
        found, at, yaw := flat_spot(land, i, *d);
        if !found  continue;
        p := *land.props[first + k];
        p.* = .{kind = ifx k < CHESTS then .CHEST else .FUEL};
        if !k  p.stuff = 1;
        p.at = at;
        p.yaw = yaw;
        p.scale = 1;
        p.tint = 0xffff_ffff;
        p.height = ifx k < CHESTS then CHEST_HALF[p.stuff].y*2 else 1.0;
        if k >= CHESTS  prop_solids(land, first + k);
    }

    // Every few bushes that are large enough bear fruit.
    s := *land.shards[i];
    n := 0;
    skip := 0;
    for s.first_rock..s.first_rock+s.rocks-1 {
        b := *land.rocks[it];
        if b.model < .BUSH_1 || b.model > .BUSH_3 || b.scale < 0.95  continue;
        skip += 1;
        if skip % 3 || n >= FRUIT  continue;
        p := *land.props[first + CHESTS + CANISTERS + n];
        n += 1;
        p.* = .{kind = .BERRIES};
        p.placed = b.*;
        p.placed.first  = 0;
        p.placed.solids = 0;
        prop_solids(land, p - land.props.data);
    }
}

open_above :: (land: *Land, i: int, at: Vector3) -> bool {
    clear :: (p: *Placed, land: *Land, at: Vector3) -> bool {
        if vlen(at - p.mid) > p.size + 1.4  return true;
        for p.first..p.first+p.solids-1  if solid_probe(*land.solids[it], at) < 1.3  return false;
        return true;
    }
    s := *land.shards[i];
    for i*PROPS_PER_SHARD..(i + 1)*PROPS_PER_SHARD-1
        if land.props[it].kind != .NONE && !clear(*land.props[it].placed, land, at)  return false;
    for s.first_rock..s.first_rock+s.rocks-1
        if !clear(*land.rocks[it], land, at)  return false;
    return true;
}

//
// Knowledge banks. They stand somewhat out of sight: where rocks, walls, bushes and rising ground hide
// them from most sides. knowledge.jai has what they give.
//

MOST_BANKS :: 4;
BANKS      :: int.[2, 3, 4, 4];    // on an island, by its tier
BANK_FAR   :: 8.0;                 // what is farther off than this hides nothing
BANK_WAYS  :: 32;                  // directions that are looked at

Bank_Spot :: struct {
    at:     Vector3;
    yaw:    float;    // its front is towards the widest gap
    hidden: int;      // from how many of the directions
}

place_banks :: (land: *Land, i: int) {
    TRIES :: 20;
    s := *land.shards[i];
    d := Dice.{mix32(land.seed + cast(u32)i*6151 + 41)};
    s.first_bank = s.first_rock + s.rocks;
    s.banks = 0;
    spots: [TRIES] Bank_Spot;
    n := 0;
    for try: 0..1999 {
        if n == TRIES || (try >= 200 && n >= MOST_BANKS*2)  break;
        if !bank_spot(land, i, *d, try, *spots[n])  continue;
        for 0..n-1  if vlen(spots[it].at - spots[n].at) < 4 { spots[n] = .{}; continue try; }
        n += 1;
    }

    // The best hidden first, and well apart if the island lets them.
    many  := BANKS[REGIONS[region_of_shard(i)].tier];
    apart := s.radius*0.7;
    while s.banks < many {
        best: *Bank_Spot;
        for * spots {
            if !it.hidden || (best && it.hidden <= best.hidden)  continue;
            free := true;
            for s.first_bank..s.first_bank+s.banks-1
                if vlen(land.rocks[it].at - spots[it_index].at) < apart  free = false;
            if free  best = it;
        }
        if !best {
            if apart < 2  return;
            apart *= 0.7;
            continue;
        }
        if !add_rock(land, s, .BANK, best.at, best.yaw, 1, look = .STONE)  return;
        s.banks += 1;
        best.hidden = 0;
    }
}

// Beside something that stands on the island, picked by chance, just far enough from it to walk between
beside :: (land: *Land, i: int, d: *Dice) -> yes: bool, x: float, z: float {
    s := *land.shards[i];
    p: *Placed;
    if roll(d) < 0.4 {
        k := *land.props[i*PROPS_PER_SHARD + cast(int)(roll(d)*GROWN)];
        if k.kind == .NONE || k.kind == .TREE  return false, 0, 0;
        p = *k.placed;
    } else {
        // Every building has as good a chance as a hundred of the rocks.
        n := cast(int)(roll(d)*(s.rocks + s.builds*100));
        n  = ifx n < s.rocks then n else (n - s.rocks)/100;
        p  = *land.rocks[s.first_rock + n];
    }
    if !p.solids || p.size < 1.1  return false, 0, 0;
    x, z := p.at.x - s.center.x, p.at.z - s.center.z;
    inside, top := shard_heights(s, x, z);
    if !inside || abs(p.at.y - s.center.y - top) > 2.5  return false, 0, 0;    // it hangs below
    way := roll(d)*TAU;
    far := 0.5;
    while far < 15 {
        px, pz := x + cos(way)*far, z + sin(way)*far;
        in, high := shard_heights(s, px, pz);
        if !in  return false, 0, 0;
        at   := s.center + .{px, high + 0.9, pz};
        near := 100.0;
        for p.first..p.first+p.solids-1 {
            k := *land.solids[it];
            if vlen(at - k.mid) - k.size < near  near = min(near, solid_probe(k, at));
        }
        if near > 1.35  return true, px, pz;
        far += max(0.4, ifx near < 0 then -near else 1.4 - near);
    }
    return false, 0, 0;
}

// Tries one place. The later ones may be steeper, and out in the open, so that every island has some.
bank_spot :: (land: *Land, i: int, d: *Dice, try: int, out: *Bank_Spot) -> bool {
    s := *land.shards[i];
    a := roll(d)*TAU;
    r := sqrt(roll(d))*s.radius*0.9;
    x, z := cos(a)*r, sin(a)*r;
    if try < 300 {
        yes, bx, bz := beside(land, i, d);
        if !yes  return false;
        x, z = bx, bz;
    }
    inside, top, bottom, dx, dz := shard_heights(s, x, z);
    if !inside || top - bottom < 3 || dx*dx + dz*dz > (ifx try < 200 then 0.12 else ifx try < 1000 then 0.40 else 1.0)  return false;
    if i == 0 && r < 14  return false;
    at := s.center + .{x, top, z};
    t  := tower_on(land, i);
    if t && vlen(t.at - at) < TOWER_FRONT + 6  return false;    // people wake there
    if !open_above(land, i, at + .{0, 0.9, 0})  return false;

    ways: u32;
    hide :: (ways: *u32, at: Vector3, mid: Vector3, wide: float, low: float, high: float) {
        g   := mid - at;
        far := sqrt(g.x*g.x + g.z*g.z);
        if far > BANK_FAR || far < 0.3 || low > at.y + 0.8 || high < at.y + 1.3  return;
        way  := atan2(g.z, g.x);
        half := atan2(wide, far);
        for 0..BANK_WAYS-1 {
            off := it*TAU/BANK_WAYS - way;
            off -= floor(off/TAU + 0.5)*TAU;
            if abs(off) < half  ways.* |= cast(u32)1 << cast(u32)it;
        }
    }
    hide_all :: (ways: *u32, land: *Land, at: Vector3, p: *Placed) {
        if vlen(p.mid - at) > p.size + BANK_FAR  return;
        if !p.solids { hide(ways, at, p.mid, p.size*0.8, p.at.y, p.at.y + p.size*1.4); return; }    // a bush
        for p.first..p.first+p.solids-1 {
            k := *land.solids[it];
            if is_leaves(k)  continue;
            if k.kind == .LIMB {
                hide(ways, at, k.a, max(k.ra, k.rb), min(k.a.y, k.b.y), max(k.a.y, k.b.y));
                continue;
            }
            hide(ways, at, k.a, min(k.b.x, k.b.z), k.a.y - k.b.y, k.a.y + k.b.y);
        }
    }
    for s.first_rock..s.first_rock+s.rocks-1  hide_all(*ways, land, at, *land.rocks[it]);
    for i*PROPS_PER_SHARD..i*PROPS_PER_SHARD+GROWN-1
        if land.props[it].kind != .NONE  hide_all(*ways, land, at, *land.props[it].placed);
    for 0..BANK_WAYS-1  for far: float.[3, 6, 10] {
        a := it*TAU/BANK_WAYS;
        in, up := shard_heights(s, x + cos(a)*far, z + sin(a)*far);
        if in && up - top > 1.4  ways |= cast(u32)1 << cast(u32)it;
    }

    // Its front looks out of the widest gap, and one has to be able to get in there.
    hidden, wide, middle := 0;
    for 0..BANK_WAYS-1  if ways & (cast(u32)1 << cast(u32)it)  hidden += 1;
    run := 0;
    for 0..BANK_WAYS*2-1 {
        if ways & (cast(u32)1 << cast(u32)(it % BANK_WAYS)) { run = 0; continue; }
        run += 1;
        if run > wide && run <= BANK_WAYS { wide = run; middle = it*2 - run + 1; }    // in halves
    }
    if wide < 4  return false;
    way := middle*0.5*TAU/BANK_WAYS;
    out.* = .{at, atan2(cos(way), -sin(way)), hidden + 1};
    return true;
}

HOME_RING :: 3;    // islands close around the very first

place_shards :: (land: *Land, seed: u32) {
    land.seed = seed;
    d := Dice.{mix32(seed)};
    i := 0;
    for home, region: REGIONS {
        room   := region_room(region);
        mid    := region_middle(region);
        first  := i;
        turned := roll(*d)*TAU;

        // Any twelve in a row of these steps through the forms are different ones.
        form  := cast(int)(roll(*d)*FORMS);
        steps := int.[1, 5, 7, 11][min(cast(int)(roll(*d)*4), 3)];

        for k: 0..home.shards-1 {
            s := *land.shards[i];
            s.* = .{};
            s.form  = xx ((form + k*steps) % FORMS);
            s.look  = home.look;
            if k && roll(*d) < 0.22  s.look = xx min(cast(int)(roll(*d)*LOOKS), LOOKS - 1);
            luck := roll(*d);
            s.cover = ifx luck < 0.34 then Cover.MIXED else ifx luck < 0.58 then .WOOD
                else ifx luck < 0.70 then .MEADOW else ifx luck < 0.82 then .BARE else .TOWN;
            if k == 0  s.cover = .MIXED;    // so that whoever is stranded there can build again
            s.way   = roll(*d)*TAU;
            s.rough = between(*d, 0.35, 1.25);
            size := roll(*d);
            deep := roll(*d);
            s.radius = 55 + size*(45 + 15*home.tier);
            s.depth  = s.radius*(0.50 + 0.60*deep);
            if s.form == {
                case .PILLAR;   s.radius = 36 + size*20;  s.depth = s.radius*(1.7 + 0.9*deep);
                case .RING;     s.radius = max(s.radius, 85.0);  s.depth = s.radius*(0.4 + 0.3*deep);
                case .CRESCENT; s.radius = max(s.radius, 80.0);
                case .TWINS;    s.radius = max(s.radius, 80.0);
                case .STAR;     s.radius = max(s.radius, 80.0);
                case .RIDGE;    s.radius = max(s.radius, 75.0);
            }

            if i == 0 {
                s.form   = .HILL;
                s.cover  = .MIXED;
                s.rough  = 1;
                s.radius = 95;
                s.depth  = 80;
            } else for try: 0..200 {
                a := turned + (k + between(*d, -0.3, 0.3))*TAU/home.shards;
                far := between(*d, 0.35, 1)*(room - s.radius*1.25 - 20);
                if !region && k <= HOME_RING {    // near enough to the first one for a rope and a glider
                    a   = turned + (k + between(*d, -0.2, 0.2))*TAU/HOME_RING;
                    far = between(*d, 230, 300);
                } else if !region {
                    a   = turned + (k + 0.5 + between(*d, -0.2, 0.2))*TAU/(home.shards - 1 - HOME_RING);
                    far = between(*d, 430, 620);
                } else if try > 40  a = roll(*d)*TAU;
                s.center = mid + .{cos(a)*far, between(*d, -110, 190), sin(a)*far};
                free := true;
                for o: first..i-1 {
                    g := s.center - land.shards[o].center;
                    gap := (s.radius + land.shards[o].radius)*1.25 + 30;
                    if g.x*g.x + g.z*g.z < gap*gap { free = false; break; }
                }
                if free  break;
                if try % 40 == 39  s.radius *= 0.9;
            }
            s.first_solid = xx (i*ROOM_SOLIDS);
            s.first_rock  = xx (i*ROOM_ROCKS);
            i += 1;
        }
        land.towers[region].shard = first;
    }
}

FORMS :: 11 + 1;
LOOKS :: 7 + 1;

land_held: s32;    // 1 while a thread makes pictures of the land: it must not change then

build_island :: (i: int, worker: int) {
    build_shard(*land, i);
    shard_rocks(*land, i);
    first := i*PROPS_PER_SHARD;
    for first+GROWN..first+PROPS_PER_SHARD-1  land.props[it] = .{};    // of the last land
    for first..first+GROWN-1  if land.props[it].kind != .NONE  prop_solids(*land, it);
    place_finds(*land, i);
    place_banks(*land, i);
    for first..first+GROWN-1  if land.props[it].kind != .NONE  prop_pieces(*land, it);
}

// Its islands do not need one another, so as many are built at a time as the computer has threads.
build_land :: (land: *Land, seed: u32) {
    find_borders();
    place_shards(land, seed);
    parallel_for(SHARDS, build_island);
}
