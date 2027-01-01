//
// What there is to see between two ticks: the camera, the land in view, ships, people.
//

Seen_Ship :: struct {
    pose: Stance;       // from the ship's own space to the world
    mid:  Vector3;
    rot:  Quaternion;
}

seen: [MAX_SHIPS] Seen_Ship;

// `camera` is the engine's, and this is where the scene has it.
eye_at: Vector3;
camera_far := 3.1;
view_r, view_u, view_f: V3;    // right, up and ahead
view_kx, view_ky: float;       // half the window, one metre ahead

cur_x, cur_y: float;    // the dot, in pixels from the middle of the window
aim_yaw_now, aim_pitch_now: float;
spot: Spot;             // where the chosen part would go

moving: Mesh;
runs, shadow_runs: Runs;
far_runs_now: Runs;    // see Shown
crowds: Crowds;

Crowd :: struct { first, count, near, mid, close: u32; }    // one of the four: first in the memory of the card, how many, and up to where each level of detail goes

Drawn :: struct {
    doing: Doing;
    far:   float;
    pose:  int;    // which stretch of `posed`
    slot:  int;    // which clothes are theirs
    grounded: bool;
}

drawn: Drawns;
posed: Rows;

runs_room, shadow_runs_room, far_runs_room: [MAX_PROPS + SHARDS] Run;
grass_runs_room: [GRASS_TILES] Run;
drawn_room: [MAX_PEOPLE*2] Drawn;
posed_room: [MAX_PEOPLE*2*BONES*3] Vector4;
crowds_room: [4] Crowd;

scene_open :: () {
    list_open(*moving, moving_vertices);
    list_open(*paint,  paint_vertices);
    list_open(*runs,         runs_room);
    list_open(*shadow_runs,  shadow_runs_room);
    list_open(*far_runs_now, far_runs_room);
    list_open(*grass_runs,   grass_runs_room);
    list_open(*crowds, crowds_room);
    list_open(*drawn,  drawn_room);
    list_open(*posed,  posed_room);
    models_open();
}

see_ships :: (t: float) {
    for * s, i: client.now.ships  if s.live {
        o := *client.before.ships[i];
        if !o.live || o.version != s.version  o = s;
        v := *seen[i];
        v.mid  = o.pos + (s.pos - o.pos)*t + client.ship_slip[i];
        v.rot  = qunit(qmul(client.ship_twist[i], blend_of(o.rot, s.rot, t)));
        v.pose = .{v.mid - turn(v.rot, s.com), v.rot};
    }
}

see_player :: (i: int, t: float) -> Vector3 {
    a := *client.before.players[i];
    b := *client.now.players[i];
    if !a.live || a.alive != b.alive  a = b;
    mine := i == client.id;

    if b.ship {
        l := b.pos;
        if a.ship == b.ship  l = a.pos + (b.pos - a.pos)*t;
        if mine && client.slip_ship == b.ship  l += client.slip;
        return apply(seen[b.ship-1].pose, l);
    }
    p := player_place(*client.before, a);
    r := p + (b.pos - p)*t;
    if mine && !client.slip_ship  r += client.slip;
    return r;
}

see_hook :: (i: int, t: float) -> Vector3 {
    a := *client.before.players[i];
    b := *client.now.players[i];
    if b.hook_ship  return apply(seen[b.hook_ship-1].pose, b.hook_pos);
    if b.hook_beast {
        c := *creatures_seen[b.hook_beast-1];
        return b.hook_pos + ifx c.live then c.at else client.now.creatures[b.hook_beast-1].pos;
    }
    if a.hook != b.hook || a.hook_ship || a.hook_beast  return b.hook_pos;
    return a.hook_pos + (b.hook_pos - a.hook_pos)*t;
}

// The wind on the islands: always there, veering slowly, with gusts that travel. Metres a second.
wind_at :: (p: Vector3) -> Vector3 {
    t := cast(float)round_and_round(clock_now, 3600);
    a := 0.9 + 0.5*sin(t*0.11);
    d := Vector3.{cos(a), 0, sin(a)};
    along := (p.x*d.x + p.z*d.z)*0.12;
    calm := d*(6.0 + 2.4*sin(t*1.1 - along) + 1.3*sin(t*2.7 - along*2.3));
    wall := weather_at(p);
    return ifx wall.deep then calm + (wall.along*(18 + 3*sin(t*5.3 - along)) - calm)*wall.full else calm;
}

heading :: (q: Quaternion) -> float {
    f := turn(q, .{0, 0, -1});
    return atan2(f.x, -f.z);
}

//
// The camera
//

// The engine makes the picture from this. All else asks view_kx and view_ky.
set_lens :: (fov: float) {
    k := 1/tan(fov*0.5);
    view_kx = screen_w/screen_h/k;
    view_ky = 1/k;
    camera.position = eye_at;
    camera.yaw   = atan2(-view_f.x, -view_f.z);
    camera.pitch = asin(clampf(view_f.y, -1, 1));
    camera.roll  = 0;
    camera.view  = fov;
}

set_view :: (yaw: float, pitch: float) {
    view_f = look(yaw, pitch);
    view_r = .{cos(yaw), 0, sin(yaw)};
    view_u = cross(view_r, view_f);
}

// How far back it stands: near on foot, further on the rope, and far off in a long flight.
NEAR_FOOT :: 3.1;
NEAR_ROPE :: 4.5;
FAR_SWING :: 9.0;

camera_wants :: (now: *World, me: *Player) -> float {
    if me.helm    return now.ships[me.helm-1].reach*1.7 + 3;
    if !me.alive  return NEAR_ROPE;
    if me.grounded || me.gun  return NEAR_FOOT;

    flying := smooth01((me.air - 40)/80.0)*smooth01((vlen(me.vel) - 7)/14);
    near   := ifx me.hook == .HELD then NEAR_ROPE else NEAR_FOOT;
    return near + (FAR_SWING - near)*flying;
}

// Behind the barrel and a little above it. The view turns as far as the gun does.
camera_on_gun :: (now: *World, me: *Player) {
    g := gun_of(now, me);
    if !g  return;
    s    := *now.ships[me.ship-1];
    base := inside_of(seen[me.ship-1].pose, part_at(g.*), part_turn(g.*));
    d    := gun_dir(s, g.*, yaw, pitch);
    f    := turn(base.rot, d);
    yaw   = atan2(f.x, -f.z);
    pitch = asin(clampf(f.y, -1, 1));
    set_view(yaw, pitch);
    eye_at = apply(base, V3.{0, BARREL_HIGH + 0.75, 0} - d*2.3);
}

place_camera :: (now: *World, me: *Player, at: Vector3, dt: float) {
    if dressing() { look_at_person(now, at, me.face); return; }
    eye     := at + .{0, EYE, 0};
    if designing  set_view(orbit_yaw, orbit_pitch);
    else          set_view(yaw, pitch);
    f := view_f;
    r := view_r;
    u := view_u;

    ease(*camera_far, camera_wants(now, me), 3, dt);

    if designing {
        from := design_middle();
        h := ray_land(now, from, f*-1, orbit_far + 0.4);
        eye_at = from - f*max(0.6, min(orbit_far, h.t - 0.35));
        return;
    }
    if me.gun && me.alive { camera_on_gun(now, me); return; }
    eye.y -= feel[client.id].low*EYE_LOW;
    if in_eyes(me) { eye_at = eye; return; }

    // It gives a little with the knees, and sinks to look at a body on the ground.
    e := *feel[client.id];
    if !me.helm  eye.y -= clampf(e.crouch, 0, 1)*0.16 + e.limp*0.55;

    // Over the shoulder, but never inside the rock.
    side := ifx me.helm then 0.0 else 0.75;
    lift := ifx me.helm then 2.6 else 0.35;
    from := eye + u*lift*0.5;
    back := r*side + u*lift*0.5 - f*camera_far;
    far  := vlen(back);
    dir  := back*(1/far);
    h := ray_land(now, from, dir, far + 0.4);
    if !me.helm {
        g := ray_ships(now, from, dir, h.t);
        if g.yes  h = g;
    }
    eye_at = from + dir*max(0.25, min(far, h.t - 0.35));
}

in_view :: (p: Vector3, r: float) -> bool {
    q := p - eye_at;
    k := dot(q, view_f);
    return k > -r && vlen(q - view_f*k) < max(k, 0.0)*1.9 + r*2.6;
}

//
// Being hurt: a white flash, and color drains from the world until it heals.
//

hurt_flash, hurt_drain: float;
hurt_was := 100.0;

see_hurt :: (me: *Player, dt: float) {
    if !me.live { hurt_flash = 0; hurt_drain = 0; hurt_was = 100; return; }
    hp := ifx me.alive then me.hp else 0.0;

    lost := hurt_was - hp;
    if lost > 1.5  hurt_flash = min(0.7, hurt_flash + 0.15 + lost*0.012);
    hurt_was = hp;

    ease(*hurt_flash, 0, 5, dt);
    want := ifx me.alive then smooth01((90 - hp)/80)*0.85 else 0.95;
    ease(*hurt_drain, want, ifx want > hurt_drain then 9.0 else 1.5, dt);
    look_now[0].flash = hurt_flash;
    look_now[0].drain = hurt_drain;
}

//
// Everything but the people
//

SHADOWS_FAR :: 105.0;

show_run :: (r: Run, seen_: bool, near_: bool) {
    if seen_       add_run(ifx near_ then *runs else *far_runs_now, r);
    else if near_  add_run(*shadow_runs, r);
}

// Shows a model if it is in view, and its shadow if that might be. How far off is its near side?
see_model :: (p: *Placed) -> float {
    far := vlen(p.mid - eye_at) - p.size;
    if far > 90*p.size + 60  return far;    // a speck by now
    coarse := far > 30 + p.size*3;
    if in_view(p.mid, p.size)  show_model(p, ifx far < SHADOWS_FAR then Shown.NEAR else .FAR, coarse);
    else if far < SHADOWS_FAR  show_model(p, .SHADOW, coarse);
    return far;
}

gather_land :: (now: *World, at: Vector3) {
    wanted.count = 0;
    for * s, i: land.shards {
        slot := ifx in_slot[i] then *land_slots[in_slot[i]-1] else null;
        ground := ifx slot then slot.ground else far_runs[i];
        g := s.center - at;
        show_run(ground, in_view(s.center - .{0, s.depth*0.3, 0}, s.radius*1.35 + s.depth), vlen(.{g.x, 0, g.z}) < s.radius*1.4 + 110);

        // Nothing that stands there is larger than this lets one see.
        if vlen(eye_at - s.center) - s.radius > STANDS_FAR  continue;
        for s.first_rock..s.first_bank-1  see_model(*land.rocks[it]);
        for 0..s.banks-1 {    // those that one has read have gone dark
            p := land.rocks[s.first_bank + it];
            if has_found(*now.players[client.id], FIND_BANK + i*MOST_BANKS + it)  p.tint = 0xff80_7070;
            see_model(*p);
        }
        gather_props(now, i, slot);
    }
    draw_pieces(now);
    grow_grass(eye_at, view_f);
}

STANDS_FAR :: 2600.0;

gather_props :: (now: *World, shard: int, slot: *Land_Slot) {
    first := shard*PROPS_PER_SHARD;
    for i: first..first+PROPS_PER_SHARD-1 {
        p := *land.props[i];
        if p.kind == .NONE || prop_gone(now, i)  continue;
        run := ifx slot then slot.props[i - first] else .{};    // chests, and the ore on the rest
        if p.kind >= .CHEST {    // all of it is in the one mesh
            far := vlen(p.mid - eye_at);
            show_run(run, far < 160 && in_view(p.mid, p.size), far < 60);
            continue;
        }
        far := see_model(p);
        show_run(run, far < 500 && in_view(p.mid, p.size), far < 100);
    }
}

draw_ships :: (now: *World) {
    for * s, i: now.ships  if s.live {
        far := vlen(seen[i].mid - eye_at);
        if far > 1800 || (far > 140 && !in_view(seen[i].mid, s.reach))  continue;
        coarse = far > 45;
        plain := far > 160 || moving.count > MOVING_MAX/2;    // boxes, before anything goes missing
        from := moving.count;
        ship_mesh(*moving, now, i, seen[i].pose, xx clock_now, plain);
        if s.laid > 0 {    // out of nothing, from the bow to the stern
            cw, cm := hull_cost(*s.hull);
            lo := s.hull.ribs[0].z*STEP - 1;
            hi := s.hull.ribs[s.hull.count-1].z*STEP + 1;
            materialize(*moving, from, apply(seen[i].pose, .{}), turn(seen[i].pose.rot, .{0, 0, 1}), lo, hi,
                1 - cast(float)s.laid/hull_ticks(cw + cm));
        }
        coarse = false;
    }
    for * y: now.yards  if y.live {
        if vlen(y.pos - eye_at) < 500  yard_mesh(*moving, y.*, xx clock_now);
        if y.bench && vlen(y.bench_pos - eye_at) < 500  station_mesh(*moving, y.bench_pos, y.bench_yaw);
    }
    for * l, i: now.loose  if l.live && vlen(l.pos - eye_at) < 400 {
        if is_moving(.LOOSE, i, 0)  continue;
        draw_loose(now, l, i);
    }
}

// Is this what one is just now looking for a place for? It is not drawn where it was then.
is_moving :: (kind: Source_Kind, id: int, ship: int) -> bool {
    return building && moved.kind == kind && moved.id == id && (kind == .LOOSE || moved.ship == ship + 1);
}

no_ship: Ship;    // for the parts that are on none

draw_loose :: (now: *World, l: *Loose, i: int) {
    from := moving.count;
    pose := Stance.{l.pos, loose_turn(l)};
    coarse = vlen(l.pos - eye_at) > 45;
    part_mesh(*moving, pose, l.part, *no_ship, 0, false);
    coarse = false;
    left := cast(float)cast,no_check(s32)(l.ready - now.tick);
    if left > 0 {
        info := PARTS[l.part.kind];
        materialize(*moving, from, l.pos, .{0, 1, 0}, info.mid.y - info.half.y, info.mid.y + info.half.y,
            1 - left/assemble_ticks(l.part.kind, l.part.design));
    } else if movable.kind == .LOOSE && movable.id == i  holo(*moving, from, tone(0.40, 0.95, 0.90), 0.10);
}

// Where the dot is now, and not where the last tick had it.
use_under_dot :: (now: *World) -> Use {
    me := *now.players[client.id];
    was_yaw, was_pitch := me.yaw, me.pitch;
    me.yaw, me.pitch = aim_yaw_now, aim_pitch_now;
    u := use_target(now, client.id);
    me.yaw, me.pitch = was_yaw, was_pitch;
    return u;
}

// A lamp on whatever the use key would open or pick. The dot shows the rest.
draw_use :: (now: *World, me: *Player) {
    if use_now.kind == {
        case .CHEST; #through;
        case .BERRIES; find_mesh(*moving, *land.props[use_now.id], true);
        case .STORE;
            k := now.ships[use_now.ship].parts[use_now.id];
            chest_body(*moving, chest_pose(seen[use_now.ship].pose, k), PARTS[k.kind].half, 0, true);
    }
}

// Drawn last of all, and seen through.
draw_bubbles :: (now: *World) {
    for 0..MOST_PLAYERS-1 {
        mid, size := bubble(now, it);
        if size && in_view(mid, size) && vlen(mid - eye_at) < 1200
            bubble_mesh(*moving, mid, size);
    }
}

draw_balls :: (now: *World, t: float) {
    for * b: now.balls  if b.live {
        if b.bomb {
            at := ifx b.ship then apply(seen[b.ship-1].pose, b.pos) else b.pos;
            rot := ifx b.ship then seen[b.ship-1].rot else Quaternion.{0, 0, 0, 1};
            beat := cast(float)b.age/TICKS;    // the lamp blinks faster and faster
            lit := ifx sin(beat*beat*7) > 0 then 1.0 else 0.0;
            bomb_mesh(*moving, .{at, rot}, lit);
            continue;
        }
        p := b.pos - b.vel*(DT*(1 - t));
        if b.small {
            if b.age < 2  continue;    // not yet clear of the shooter's head
            d := unit(b.vel);
            tube(*moving, p, p - d*2.6, 0.016, 0.003, 5, tone(1, 0.82, 0.50, 0.95));
            continue;
        }
        blob(*moving, p, .{0.13, 0.13, 0.13}, 0, tone(0.12, 0.12, 0.14), tone(0.25, 0.25, 0.28), 0,
            1, 8, 6, .METAL);
        n := unit(b.vel);
        tube(*moving, p - n*0.1, p - n*2.2, 0.07, 0.004, 6, tone(1, 0.75, 0.45, 0.6));
        if b.age < 5 {
            blob(*moving, p, .{0.5, 0.5, 0.5}, 0, tone(1, 0.7, 0.3, 1), tone(1, 0.9, 0.6, 1), 0.3,
                3, 8, 6, .PLAIN);
        }
    }
}

// The part being built, as light: blue where it can go, red where it cannot.
draw_spot :: (now: *World) {
    if spot.kind == .NONE  return;
    from  := moving.count;
    stuff := stuff_for[picked];
    if spot.kind == .YARD {
        if spot.why && vlen(spot.at) < 0.01  return;
        yard_mesh(*moving, .{live = true, pos = spot.at, yaw = spot.yaw}, xx clock_now);
    } else if spot.kind == .STATION {
        if spot.why && vlen(spot.at) < 0.01  return;
        station_mesh(*moving, spot.at, spot.yaw);
    } else if spot.ground {
        part := spot.part;
        set_part(*part, .{}, .{0, 0, 0, 1});
        part_mesh(*moving, .{spot.at, about(.{0, 1, 0}, -spot.yaw)}, part, *no_ship, xx clock_now, false);
    } else {
        if spot.cell < 0 || !spot.ship  return;
        pose := seen[spot.ship-1].pose;
        s := *now.ships[spot.ship-1];
        if spot.kind == .WALL  wall_mesh(*moving, pose, s, spot.cell, stuff, false);
        else {    // turned as finely as the mouse goes, and not as it will be kept
            kept := part_turn(spot.part);
            at   := part_at(spot.part);
            rot  := qmul(pose.rot, qmul(spot.rot, .{-kept.x, -kept.y, -kept.z, kept.w}));
            part_mesh(*moving, .{apply(pose, at) - turn(rot, at), rot}, spot.part, s, xx clock_now, false);
        }
    }
    holo(*moving, from, ifx spot.ok then tone(0.40, 0.95, 0.90) else tone(1, 0.30, 0.25), 0.22);
}

// What the dot is on: whether the rope would hold there, and where the chosen part would go.
look_along_dot :: (now: *World, me: *Player, dt: float) {
    if !aiming && !thrown && !designing {
        k := exp(-14*dt);
        cur_x *= k;
        cur_y *= k;
    }
    aim_yaw_now, aim_pitch_now = aim_at();
    free := !designing && !pack_open && !me.helm && !me.gun && me.alive;

    wanted := free && (aiming || (!building && me.hook == .NONE));
    want   := ifx wanted && hook_would_hold(now, me, aim_yaw_now, aim_pitch_now) then 1.0 else 0.0;
    left := min(dt, 0.05);
    while left > 0 {
        h := min(left, 0.004);
        left -= h;
        grip_ring_speed += ((want - grip_ring)*900 - grip_ring_speed*34)*h;
        grip_ring += grip_ring_speed*h;
    }
    grip_ring = clampf(grip_ring, 0, 1.4);

    spot = .{};
    ease_turn(dt);
    if building && free {
        in: Input;
        fit_input(*in);
        was_yaw, was_pitch := me.yaw, me.pitch;
        me.yaw, me.pitch = place_aim();
        in.spin = spin_wanted(me.yaw);
        spot = find_spot(now, client.id, in);
        // It is let go of when one walks away from it.
        if fixed.on && vlen(lock_place(now) - player_eye(now, me)) > REACH + 3  fixed.on = false;
        me.yaw   = was_yaw;
        me.pitch = was_pitch;
    }
}

//
// People
//

// Where each person's pose has got to. Everything eases toward what they do, so none snaps.
Feel :: struct {
    air, hang, helm, point, limp, wield, glide, climb: float;    // how far into each pose
    climb_n: V3;
    climb_deep, climb_step: float;
    emote: Emote;            // the last one
    emoting, emote_time: float;
    off, fall: float;                 // seconds off the ground, and the fastest fall
    crouch, crouch_speed: float;      // knees giving after a landing
    low: float;
    swing: Swing;
    loose: float;    // how far the limbs swing: on for a while after the rope is let go
    bank, yaw, look, nod: float;
    flutter: float;
    stride:  float;
    run:     V3;
    shot_was: u8;
    floor:   [2] float;
    floor_n: [2] V3;
}

feel: [MOST_PLAYERS] Feel;

ease :: (now: *float, want: float, rate: float, dt: float) {
    now.* += (want - now.*)*(1 - exp(-rate*dt));
}

draw_players :: (now: *World, t: float, dt: float) {
    for * p, i: now.players  if p.live && p.alive {
        q := see_player(i, t);
        if vlen(q - eye_at) > 600  continue;
        o: Doing;
        lead: V3;
        if p.hook != .NONE {
            from := ifx p.bends then p.bend[p.bends-1] else see_hook(i, t);
            lead = unit(from - q - .{0, 0.45, 0});
        }
        face := pose_player(*o, now, p, i, q, lead, t, dt);

        hand := q + .{cos(face)*0.3, 0.32, sin(face)*0.3} + look(face, o.pitch)*0.45;
        hidden := i == client.id && !dressing() && (in_eyes(p) || vlen(eye_at - q - .{0, EYE, 0}) <= 1);
        tool := tool_shown(p);
        grip := held_tool;
        if !hidden {
            hand = add_person(o, i, p.grounded);
            grip = held_tool;
            if p.back == GLIDER
                glider_mesh(*moving, held_back, o.glide);
        } else grip = tool_in_view(p);
        if tool != .NONE && vlen(q - eye_at) < 70 {
            tool_mesh(*moving, grip, tool, ifx tool_in_use(p) then 1.0 else 0.0);
            draw_work(*moving, now, p, grip);
            // The flash is at the barrel, wherever the bullet was counted from.
            last := *feel[i].shot_was;
            if p.shot_wait > last.* && tool == .GUN {
                tip := apply(grip, TOOL_TIP[Tool.GUN]);
                d := turn(grip.rot, .{0, 0, -1});
                push := player_speed(now, p);
                add_burst(tip + d*0.05, push + d*3, 0.09);
                for 1..3
                    add_smoke(tip + d*0.1, push + d*(1 + chance()) + scatter(0.2), 0.05, 0.7, 0.1);
            }
            last.* = p.shot_wait;
        }
        if p.hook != .NONE  draw_rope(p, see_hook(i, t), hand);
    }
}

draw_rope :: (p: *Player, hook: Vector3, hand: Vector3) {
    from := hook;
    for 0..p.bends-1 {
        rope_mesh(*moving, from, p.bend[it]);
        from = p.bend[it];
    }
    rope_mesh(*moving, hand, from);
}

pose_player :: (o: *Doing, now: *World, p: *Player, i: int, q: Vector3, lead: V3, t: float,
    dt: float) -> face: float {
    e    := *feel[i];
    mine := i == client.id;
    points  := ifx mine then aiming else p.held & .AIM != 0;
    aim_yaw := p.yaw;
    tilt    := p.pitch;
    if mine {
        aim_yaw = ifx aiming then aim_yaw_now   else yaw;
        tilt    = ifx aiming then aim_pitch_now else pitch;
    }
    was  := *client.before.players[i];
    face := ifx was.live then was.face + wrap(p.face - was.face)*t else p.face;
    if mine && in_eyes(p) && !aiming  face = yaw;

    o.at    = q;
    o.yaw   = face;
    o.time  = xx clock_now;
    o.who   = i;
    o.wear  = look_of(p, i);
    o.roped = p.hook != .NONE;
    o.rope  = lead;
    o.wind  = wind_at(q);
    v   := ifx p.ship then turn(seen[p.ship-1].rot, p.vel) else p.vel;
    run := turn(about(.{0, 1, 0}, o.yaw), v);

    if p.helm {
        k := *now.ships[p.helm-1];
        h := k.parts[k.helm];
        o.steer = k.steer;
        o.wheel = apply(inside_of(seen[p.helm-1].pose, part_at(h), part_turn(h)), pivot(.HELM));
        ahead := turn(seen[p.helm-1].rot, turn(part_turn(h), .{0, 0, -1}));
        o.yaw = atan2(ahead.x, -ahead.z);
        run = .{};
    }

    // Landing bends the knees, more after a longer fall.
    // A step's height of air under the feet is not flying: they reach down for it.
    near_ground := feet_find_ground(e, now, p, q, o.yaw, dt);
    flying := !p.grounded && !p.helm && !p.climb && !(near_ground && e.off == 0 && run.y < 1.5 && run.y > -5
        && !o.roped);
    if flying {
        if e.off == 0 && run.y > 3  e.crouch_speed -= 1.6;    // the legs stretch in a jump
        e.off += dt;
        e.fall = max(e.fall, -run.y);
    } else {
        if e.off > 0.12  e.crouch_speed += clampf(e.fall*0.42, 0.6, 5.5);
        e.off  = 0;
        e.fall = 0;
    }
    step := min(dt, 0.03);    // a long frame must not kick the spring
    e.crouch_speed += (-190*e.crouch - 19*e.crouch_speed)*step;
    e.crouch = clampf(e.crouch + e.crouch_speed*step, -0.12, 1);

    aside := wrap(aim_yaw - o.yaw);
    sees  := abs(aside) < 2;    // nobody turns their head to look straight behind
    ease(*e.look,  ifx sees then clampf(aside, -1.1, 1.1) else 0.0, 10, dt);
    ease(*e.nod,   ifx sees then tilt else 0.0, 14, dt);
    ease(*e.air,   ifx flying && e.off > 0.05 then 1.0 else 0.0, ifx flying then 9.0 else 16.0, dt);
    ease(*e.hang,  ifx p.hook == .HELD && flying then 1.0 else 0.0, 9, dt);
    ease(*e.helm,  ifx p.helm then 1.0 else 0.0, 9, dt);
    if !flying           ease(*e.loose, 0, 12, dt);
    else if o.roped      ease(*e.loose, e.hang, 12, dt);
    else                 ease(*e.loose, 0, 2.2, dt);
    if e.loose > 0.005 || p.hook == .HELD  step_swing(*e.swing, now, p, lead, o.yaw, dt);
    else                                   e.swing.live = false;
    o.loose = e.loose;
    o.swing = *e.swing;
    ease(*e.point, ifx points && !p.helm && !p.gun && !o.roped then 1.0 else 0.0, 16, dt);

    ease(*e.low,   ifx p.low then 1.0 else 0.0, 13, dt);
    o.low = e.low;
    ease(*e.glide, ifx p.glide then 1.0 else 0.0, 7, dt);
    o.glide = e.glide;
    ease(*e.climb, ifx p.climb then 1.0 else 0.0, 11, dt);
    if p.climb {
        near: Near = ---;
        near.count = 0;
        place := player_place(now, p);
        gather_solids(now, place, 2, *near);
        hold := find_hold(now, place, false, *near);
        if hold.yes {
            k := ifx e.climb < 0.15 then 1.0 else 1 - exp(-10*dt);
            e.climb_n    = unit(e.climb_n + (hold.n - e.climb_n)*k + .{0, 0.0001, 0});
            e.climb_deep += (hold.deep - e.climb_deep)*k;
        }
        e.climb_step += vlen(p.vel)*dt*0.85;
        e.climb_step -= cast(float)floor_int(e.climb_step);
    }
    if p.emote {
        if p.emote != e.emote || e.emoting < 0.02  e.emote_time = 0;
        e.emote = p.emote;
    }
    e.emote_time += dt;
    ease(*e.emoting, ifx p.emote then 1.0 else 0.0, 7, dt);
    o.emote      = e.emote;
    o.emoting    = e.emoting;
    o.emote_time = e.emote_time;
    o.climb      = e.climb;
    o.climb_n    = e.climb_n;
    o.climb_deep = e.climb_deep;
    o.climb_step = e.climb_step;

    o.tool = tool_shown(p) != .NONE;
    o.kick = kick_of(p);
    works := o.tool && tool_in_use(p);
    if p.shot_wait > e.shot_was  e.wield = 1;    // the flash must not come from the hip
    ease(*e.wield, ifx works then 1.0 else 0.0, ifx works then 22.0 else 7.0, dt);
    ease(*e.limp,  ifx p.limp > 0 then 1.0 else 0.0, ifx p.limp > 0 then 16.0 else 7.0, dt);
    if p.limp || e.limp > 0.01
        step_doll(*dolls[i], now, p, *people[o.wear.body], q, o.yaw, dt);
    else dolls[i].live = false;

    turning := wrap(o.yaw - e.yaw);
    e.yaw = o.yaw;
    pace := vlen(.{run.x, 0, run.z});
    ease(*e.bank, clampf(turning/max(dt, 0.002)*pace*0.010, -0.30, 0.30), 7, dt);
    if p.ship  e.bank = 0;
    e.run += (run - e.run)*(1 - exp(-14*dt));

    pace = vlen(.{e.run.x, 0, e.run.z});
    down, reach, length := gait(pace);
    e.stride += dt*min(pace, 9.0)/length;
    e.stride -= cast(float)floor_int(e.stride);

    // Hair waves faster in more wind. Ten turns, for the tenths in person.jai.
    e.flutter += dt*(4.5 + 4.5*min(vlen(o.wind - v)*0.075, 1.4));
    if e.flutter > TAU*10  e.flutter -= TAU*10;

    o.look    = e.look;
    o.pitch   = e.nod;
    o.air     = e.air;
    o.hang    = e.hang;
    o.helm    = e.helm;
    o.point   = e.point;
    o.wield   = e.wield;
    o.limp    = e.limp;
    o.doll    = *dolls[i];
    o.at_what = ifx works then look(p.yaw, p.pitch) else look(aim_yaw, tilt);
    o.floor   = e.floor;
    o.floor_n = e.floor_n;
    o.crouch  = max(0.0, e.crouch);
    o.bank    = e.bank;
    o.run     = e.run;
    o.stride  = e.stride;
    o.flutter = e.flutter;
    return face;
}

// Bodies are round underneath, so on a slope, a step or an edge the soles would hang in the air or
// sink in. Looks for what is really under each foot.
feet_find_ground :: (e: *Feel, now: *World, p: *Player, q: V3, yaw_: float, dt: float) -> bool {
    UP   :: 0.50;    // how far above and below the soles is looked, and what a leg can bridge
    DOWN :: 0.45;
    PLANKS :: 0.055;    // how thick a deck is drawn above that
    found := false;
    looks := vlen(q - eye_at) < 45 && !p.limp;
    pace := vlen(.{e.run.x, 0, e.run.z});
    way  := ifx pace > 0.05 then V3.{e.run.x/pace, 0, e.run.z/pace} else V3.{0, 0, -1};
    go   := clamp01(pace/1.6);
    rot  := about(.{0, 1, 0}, -yaw_);

    for side: 0..1 {
        rise := 0.0;
        n := V3.{0, 1, 0};
        if looks {
            along := footstep(e.stride, side, pace);
            s := ifx side then 1.0 else -1.0;
            spot := V3.{s*0.10, 0, -0.06} + way*(along*go);
            from := q + turn(rot, spot) + .{0, UP - 0.9, 0};
            down := V3.{0, -1, 0};
            // The deck is felt for where the ship really is, not where it is drawn.
            if p.ship {
                s := *now.ships[p.ship-1];
                a := seen[p.ship-1].pose;
                from = ship_point(s, unturn(a.rot, from - a.at));
                down = turn(s.rot, unturn(a.rot, down));
            }
            h := ray_all(now, from, down, UP + DOWN);
            if h.yes && h.t > 0.02 {
                rise = UP - h.t;
                if h.ship && h.part >= WALL_ID  rise += PLANKS;    // the ray meets the middle of a wall
                n = h.normal;
                if p.ship  n = turn(seen[p.ship-1].rot, unturn(now.ships[p.ship-1].rot, n));
                if n.y < 0.5  n = .{0, 1, 0};    // the side of something
                found = true;
            }
        }
        ease(*e.floor[side], rise, 18, dt);
        e.floor_n[side] = unit(e.floor_n[side] + (n - e.floor_n[side])*(1 - exp(-14*dt))
            + .{0, 0.0001, 0});
    }
    return found;
}

// Poses someone now, because the rope needs the hand, and draws them later with the rest.
add_person :: (o: Doing, slot: int, grounded: bool) -> V3 {
    at := posed.count;
    if at + BONES*3 > posed.capacity || drawn.count >= drawn.capacity  return o.at;
    posed.count += BONES*3;
    far  := vlen(o.at - eye_at);
    hand := pose_person(*people[o.wear.body], *o, posed.data + at, far < 26);
    list_add(*drawn, Drawn.{o, far, at, slot, grounded});
    return hand;
}

// The clothes remember where they hung. This remembers where their wearer was.
Hung :: struct {
    at:    V3;
    frame: int;
    whose: int;    // which of the four made them
}

hung: [CLOTH_SLOTS] Hung;
picture_number: int;

// Hands the card everyone in view, sorted so that each level of detail is one stretch. Whoever has
// clothes of several of the four is among each of those.
gather_people :: (dt: float) -> int {
    rows := person_rows.data;
    cloth_steps = 1;
    crowds.count = 0;
    first := 0;
    list: [LAYERS_MAX] int = ---;

    for who: 0..people.count-1 {
        n := 0;
        for * p, i: list_view(drawn) {
            if !shows_any(*p.doing.wear, who) || first + n >= LAYERS_MAX  continue;
            q := p.doing.at - eye_at;
            k := dot(q, view_f);
            seen := k > -1.5 && vlen(q - view_f*k) < max(k, 0.0)*1.6 + 2.5;
            if p.far > 14 && !seen  continue;
            j := n;
            while j > 0 && drawn.data[list[j-1]].far > p.far { list[j] = list[j-1]; j -= 1; }
            list[j] = i;
            n += 1;
        }

        g := Crowd.{first = xx first, count = xx n};
        for 0..n-1 {
            d := *drawn.data[list[it]];
            if d.far < 7   g.near  += 1;
            if d.far < 26  g.mid   += 1;
            if d.far < 17  g.close += 1;
            index := first + it;
            to := rows + index*ROWS_EACH;
            body := d.doing.wear.body;
            slot := d.slot;
            if who != body && slot < MOST_PLAYERS
                slot = CLOTH_SLOTS - MOST_PLAYERS*3 + slot*3 + who - ifx who > body then 1 else 0;
            borrow_bones(to, posed.data + d.pose, body, who);
            to[BONES*3] = .{d.doing.at.x, d.doing.at.y, d.doing.at.z, xx slot};
            write_tints(to + BONES*3 + 1, *d.doing.wear, who);
            wearers[index] = dress(d, index, slot, who, dt);
        }
        list_add(*crowds, g);
        first += n;
    }
    return first;
}

dress :: (d: *Drawn, index: int, slot: int, kind: int, dt: float) -> Wearer {
    h := *hung[slot];
    w: Wearer;
    w.row  = xx index;
    w.slot = xx slot;
    w.kind = xx kind;
    w.at   = d.doing.at;
    w.moved = w.at - h.at;
    if h.frame != picture_number - 1 || h.whose != kind || vlen(w.moved) > 4 { w.fresh = 1; w.moved = .{}; }
    h.at    = w.at;
    h.frame = picture_number;
    h.whose = kind;

    STEP :: 1.0/180;
    whole := clampf(dt, 0.0005, 1.0/30);
    w.steps = xx clamp(cast(int)(whole/STEP + 0.999), 1, 6);    // the same for everybody in a picture
    cloth_steps = w.steps;
    w.step  = whole/w.steps;
    w.wind  = d.doing.wind;
    w.time  = cast(float)round_and_round(clock_now, 600);
    w.floor = ifx d.grounded then -0.9 else -100.0;
    return w;
}

//
// All of it
//

build_scene :: (t: float, dt: float) {
    picture_number += 1;
    moving.count       = 0;
    fittings_wanted_count = 0;
    hull_draw_count    = 0;
    hulls_made         = 0;
    runs.count         = 0;
    far_runs_now.count = 0;
    shadow_runs.count  = 0;
    drawn.count        = 0;
    posed.count        = 0;

    now := *client.now;
    me  := *now.players[client.id];
    see_ships(t);
    at := see_player(client.id, t);
    if designing && (!me.alive || me.helm || !near_desk(now, client.id, desk_now))  designing = false;
    if !me.alive  pack_open = false;
    follow_chest(me);

    place_camera(now, me, at, dt);
    set_lens(1.22 + clamp01(vlen(player_speed(now, me))/70)*0.22);
    see_weather(now, dt);
    see_hurt(me, dt);
    look_along_dot(now, me, dt);
    step_scan(now, me, dt);

    movable = .{};
    if !building && !designing && !pack_open && me.alive && !me.helm && !me.gun && hand_is_empty(me)
        movable = movable_at(now, client.id, player_eye(now, me), look(aim_yaw_now, aim_pitch_now));
    use_now = ifx building || me.chest then Use.{} else use_under_dot(now);
    stream_land(eye_at);
    gather_land(now, at);
    draw_ships(now);
    draw_balls(now, t);
    draw_bags(now, me);
    draw_creatures(now, dt);
    draw_use(now, me);
    if designing  design_draw(*moving);
    if building   draw_spot(now);
    draw_players(now, t, dt);
    wearer_count := gather_people(dt);

    step_effects(now, dt);
    step_breaking(now, dt);
    solid := moving.count;
    draw_walls(*moving);
    draw_puffs(*moving);
    draw_weather(now, dt);
    draw_bubbles(now);
    sort_models(stands.data);
    draw_all(solid, wearer_count);
}
