//
// The assembly station, where the parts of ships are made, and the parts themselves for as long as they
// are not on a ship. A part takes shape on top of the station out of what its maker had in the pack. When
// it is whole it can be moved: onto the ship, about on it, or to the ground, by a click with nothing in
// the hand. All of this happens inside the bubble of a shipyard and nowhere else.
//

LOOSE      :: 256;    // parts that stand about, in the whole world
LOOSE_EACH :: 12;     // and around one shipyard
BENCH_R    :: 1.05;
BENCH_H    :: 0.90;
PICK_REACH :: 7.0;

Loose :: struct {
    live:  bool;
    top:   bool;       // it stands on the station
    yard:  u8;         // number+1 of whose shipyard it belongs to
    part:  Part;
    pos:   Vector3;    // of its foot
    yaw:   float;
    ready: u32;        // the tick at which it is whole
}

is_whole :: (w: *World, l: *Loose) -> bool { return cast,no_check(s32)(w.tick - l.ready) >= 0; }

loose_turn :: (l: *Loose) -> Quaternion { return about(.{0, 1, 0}, -l.yaw); }

// Which parts are made at the station. The others go straight from the pack to where they belong.
is_assembled :: (kind: Part_Kind) -> bool {
    return kind != .NONE && kind != .YARD && kind != .STATION && kind != .WALL;
}

assemble_ticks :: (kind: Part_Kind, design: int) -> int {
    return clamp(180 + cast(int)part_cost(kind, design)*8, 240, 1200);
}

// Kind and design in one byte, for an order
assembly_code :: (kind: Part_Kind, design: int) -> int { return cast(int)kind*DESIGNS + design; }

//
// Making
//

// Whose station somebody stands at, of those they may use. -1: at none
station_near :: (w: *World, i: int) -> int {
    at := player_place(w, *w.players[i]);
    for * y, o: w.yards  if y.live && y.bench && may_use_yard(w, i, o)
        if vlen(at - y.bench_pos - .{0, 0.9, 0}) < BENCH_R + 2.4  return o;
    return -1;
}

on_station :: (w: *World, yard: int) -> *Loose {
    for * w.loose  if it.live && it.top && it.yard == yard + 1  return it;
    return null;
}

loose_around :: (w: *World, yard: int) -> int {
    n := 0;
    for w.loose  if it.live && it.yard == yard + 1  n += 1;
    return n;
}

TOO_MANY :: "Too many parts stand about here";

// Why it cannot be made, or nothing
assemble_why :: (w: *World, i: int, kind: Part_Kind, design: int, stuff: int) -> string {
    p := *w.players[i];
    yard := station_near(w, i);
    if yard < 0  return "Ship parts are made at an assembly station";
    if !is_assembled(kind) || design < 0 || design >= DESIGNS || stuff < 0 || stuff >= MATERIALS.count
        return "This is not made here";
    if !is_open(p, kind)             return "Open this kind of part first";
    if !knows(p, kind, design)       return "You have not learned this design";
    if !fits_part(kind, stuff)       return ifx PARTS[kind].of == .METAL then "This needs metal" else "This needs wood";
    on := on_station(w, yard);
    if on && is_whole(w, on)         return "Move the finished part off the station first";
    if on                            return "The station is busy";
    if loose_around(w, yard) >= LOOSE_EACH  return TOO_MANY;
    if p.stock[stuff] < part_cost(kind, design)  return "Not enough of this";
    return "";
}

assemble :: (w: *World, i: int, kind: Part_Kind, design: int, stuff: int) {
    if assemble_why(w, i, kind, design, stuff)  return;
    yard := station_near(w, i);
    y := *w.yards[yard];
    for * l: w.loose  if !l.live {
        give(*w.players[i], stuff, -part_cost(kind, design));
        l.* = .{live = true, top = true, yard = xx (yard + 1), yaw = y.bench_yaw};
        l.pos   = y.bench_pos + .{0, BENCH_H, 0};
        l.ready = w.tick + cast(u32)assemble_ticks(kind, design);
        l.part  = new_part(kind, design, stuff);
        w.loose_version += 1;
        return;
    }
}

new_part :: (kind: Part_Kind, design: int, stuff: int) -> Part {
    p: Part;
    p.kind   = kind;
    p.stuff  = xx stuff;
    p.design = xx design;
    p.hp     = xx full_hp(kind, stuff, design);
    set_part(*p, .{}, .{0, 0, 0, 1});
    return p;
}

// All that went in comes back.
stop_assembling :: (w: *World, i: int) {
    yard := station_near(w, i);
    if yard < 0  return;
    l := on_station(w, yard);
    if !l || is_whole(w, l)  return;
    give(*w.players[i], l.part.stuff, part_spent(l.part));
    l.* = .{};
    w.loose_version += 1;
}

// What stood on a station that goes away stands on the ground then.
drop_bench :: (w: *World, i: int) {
    y := *w.yards[i];
    if !y.live || !y.bench  return;
    give(*w.players[i], y.bench_stuff, PARTS[Part_Kind.STATION].cost/2);
    l := on_station(w, i);
    if l { l.pos = y.bench_pos; l.top = false; w.loose_version += 1; }
    y.bench = false;
    w.yards_version += 1;
}

//
// Finding with the eye
//

// Any part that is not on a ship
ray_loose :: (w: *World, o: Vector3, d: Vector3, far: float) -> which: int, t: float {
    which := -1;
    best  := far;
    for * l, i: w.loose  if l.live && vlen(l.pos - o) < far + FARTHEST_PART {
        rot := loose_turn(l);
        lo, ld := unturn(rot, o - l.pos), unturn(rot, d);
        boxes, box := boxes_of(l.part);
        for 0..boxes-1 {
            yes, t := ray_box(lo - box[it].mid, ld, box[it].half + .{0.05, 0.05, 0.05});
            if yes && t < best { which = i; best = t; }
        }
    }
    return which, best;
}

ray_station :: (w: *World, i: int, o: Vector3, d: Vector3, far: float) -> yard: int, t: float {
    which := -1;
    best  := far;
    HALF  :: Vector3.{BENCH_R, BENCH_H*0.5, BENCH_R};
    for * y, k: w.yards  if y.live && y.bench && vlen(y.bench_pos - o) < far + 2 && may_use_yard(w, i, k) {
        yes, t := ray_box(spun(o - y.bench_pos, -y.bench_yaw) - .{0, HALF.y, 0}, spun(d, -y.bench_yaw), HALF);
        if yes && t < best { which = k; best = t; }
    }
    return which, best;
}

// What is moved: a part that stands about, or one on the ship
Source_Kind :: enum u8 { NONE; LOOSE; PART; }

Source :: struct {
    kind: Source_Kind;
    id:   int;
    ship: u8;     // number+1, for the picture. The server finds it by itself
}

// Whether a person may move what belongs to a shipyard
may_move :: (w: *World, i: int, yard: int) -> bool {
    return may_use_yard(w, i, yard) && in_bubble(w, i, yard);
}

movable_at :: (w: *World, i: int, o: Vector3, d: Vector3) -> Source {
    h := ray_all(w, o, d, PICK_REACH);
    which, t := ray_loose(w, o, d, h.t);
    if which >= 0 {
        l := *w.loose[which];
        if is_whole(w, l) && may_move(w, i, l.yard - 1) && holds(w, l.yard - 1, l.pos)  return .{.LOOSE, which, 0};
        return .{};
    }
    if !h.yes || !h.ship || h.part < 0 || h.part >= WALL_ID  return .{};
    if !may_refit(w, i, *w.ships[h.ship-1]) || work_ship(w, i) != h.ship - 1  return .{};
    return .{.PART, h.part, h.ship};
}

//
// Moving. The input says which part, where the kind of a new one would be.
//

MOVE_LOOSE :: 15;
MOVE_PART  :: 14;

move_input :: (in: *Input, from: Source) {
    code := ifx from.kind == .LOOSE then MOVE_LOOSE else MOVE_PART;
    in.part = xx (code + (from.id & 15)*16);
    in.turn = xx ((from.id >> 4)*8);
}

move_source :: (in: Input) -> Source {
    code := in.part & 15;
    id   := cast(int)(in.part >> 4) + cast(int)(in.turn >> 3)*16;
    if code == MOVE_LOOSE  return .{.LOOSE, id, 0};
    if code == MOVE_PART   return .{.PART,  id, 0};
    return .{};
}

SOMEONE_USES :: "Someone is using it";

find_move :: (w: *World, i: int, in: Input) -> Spot {
    r: Spot;
    p := *w.players[i];
    r.from = move_source(in);
    part: Part;
    yard := -1;
    if r.from.kind == .LOOSE {
        if r.from.id >= LOOSE || !w.loose[r.from.id].live  return r;
        l := *w.loose[r.from.id];
        part = l.part;
        yard = l.yard - 1;
        if !is_whole(w, l) { r.why = "It is not finished yet"; return r; }
        if !may_move(w, i, yard) { r.why = NEEDS_BUBBLE; return r; }
    } else {
        k := work_ship(w, i);
        if k < 0 || r.from.id >= w.ships[k].count  return r;
        s := *w.ships[k];
        part = s.parts[r.from.id];
        yard = s.berth - 1;
        r.from.ship = xx (k + 1);
        if !may_refit(w, i, s) { r.why = NEEDS_BUBBLE; return r; }
        if part.kind == .HELM && s.pilot { r.why = SOMEONE_USES; return r; }
        for w.players  if it.live && it.ship == k + 1 && it.gun == r.from.id + 1 { r.why = SOMEONE_USES; return r; }
    }
    r.kind = part.kind;
    r.part = part;

    eye  := player_eye(w, p);
    d    := look(p.yaw, p.pitch);
    land_h := ray_land(w, eye, d, REACH);
    k := berthed(w, yard);
    if k >= 0 && !w.ships[k].laid {
        s := *w.ships[k];
        o := ship_local(s, eye);
        l := unturn(s.rot, d);
        if ray_solid_cells(s, o, l, land_h.t) < land_h.t {
            if !may_build(w, i, s) { r.why = "Only whoever docked it builds on it"; return r; }
            r.ship = xx (k + 1);
            fresh := r.from.kind == .LOOSE;
            yes, set, why, rot := seat_part(s, part.kind, part.stuff, spin_of(in), o, l, land_h.t, part.design,
                ifx fresh then -1 else r.from.id);
            set.hp   = part.hp;
            set.slot = part.slot;
            r.part = set;
            r.rot  = rot;
            r.cell = ifx set.kind == .NONE then -1 else cast(int)set.cell;
            r.why  = why;
            if !yes  return r;
            if fresh {
                if part.kind == .HELM && s.helm >= 0           r.why = "A ship has one helm";
                else if part.kind == .CORE && first_part(s, .CORE) >= 0  r.why = "A ship has one heartglass. Look at it and hold the use key to upgrade it";
                else if part.kind == .TANK && first_part(s, .TANK) >= 0  r.why = "A ship has one fuel tank. Look at it and hold the use key to upgrade it";
                else if s.count >= MAX_PARTS                   r.why = "No room for more";
                else if part.kind == .CHEST && chests_on(s) >= SHIP_CHESTS  r.why = tprint("No more than % chests", SHIP_CHESTS);
            }
            if !r.why && someone_there(w, s, set)  r.why = SOMEONE_THERE;
            r.ok = !r.why;
            return r;
        }
    }

    // Else on the ground
    r.ground = true;
    if !land_h.yes || land_h.prop != -1 { r.ground = false; r.why = "Point at the ship or at open ground"; return r; }
    r.at  = eye + d*land_h.t;
    r.yaw = wrap(p.yaw + spin_of(in));
    if land_h.normal.y < 0.80                 r.why = "Too steep";
    else if !holds(w, yard, r.at)             r.why = NEEDS_BUBBLE;
    else if stands_close(w, r.at, part.kind, ifx r.from.kind == .LOOSE then r.from.id else -1)  r.why = IN_THE_WAY;
    else if r.from.kind == .PART {
        if loose_around(w, yard) >= LOOSE_EACH  r.why = TOO_MANY;
        if part.kind == .CHEST && !store_empty(w, r.from.ship - 1, part.slot)  r.why = "Empty the chest first";
    }
    if !r.why  for * q: w.players  if q.live && q.alive && !q.ship {
        g := q.pos - r.at;
        if abs(g.y - 0.9) < 1.5 && g.x*g.x + g.z*g.z < (part_wide(part.kind) + 0.3)*(part_wide(part.kind) + 0.3)
            r.why = SOMEONE_THERE;
    }
    r.ok = !r.why;
    return r;
}

part_wide :: (kind: Part_Kind) -> float {
    h := PARTS[kind].half;
    return min(max(h.x, h.z), 1.0);
}

store_empty :: (w: *World, ship: int, slot: u8) -> bool {
    if slot >= SHIP_CHESTS  return true;
    for w.stores[ship*SHIP_CHESTS + slot].stock  if it  return false;
    return true;
}

// Whether something else that stands on the ground is in the way
stands_close :: (w: *World, at: Vector3, kind: Part_Kind, but: int) -> bool {
    close :: (a: Vector3, b: Vector3, far: float) -> bool {
        g := a - b;
        return abs(g.y) < 3 && g.x*g.x + g.z*g.z < far*far;
    }
    wide := part_wide(kind);
    for * w.loose  if it.live && it_index != but && close(it.pos, at, wide + part_wide(it.part.kind))  return true;
    for * w.yards  if it.live {
        if close(it.pos, at, wide + DESK_R)                    return true;
        if it.bench && close(it.bench_pos, at, wide + BENCH_R)  return true;
    }
    return false;
}

do_move :: (w: *World, i: int, r: Spot) {
    p := *w.players[i];
    w.loose_version += 1;
    if r.from.kind == .LOOSE {
        l := *w.loose[r.from.id];
        l.top = false;
        if r.ground { l.pos = r.at; l.yaw = r.yaw; return; }
        s := *w.ships[r.ship-1];
        q := r.part;
        if q.kind == .ANCHOR { take_anchor(w, i); q.slot = xx i; }
        if q.kind == .CHEST  q.slot = free_slot(w, r.ship - 1);
        s.parts[s.count] = q;
        s.count += 1;
        l.* = .{};
        ship_changed(s);
        return;
    }
    s := *w.ships[r.from.ship-1];
    if !r.ground { s.parts[r.from.id] = r.part; ship_changed(s); return; }
    for * l: w.loose  if !l.live {
        l.* = .{live = true, yard = s.berth, part = r.part, pos = r.at, yaw = r.yaw, ready = w.tick};
        set_part(*l.part, .{}, .{0, 0, 0, 1});
        fuel := s.fuel;
        s.parts[r.from.id].hp = 0;
        sweep_dead_parts(s);
        if r.kind == .TANK  give(p, FUEL, cast(int)fuel);    // whoever takes it off empties it first
        return;
    }
}

// The mining tool takes them apart, and the station too. Half comes back, or all of what is not yet whole.
dismantle_loose :: (w: *World, i: int, far: float) -> bool {
    p := *w.players[i];
    eye, d := player_eye(w, p), look(p.yaw, p.pitch);
    which, t := ray_loose(w, eye, d, far);
    yard, _ := ray_station(w, i, eye, d, t);
    if yard >= 0 && yard != i  return false;    // that of a friend stays
    if which < 0 && yard < 0   return false;
    if work_moved(p, ifx yard >= 0 then cast(s32)-900001 else xx (-910000 - which))  p.work = 0;
    p.work += 1;
    if p.work < DISMANTLE  return true;
    p.work = 0;
    if yard >= 0 { drop_bench(w, i); return true; }
    l := *w.loose[which];
    give(p, l.part.stuff, ifx is_whole(w, l) then part_spent(l.part)/2 else part_spent(l.part));
    l.* = .{};
    w.loose_version += 1;
    return true;
}
