//
// Berths. A shipyard belongs to whoever set it down, but the ship in its berth does not have to be theirs:
// any ship that comes close is drawn in, gently, and whoever flew it there may build on it from then on.
// So one shipyard serves for any number of ships, one after the other.
//

DRAW_FAR    :: 18.0;    // metres from its place in the berth at which a ship begins to feel it
DRAW_LOSES  :: 26.0;    // and at which it is free again
DRAW_LEAST  :: 0.6;     // m/s2 at the rim
DRAW_MOST   :: 2.6;     // and at the end
DRAW_SPEED  :: 3.5;     // m/s, no faster than this
DRAW_BEGINS :: 8.0;     // a ship that comes faster than this only passes by
LEFT_FAR    :: 38.0;    // from the desk. A ship that took off is not drawn back before it was this far away
BERTH_LOOK  :: 15;      // ticks between two looks around for ships

SHIPS_EACH :: 6;        // hulls that one person may have at a time
SHIPS_KEPT :: 20;       // places that stay free for those who have none yet

// The ship that lies in a berth or is on its way into it, or -1
docked_ship :: (w: *World, yard: int) -> int {
    for * s, k: w.ships  if s.live && s.berth == yard + 1  return k;
    return -1;
}

// The ship that can be worked on there, or -1
berthed :: (w: *World, yard: int) -> int {
    k := docked_ship(w, yard);
    return ifx k >= 0 && w.ships[k].dock then k else -1;
}

slip_turn :: (s: *Ship) -> Quaternion { return about(.{0, 1, 0}, -s.slip_yaw); }
slip_place :: (s: *Ship) -> Vector3 { return s.slip + turn(slip_turn(s), s.com); }

// Takes hold of a ship where it is now
moor :: (w: *World, s: *Ship, yard: int) {
    f := turn(s.rot, .{0, 0, -1});
    s.berth    = xx (yard + 1);
    s.slip_yaw = atan2(f.x, -f.z);
    s.slip     = s.pos - turn(slip_turn(s), s.com);
    s.dock     = true;
    s.left     = 0;
    if w.yards[yard].away { w.yards[yard].away = false; w.yards_version += 1; }
}

// And lets go. The bubble goes with it.
cast_off :: (w: *World, s: *Ship, server: bool) {
    s.dock = false;
    if !s.berth  return;
    y := *w.yards[s.berth-1];
    if !y.away {
        y.away = true;
        if server  w.yards_version += 1;
    }
    s.left  = s.berth;
    s.berth = 0;
}

// Where a hull would lie: the way round that is nearer to how it is turned now
slip_for :: (w: *World, y: Yard, s: *Ship) -> at: Vector3, yaw: float {
    f := turn(s.rot, .{0, 0, -1});
    yaw := y.yaw - PI*0.5;
    if abs(wrap(atan2(f.x, -f.z) - yaw)) > PI*0.5  yaw += PI;
    return berth(w, y, *s.hull, yaw).at, wrap(yaw);
}

// Which free berth is close to which ship. Only the server looks. The rest is in berth_draws, which a client
// reckons as well.
berths_step :: (w: *World) {
    for * s: w.ships  if s.live && s.berth && !s.dock {
        y := *w.yards[s.berth-1];
        off := slip_place(s) - s.pos;
        if !y.live  s.berth = 0;
        else if vlen(off) > DRAW_LOSES  cast_off(w, s, true);
        else if in_place(s, off) {
            s.throttle = 0;
            s.steer    = 0;
            s.lift     = 0;
            s.dock     = true;
            s.left     = 0;
            if s.flown  s.owner = s.flown;    // whoever brought it here builds on it
            if y.away { y.away = false; w.yards_version += 1; }
        }
    }
    if w.tick % BERTH_LOOK  return;

    for * s: w.ships  if s.live && !s.dock && !s.berth && s.flown && !s.laid {
        if s.left {
            y := *w.yards[s.left-1];
            if !y.live || !s.pilot || vlen(s.pos - y.pos) > LEFT_FAR  s.left = 0;
        }
        if vlen(s.vel) > DRAW_BEGINS  continue;
        best := DRAW_FAR;
        for * y, k: w.yards  if y.live && s.left != k + 1 && vlen(s.pos - y.pos) < DRAW_FAR + 30 {
            if docked_ship(w, k) >= 0  continue;
            at, yaw := slip_for(w, y.*, s);
            far := vlen(at + turn(about(.{0, 1, 0}, -yaw), s.com) - s.pos);
            if far >= best  continue;
            best       = far;
            s.berth    = xx (k + 1);
            s.slip     = at;
            s.slip_yaw = yaw;
        }
    }
}

// Close enough to be held. A wing or an engine may rest on the ground a little before that.
in_place :: (s: *Ship, off: Vector3) -> bool {
    far, fast := vlen(off), vlen(s.vel);
    return ((far < 0.35 && fast < 0.6) || (far < 1.5 && fast < 0.12)) && vlen(s.spin) < 0.15 && abs(slip_turns(s)) < 0.06
        && abs(s.throttle) < 0.1 && abs(s.lift) < 0.2;
}

// How far it still has to turn
slip_turns :: (s: *Ship) -> float {
    f := turn(s.rot, .{0, 0, -1});
    return wrap(s.slip_yaw - atan2(f.x, -f.z));
}

// 0 at the rim of the pull, 1 in the berth
slip_near :: (s: *Ship) -> float { return 1 - clampf(vlen(slip_place(s) - s.pos)/DRAW_FAR, 0, 1); }

// What the berth does to the speed of a ship in one second, and how fast it wants it to turn. Whoever gives way
// on a lever feels less of it, and can always leave. Let go, the levers come back to the middle.
berth_draws :: (s: *Ship) -> pull: Vector3, round: float {
    s.throttle = toward(s.throttle, 0, 0.25*DT);
    s.lift     = toward(s.lift, 0, 0.5*DT);
    near := slip_near(s);
    held := 1 - 0.85*clampf(max(abs(s.throttle), abs(s.lift)), 0, 1);

    off  := slip_place(s) - s.pos;
    // It comes down only over the berth, not through the hillside.
    side := vlen(.{off.x, 0, off.z});
    if off.y < 0  off.y *= 1 - clampf((side - 3)/6, 0, 1);
    far  := vlen(off);
    want := off*(min(far*0.9, DRAW_SPEED)/max(far, 0.001));
    pull := (want - s.vel)*1.6;
    l    := vlen(pull);
    most := DRAW_LEAST + (DRAW_MOST - DRAW_LEAST)*near;
    if l > most  pull *= most/l;
    return pull*held, clampf(slip_turns(s)*-0.8, -0.35, 0.35)*held;
}

// The last bit of the way, when it is held already
settle :: (s: *Ship) {
    if !s.berth  return;
    k   := 1 - exp(-3*DT);
    off := slip_place(s) - s.pos;
    far := vlen(off);
    s.pos += ifx far < 0.002 then off else off*min(k, 1.0*DT/far);
    to := slip_turn(s);
    if to.x*s.rot.x + to.y*s.rot.y + to.z*s.rot.z + to.w*s.rot.w < 0  to = .{-to.x, -to.y, -to.z, -to.w};
    if vlen(.{to.x - s.rot.x, to.y - s.rot.y, to.z - s.rot.z}) < 0.0005  s.rot = to;
    else  s.rot = qunit(.{s.rot.x + (to.x - s.rot.x)*k, s.rot.y + (to.y - s.rot.y)*k,
        s.rot.z + (to.z - s.rot.z)*k, s.rot.w + (to.w - s.rot.w)*k});
}

//
// Who may do what there
//

// The desk that somebody stands at, or -1
desk_at :: (w: *World, i: int) -> int {
    which := -1;
    best  := 2.6;
    at := player_place(w, *w.players[i]);
    for * y, k: w.yards  if y.live {
        far := vlen(at - (y.pos + .{0, 0.9, 0}));
        if far < best { best = far; which = k; }
    }
    return which;
}

near_desk :: (w: *World, i: int, yard: int) -> bool {
    y := *w.yards[yard];
    return y.live && vlen(player_place(w, *w.players[i]) - (y.pos + .{0, 0.9, 0})) < 2.6;
}

// Its owner, and whom they let build
keeps_yard :: (w: *World, i: int, yard: int) -> bool {
    y := *w.yards[yard];
    return y.live && (yard == i || may_help(y, i));
}

// And those who may build on the ship that lies there now: its station, and the parts that stand about
may_use_yard :: (w: *World, i: int, yard: int) -> bool {
    if !w.yards[yard].live      return false;
    if keeps_yard(w, i, yard)   return true;
    k := berthed(w, yard);
    return k >= 0 && may_build(w, i, *w.ships[k]);
}

ships_of :: (w: *World, i: int) -> int {
    n := 0;
    for * w.ships  if it.live && it.owner == i + 1  n += 1;
    return n;
}

// Why nobody can lay a hull there now, or nothing
lay_why :: (w: *World, i: int, yard: int) -> string {
    if !keeps_yard(w, i, yard)     return "Only its owner lays hulls here";
    if docked_ship(w, yard) >= 0   return "There is a ship in the berth";
    mine := ships_of(w, i);
    if mine >= SHIPS_EACH          return tprint("You have % ships. Scuttle one first", mine);
    free := 0;
    for * w.ships  if !it.live  free += 1;
    if !free                       return "The sky is full of ships";
    if !mine                       return "";
    has: [MOST_PLAYERS] bool;
    for * w.ships  if it.live && it.owner  has[it.owner-1] = true;
    none := 0;
    for * w.players  if (it.live || w.names[it_index][0]) && !has[it_index]  none += 1;
    return ifx free <= none + SHIPS_KEPT then "The last places are for those without a ship" else "";
}
