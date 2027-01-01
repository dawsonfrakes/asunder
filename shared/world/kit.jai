//
// The models that islands and ships are put together from. They are in models/world, and
// tools/pack_world.jai packs them: their triangles into data/world.bin, which only the game needs,
// and their solid shapes into kit_solids.jai, which the server needs too.
//

Model :: enum u8 {
    CEDAR_1;    CEDAR_2;    CEDAR_3;
    ELM_1;      ELM_2;      ELM_3;
    OAK_1;      OAK_2;      OAK_3;
    HEMLOCK_1;  HEMLOCK_2;  HEMLOCK_3;
    CHESTNUT_1; CHESTNUT_2; CHESTNUT_3;
    BIRCH_1;    BIRCH_2;    BIRCH_3;
    ASH_1;      ASH_2;      ASH_3;
    PALM_1;     PALM_2;     PALM_3;
    BUSH_1;     BUSH_2;     BUSH_3;
    CLIFF_1;    CLIFF_2;    CLIFF_3;    CLIFF_4;
    HANG_1;     HANG_2;     HANG_3;
    BOULDER_1;  BOULDER_2;  BOULDER_3;
    SPIRE_1;    SPIRE_2;    SPIRE_3;
    TOWER_1;    TOWER_2;    ARCH_1;     WALL_1;     WALL_2;
    BLOCK_1;    BLOCK_2;    BLOCK_3;
    SPAWN_TOWER;
    WATCHTOWER; GATE; TERRACE; HALL; LANTERN; CAPTOWER;    // what the old sky people left. BUILDS in world.jai
    BRIDGE; SHRINE; STUMPS; BASTION; STAIR; COLOSSUS;
    BANK;    // of knowledge

    // Ship parts have no solids of their own: a part's box is in hull.jai.
    HELM; HEARTGLASS; SHIPYARD; STATION;
    ENGINE_1; ENGINE_2; ENGINE_3; ENGINE_4; ENGINE_5; ENGINE_6; ENGINE_7; ENGINE_8; ENGINE_9; ENGINE_10; ENGINE_11; ENGINE_12; ENGINE_13; ENGINE_14; ENGINE_15; ENGINE_16; ENGINE_17; ENGINE_18; ENGINE_19; ENGINE_20; WING_1; WING_2; WING_3; WING_4; WING_5; WING_6; WING_7; WING_8; WING_9; WING_10; WING_11; WING_12; WING_13; WING_14; WING_15; WING_16; WING_17; WING_18; WING_19; WING_20; CANNON_1; CANNON_2; CANNON_3; CANNON_4; CANNON_5; CANNON_6; CANNON_7; CANNON_8; CANNON_9; CANNON_10; CANNON_11; CANNON_12; CANNON_13; CANNON_14; CANNON_15; CANNON_16; CANNON_17; CANNON_18; CANNON_19; CANNON_20;
       // ENGINE_1 to ENGINE_20, and so on
    CHEST; ANCHOR; REPAIR_TOOL;
    FUEL_TANK_1; FUEL_TANK_2; FUEL_TANK_3; FUEL_TANK_4;    // by level
    SAIL; SAIL_UP; SAIL_DOWN;    // the mast, and what hangs on it
    BEE; BEE_WING; MANTA;
    CEDAR_LOG; HEMLOCK_LOG; CHESTNUT_LOG; ELM_LOG; BIRCH_LOG; ASH_LOG; OAK_LOG; PALM_LOG;    // in the order of MATERIALS
}

design_model :: (kind: Part_Kind, design: int) -> Model {
    return xx (cast(int)Model.ENGINE_1 + (cast(int)kind - cast(int)FIRST_DESIGNED)*DESIGNS + design);
}

MODELS       :: 146 + 1;
FIRST_PART   :: cast(int)Model.HELM;

Kit_Solid :: struct {
    kind: Solid_Kind;
    a, b: Vector3;        // as in Solid
    ra, rb, yaw: float;
}

// One model standing somewhere. Its solids are in land.solids, already turned and moved.
Placed :: struct {
    model: Model;
    at:    Vector3;
    yaw:   float;         // from x toward z
    scale: float;
    tint:  u32;           // the color is multiplied by this
    slope: Vector2;       // how the ground rises along x and z. The foot of it leans to match

    first, solids: s32;
    mid:   Vector3;       // a ball around it all
    size:  float;
}

// Turns v from x toward z.
spun :: (v: Vector3, yaw: float) -> Vector3 {
    c := cos(yaw);
    s := sin(yaw);
    return .{v.x*c - v.z*s, v.y, v.x*s + v.z*c};
}

// Up to this height, in the model's own size, it follows the slope it stands on: roots all of
// the way, the trunk above them less and less. model_vertex in shaders.jai does the same.
SLOPED_FOOT :: 4.0;

on_model :: (p: *Placed, v: Vector3) -> Vector3 {
    q := spun(v*p.scale, p.yaw);
    k := min(max(1 - v.y/SLOPED_FOOT, 0.0), 1.0);
    q.y += (q.x*p.slope.x + q.z*p.slope.y)*k;
    return p.at + q;
}

add_model_solids :: (land: *Land, on: *Shard, p: *Placed, look: Look_As) {
    p.first = next_stone(on);
    k := cast(int)p.model;
    for KIT_FIRST[k]..KIT_FIRST[k+1]-1 {
        from := *KIT_SOLIDS[it];
        s: Solid;
        s.kind = from.kind;
        s.look = look;
        s.a    = on_model(p, from.a);
        s.b    = ifx s.kind == .LIMB then on_model(p, from.b) else from.b*p.scale;
        s.ra   = from.ra*p.scale;
        s.rb   = from.rb*p.scale;
        s.yaw  = from.yaw + p.yaw;
        add_solid(land, on, s);
    }
    p.solids = next_stone(on) - p.first;
}

// The soft parts of a tree. A rope holds in them, but the camera looks through.
is_leaves :: (s: *Solid) -> bool { return s.look == .TREE && s.kind == .EGG; }

// The ball around some solids
ball_around :: (land: *Land, first: int, count: int) -> mid: Vector3, size: float {
    lo := Vector3.{100000, 100000, 100000};
    hi := lo*-1;
    for first..first+count-1 {
        s := *land.solids[it];
        lo = .{min(lo.x, s.mid.x - s.size), min(lo.y, s.mid.y - s.size),
               min(lo.z, s.mid.z - s.size)};
        hi = .{max(hi.x, s.mid.x + s.size), max(hi.y, s.mid.y + s.size),
               max(hi.z, s.mid.z + s.size)};
    }
    mid  := (lo + hi)*0.5;
    size := 0.0;
    for first..first+count-1 {
        s := *land.solids[it];
        size = max(size, vlen(s.mid - mid) + s.size);
    }
    return mid, size;
}

