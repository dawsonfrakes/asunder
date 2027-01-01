// Ships as their crews design them.
//
// A hull is a row of ribs. Each rib has four points on its right side and the same
// four mirrored on its left: keel, bilge, deck edge and rail. The skin between two
// ribs is nine cells: the keel plank, three up each side, the roof and the deck. The two ends
// have two cells each. A wall fills a cell, so it always has the hull's own shape.
// Everything else sits wherever it was put, turned to suit the surface beneath it.

// The woods and metals of Worlds Adrift, as its players weighed and measured them. docs/PARITY.md says
// where each number is from, and which few of them nobody ever wrote down.
//
// weight:   kilograms for one of it
// strength: what a part made of it withstands, against one that adds nothing
// conducts: how much more a Heartglass in it lifts
// thrust:   how much more an engine of it pushes
// cool:     how much more a cannon of it takes before it is too hot
Rarity :: enum u8 { COMMON; UNCOMMON; RARE; EXOTIC; }

Material :: struct {
    name: string;
    metal: bool;
    rarity: Rarity;    // woods have none
    weight, strength, conducts, thrust, cool: float;
    note: string;
}

MATERIALS :: Material.[
    // name         metal  rarity     weight strength conducts thrust cool
    .{"Cedar",      false, .COMMON,   0.13,  0.90,    0,       0,     0,     "Very light and soft"},
    .{"Hemlock",    false, .COMMON,   0.15,  1.00,    0,       0,     0,     "Light, and holds more than it looks"},
    .{"Chestnut",   false, .COMMON,   0.17,  1.02,    0,       0,     0,     "Light, good for most things"},
    .{"Elm",        false, .COMMON,   0.18,  1.05,    0,       0,     0,     "In the middle in everything"},
    .{"Birch",      false, .COMMON,   0.20,  1.08,    0,       0,     0,     "Soft, but good for its weight"},
    .{"Ash",        false, .COMMON,   0.22,  1.12,    0,       0,     0,     "Bends before it breaks. Heavy"},
    .{"Oak",        false, .COMMON,   0.23,  1.16,    0,       0,     0,     "Lasts. Heavy for wood"},
    .{"Palm",       false, .COMMON,   0.25,  1.20,    0,       0,     0,     "The hardest wood, and the heaviest"},
    .{"Aluminium",  true,  .EXOTIC,   0.33,  1.25,    0.090,   0.11,  0.13,  "The lightest metal, and strong for it"},
    .{"Titanium",   true,  .RARE,     0.35,  1.13,    0.015,   0.21,  0.23,  "Light, good for engines. Hardly conducts"},
    .{"Tin",        true,  .UNCOMMON, 0.38,  1.18,    0.068,   0.16,  0.12,  "Light and soft. Heat is bad for it"},
    .{"Iron",       true,  .COMMON,   0.39,  1.20,    0.046,   0.13,  0.23,  "Does everything fairly well"},
    .{"Bronze",     true,  .COMMON,   0.42,  1.13,    0.038,   0.13,  0.17,  "Everywhere. Iron is mostly better"},
    .{"Nickel",     true,  .RARE,     0.43,  1.25,    0.060,   0.22,  0.27,  "Good at most things"},
    .{"Orthite",    true,  .UNCOMMON, 0.43,  1.18,    0.075,   0.13,  0.12,  "Conducts fairly well. Heat is bad for it"},
    .{"Epilar",     true,  .RARE,     0.46,  1.32,    0.040,   0.05,  0.17,  "Lasts long. Weak in an engine"},
    .{"Steel",      true,  .UNCOMMON, 0.50,  1.32,    0.023,   0.09,  0.25,  "Very hard. Hardly conducts"},
    .{"Eternium",   true,  .EXOTIC,   0.50,  1.47,    0.030,   0.22,  0.29,  "Harder than steel, and heat does little to it"},
    .{"Copper",     true,  .UNCOMMON, 0.55,  1.03,    0.113,   0.02,  0.19,  "Conducts very well, and is good for little else"},
    .{"Lead",       true,  .COMMON,   0.56,  1.10,    0.030,   0.05,  0.12,  "Heavy, and everywhere"},
    .{"Silver",     true,  .RARE,     0.66,  1.03,    0.120,   0.02,  0.15,  "Conducts even better than copper. Heavy"},
    .{"Tungsten",   true,  .EXOTIC,   0.70,  1.62,    0.053,   0.34,  0.33,  "The strongest of all, and very heavy"},
    .{"Gold",       true,  .EXOTIC,   0.73,  1.03,    0.128,   0.02,  0.19,  "Conducts best. The heaviest"},
];

WEIGHT_MOST   :: 0.73;    // for the bars that show them
STRENGTH_MOST :: 1.62;
CONDUCTS_MOST :: 0.128;

HEFT  :: 5.0;    // what a kilogram there is to a ship here
TOUGH :: 1.5;    // and what a strength of 1 there

heft :: (stuff: int) -> float { return MATERIALS[stuff].weight*HEFT; }

FIRST_METAL: int;    // made by make_tables()
first_metal :: () -> int {
    for MATERIALS  if it.metal  return it_index;
    return 0;
}

// What else lies in a pack. In a stock these come after the materials.
Good :: struct { name, note: string; }

GOODS :: Good.[
    .{"Cloth",   "For bandages"},
    .{"Bandage", "Heals. Click to use one"},
    .{"Pistol bullets", "The pistol loads up to 10 of them"},
    .{"Cannonballs",    "A cannon takes one for each shot"},
    .{"Berries",   "Food. Click to eat one"},
    .{"Berry stew", "A hot meal. Click to eat it"},
    .{"Fuel",      "For engines. For the tank of a ship: click it aboard, or use an engine with it in the pack"},
    .{"Explosive", "Goes off 4 seconds after it is set down"},
    .{"Glider pack", "Click to wear it. Jump in the air opens it"},
];

CLOTH   :: MATERIALS.count;
BANDAGE :: CLOTH + 1;
BULLETS :: CLOTH + 2;
CANNONBALLS :: CLOTH + 3;
BERRIES   :: CLOTH + 4;
STEW      :: CLOTH + 5;
FUEL      :: CLOTH + 6;
EXPLOSIVE :: CLOTH + 7;
GLIDER    :: CLOTH + 8;
FIRST_PLAN :: CLOTH + GOODS.count;    // blueprints: of each kind that has designs, one for each but the first
PLANS      :: DESIGNED*(DESIGNS - 1);
STOCK      :: FIRST_PLAN + PLANS;

stock_name :: (i: int) -> string {
    if i >= FIRST_PLAN { kind, design := plan_of(i); return part_name(kind, design); }
    return ifx i < MATERIALS.count then MATERIALS[i].name else GOODS[i - MATERIALS.count].name;
}

stock_note :: (i: int) -> string {
    if i >= FIRST_PLAN  return PLAN_NOTES[i - FIRST_PLAN];
    return ifx i < MATERIALS.count then MATERIALS[i].note else GOODS[i - MATERIALS.count].note;
}

//
// The parts that are worth looking for come in twenty designs: four makes of each grade. Everybody can
// build the first. The others are learned from blueprints, which lie in chests, and the best only far
// from home.
//

Grade :: struct {
    name: string;
    worth: float;    // how much an engine pushes, a wing holds and a cannon hurts
    tough: float;
    cost:  float;
}

GRADES :: Grade.[
    // name       worth tough cost
    .{"Common",    1.00, 1.00, 1.00},
    .{"Uncommon",  1.20, 1.15, 1.25},
    .{"Rare",      1.45, 1.30, 1.50},
    .{"Epic",      1.75, 1.50, 1.75},
    .{"Legendary", 2.10, 1.80, 2.00},
];

// What sets the four of one grade apart. appetite: the fuel an engine burns, and the heat of a cannon
Make :: struct {
    name: string;
    worth, tough, cost, mass, appetite: float;
}

MAKES :: Make.[
    // name       worth tough cost  mass  appetite
    .{"even",      1.00, 1.00, 1.00, 1.00, 1.00},
    .{"strong",    1.18, 1.10, 1.25, 1.40, 1.30},
    .{"light",     0.92, 0.75, 0.90, 0.55, 1.00},
    .{"thrifty",   0.90, 1.25, 1.00, 1.00, 0.55},
];

DESIGNS :: GRADES.count*MAKES.count;    // of each kind

grade_of_design :: (design: int) -> int { return design/MAKES.count; }

// Everything about a design in one: the grade times the make
design_quality :: (design: int) -> Make {
    q := MAKES[design % MAKES.count];
    g := GRADES[design/MAKES.count];
    q.worth *= g.worth;
    q.tough *= g.tough;
    q.cost  *= g.cost;
    return q;
}

FIRST_DESIGNED :: Part_Kind.ENGINE;    // it and those after it in Part_Kind
DESIGNED       :: DESIGN_NAMES.count;

DESIGN_NAMES :: ([DESIGNS] string).[
    .["Keg engine",      "Stoker engine",    "Cricket engine",  "Kettle engine",
      "Ribbed engine",   "Bullock engine",   "Sparrow engine",  "Lantern engine",
      "Riveted engine",  "Boar engine",      "Kestrel engine",  "Badger engine",
      "Pike engine",     "Sturgeon engine",  "Swift engine",    "Heron engine",
      "Sunpike engine",  "Leviathan engine", "Comet engine",    "Ember engine"],
    .["Barn door wing",  "Shutter wing",     "Kite wing",       "Plough wing",
      "Planked wing",    "Sledge wing",      "Reed wing",       "Keelboard wing",
      "Plated wing",     "Anvil wing",       "Swallow wing",    "Shield wing",
      "Feathered wing",  "Vulture wing",     "Tern wing",       "Mail wing",
      "Hawk wing",       "Thunderbird wing", "Dragonfly wing",  "Bulwark wing"],
    .["Deck cannon",     "Thumper cannon",   "Reed cannon",     "Drip cannon",
      "Sleeved cannon",  "Ram cannon",       "Whip cannon",     "Finned cannon",
      "Plated cannon",   "Bear cannon",      "Lance cannon",    "Vented cannon",
      "Bell cannon",     "Bombard cannon",   "Needle cannon",   "Bellows cannon",
      "Sunlance cannon", "Titan cannon",     "Ray cannon",      "Frostmouth cannon"],
];

PLAN_NOTES: [PLANS] string;    // made by make_tables()
plan_notes :: () -> [PLANS] string {
    notes: [PLANS] string;
    for * notes
        it.* = tprint("% blueprint. Click it in the pack to learn it",
            GRADES[grade_of_design(1 + it_index % (DESIGNS - 1))].name);
    return notes;
}

is_designed :: (kind: Part_Kind) -> bool {
    return kind >= FIRST_DESIGNED && cast(int)kind < cast(int)FIRST_DESIGNED + DESIGNED;
}

part_name :: (kind: Part_Kind, design: int) -> string {
    if !is_designed(kind)  return PARTS[kind].name;
    return DESIGN_NAMES[cast(int)kind - cast(int)FIRST_DESIGNED][design];
}

plan_of :: (stuff: int) -> Part_Kind, design: int {
    n := stuff - FIRST_PLAN;
    return xx (cast(int)FIRST_DESIGNED + n/(DESIGNS - 1)), 1 + n % (DESIGNS - 1);
}

plan_for :: (kind: Part_Kind, design: int) -> int {
    return FIRST_PLAN + (cast(int)kind - cast(int)FIRST_DESIGNED)*(DESIGNS - 1) + design - 1;
}

knows :: (p: *Player, kind: Part_Kind, design: int) -> bool {
    if !design  return true;
    if !is_designed(kind) || design < 0 || design >= DESIGNS  return false;
    return (p.plans >> cast(u64)(plan_for(kind, design) - FIRST_PLAN)) & 1 != 0;
}

// The blueprint is used up, and what it says is never forgotten.
learn :: (p: *Player, stuff: int) {
    if stuff < FIRST_PLAN || stuff >= STOCK || p.stock[stuff] <= 0  return;
    kind, design := plan_of(stuff);
    if knows(p, kind, design)  return;
    p.stock[stuff] -= 1;
    p.plans |= (cast(u64)1) << cast(u64)(stuff - FIRST_PLAN);
}

CEDAR  :: 0;
ELM    :: 3;
OAK    :: 6;
PALM   :: 7;
TITANIUM :: 9;
TIN    :: 10;
IRON   :: 11;
NICKEL :: 13;
STEEL_BARS :: 16;
COPPER :: 18;
TUNGSTEN :: 21;

Part_Kind :: enum u8 {
    NONE;
    YARD;
    WALL;
    HELM;
    CORE;
    ENGINE;
    WING;
    CANNON;
    CHEST;
    ANCHOR;
    TANK;
    SAIL;
    STATION;    // where the rest are made: assembly.jai
}

Needs :: enum u8 {
    ANY;
    WOOD;
    METAL;
}

Part_Info :: struct {
    name: string;
    mass: float;
    half, mid: Vector3;
    hp: float;
    cost: s32;
    of: Needs;
}

PARTS :: Part_Info.[    // a part's own space has y out of the surface and -z ahead
        .{},
        .{"Shipyard",    0, .{0.5,0.6,0.4},    .{0,0.6,0},   0, 20, .ANY},
        .{"Wall",        0, .{},               .{},         47,  0, .ANY},
        .{"Helm",       70, .{0.25,0.60,0.22}, .{0,0.6,0},  80,  6, .ANY},
        .{"Heartglass",160, .{0.45,0.50,0.45}, .{0,0.5,0}, 160, 10, .METAL},
        .{"Engine",    210, .{0.75,0.75,1.30}, .{0,0.95,0}, 90, 60, .METAL},
        .{"Wing",       70, .{0.14,2.50,1.00}, .{0,2.5,0},  60, 20, .WOOD},
        .{"Cannon",    190, .{0.45,0.65,1.50}, .{0,0.65,0}, 95, 28, .METAL},
        .{"Chest",      60, .{0.62,0.43,0.40}, .{0,0.43,0}, 80, 16, .WOOD},
        .{"Respawn anchor", 45, .{0.50,0.06,0.50}, .{0,0.06,0}, 90, 12, .METAL},
        .{"Fuel tank",  90, .{0.50,0.61,0.71}, .{0,0.61,0}, 100, 16, .METAL},
        .{"Sail",       60, .{0.14,3.00,0.14}, .{0,3.0,0},  70, 16, .WOOD},
        .{"Assembly station", 0, .{1.05,0.45,1.05}, .{0,0.45,0}, 0, 20, .ANY},
];

SHIP_CHESTS :: 8;    // on one ship

FARTHEST_PART :: 6.1;    // from where a part is put to its own end

part_cost :: (kind: Part_Kind, design: int) -> s32 {
    return xx (PARTS[kind].cost*design_quality(design).cost + 0.5);
}

// A ship has one tank, a part like any other, from which all of its engines burn at a rate that
// follows the throttle. Without a tank or with an empty one they stand still. Heartglass needs none.
TANK      :: 300.0;      // what each of its levels holds
BURN      :: 10.0/60;    // a second, at full throttle
FUEL_POUR :: 25;         // at a time: what one canister gives

engines_run :: (s: *Ship) -> bool { return s.tanks > 0 && s.fuel > 0; }

// A ship has one Heartglass and one tank, and both grow. Each level holds as much more as the first, weighs
// as much more, and costs as much more than the level before it.
CORE_LEVELS :: 12;
TANK_LEVELS :: 4;
CORE_LIFT :: 3400.0*GRAVITY;    // of each level, in a cage that conducts middling well
ENGINE_THRUST :: 6500.0;
WALL_MASS     :: 20.0;              // a square metre, for a material of weight 1

levels_of  :: (kind: Part_Kind) -> int {
    return ifx kind == .CORE then CORE_LEVELS else ifx kind == .TANK then TANK_LEVELS else 1;
}
part_level :: (p: Part) -> int { return ifx levels_of(p.kind) > 1 then cast(int)p.slot + 1 else 1; }
level_cost :: (kind: Part_Kind, level: int) -> s32 { return xx (PARTS[kind].cost*level); }    // to get to it

first_part :: (s: *Ship, kind: Part_Kind) -> int {
    for 0..s.count-1  if s.parts[it].kind == kind  return it;
    return -1;
}

// All that has gone into a part
part_spent :: (p: Part) -> s32 {
    if levels_of(p.kind) == 1  return part_cost(p.kind, p.design);
    sum: s32;
    for 1..part_level(p)  sum += level_cost(p.kind, it);
    return sum;
}

// cell: the wall it stands on
Part :: struct {
    kind: Part_Kind;
    stuff: u8;
    cell: u8;
    design: u8;   // of the twenty
    hp: u8;
    slot: u8;     // of a chest: which of the stores in loot.jai. Of an anchor: whose it is.
                  // Of a Heartglass and a tank: the level, from 0. Of a sail: 1 when it is set
    at: [3] s16;
    turn: [4] s8;
}

MAX_RIBS :: 10;
STRIPS   :: 9;
CAPS :: (MAX_RIBS - 1)*STRIPS;
MAX_CELLS :: CAPS + 4;

KEEL :: 0;
ROOF :: 4;
DECK :: 8;

FROM :: int.[7, 0, 1, 2, 3, 4, 5, 6, 2];
TO   :: int.[0, 1, 2, 3, 4, 5, 6, 7, 5];    // which points of a rib each strip joins

// in twentieths of a metre
Rib :: struct {
    z: s16;
    x: [4] u8;
    y: [4] s8;
    lean: [4] s8;    // how far aft of z each point is
}

Hull :: struct {
    count: s16;
    ribs: [MAX_RIBS] Rib;
}

STEP :: 0.05;
LEAN_MOST :: 60;
EDGE_LEAST :: 8;      // between a point and the same one of the next rib
EDGE_MOST  :: 110;

// whatever a client sends, this is a hull
hull_fix :: (h: *Hull) {
    h.count = xx clamp(cast(int)h.count, 3, MAX_RIBS);
    if h.ribs[0].z < -400  h.ribs[0].z = -400;
    if h.ribs[0].z > 0  h.ribs[0].z = 0;

    for * r, i: h.ribs {
        if i >= h.count {
            r.* = .{};
            continue;
        }

        if i {
            a := cast(int)h.ribs[i-1].z;
            r.z = xx clamp(cast(int)r.z, a + 12, a + 80);
        }

        for * r.x  it.* = xx clamp(cast(int)it.*, 2, 140);
        r.y[0] = xx clamp(cast(int)r.y[0], -110, 60);
        for k: 1..3  r.y[k] = xx clamp(cast(int)r.y[k], cast(int)r.y[k-1] + 2, 70 + k*18);

        for k: 0..3 {
            lean := clamp(cast(int)r.lean[k], -LEAN_MOST, LEAN_MOST);
            if i {
                q := cast(int)h.ribs[i-1].z + h.ribs[i-1].lean[k] - r.z;
                lean = clamp(lean, q + EDGE_LEAST, q + EDGE_MOST);
            }
            r.lean[k] = xx lean;
        }
    }
}

// a sound shape to begin from
hull_make :: (count: int, long: float, wide: float, deep: float) -> Hull {
    h: Hull;
    h.count = xx count;
    grid :: (v: float) -> int { return floor_int(v/STEP + 0.5); }

    for i: 0..count-1 {
        t := cast(float)i/(count - 1);

        w := ifx t < 0.5 then sqrt(sin(PI*clampf(t + 0.01, 0, 0.5)))
            else 1 - 0.30*(t - 0.5)*(t - 0.5)*4;

        low := ifx t < 0.45 then 0.30 + 0.70*smooth01(t/0.45) else 1 - 0.35*smooth01((t - 0.6)/0.4);
        up := 0.55*(1 - smooth01(t/0.4)) + 0.18*smooth01((t - 0.7)/0.3);

        r := *h.ribs[i];
        r.z = xx grid((t - 0.5)*long);
        b := wide*0.5*w;
        r.x[0] = xx grid(0.12 + 0.10*w);
        r.x[1] = xx grid(b*0.66);
        r.x[2] = xx grid(b);
        r.x[3] = xx grid(b*1.10);

        r.y[0] = xx grid(-deep*low + up*0.6);
        r.y[1] = xx grid(-deep*low*0.58 + up*0.8);
        r.y[2] = xx grid(up);
        r.y[3] = xx grid(up + 0.95);
    }

    hull_fix(*h);
    return h;
}

hull_points :: (h: *Hull, rib: *[MAX_RIBS] [8] Vector3) {
    for i: 0..MAX_RIBS-1  for k: 0..3 {
        r := h.ribs[i];
        p := Vector3.{r.x[k]*STEP, r.y[k]*STEP, (cast(int)r.z + r.lean[k])*STEP};
        rib.*[i][k] = p;
        p.x = -p.x;
        rib.*[i][7-k] = p;
    }
}

BONE_WOOD      :: 0.16;    // wood for a metre of the frame
BONE_WOOD_MASS :: 3.5;

hull_cost :: (h: *Hull) -> wood: s32, metal: s32, mass_wood: float, mass_metal: float {
    rib: [MAX_RIBS] [8] Vector3;
    hull_points(h, *rib);
    bones := 0.0;
    deck := 0.0;

    for i: 0..h.count-1 {
        for k: 0..6  if k != 3  bones += vlen(rib[i][k+1] - rib[i][k]);
        bones += 2*rib[i][2].x;

        if i {
            for k: 0..7  bones += vlen(rib[i][k] - rib[i-1][k]);
            deck += (rib[i][2].x + rib[i-1][2].x)*vlen(rib[i][2] - rib[i-1][2]);
        }
    }

    return cast(s32)(bones*BONE_WOOD + deck*0.5) + 1, cast(s32)(bones*0.07) + 2, bones*BONE_WOOD_MASS, bones*0.7;
}

// The corners of a cell, going round so that cross(p1-p0, last-p0) points out of the hull. The
// deck's points up.
cell_points :: (s: *Ship, c: int, p: *[4] Vector3) -> bool {
    n := cast(int)s.hull.count;
    if n < 2 || c >= MAX_CELLS  return false;

    if c < CAPS {
        bay := c/STRIPS;
        k := c%STRIPS;
        if bay >= n - 1  return false;
        a := *s.rib[bay];
        b := *s.rib[bay+1];
        i := FROM[k];
        j := TO[k];
        p.*[0] = a.*[i];
        p.*[1] = a.*[j];
        p.*[2] = b.*[j];
        p.*[3] = b.*[i];
        return true;
    }

    e := *s.rib[ifx c < CAPS+2 then 0 else n-1];
    low := (c - CAPS) & 1;

    if !low {
        p.*[0] = e.*[6];
        p.*[1] = e.*[5];
        p.*[2] = e.*[2];
        p.*[3] = e.*[1];
    } else {
        p.*[0] = e.*[5];
        p.*[1] = e.*[4];
        p.*[2] = e.*[3];
        p.*[3] = e.*[2];
    }

    if c >= CAPS + 2 {
        t := p.*[0];
        p.*[0] = p.*[3];
        p.*[3] = t;
        t = p.*[1];
        p.*[1] = p.*[2];
        p.*[2] = t;
    }

    return true;
}

// below the bilge an end closes to the keel; one more flat piece
cell_low_cap :: (s: *Ship, c: int, t: *[3] Vector3) -> bool {
    if c != CAPS && c != CAPS + 2  return false;
    e := *s.rib[ifx c == CAPS then 0 else cast(int)s.hull.count-1];
    t.*[0] = e.*[6];
    t.*[1] = e.*[1];
    t.*[2] = (e.*[0] + e.*[7])*0.5;
    return true;
}

cell_normal :: (p: [4] Vector3) -> Vector3 { return unit(cross(p[2] - p[0], p[3] - p[1])); }
cell_area :: (p: [4] Vector3) -> float { return vlen(cross(p[2] - p[0], p[3] - p[1]))*0.5; }
cell_cost :: (p: [4] Vector3) -> s32 { return cast(s32)(cell_area(p)*0.5) + 1; }

cell_solid :: (s: *Ship, c: int) -> bool {
    return s.walls[c] != 0 || (c < CAPS && c%STRIPS == KEEL);
}

part_at :: (p: Part) -> Vector3 { return Vector3.{xx p.at[0], xx p.at[1], xx p.at[2]}*(1.0/512); }

part_turn :: (p: Part) -> Quaternion {
    return qunit(.{xx p.turn[0], xx p.turn[1], xx p.turn[2], xx p.turn[3]});
}

// What is solid of a part. Most fill the one box in PARTS. A cannon is its foot, and a barrel that
// is longer ahead than behind and as thick as its design.
Solid_Box :: struct { mid, half: Vector3; }

BARREL_THICK :: float.[0.28, 0.28, 0.30, 0.31, 0.28];    // by grade
BARREL_BACK  :: float.[0.65, 0.80, 0.90, 0.95, 0.95];    // the tails of the best ones go on, for show

boxes_of :: (p: Part) -> count: int, [2] Solid_Box {
    all: [2] Solid_Box;
    if p.kind != .CANNON {
        all[0] = .{PARTS[p.kind].mid, PARTS[p.kind].half};
        return 1, all;
    }
    grade := grade_of_design(p.design);
    r, back := BARREL_THICK[grade], BARREL_BACK[grade];
    all[0] = .{.{0, 0.35, 0}, .{0.45, 0.35, 0.45}};
    all[1] = .{.{0, BARREL_HIGH, (back - 1.50)*0.5}, .{r, r, (back + 1.50)*0.5}};
    return 2, all;
}

part_middle :: (p: Part) -> Vector3 { return part_at(p) + turn(part_turn(p), PARTS[p.kind].mid); }

part_mass :: (p: Part) -> float {
    times := design_quality(p.design).mass*part_level(p);
    return PARTS[p.kind].mass*(0.6 + 0.25*heft(p.stuff))*times;
}

set_part :: (p: *Part, at: Vector3, rot: Quaternion) {
    for 0..2  p.at[it] = xx floor_int(clampf((*at.x)[it], -60, 60)*512 + 0.5);
    for 0..3  p.turn[it] = xx floor_int((*rot.x)[it]*127 + 0.5);
}

// the turn that takes -z to ahead and y to up
frame_turn :: (ahead: Vector3, up: Vector3) -> Quaternion {
    f := unit(ahead);
    x := unit(cross(f, up));
    y := cross(x, f);
    z := f*-1;
    t := x.x + y.y + z.z;

    if t > 0 {
        s := sqrt(t + 1)*2;
        return qunit(.{(y.z - z.y)/s, (z.x - x.z)/s, (x.y - y.x)/s, s*0.25});
    }

    if x.x > y.y && x.x > z.z {
        s := sqrt(1 + x.x - y.y - z.z)*2;
        return qunit(.{s*0.25, (y.x + x.y)/s, (z.x + x.z)/s, (y.z - z.y)/s});
    }

    if y.y > z.z {
        s := sqrt(1 + y.y - x.x - z.z)*2;
        return qunit(.{(y.x + x.y)/s, s*0.25, (z.y + y.z)/s, (z.x - x.z)/s});
    }

    s := sqrt(1 + z.z - x.x - y.y)*2;
    return qunit(.{(z.x + x.z)/s, (z.y + y.z)/s, s*0.25, (x.y - y.x)/s});
}

ship_measure :: (s: *Ship) {
    old := s.com;
    had := s.mass > 0;

    Lump :: struct {
        at: Vector3;
        m: float;
    }

    lump: [MAX_PARTS+MAX_CELLS+MAX_RIBS] Lump = ---;
    n := 0;

    s.mass = 0;
    s.com = .{};
    s.lift_cap = 0;
    s.engines = 0;
    s.tanks = 0;
    s.room = 0;
    s.sails = 0;
    s.sail_side = 0;
    s.appetite = 0;
    s.wings = 0;
    s.grip = 0;
    s.cores = 0;
    s.helm = -1;
    s.reach = 0;
    s.thrust = .{};
    s.twist = .{};

    if !s.live || !s.hull.count {
        s.live = false;
        return;
    }

    hull_points(*s.hull, *s.rib);
    wood, metal, mw, mm := hull_cost(*s.hull);
    each := (mw*heft(s.wood) + mm*heft(s.metal))/s.hull.count;

    for i: 0..s.hull.count-1 {
        mid: Vector3;
        for k: 0..7  mid += s.rib[i][k];
        lump[n] = .{mid*0.125, each};
        n += 1;
    }

    p: [4] Vector3 = ---;

    for c: 0..MAX_CELLS-1  if s.walls[c] && cell_points(s, c, *p) {
        lump[n] = .{(p[0] + p[1] + p[2] + p[3])*0.25,
            cell_area(p)*WALL_MASS*heft(s.walls[c]-1)};

        n += 1;
    }

    for i: 0..s.count-1 {
        q := s.parts[i];
        lump[n] = .{part_middle(q), part_mass(q)};
        n += 1;

        if q.kind == .CORE {
            s.cores += xx part_level(q);
            s.lift_cap += CORE_LIFT*part_level(q)*(1 + MATERIALS[q.stuff].conducts);
        }

        if q.kind == .TANK { s.tanks += 1; s.room += TANK*part_level(q); }
        if q.kind == .WING { s.wings += 1; s.grip += 3*design_quality(q.design).worth; }
        if q.kind == .HELM && s.helm < 0  s.helm = xx i;
    }

    for 0..n-1 {
        s.mass += lump[it].m;
        s.com += lump[it].at*lump[it].m;
    }

    s.com *= 1/s.mass;
    s.inv_mass = 1/s.mass;

    for i: 0..s.count-1 {
        q := s.parts[i];
        if q.kind == .SAIL && q.slot {
            s.sails += 1;
            s.sail_side += part_at(q).x - s.com.x;
        }
        if q.kind != .ENGINE  continue;
        make := design_quality(q.design);
        f := turn(part_turn(q), .{0, 0, -1})*(engine_worth(q.stuff)*make.worth);
        s.engines += 1;
        s.appetite += make.appetite;
        s.thrust += f;
        s.twist += cross(part_middle(q) - s.com, f);
    }

    inertia: Vector3;

    for 0..n-1 {
        r := lump[it].at - s.com;

        inertia += .{r.y*r.y + r.z*r.z + 0.3, r.x*r.x + r.z*r.z + 0.3,
            r.x*r.x + r.y*r.y + 0.3}*lump[it].m;
    }

    s.inv_inertia = .{1/inertia.x, 1/inertia.y, 1/inertia.z};

    lo := Vector3.{1000, 1000, 1000};
    hi := lo*-1;

    for i: 0..s.hull.count-1  for k: 0..7 {
        r := s.rib[i][k];
        s.reach = max(s.reach, vlen(r - s.com) + 0.2);
        lo = .{min(lo.x, r.x), min(lo.y, r.y), min(lo.z, r.z)};
        hi = .{max(hi.x, r.x), max(hi.y, r.y), max(hi.z, r.z)};
    }

    for i: 0..s.count-1
        s.reach = max(s.reach, vlen(part_middle(s.parts[i]) - s.com)
            + vlen(PARTS[s.parts[i].kind].half));

    e := hi - lo;
    s.front = e.x*e.y;
    s.flank = e.z*e.y;
    s.belly = e.x*e.z;

    // the parts stay where they are, only the centre moves
    if had  s.pos += turn(s.rot, s.com - old);
}

engine_worth :: (stuff: int) -> float { return 1 + MATERIALS[stuff].thrust; }

// What a shot leaves behind in a cannon, against one that the metal does not help
gun_warms :: (stuff: int) -> float { return 1.3/(1 + MATERIALS[stuff].cool); }

ship_changed :: (s: *Ship) {
    s.version += 1;
    ship_measure(s);
}

// What is hit is named by number: parts from 0, walls from WALL_ID.
WALL_ID :: 1000;

damage :: (s: *Ship, id: s32, amount: float) {
    hp: *u8;

    if id >= WALL_ID { if s.walls[id-WALL_ID]  hp = *s.wall_hp[id-WALL_ID]; }
    else if id >= 0 && id < s.count  hp = *s.parts[id].hp;

    if !hp  return;
    whole := cast(int)amount;
    hp.* = xx max(0, cast(int)hp.* - whole);
}

full_hp :: (kind: Part_Kind, stuff: int, design := 0) -> int {
    return cast(int)min(255.0, PARTS[kind].hp*TOUGH*MATERIALS[stuff].strength*design_quality(design).tough);
}

part_hurt :: (p: Part) -> bool { return cast(int)p.hp*100 < full_hp(p.kind, p.stuff, p.design)*55; }

wall_hurt :: (s: *Ship, c: int) -> bool {
    return s.walls[c] && cast(int)s.wall_hp[c]*100 < full_hp(.WALL, s.walls[c] - 1)*55;
}

MEND_REACH :: 7.0;
MEND_TICKS :: 12;    // for each step, and there are eight from nothing to whole

// One step of mending costs one of what the thing is made of. False when there is nothing to do.
mend :: (s: *Ship, id: s32, p: *Player) -> bool {
    hp: *u8;
    kind: Part_Kind = .WALL;
    stuff, design: int;

    if id >= WALL_ID {
        c := id - WALL_ID;
        if !s.walls[c]  return false;
        hp = *s.wall_hp[c];
        stuff = s.walls[c] - 1;
    } else if id >= 0 && id < s.count {
        hp = *s.parts[id].hp;
        kind = s.parts[id].kind;
        stuff = s.parts[id].stuff;
        design = s.parts[id].design;
    } else return false;

    full := full_hp(kind, stuff, design);
    if hp.* >= full || p.stock[stuff] <= 0  return false;
    p.work += 1;
    if p.work < MEND_TICKS  return true;
    p.work = 0;
    p.stock[stuff] -= 1;
    hp.* = xx min(full, cast(int)hp.* + max(full/8, 1));
    return true;
}

// a part falls with the wall that held it
sweep_dead_parts :: (s: *Ship) {
    changed := false;
    for c: 0..MAX_CELLS-1  if s.walls[c] && !s.wall_hp[c] {
        s.walls[c] = 0;
        changed = true;
    }

    out: s32 = 0;

    for i: 0..s.count-1 {
        p := s.parts[i];
        lost := !p.hp || !cell_solid(s, p.cell);
        if lost && p.kind == .TANK  s.fuel = 0;    // it runs out

        if !lost {
            s.parts[out] = p;
            out += 1;
        }
    }

    if out != s.count {
        for i: out..s.count-1  s.parts[i] = .{};
        s.count = out;
        changed = true;
    }

    if changed  ship_changed(s);
}

solid_count :: (s: *Ship) -> int {
    n := cast(int)s.count;
    for s.walls  if it  n += 1;
    return n;
}

// Touching a hull.

// on a triangle
nearest_on :: (p: Vector3, a: Vector3, b: Vector3, c: Vector3) -> Vector3 {
    ab := b - a;
    ac := c - a;
    ap := p - a;
    d1 := dot(ab, ap);
    d2 := dot(ac, ap);
    if d1 <= 0 && d2 <= 0  return a;

    bp := p - b;
    d3 := dot(ab, bp);
    d4 := dot(ac, bp);
    if d3 >= 0 && d4 <= d3  return b;
    vc := d1*d4 - d3*d2;
    if vc <= 0 && d1 >= 0 && d3 <= 0  return a + ab*(d1/max(d1 - d3, 0.000001));

    cp := p - c;
    d5 := dot(ab, cp);
    d6 := dot(ac, cp);
    if d6 >= 0 && d5 <= d6  return c;
    vb := d5*d2 - d1*d6;
    if vb <= 0 && d2 >= 0 && d6 <= 0  return a + ac*(d2/max(d2 - d6, 0.000001));

    va := d3*d6 - d5*d4;

    if va <= 0 && d4 - d3 >= 0 && d5 - d6 >= 0
        return b + (c - b)*((d4 - d3)/max((d4 - d3) + (d5 - d6), 0.000001));

    k := 1/max(va + vb + vc, 0.000001);
    return a + ab*(vb*k) + ac*(vc*k);
}

THICK :: 0.07;    // half a wall

// Distance from a point in a ship's own space to the nearest solid thing within reach.
parts_probe :: (s: *Ship, p: Vector3, reach: float) -> distance: float, normal: Vector3, id: s32 {
    best := 1000.0;
    n := Vector3.{0, 1, 0};
    which: s32 = -1;
    q: [4] Vector3 = ---;
    far := reach + THICK;
    ribs := cast(int)s.hull.count;

    try :: (p: Vector3, best: *float, n: *Vector3, which: *s32, c: int, a: Vector3, b: Vector3, d: Vector3) {
        g := p - nearest_on(p, a, b, d);
        l := vlen(g);

        if l - THICK < best.* {
            best.* = l - THICK;
            n.* = ifx l > 0.0001 then g*(1/l) else unit(cross(b - a, d - a));
            which.* = xx (c + WALL_ID);
        }
    }

    wall :: (s: *Ship, p: Vector3, far: float, best: *float, n: *Vector3, which: *s32, c: int) {
        q: [4] Vector3 = ---;
        if cell_solid(s, c) && cell_points(s, c, *q) {
            lo := q[0];
            hi := q[0];

            for 1..3 {
                v := q[it];
                lo = .{min(lo.x, v.x), min(lo.y, v.y), min(lo.z, v.z)};
                hi = .{max(hi.x, v.x), max(hi.y, v.y), max(hi.z, v.z)};
            }

            low: [3] Vector3 = ---;
            extra := cell_low_cap(s, c, *low);
            if extra  lo.y = min(lo.y, low[2].y);

            if p.x > lo.x - far && p.x < hi.x + far && p.y > lo.y - far && p.y < hi.y + far {
                try(p, best, n, which, c, q[0], q[1], q[2]);
                try(p, best, n, which, c, q[0], q[2], q[3]);
                if extra  try(p, best, n, which, c, low[0], low[1], low[2]);
            }
        }
    }

    for bay: 0..ribs-2 {
        lo := s.rib[bay][0].z;
        hi := s.rib[bay+1][0].z;
        for 1..3 { lo = min(lo, s.rib[bay][it].z); hi = max(hi, s.rib[bay+1][it].z); }
        if p.z < lo - far || p.z > hi + far  continue;
        for k: 0..STRIPS-1  wall(s, p, far, *best, *n, *which, bay*STRIPS + k);
    }

    if ribs {
        for e: 0..1 {
            r  := *s.rib[ifx e then ribs-1 else 0];
            lo := min(min(r.*[0].z, r.*[1].z), min(r.*[2].z, r.*[3].z));
            hi := max(max(r.*[0].z, r.*[1].z), max(r.*[2].z, r.*[3].z));
            if p.z < lo - far || p.z > hi + far  continue;
            wall(s, p, far, *best, *n, *which, CAPS + e*2);
            wall(s, p, far, *best, *n, *which, CAPS + e*2 + 1);
        }
    }

    for i: 0..s.count-1 {
        k := s.parts[i];
        o := part_at(k);

        if abs(p.x - o.x) > reach + FARTHEST_PART || abs(p.y - o.y) > reach + FARTHEST_PART
            || abs(p.z - o.z) > reach + FARTHEST_PART
            continue;

        r := part_turn(k);
        boxes, box := boxes_of(k);
        for b: 0..boxes-1 {
            h := box[b].half;
            e := unturn(r, p - o) - box[b].mid;
            c := Vector3.{clampf(e.x, -h.x, h.x), clampf(e.y, -h.y, h.y), clampf(e.z, -h.z, h.z)};
            d := e - c;
            l := vlen(d);

            if l > 0.0001 {
                if l < best {
                    best = l;
                    n = turn(r, d*(1/l));
                    which = xx i;
                }
            } else {
                g := Vector3.{h.x - abs(e.x), h.y - abs(e.y), h.z - abs(e.z)};
                m := Vector3.{0, ifx e.y < 0 then -1.0 else 1.0, 0};
                deep := g.y;

                if g.x < deep && g.x < g.z {
                    deep = g.x;
                    m = .{ifx e.x < 0 then -1.0 else 1.0, 0, 0};
                } else if g.z < deep {
                    deep = g.z;
                    m = .{0, 0, ifx e.z < 0 then -1.0 else 1.0};
                }

                if -deep < best {
                    best = -deep;
                    n = turn(r, m);
                    which = xx i;
                }
            }
        }
    }

    return best, n, which;
}

// how far, or less than nothing
ray_tri :: (o: Vector3, d: Vector3, a: Vector3, b: Vector3, c: Vector3) -> float {
    e := b - a;
    f := c - a;
    h := cross(d, f);
    k := dot(e, h);
    if abs(k) < 0.0000001  return -1;
    k = 1/k;
    s := o - a;
    u := dot(s, h)*k;
    if u < 0 || u > 1  return -1;
    q := cross(s, e);
    v := dot(d, q)*k;
    if v < 0 || u + v > 1  return -1;
    return dot(f, q)*k;
}

// how far, and which way the cell faces
ray_cell :: (s: *Ship, c: int, o: Vector3, d: Vector3) -> float, Vector3 {
    q: [4] Vector3 = ---;
    if !cell_points(s, c, *q)  return -1, .{};
    t := ray_tri(o, d, q[0], q[1], q[2]);
    if t <= 0  t = ray_tri(o, d, q[0], q[2], q[3]);
    low: [3] Vector3 = ---;
    if t <= 0 && cell_low_cap(s, c, *low)  t = ray_tri(o, d, low[0], low[1], low[2]);
    return t, cell_normal(q);
}

// Fitting out. The client draws its preview with these, and the server decides with them.
Spot :: struct {
    ok: bool;
    kind: Part_Kind;
    from: Source;    // for a part that is moved. Others come out of the pack
    ground: bool;    // it goes to the ground, and not onto the ship
    ship: u8;
    cell: int = -1;
    part: Part;
    rot: Quaternion;    // of the part, finer than it is kept: only to draw it
    at: Vector3;
    yaw: float;
    cost: s32;
    why: string;
}

REACH :: 12.0;

fits_part :: (kind: Part_Kind, stuff: int) -> bool {
    of := PARTS[kind].of;
    return of == .ANY || MATERIALS[stuff].metal == (of == .METAL);
}

// Whether the boxes of two parts meet. They do unless some direction parts them: one of the six they
// lie along, or one square to two of those.
parts_meet :: (a: Part, b: Part) -> bool {
    CLOSE :: 0.06;    // by so much they may
    qa, qb := part_turn(a), part_turn(b);
    X :: Vector3.[.{1, 0, 0}, .{0, 1, 0}, .{0, 0, 1}];
    ax, bx: [3] Vector3;
    for X { ax[it_index] = turn(qa, it); bx[it_index] = turn(qb, it); }
    na, la := boxes_of(a);
    nb, lb := boxes_of(b);
    for i: 0..na-1  for j: 0..nb-1 {
        away := part_at(b) + turn(qb, lb[j].mid) - part_at(a) - turn(qa, la[i].mid);
        if boxes_meet(ax, la[i].half, bx, lb[j].half, away, CLOSE)  return true;
    }
    return false;
}

boxes_meet :: (ax: [3] Vector3, ha: Vector3, bx: [3] Vector3, hb: Vector3, away: Vector3, near: float) -> bool {
    for 0..14 {
        d := ifx it < 3 then ax[it] else ifx it < 6 then bx[it - 3]
            else cross(ax[(it - 6)/3], bx[(it - 6) % 3]);
        l := vlen(d);
        if l < 0.01  continue;
        d *= 1/l;
        r := abs(dot(d, ax[0]))*ha.x + abs(dot(d, ax[1]))*ha.y + abs(dot(d, ax[2]))*ha.z
            + abs(dot(d, bx[0]))*hb.x + abs(dot(d, bx[1]))*hb.y + abs(dot(d, bx[2]))*hb.z;
        if abs(dot(d, away)) > r - near  return false;
    }
    return true;
}

// Where a part lands when put on what a ray meets. Its foot is on the surface and its nose
// points to the bow as far as the surface lets it. round is how far it is turned from there, in radians.
// How far off the first wall or deck is
ray_solid_cells :: (s: *Ship, o: Vector3, d: Vector3, far: float) -> float {
    best := far;
    for c: 0..MAX_CELLS-1  if cell_solid(s, c) {
        t := ray_cell(s, c, o, d);
        if t > 0  best = min(best, t);
    }
    return best;
}

NEEDS_HULL :: "Design a hull at a shipyard first";
IN_THE_WAY :: "Something is in the way";
SOMEONE_THERE :: "Someone is in the way";

seat_part :: (s: *Ship, kind: Part_Kind, stuff: int, round: float, o: Vector3, d: Vector3,
    far: float, design := 0, skip := -1) -> yes: bool, Part, why: string, rot: Quaternion {    // skip: a part to look past

    none := Quaternion.{0, 0, 0, 1};

    p: Part;
    best := far;
    cell := -1;
    n: Vector3;

    for c: 0..MAX_CELLS-1  if cell_solid(s, c) {
        t, m := ray_cell(s, c, o, d);

        if t > 0 && t < best {
            best = t;
            cell = c;
            n = m;
        }
    }

    if cell < 0  return false, p, "Point at a wall or the deck", none;
    skin := cell >= CAPS || (cell%STRIPS != DECK && cell%STRIPS != ROOF);
    side := ifx dot(n, d) > 0 && !(skin && (kind == .WING || kind == .ENGINE)) then n*-1 else n;
    hit := o + d*best + side*THICK;
    ahead := Vector3.{0, 0, -1};
    up := side;
    out := 0.0;
    base := hit;

    if kind == .CANNON && abs(n.y) < 0.6 {
        up = .{0, 1, 0};
        ahead = unit(.{n.x, 0, n.z});
        base = hit - ahead*0.5 - Vector3.{0, BARREL_HIGH, 0};
    }
    // through the wall, muzzle outward
    else if kind == .ENGINE && abs(n.z) > 0.75 {
        up = .{0, 1, 0};
        base = hit + side*(PARTS[kind].half.z + 0.02) - PARTS[kind].mid;
    }
    // flat against the stern, and like a wing always outside, even when placed from the deck
    else {
        if (kind == .HELM || kind == .CANNON || kind == .CHEST || kind == .ANCHOR
            || kind == .TANK || kind == .SAIL) && side.y < 0.7
            return false, p, "This stands on a deck", none;

        ahead -= side*dot(ahead, side);
        if vlen(ahead) < 0.3  ahead = Vector3.{0, 1, 0} - side*side.y;
    }

    p.kind = kind;
    p.stuff = xx stuff;
    p.cell = xx cell;
    p.design = xx design;
    p.hp = xx full_hp(kind, stuff, design);
    rot := qmul(frame_turn(ahead, up), about(.{0, 1, 0}, -round));
    set_part(*p, base, rot);

    for 0..s.count-1  if it != skip && parts_meet(s.parts[it], p)  return false, p, IN_THE_WAY, rot;

    return true, p, "", rot;
}

chests_on :: (s: *Ship) -> int {
    n := 0;
    for 0..s.count-1  if s.parts[it].kind == .CHEST  n += 1;
    return n;
}

may_build :: (w: *World, i: int, s: *Ship) -> bool {
    if !s.owner  return false;
    return s.owner == i + 1 || may_help(*w.yards[s.owner-1], i);
}

in_bubble :: (w: *World, i: int, yard: int) -> bool {
    return holds(w, yard, player_place(w, *w.players[i]));
}

// Whether a place is inside the bubble of a shipyard
holds :: (w: *World, yard: int, at: Vector3) -> bool {
    y := *w.yards[yard];
    return y.live && vlen(at - bubble_middle(w, y, docked_ship(w, yard))) < BUBBLE;
}

// The ship that somebody builds on: the one in the berth whose bubble they are in, if they may, or else the
// one underfoot, or else any of theirs
work_ship :: (w: *World, i: int) -> int {
    for * s, k: w.ships  if s.live && s.dock && s.berth && may_build(w, i, s) && in_bubble(w, i, s.berth - 1)
        return k;
    on := w.players[i].ship;
    return ifx on && may_build(w, i, *w.ships[on-1]) then cast(int)on - 1 else owned_ship(w, i);
}

// By somebody at any desk, for anybody in the game, wherever they are. It holds at once, and until the
// owner takes it back.
invite :: (w: *World, i: int, who: int) {
    if who < 0 || who >= MOST_PLAYERS || who == i || !w.players[who].live || desk_at(w, i) < 0  return;
    y := *w.yards[i];
    let_help(y, who, !may_help(y, who));
    w.yards_version += 1;
}

// A ship changes only in its berth, by a person inside its bubble. Elsewhere it can be patched up.
may_refit :: (w: *World, i: int, s: *Ship) -> bool {
    return s.dock && s.berth && !s.laid && may_build(w, i, s) && in_bubble(w, i, s.berth - 1);
}

NEEDS_BUBBLE :: "Only in the bubble of a shipyard";

someone_there :: (w: *World, s: *Ship, part: Part) -> bool {
    for * q: w.players  if q.live && q.alive {
        at := unturn(part_turn(part), ship_local(s, player_place(w, q)) - part_at(part));
        boxes, box := boxes_of(part);
        for 0..boxes-1 {
            a := at - box[it].mid;
            h := box[it].half;
            if abs(a.x) < h.x + 0.35 && abs(a.z) < h.z + 0.35 && abs(a.y) < h.y + 0.85  return true;
        }
    }
    return false;
}

spin_of :: (in: Input) -> float { return in.spin*TAU/65536; }

as_spin :: (round: float) -> u16 { return cast(u16)(floor_int(round/TAU*65536 + 0.5) & 0xffff); }

// in.part: the kind, and the design times 16, of which the last bit is in in.turn
find_spot :: (w: *World, i: int, in: Input) -> Spot {
    if move_source(in).kind != .NONE  return find_move(w, i, in);
    r: Spot;
    p := *w.players[i];
    r.kind = xx min(cast(int)(in.part & 15), PARTS.count - 1);
    design := cast(int)(in.part >> 4) + cast(int)(in.turn & DESIGN_HIGH)*2;
    stuff := cast(int)(in.turn >> 4);
    if stuff >= MATERIALS.count || r.kind == .NONE  return r;

    eye := player_eye(w, p);
    d := look(p.yaw, p.pitch);
    known := knows(p, r.kind, design);
    if !known  design = 0;
    r.cost = part_cost(r.kind, design);
    mine := work_ship(w, i);
    if is_assembled(r.kind) { r.why = "Make it at an assembly station"; return r; }

    if r.kind == .YARD || r.kind == .STATION {
        h := ray_land(w, eye, d, REACH + 4);

        if !h.yes || h.prop != -1 {
            r.why = "Point at open ground";
            return r;
        }

        r.at = eye + d*h.t;
        r.yaw = wrap(p.yaw + spin_of(in));

        if h.normal.y < 0.80 {
            r.why = "Too steep";
            return r;
        }

        if r.kind == .YARD && docked_ship(w, i) >= 0 {
            r.why = "A ship is on the stocks";
            return r;
        }

        if r.kind == .STATION {
            if !w.yards[i].live          r.why = "Set down a shipyard first";
            else if !holds(w, i, r.at)   r.why = NEEDS_BUBBLE;
            else if stands_close(w, r.at, .STATION, -1) && vlen(r.at - w.yards[i].bench_pos) > BENCH_R*2  r.why = IN_THE_WAY;
            if r.why  return r;
        }
    } else {
        if p.ship && w.ships[p.ship-1].owner && !may_build(w, i, *w.ships[p.ship-1]) {
            r.why = "Whoever docked it has to let you build, at the desk";
            return r;
        }
        if mine < 0 {
            r.why = NEEDS_HULL;
            return r;
        }

        s := *w.ships[mine];
        if !may_refit(w, i, s) {
            r.why = ifx s.laid then "The hull is not finished yet" else NEEDS_BUBBLE;
            return r;
        }
        r.ship = xx (mine + 1);
        o := ship_local(s, eye);
        l := unturn(s.rot, d);
        far := ray_land(w, eye, d, REACH).t;
        best := far;
        blocked := far;
        for c: 0..MAX_CELLS-1 {
            t := ray_cell(s, c, o, l);
            if t <= 0  continue;

            if cell_solid(s, c)  blocked = min(blocked, t);
            else if t < best && (c >= CAPS || c%STRIPS != ROOF || l.y > 0.05) {
                best = t;
                r.cell = c;
            }
        }

        if r.cell < 0 || best > blocked + 0.05 {
            r.cell = -1;
            r.why = "Point at an open part of the frame";
            return r;
        }

        q: [4] Vector3;
        cell_points(s, r.cell, *q);
        r.cost = cell_cost(q);
    }

    if !is_open(p, r.kind) {
        r.why = tprint("Open this kind of part in the pack first, for % knowledge", PART_PRICE[r.kind]);
        return r;
    }

    if !known {
        r.why = "You have not learned this design";
        return r;
    }

    if !fits_part(r.kind, stuff) {
        r.why = ifx PARTS[r.kind].of == .METAL then "This needs metal" else "This needs wood";
        return r;
    }

    if p.stock[stuff] < r.cost {
        r.why = "Not enough of this";
        return r;
    }

    r.ok = true;
    return r;
}

// What the grid in inventory.jai has room for, however it is arranged: materials take the wide
// part of it, and goods the rest.
STACK           :: 300;    // of one thing in one stack
MATERIAL_STACKS :: 12;
GOOD_STACKS     :: 11;

// Adds to the pack, as far as there is room. The rest is left behind.
// What hangs on the belt takes none of it.
give :: (p: *Player, stuff: int, n: int) {
    if n < 0 { p.stock[stuff] = xx max(p.stock[stuff] + n, 0); keep_follow(p); return; }
    loose := loose_stock(p);
    was   := loose[stuff];
    give(*loose, stuff, n);
    p.stock[stuff] += loose[stuff] - was;
}

give :: (stock: *[STOCK] s16, stuff: int, n: int) {
    others := 0;
    good   := stuff >= CLOTH;
    for stock.*  if it_index != stuff && (it_index >= CLOTH) == good
        others += (it + STACK - 1)/STACK;
    room := ifx good then GOOD_STACKS else MATERIAL_STACKS;
    most := max((room - others)*STACK, 0);
    have := cast(int)(stock.*)[stuff];
    (stock.*)[stuff] = xx max(min(have + n, max(most, have)), 0);
}

place_part :: (w: *World, i: int, in: Input) {
    r := find_spot(w, i, in);
    if !r.ok  return;
    if r.from.kind != .NONE { do_move(w, i, r); return; }
    p := *w.players[i];
    stuff := cast(int)(in.turn >> 4);
    give(p, stuff, -r.cost);
    y := *w.yards[i];

    if r.kind == .YARD {
        take_yard(w, i);
        y.* = .{live = true, pos = r.at, yaw = r.yaw, helpers = y.helpers, stuff = xx stuff};
        w.yards_version += 1;
        return;
    }
    if r.kind == .STATION {
        drop_bench(w, i);
        y.bench = true;
        y.bench_pos   = r.at;
        y.bench_yaw   = r.yaw;
        y.bench_stuff = xx stuff;
        w.yards_version += 1;
        return;
    }

    s := *w.ships[r.ship-1];
    s.walls[r.cell] = xx (stuff + 1);
    s.wall_hp[r.cell] = xx full_hp(.WALL, stuff);
    ship_changed(s);
}

grow_part :: (q: *Part) {
    q.slot += 1;
    q.hp = xx full_hp(q.kind, q.stuff);
}

// Which metal the next level of a Heartglass or a tank takes from a pack: the one it is made of, or else
// the one there is most of. -1 if there is not enough of any.
metal_to_grow :: (p: *Player, q: Part) -> int {
    level := part_level(q) + 1;
    if level > levels_of(q.kind)  return -1;
    cost := level_cost(q.kind, level);
    if p.stock[q.stuff] >= cost  return q.stuff;
    best := -1;
    for MATERIALS  if it.metal && p.stock[it_index] >= cost
        if best < 0 || p.stock[it_index] > p.stock[best]  best = it_index;
    return best;
}

// From the pack into the ship underfoot
fill_tank :: (p: *Player, s: *Ship) {
    if !s || !s.tanks  return;
    n := min(cast(int)p.stock[FUEL], FUEL_POUR, cast(int)(s.room - s.fuel + 0.99));
    if n <= 0  return;
    p.stock[FUEL] -= xx n;
    s.fuel = min(s.fuel + n, s.room);
}

// Everybody has one anchor at most. They come back to it after dying, on whichever ship it is.
anchor_of :: (w: *World, i: int) -> ship: int, part: int {
    for * s, k: w.ships  if s.live  for j: 0..s.count-1
        if s.parts[j].kind == .ANCHOR && s.parts[j].slot == i  return k, j;
    return -1, -1;
}

take_anchor :: (w: *World, i: int) {
    ship, part := anchor_of(w, i);
    if ship >= 0  take_off(*w.players[i], *w.ships[ship], part);
}

same_spot :: (a: Part, b: Part) -> bool { return a.at[0] == b.at[0] && a.at[1] == b.at[1] && a.at[2] == b.at[2]; }

// The anchor of somebody else becomes one's own, and the one that was goes, as when a new one is placed.
// They then have none.
claim_anchor :: (w: *World, i: int, ship: int, part: int) {
    s  := *w.ships[ship];
    was := s.parts[part];
    take_anchor(w, i);
    for 0..s.count-1  if s.parts[it].kind == .ANCHOR && same_spot(s.parts[it], was) {    // the others may have moved up
        s.parts[it].slot = xx i;
        ship_changed(s);
        return;
    }
}

// Half of what it cost comes back. id: a part, or a wall
take_off :: (p: *Player, s: *Ship, id: int) {
    had, held := s.tanks, s.fuel;
    if id >= WALL_ID {
        c := id - WALL_ID;
        if !s.walls[c]  return;
        q: [4] Vector3;
        cell_points(s, c, *q);
        give(p, s.walls[c] - 1, cell_cost(q)/2);
        s.walls[c] = 0;

        for j: 0..s.count-1
            if s.parts[j].cell == c
                give(p, s.parts[j].stuff, part_spent(s.parts[j])/2);

        if !cell_solid(s, c)  sweep_dead_parts(s);
        ship_changed(s);
    } else if id >= 0 && id < s.count {
        q := s.parts[id];
        give(p, q.stuff, part_spent(q)/2);
        s.parts[id].hp = 0;
        sweep_dead_parts(s);
    } else return;

    if had && !s.tanks  give(p, FUEL, cast(int)held);    // whoever takes it off empties it first
    else if had  s.fuel = min(s.fuel, s.room);
    if solid_count(s)  return;    // with the last of it goes the bare frame, in world_step
    _, metal, bones := hull_cost(*s.hull);
    give(p, s.wood, cast(int)(bones/BONE_WOOD_MASS*BONE_WOOD*0.5));
    give(p, s.metal, metal/2);
    give(p, FUEL, cast(int)s.fuel);
    s.fuel = 0;
}

// The mining tool takes any ship apart, wherever it is and whosever it is. The frame and its bare keel
// go with the last piece.
DISMANTLE :: 40;    // ticks for each part or wall

may_dismantle :: (w: *World, i: int, h: Ray_Hit) -> bool {
    if !h.yes || !h.ship || h.part < 0  return false;
    s := *w.ships[h.ship-1];
    if !s.live || s.laid  return false;
    if may_build(w, i, s) && !may_refit(w, i, s)  return false;    // one's own only in the bubble
    return ifx h.part >= WALL_ID then s.walls[h.part - WALL_ID] != 0 else h.part < s.count;
}

// The desk of one's own shipyard, nearer than `far`. It stays while a ship lies in its berth.
at_own_yard :: (w: *World, i: int, far: float) -> bool {
    y := w.yards[i];
    if !y.live  return false;
    p := *w.players[i];
    mid := y.pos + .{0, DESK_H*0.5, 0};
    yes, t := ray_box(player_eye(w, p) - mid, look(p.yaw, p.pitch), .{DESK_R, DESK_H*0.5, DESK_R});
    if !yes || t > far  return false;
    return docked_ship(w, i) < 0;
}

// Half of what it cost comes back.
take_yard :: (w: *World, i: int) {
    y := *w.yards[i];
    if !y.live  return;
    drop_bench(w, i);
    give(*w.players[i], y.stuff, PARTS[Part_Kind.YARD].cost/2);
    y.* = .{helpers = y.helpers};    // who may build along is not forgotten
    w.yards_version += 1;
}

dismantle :: (w: *World, i: int, h: Ray_Hit) {
    p := *w.players[i];
    if at_own_yard(w, i, ifx h.yes then h.t else MEND_REACH) {
        if work_moved(p, -900000)  p.work = 0;
        p.work += 1;
        if p.work < DISMANTLE  return;
        p.work = 0;
        take_yard(w, i);
        return;
    }
    if !may_dismantle(w, i, h) { p.work = 0; return; }
    if work_moved(p, -1 - cast(s32)h.ship*1000 - h.part)  p.work = 0;
    p.work += 1;
    if p.work < DISMANTLE  return;
    p.work = 0;
    take_off(p, *w.ships[h.ship-1], h.part);
}

// Whether the tool has gone on to something else
work_moved :: (p: *Player, on: s32) -> bool {
    if p.work_on == on  return false;
    p.work_on = on;
    return true;
}

// The shipyard: a desk to design at, and a berth beside it that holds the ship until it can fly.
Yard :: struct {
    live: bool;
    pos: Vector3;
    yaw: float;
    away: bool;      // a ship took off from it, and the bubble went too
    helpers: [(MOST_PLAYERS + 31)/32] u32;    // a bit for each person the owner lets build there and on their ships
    stuff: u8;       // what it is made of. Only the server knows

    bench: bool;     // its assembly station
    bench_pos: Vector3;
    bench_yaw: float;
    bench_stuff: u8;
}

may_help :: (y: *Yard, who: int) -> bool { return (y.helpers[who >> 5] >> cast(u32)(who & 31)) & 1 != 0; }

let_help :: (y: *Yard, who: int, yes: bool) {
    bit := (cast(u32)1) << cast(u32)(who & 31);
    if yes  y.helpers[who >> 5] |= bit;
    else    y.helpers[who >> 5] &= ~bit;
}

DESK_R :: 0.55;
DESK_H :: 1.15;
BERTH_FAR :: 6.0;    // from the desk to the side of the hull: room for a wing

// broadside on to the desk, and clear of ground and trees
berth :: (w: *World, y: Yard, h: *Hull) -> Pose_At { return berth(w, y, h, y.yaw - PI*0.5); }

berth :: (w: *World, y: Yard, h: *Hull, yaw: float) -> Pose_At {
    rib: [MAX_RIBS] [8] Vector3;
    hull_points(h, *rib);
    wide := 0.0;
    for i: 0..h.count-1  for k: 0..3  wide = max(wide, rib[i][k].x);
    f := look(y.yaw, 0);
    rot := about(.{0, 1, 0}, -yaw);
    at := y.pos + f*(wide + BERTH_FAR) + .{0, 1, 0};

    for 0..60 {
        free := true;

        for i: 0..h.count-1 {
            for k: 0..7 {
                p := at + turn(rot, rib[i][k]);

                if land_probe(*land, p) < 0.7 {
                    free = false;
                    break;
                }

                for * s, si: land.shards {
                    g := p - s.center;
                    if g.x*g.x + g.z*g.z > s.radius*s.radius*1.7  continue;

                    for j: si*PROPS_PER_SHARD..(si + 1)*PROPS_PER_SHARD-1 {
                        o := *land.props[j];
                        if o.kind == .NONE  continue;
                        e := p - o.mid;
                        m := o.size + 1.5;

                        if e.x*e.x + e.z*e.z < m*m && !prop_gone(w, j) && prop_probe(o, p) < 0.4 {
                            free = false;
                            break;
                        }
                    }
                }

                if !free  break;
            }

            if !free  break;
        }

        if free  break;
        at.y += 0.5;
    }

    return .{at, rot};
}

Pose_At :: struct {
    at: Vector3;
    rot: Quaternion;
}

Order :: enum u8 {
    NONE;
    BUILD;
    SCRAP;
    GROW;    // the Heartglass, with metal
    ASSEMBLE;    // at the station: metal is what (see assembly_code), wood is of what
    STOP;        // and give it all back
}

do_order :: (w: *World, i: int, what: Order, hull: Hull, wood: int, metal: int) {
    p := *w.players[i];
    if !p.live || !p.alive  return;
    if what == .ASSEMBLE { assemble(w, i, xx (metal/DESIGNS), metal % DESIGNS, wood); return; }
    if what == .STOP     { stop_assembling(w, i); return; }
    yard := desk_at(w, i);
    if yard < 0  return;
    k := berthed(w, yard);

    if what == {
        case .BUILD;
            if lay_why(w, i, yard) || wood < 0 || wood >= MATERIALS.count || metal < 0
                || metal >= MATERIALS.count || MATERIALS[wood].metal || !MATERIALS[metal].metal
                return;

            h := hull;
            hull_fix(*h);
            cw, cm := hull_cost(*h);
            if p.stock[wood] < cw || p.stock[metal] < cm  return;

            for * s, n: w.ships  if !s.live {
                give(p, wood, -cw);
                give(p, metal, -cm);
                lay_hull(s, h, wood, metal);
                s.owner = xx (i + 1);
                s.laid = xx hull_ticks(cw + cm);
                b := berth(w, w.yards[yard], *h);
                s.rot = b.rot;
                s.pos = b.at + turn(b.rot, s.com);
                moor(w, s, yard);
                return;
            }

        case .SCRAP;
            if k < 0  return;
            s := *w.ships[k];
            if s.pilot || s.owner != i + 1  return;
            cw, cm := hull_cost(*s.hull);
            give(p, s.wood, cw/2);
            give(p, s.metal, cm/2);
            q: [4] Vector3;

            for c: 0..MAX_CELLS-1
                if s.walls[c] && c%STRIPS != DECK && cell_points(s, c, *q)
                    give(p, s.walls[c] - 1, cell_cost(q)/2);

            for 0..s.count-1
                give(p, s.parts[it].stuff, part_spent(s.parts[it])/2);
            give(p, FUEL, cast(int)s.fuel);
            s.fuel = 0;
            s.live = false;
            s.version += 1;
        case .GROW;
            if k < 0 || metal < 0 || metal >= MATERIALS.count || !MATERIALS[metal].metal  return;
            s := *w.ships[k];
            core := first_part(s, .CORE);
            if core < 0 || !may_build(w, i, s)  return;
            level := part_level(s.parts[core]) + 1;
            if level > CORE_LEVELS || p.stock[metal] < level_cost(.CORE, level)  return;
            give(p, metal, -level_cost(.CORE, level));
            grow_part(*s.parts[core]);
            ship_changed(s);
    }
}

// How long a hull takes to come out of nothing. Till then it is only light, and nobody can touch it.
hull_ticks :: (cost: int) -> int { return clamp(300 + cost*4, 360, 1200); }

is_solid :: (s: *Ship) -> bool { return s.live && !s.laid; }

// the frame, with its deck laid
lay_hull :: (s: *Ship, h: Hull, wood: int, metal: int) {
    version := s.version;
    s.* = .{};
    s.live = true;
    s.version = version + 1;
    s.rot = .{0, 0, 0, 1};
    s.hull = h;
    s.wood = xx wood;
    s.metal = xx metal;

    for bay: 0..h.count-2 {
        c := cast(int)bay*STRIPS + DECK;
        s.walls[c] = xx (wood + 1);
        s.wall_hp[c] = xx full_hp(.WALL, wood);
    }

    ship_measure(s);
}

// A finished ship, for the tests and the pictures. In the game a ship is built or there is none.
sample_ship :: (s: *Ship, pos: Vector3, yaw: float) {
    lay_hull(s, hull_make(7, 12, 4.4, 1.9), CEDAR, IRON);
    s.rot = about(.{0, 1, 0}, -yaw);
    p: [4] Vector3;

    for c: 0..MAX_CELLS-1  if cell_points(s, c, *p) && (c >= CAPS || c%STRIPS != ROOF) {
        s.walls[c] = xx ((ifx c >= CAPS then OAK else CEDAR) + 1);
        s.wall_hp[c] = 50;
    }

    fit :: (s: *Ship, kind: Part_Kind, stuff: int, eighths: int, o: Vector3, d: Vector3) {
        yes, p, why := seat_part(s, kind, stuff, eighths*TAU/8, o, d, 50);
        assert(yes, why);
        s.parts[s.count] = p;
        s.count += 1;
    }

    fit(s, .HELM, OAK, 0, .{0, 3, 2.4}, .{0, -1, 0});
    fit(s, .CORE, COPPER, 0, .{0, -0.3, 0.8}, .{0, -1, 0});
    s.parts[s.count-1].slot = 1;    // the second level
    fit(s, .TANK, IRON, 2, .{0, 3, 4.6}, .{0, -1, 0});

    for -1..1  if it {
        fit(s, .ENGINE, IRON, 0, .{it*0.85, -0.45, 20}, .{0, 0, -1});
        fit(s, .WING, CEDAR, 0, .{xx (it*20), -0.25, 1.2}, .{xx -it, 0, 0});
        fit(s, .CANNON, IRON, ifx it < 0 then 6 else 2, .{it*0.55, 3, -1.7 + it*0.6}, .{0, -1, 0});
    }

    ship_measure(s);
    s.fuel = TANK;
    s.pos = pos;
}

// Guns.
MAX_BALLS  :: 128;
BALL_SPEED :: 95.0;
BALL_FALL  :: 9.0;
GUN_AGAIN  :: 40;     // ticks between shots
GUN_HOT    :: 400;    // about four quick shots. A tick cools it by one

// owner and ship are numbers+1
Ball :: struct {
    live: bool;
    owner, ship: u8;
    small: bool;    // a bullet from a pistol
    design: u8;     // of the cannon. server only
    bomb:  bool;    // lies still. pos is in the space of ship, if there is one
    age: s16;
    pos, vel: Vector3;
}

BARREL_HIGH :: 0.85;    // over the foot of a cannon, and what it swings about
BARREL_LONG :: 1.60;    // from there to the muzzle

gun_of :: (w: *World, p: *Player) -> *Part {
    s := player_ship(w, p);
    if !p.gun || !s || p.gun > s.count || s.parts[p.gun-1].kind != .CANNON  return null;
    return *s.parts[p.gun-1];
}

gun_stand :: (g: Part) -> Vector3 { return part_at(g) + turn(part_turn(g), .{0, 0.9, 1.9}); }

// in the gun's own space, as far as it can swing
gun_dir :: (s: *Ship, g: Part, yaw: float, pitch: float) -> Vector3 {
    l := unturn(qmul(s.rot, part_turn(g)), look(yaw, pitch));

    return look(clampf(atan2(l.x, -l.z), -0.75, 0.75),
        clampf(asin(clampf(l.y, -1, 1)), -0.30, 0.65));
}

gun_muzzle :: (s: *Ship, g: Part, dir: Vector3) -> Vector3, Vector3 {
    q := part_turn(g);
    end := part_at(g) + turn(q, .{0, BARREL_HIGH, 0} + dir*BARREL_LONG);
    return ship_point(s, end), turn(s.rot, turn(q, dir));
}

gun_fire :: (w: *World, i: int, g: Part) {
    p := *w.players[i];
    s := *w.ships[p.ship-1];
    at, d := gun_muzzle(s, g, gun_dir(s, g, p.yaw, p.pitch));
    p.stock[CANNONBALLS] -= 1;
    p.reload = GUN_AGAIN;
    make := design_quality(g.design);
    p.heat  += xx (150*make.appetite*gun_warms(g.stuff)/(0.5 + 0.5*make.worth));
    if p.heat >= GUN_HOT  p.jammed = true;

    for * b: w.balls  if !b.live {
        b.* = .{live = true, owner = xx (i + 1), ship = p.ship, design = g.design, pos = at,
            vel = d*BALL_SPEED + ship_velocity(s, at)};
        break;
    }

    ship_push(s, at, d*-900);
}

balls_step :: (w: *World, server: bool) {
    for * b: w.balls  if b.live {
        if b.bomb { bomb_waits(w, b, server); continue; }
        b.vel.y -= (ifx b.small then BULLET_FALL else BALL_FALL)*DT;
        go := b.vel*DT;
        l := vlen(go);
        d := go*(1/l);
        b.age += 1;
        h := ray_land(w, b.pos, d, l);
        g := ray_ships(w, b.pos, d, h.t, ifx b.age < 15 then b.ship else cast(u8)0);
        if g.yes  h = g;

        who := -1;

        for * p, i: w.players  if p.live && p.alive && i + 1 != b.owner {
            q := player_place(w, p) - b.pos;
            k := clampf(dot(q, d), 0, h.t);
            e := q - d*k;

            if e.x*e.x + e.z*e.z < (ifx b.small then 0.12 else 0.25) && abs(e.y) < 0.95 {
                who = i;
                h.t = k;
            }
        }

        beast, near := creature_on_way(w, b.pos, d, h.t);
        if beast >= 0 {
            who = -1;
            h   = .{yes = true, t = near};
            if server  creature_hurt(w, beast, ifx b.small then BULLET_HURT else 120.0, b.owner);
        }

        if who >= 0 && server {
            p := *w.players[who];
            if b.small  harm(w, p, BULLET_HURT, .SHOT, b.owner);
            else        harm(w, p, 45, .CANNON, b.owner);
        }

        if (h.yes || who >= 0) {
            if h.yes && h.ship && who < 0 {
                s := *w.ships[h.ship-1];
                at := b.pos + d*h.t;
                ship_push(s, at, b.vel*(ifx b.small then 0.5 else 14.0));

                if server {
                    l2 := ship_local(s, at);
                    damage(s, h.part, ifx b.small then BULLET_WEAR else 75.0*design_quality(b.design).worth);

                    if !b.small  for j: 0..s.count-1
                        if j != h.part && vlen(part_middle(s.parts[j]) - l2) < 1.5
                            damage(s, xx j, 35*design_quality(b.design).worth);

                    sweep_dead_parts(s);
                }
            }

            b.pos += d*h.t;
            b.* = .{};
            continue;
        }

        b.pos += go;
        if b.age > (ifx b.small then 90 else 420) || b.pos.y < WORLD_FLOOR - 40  b.* = .{};
    }
}
