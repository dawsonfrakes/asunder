//
// Knowledge. Whoever scans something for the first time earns points, and points open kinds of parts
// for ships. Which designs of a kind one can build is another matter: those are blueprints, in hull.jai.
//
// The server looks for itself at what the scanner is held on, and believes no program about it.
//

SCAN_FAR   :: 80.0;
SCAN_TICKS :: 36;

// What each kind of part costs to open. The free ones make a whole ship that sails, so nobody is stuck.
PART_PRICE: [PARTS.count] s16;    // made by make_tables()

part_prices :: () -> [PARTS.count] s16 {
    r: [PARTS.count] s16;
    r[Part_Kind.CHEST]  = 15;
    r[Part_Kind.ANCHOR] = 25;
    r[Part_Kind.WING]   = 30;
    r[Part_Kind.TANK]   = 30;
    r[Part_Kind.ENGINE] = 60;
    r[Part_Kind.CANNON] = 90;
    return r;
}

ALL_OPEN :: cast(u16)0xffff;

is_open :: (p: *Player, kind: Part_Kind) -> bool {
    return !PART_PRICE[kind] || (p.opened >> cast(u16)kind) & 1 != 0;
}

open_kind :: (p: *Player, kind: int) {
    if kind <= 0 || kind >= PART_PRICE.count  return;
    price := PART_PRICE[kind];
    if is_open(p, xx kind) || p.knowledge < price  return;
    p.knowledge -= price;
    p.opened |= cast(u16)1 << cast(u16)kind;
}

//
// What there is to find. Each is a bit of Player.finds. New ones go at the end, or saved worlds mix
// them up. When islands or regions are added, bring_up in save.jai has to move the bits.
//

FIND_FUEL    :: MATERIALS.count;    // before it, the tree or ore of each material
FIND_BERRIES :: FIND_FUEL + 1;
FIND_CHEST   :: FIND_FUEL + 2;      // a small one, then a large one
FIND_BEE     :: FIND_FUEL + 4;
FIND_MANTA   :: FIND_FUEL + 5;
FIND_TOWER   :: FIND_FUEL + 6;      // one in each region
FIND_RUIN    :: FIND_TOWER + REGIONS.count;    // one on each island
FIND_BANK    :: FIND_RUIN + SHARDS;    // the knowledge banks, MOST_BANKS to an island
FINDS        :: FIND_BANK + SHARDS*MOST_BANKS;

FIND_WORDS   :: (FINDS + 63)/64;    // of Player.finds

BANK_WORTH :: 25;
RUIN_WORTH :: int.[10, 15, 20, 25];    // by the zone, so that it pays to go further out

find_worth :: (find: int) -> int {
    if find >= FIND_BANK    return BANK_WORTH;
    if find >= FIND_RUIN    return RUIN_WORTH[zone_of(find - FIND_RUIN)];
    if find >= FIND_TOWER   return 10;
    if find == FIND_MANTA   return 15;
    if find == FIND_BEE     return 5;
    if find == FIND_CHEST+1 return 5;
    if find >= FIND_FUEL    return 3;
    return 4;
}

// Which of them something is, or -1. A log counts as its tree.
find_of :: (w: *World, t: Target) -> int {
    if t.kind == {
        case .PROP;
            k := *land.props[t.id];
            if k.kind == {
                case .TREE;    return k.stuff;
                case .SPIRE;   return k.stuff;
                case .RUIN;    return FIND_RUIN + shard_of(t.id);
                case .FUEL;    return FIND_FUEL;
                case .BERRIES; return FIND_BERRIES;
                case .CHEST;   return FIND_CHEST + ifx k.stuff then 1 else 0;
            }
        case .ROCK;
            if t.id  return FIND_TOWER + t.id - 1;
        case .BANK;
            return FIND_BANK + t.id;
        case .CREATURE;
            return ifx creature_kind(t.id) == .BEE then FIND_BEE else FIND_MANTA;
    }
    return -1;
}

// How many of the knowledge banks of an island somebody has read
banks_read :: (p: *Player, shard: int) -> int {
    n := 0;
    for 0..land.shards[shard].banks-1  if has_found(p, FIND_BANK + shard*MOST_BANKS + it)  n += 1;
    return n;
}

has_found :: (p: *Player, find: int) -> bool {
    return (p.finds[find >> 6] >> cast(u64)(find & 63)) & 1 != 0;
}

// Server only.
scan_step :: (w: *World, i: int, in: Input) {
    p := *w.players[i];
    if p.tool != .SCANNER || !(in.buttons & .SCAN) || p.helm || p.gun { p.scan = 0; return; }
    find := find_of(w, aimed_at(w, i, p.yaw, p.pitch));
    if find < 0 || has_found(p, find) { p.scan = 0; return; }
    if p.scan_on != find { p.scan_on = xx find; p.scan = 0; }
    p.scan += 1;
    if p.scan < SCAN_TICKS  return;
    p.scan = 0;
    p.finds[find >> 6] |= cast(u64)1 << cast(u64)(find & 63);
    p.knowledge += xx find_worth(find);
}

//
// What somebody points at
//

Target :: struct {
    kind: Kind_Of_1;
    id:   int;    // of ROCK: the spawn tower + 1, or 0
    part: int;    // of ROCK: the island
    // The id of a BANK is its island*MOST_BANKS, and which of them it is there.
}

// Which spawn tower a point lies on, + 1, or 0
tower_at :: (at: Vector3) -> int {
    for * t, i: land.towers {
        p := *land.rocks[land.shards[t.shard].first_rock];
        if vlen(at - p.mid) > p.size + 0.5  continue;
        for p.first..p.first+p.solids-1  if solid_probe(*land.solids[it], at) < 0.05  return i + 1;
    }
    return 0;
}

// Which knowledge bank a point of an island lies on, as in Target, or -1
bank_at :: (at: Vector3, shard: int) -> int {
    s := *land.shards[shard];
    for 0..s.banks-1 {
        p := *land.rocks[s.first_bank + it];
        if vlen(at - p.mid) > p.size + 0.5  continue;
        for k: p.first..p.first+p.solids-1
            if solid_probe(*land.solids[k], at) < 0.05  return shard*MOST_BANKS + it;
    }
    return -1;
}

aimed_at :: (w: *World, i: int, yaw: float, pitch: float) -> Target {
    eye := player_eye(w, *w.players[i]);
    d   := look(yaw, pitch);
    r: Target;
    h := ray_all(w, eye, d, SCAN_FAR);
    if h.yes {
        if h.ship            r = .{.SHIP, h.ship - 1, h.part};
        else if h.prop >= 0  r = .{.PROP, h.prop, xx (h.piece + 1)};
        else {
            at    := eye + d*h.t;
            shard := island_at(at);
            bank  := bank_at(at, shard);
            r = ifx bank >= 0 then Target.{.BANK, bank, 0} else .{.ROCK, tower_at(at), shard};
        }
    }
    best := h.t;
    who, t := ray_people(w, eye, d, best, i);
    if who >= 0 { r = .{.PERSON, who, 0}; best = t; }
    for * b, k: w.bags  if b.live {
        q := bag_place(w, b) - eye;
        l := dot(q, d);
        if l > 0 && l < best && vlen(q - d*l) < BAG_R { best = l; r = .{.BAG, k, 0}; }
    }
    beast := creature_on_way(w, eye, d, best);
    if beast >= 0  r = .{.CREATURE, beast, 0};
    return r;
}

Kind_Of_1 :: enum u8 { NONE; PROP; ROCK; SHIP; PERSON; BAG; CREATURE; BANK; }
