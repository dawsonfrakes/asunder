//
// What the use key would do: whatever is looked at, within arm's reach. The simulation and the picture ask
// the same question, so that what lights up is what gets used.
//

USE_REACH :: 3.5;     // from the eye
BAG_LOOK  :: 0.55;    // how close to a bag or to fruit a look has to pass

Use_Kind :: enum u8 { NONE; ANCHOR; TANK; CORE; SAIL; STORE; CHEST; BERRIES; BAG; HELM; GUN; DESK; STATION; }

Use :: struct {
    kind: Use_Kind;
    ship: int;    // the ship, for its parts
    id:   int;    // the part, the bag, the prop or the shipyard
}

use_target :: (w: *World, i: int) -> Use {
    p := *w.players[i];
    if !p.live || !p.alive || p.helm || p.gun  return .{};
    eye := player_eye(w, p);
    d   := look(p.yaw, p.pitch);
    h   := ray_all(w, eye, d, USE_REACH);
    r: Use;
    if h.yes {
        if h.ship && h.part >= 0 && h.part < WALL_ID  r = use_of_part(w, i, h.ship - 1, h.part);
        else if h.prop >= 0 && land.props[h.prop].kind == .CHEST && !prop_gone(w, h.prop)
            r = .{.CHEST, 0, h.prop};
    }

    // A helm is mostly air, and a mast is thin: past them by a hand's breadth will do.
    if r.kind == .NONE {
        best := h.t;
        for * s, k: w.ships  if s.live && vlen(s.pos - eye) < s.reach + USE_REACH + 1 {
            o  := ship_local(s, eye);
            to := unturn(s.rot, d);
            for j: 0..s.count-1 {
                q := s.parts[j];
                if q.kind != .HELM && q.kind != .SAIL && q.kind != .CANNON  continue;
                high := ifx q.kind == .HELM then 0.25 else 0.0;
                half := PARTS[q.kind].half + Vector3.{0.15, 0.10 + high, 0.15};
                mid  := PARTS[q.kind].mid + Vector3.{0, high, 0};
                rot  := part_turn(q);
                yes, t := ray_box(unturn(rot, o - part_at(q)) - mid, unturn(rot, to), half);
                if !yes || t >= best  continue;
                found := use_of_part(w, i, k, j);
                if found.kind != .NONE { r = found; best = t; }
            }
        }
        h.t = best;
    }

    // Then what has nothing solid about it, if it is nearer
    best := h.t;
    bag, t := ray_bags(w, eye, d, best);
    if bag >= 0 { r = .{.BAG, 0, bag}; best = t; }
    for * s, k: land.shards {
        g := eye - s.center;
        if g.x*g.x + g.z*g.z > s.radius*s.radius*1.7  continue;
        first := k*PROPS_PER_SHARD + GROWN;
        for first..first+FOUND-1 {
            c := *land.props[it];
            if c.kind != .BERRIES || prop_gone(w, it)  continue;
            yes, along := look_passes(eye, d, best + BAG_LOOK, c.mid, BAG_LOOK);    // it hangs in a bush
            if yes { r = .{.BERRIES, 0, it}; best = min(best, along); }
        }
    }
    desk, near := ray_desk(w, eye, d, best);
    if desk >= 0 { r = .{.DESK, 0, desk}; best = near; }
    yard, close := ray_station(w, i, eye, d, best);
    if yard >= 0 { r = .{.STATION, 0, yard}; best = close; }
    on, over := ray_loose(w, eye, d, best);
    if on >= 0 && w.loose[on].top  r = .{.STATION, 0, w.loose[on].yard - 1};
    return r;
}

use_of_part :: (w: *World, i: int, ship: int, part: int) -> Use {
    s := *w.ships[ship];
    q := s.parts[part];
    kind := Use_Kind.NONE;
    if q.kind == {
        case .ANCHOR; if q.slot != i                 kind = .ANCHOR;
        case .TANK;                                  kind = .TANK;
        case .CORE;                                  kind = .CORE;
        case .SAIL;                                  kind = .SAIL;
        case .CHEST;  if may_open(w, i, s)           kind = .STORE;
        case .HELM;   if part == s.helm && !s.pilot  kind = .HELM;
        case .CANNON;
            kind = .GUN;
            for w.players  if it.live && it.ship == ship + 1 && it.gun == part + 1  kind = .NONE;
    }
    return ifx kind == .NONE then Use.{} else .{kind, ship, part};
}

// Whether a look passes a point within size of it, and how far off
look_passes :: (o: Vector3, d: Vector3, far: float, at: Vector3, size: float) -> bool, float {
    q := at - o;
    k := dot(q, d);
    return k > 0 && k < far && vlen(q - d*k) < size, k;
}

ray_bags :: (w: *World, o: Vector3, d: Vector3, far: float) -> which: int, t: float {
    which := -1;
    best  := far;
    for * b, i: w.bags  if b.live {
        yes, t := look_passes(o, d, best, bag_place(w, b), BAG_LOOK);
        if yes { which = i; best = t; }
    }
    return which, best;
}

// The desk of any shipyard
ray_desk :: (w: *World, o: Vector3, d: Vector3, far: float) -> which: int, t: float {
    HALF :: Vector3.{0.70, 0.75, 0.70};
    which := -1;
    best  := far;
    for * y, k: w.yards  if y.live && vlen(y.pos - o) < far + 2 {
        yes, t := ray_box(spun(o - y.pos, -y.yaw) - Vector3.{0, 0.75, 0}, spun(d, -y.yaw), HALF);
        if yes && t < best { which = k; best = t; }
    }
    return which, best;
}

// A press of the key. The client goes to the helm at once, and leaves the rest to the server.
use_step :: (w: *World, i: int, server: bool) {
    p := *w.players[i];
    u := use_target(w, i);
    if u.kind == .HELM || u.kind == .GUN {
        rope_drop(p);
        get_up(p);
        s := *w.ships[u.ship];
        p.ship = xx (u.ship + 1);
        p.vel  = .{};
        if u.kind == .HELM {
            p.helm  = xx (u.ship + 1);
            s.pilot = xx (i + 1);
            s.flown = xx (i + 1);
            p.pos   = helm_stand(s);
        } else {
            p.gun = xx (u.id + 1);
            p.pos = gun_stand(s.parts[u.id]);
        }
        return;
    }
    if !server  return;
    if u.kind == {
        case .ANCHOR;  claim_anchor(w, i, u.ship, u.id);
        case .STORE;   open_store(w, p, u.ship, u.id);
        case .CHEST;   open_chest(w, p, u.id);
        case .BERRIES; pick_berries(w, p, u.id);
        case .BAG;     open_bag(w, p, u.id);
        case .SAIL;
            s := *w.ships[u.ship];
            s.parts[u.id].slot ^= 1;
            ship_changed(s);
        case .TANK;    // a hand on it pours in what fits, and if it stays there makes it larger
            fill_tank(p, *w.ships[u.ship]);
            p.work = 1;
            p.work_on = grow_name(u);
        case .CORE;
            p.work = 1;
            p.work_on = grow_name(u);
    }
}

//
// The Heartglass and the tank grow when the key is held on them.
//

GROW_TICKS :: 45;

grow_name :: (u: Use) -> s32 { return xx (-2000000 - u.ship*1000 - u.id); }

// Why it cannot, or nothing
grow_why :: (w: *World, i: int, u: Use) -> string {
    s := *w.ships[u.ship];
    q := s.parts[u.id];
    next := part_level(q) + 1;
    if !may_build(w, i, s)        return "Only its crew can upgrade this";
    if !may_refit(w, i, s)        return NEEDS_BUBBLE;
    if next > levels_of(q.kind)   return "Fully grown";
    if metal_to_grow(*w.players[i], q) < 0
        return tprint("Level % takes % of one metal", next, level_cost(q.kind, next));
    return "";
}

grow_step :: (w: *World, i: int) {
    p := *w.players[i];
    if p.work <= 0  return;    // only from a fresh press
    u := use_target(w, i);
    able := (u.kind == .TANK || u.kind == .CORE) && p.work_on == grow_name(u);
    if !able || grow_why(w, i, u) { p.work = 0; return; }
    p.work += 1;
    if p.work < GROW_TICKS  return;
    p.work = 0;
    s := *w.ships[u.ship];
    q := *s.parts[u.id];
    metal := metal_to_grow(p, q.*);
    give(p, metal, -level_cost(q.kind, part_level(q.*) + 1));
    grow_part(q);
    ship_changed(s);
}
