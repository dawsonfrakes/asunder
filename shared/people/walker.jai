// People: walking, standing on moving ships, and the grapple.
// A player aboard a ship is stored in that ship's own space. The ship carries them
// exactly, at any speed and through any lag, instead of physics chasing a moving floor.
EYE        :: 0.68;
EYE_LOW    :: 0.55;    // by how much a crouch lowers it
ROPE_MAX   :: 50.0;    // metres, as the owner wants it since 2026-12-31. It was 80
ROPE_MIN   :: 1.5;
HOOK_SPEED :: 130.0;
REEL_IN    :: 4.5;     // a slow haul. Speed comes from the swing
PAY_OUT    :: 7.0;

WALK       :: 3.8;
RUN        :: 6.2;
SNEAK      :: 2.0;     // crouched
SPRINT_EASE :: 0.065;   // how much of the way between the two each tick covers

// A jump goes up quickly and comes down quicker. Letting go early makes it a hop.
JUMP_SPEED :: 6.8;
JUMP_CUT   :: 26.0;    // pulls down as well while it rises and the key is up
JUMP_FALL  :: 13.0;    // and on the way down, to JUMP_FAST at most
JUMP_FAST  :: 9.0;
JUMP_LATE  :: 7;       // ticks after leaving an edge that a jump still works
JUMP_EARLY :: 8;       // ticks before landing that the key may go down
JUMP_PUSH  :: 11.0;    // how fast you change course in one
AIR_PUSH   :: 26.0;    // the same when falling or flying off a rope
SWAY       :: 12.0;    // the same on a rope

// A jump off the rope: a kick up towards what it hangs on, and a push along the way one already flies
ROPE_KICK  :: 3.5;
ROPE_UP    :: 3.0;
ROPE_BOOST :: 0.25;    // of the speed past what it hangs on
ROPE_MOST  :: 6.0;     // m/s

PLAYER_MASS :: 85.0;
GRIP        :: 48.0;
BRAKE       :: 30.0;
LIMP_SLIDE  :: 6.0;
LIMP_BOUNCE :: 0.30;    // of the speed a limp body lands with
SLIDE       :: 24.0;    // how fast feet change your speed, and how fast they slow you after a swing

// The glider. Nothing drives it: it trades height for speed and back, and loses a little to the air.
GLIDE_SINK  :: 0.12;      // how steeply it comes down when left alone, in radians: 1 metre in 8
GLIDE_DIVE  :: 0.95;
GLIDE_CLIMB :: 0.50;
GLIDE_DRAG  :: 0.0104;    // with that slope, 14 m/s
GLIDE_STALL :: 6.0;       // m/s, below which the nose drops
GLIDE_TURN  :: 1.3;       // radians a second

TURN      :: 11.0;    // how fast the body comes round, in radians a second
SAFE_FALL :: 21.0;
LIMP_MOST :: 100.0;    // ticks on the ground after the worst fall

// With the climbing key held, hands and feet hold on to whatever is near: a cliff, the underside of
// an island, a trunk, a hull or a deck. The keys then lead along that surface, and no wind shoves.
CLIMB       :: 2.2;
CLIMB_FAST  :: 3.3;
CLIMB_REACH :: 0.42;    // from the skin of the body
CLIMB_GRIP  :: 30.0;    // m/s each second. A long fall takes time to stop
CLIMB_LEAP  :: 5.0;     // off it, with the jump key
CLIMB_REST  :: 18;      // ticks after a leap

Hold :: struct {
    yes:  bool;
    n:    Vector3;
    gap:  float;    // from the skin
    deep: float;    // from the middle of the body, along n
    ship: u8;
}

// The nearest thing to hold. standing: then the floor is not left for a wall before it is touched.
find_hold :: (w: *World, at: Vector3, standing: bool, near: *Near) -> Hold {
    r: Hold;
    best := 1000.0;
    all  := BODY_R + CLIMB_REACH;
    for ball: -1..1 {
        c := at + .{0, BODY_H*ball, 0};
        gap := all;
        n: Vector3;
        on: u8;
        weigh :: (gap: *float, n: *Vector3, on: *u8, all: float, standing: bool, d: float, m: Vector3, ship: u8) {
            wall := m.y < 0.75;
            if d < all && !(standing && wall && d > BODY_R + 0.10) {
                score := d + ifx wall then 0.0 else 0.25;
                if score < gap.* + ifx n.y < 0.75 then 0.0 else 0.25 { gap.* = d; n.* = m; on.* = ship; }
            }
        }
        for * s, k: w.ships  if is_solid(s) && vlen(s.pos - c) < s.reach + 1.5 {
            d, m := parts_probe(s, ship_local(s, c), all);
            weigh(*gap, *n, *on, all, standing, d, turn(s.rot, m), xx (k + 1));
        }
        for * s: land.shards {
            g := c - s.center;
            if g.x*g.x + g.z*g.z > s.radius*s.radius*3.3  continue;
            touch: Touch;
            ground_touch(s, c, all, *touch);
            if touch.yes  weigh(*gap, *n, *on, all, standing, all - touch.deep, touch.normal, 0);
        }
        for 0..near.count-1 {
            s := near.list[it];
            if vlen(c - s.mid) > s.size + all  continue;
            d, m := solid_probe(s, c);
            weigh(*gap, *n, *on, all, standing, d, m, 0);
        }
        if gap >= all  continue;
        r.yes = true;
        r.n += n*((all - gap)*(all - gap) + 0.0001);
        if gap < best { best = gap; r.ship = on; r.deep = gap + dot(at - c, n); }
    }
    if r.yes { r.n = unit(r.n); r.gap = best - BODY_R; }
    return r;
}

// Forward is up a wall that is faced, down one behind the back, and ahead on a floor or a ceiling.
climb_way :: (n: Vector3, f: Vector3, r: Vector3, ahead: float, side: float) -> Vector3 {
    flat :: (v: Vector3, n: Vector3) -> Vector3 { return v - n*dot(v, n); }
    into := clampf(-(f.x*n.x + f.z*n.z), -1, 1);
    go   := flat(f, n) + flat(.{0, 1, 0}, n)*(into*1.5);
    if vlen(go) < 0.05  go = flat(.{0, 1, 0}, n);
    v := unit(go)*ahead + flat(r, n)*side;
    l := vlen(v);
    return ifx l > 1 then v*(1/l) else v;
}

player_ship :: (w: *World, p: *Player) -> *Ship {
    if !p.ship  return null;
    s := *w.ships[p.ship-1];
    return ifx s.live then s else null;
}

player_place :: (w: *World, p: *Player) -> Vector3 {
    s := player_ship(w, p);
    return ifx s then ship_point(s, p.pos) else p.pos;
}

player_speed :: (w: *World, p: *Player) -> Vector3 {
    s := player_ship(w, p);
    if !s  return p.vel;
    return turn(s.rot, p.vel) + ship_velocity(s, ship_point(s, p.pos));
}

eye_height :: (p: *Player) -> float { return ifx p.low then EYE - EYE_LOW else EYE; }
player_eye :: (w: *World, p: *Player) -> Vector3 { return player_place(w, p) + .{0, eye_height(p), 0}; }

hook_place :: (w: *World, p: *Player) -> Vector3 {
    if p.hook_beast  return w.creatures[p.hook_beast-1].pos + p.hook_pos;
    return ifx p.hook_ship then ship_point(*w.ships[p.hook_ship-1], p.hook_pos) else p.hook_pos;
}

// How fast the thing goes that the hook sits on
hook_speed :: (w: *World, p: *Player) -> Vector3 {
    if p.hook_beast  return w.creatures[p.hook_beast-1].vel;
    return frame_speed(w, p.hook_ship, hook_place(w, p));
}

// Whether what the hook sits on is still there
hook_lost :: (w: *World, p: *Player) -> bool {
    if p.hook_ship && !w.ships[p.hook_ship-1].live  return true;
    if !p.hook_beast  return false;
    c := *w.creatures[p.hook_beast-1];
    return !c.live || c.hp <= 0 || (p.bends > 0 && vlen(hook_place(w, p) - p.bend[0]) > ROPE_MAX);
}

rope_pivot :: (w: *World, p: *Player) -> Vector3 {
    return ifx p.bends > 0 then p.bend[p.bends-1] else hook_place(w, p);
}

rope_drop :: (p: *Player) {
    p.hook = .NONE;
    p.hook_ship = 0;
    p.hook_yard = 0;
    p.hook_beast = 0;
    p.bends = 0;
    p.rope = 0;
}

owned_ship :: (w: *World, i: int) -> int {
    for s, k: w.ships  if s.live && s.owner == i + 1  return k;
    return -1;
}

// After dying: at one's respawn anchor, or else at the spawn tower nearest to where it happened, and
// never at the shipyard. New people start in the middle of the home island.
spawn_player :: (w: *World, i: int) {
    p := *w.players[i];
    was := p.*;
    fell := player_place(w, p);
    p.* = .{};

    p.live = true;
    p.alive = true;
    p.hp = 100;
    p.stock = was.stock;
    p.kept  = was.kept;
    p.back  = was.back;
    p.order = was.order;
    p.asked = was.asked;
    p.ghost = was.ghost;
    p.god   = was.god;
    p.held = was.held;
    p.tool = was.tool;
    p.look = was.look;
    p.plans = was.plans;
    p.finds = was.finds;
    p.knowledge = was.knowledge;
    p.opened = was.opened;
    p.rounds = ifx was.live then was.rounds else ROUNDS;
    p.yaw = was.yaw;
    p.face = was.yaw;

    on, part := anchor_of(w, i);
    if on >= 0 {
        a := w.ships[on].parts[part];
        p.ship = xx (on + 1);
        p.pos  = part_at(a) + turn(part_turn(a), .{0, PARTS[a.kind].half.y*2 + 0.95, 0});
        return;
    }

    if was.live { p.pos = tower_stand(nearest_tower(fell), i); return; }

    x := cast(float)(i%6)*2 - 5;
    z := cast(float)(i/6%6)*2;    // side by side, and those who come later among them
    s := *land.shards[0];

    inside, top, bottom := shard_heights(s, x, z);
    p.pos = s.center + .{x, top + 1.2, z};
}

helm_stand :: (s: *Ship) -> Vector3 {
    h := s.parts[s.helm];
    return part_at(h) + turn(part_turn(h), .{0, 0.9, 0.85});
}

leave_helm :: (w: *World, p: *Player) {
    if p.helm {
        s := *w.ships[p.helm-1];
        s.pilot = 0;
        s.steer = 0;    // the lever for the height stays where it was put, like the throttle
        if s.dock  s.lift = 0;
    }

    p.helm = 0;
}

// The lever stays where it is let go. On its way through the middle it stops there, where the ship
// holds its height, until the key is pressed anew.
LEVER :: 1.1;    // of its way up or down, each second

lift_step :: (s: *Ship, in: Input, down: Button) {
    KEYS :: Button.JUMP | .SINK;
    want := 0.0;
    if in.buttons & .JUMP  want += 1;
    if in.buttons & .SINK  want -= 1;
    if !want {
        if abs(s.lift) < 0.05  s.lift = 0;
        return;
    }
    if !s.lift && !(down & KEYS)  return;
    to := clampf(s.lift + want*LEVER*DT, -1, 1);
    s.lift = ifx to*s.lift < 0 then 0.0 else to;
}

remove_player :: (w: *World, i: int) {
    p := *w.players[i];
    if p.helm {    // a lost pilot must not leave a runaway
        w.ships[p.helm-1].throttle = 0;
        w.ships[p.helm-1].lift     = 0;
    }

    leave_helm(w, p);
    p.* = .{};
}

Emote :: enum u8 { NONE; WAVE; POINT; CHEER; DANCE; SIT; SALUTE; CLAP; SHRUG; RALLY; }

EMOTES :: 10;

// A gesture goes on until the person does anything else.
emote_step :: (p: *Player, in: Input, down: Button) {
    BUSY :: Button.JUMP | .MEND | .HOOK | .REEL | .PLACE | .SALVAGE | .AIM | .THROW | .LIMP
        | .SHOOT | .RELOAD | .SCAN | .BANDAGE | .EAT | .CLIMB | .USE | .SINK;
    busy := in.buttons & BUSY != 0 || in.side || in.forward || p.limp || p.glide || p.climb
        || p.helm || p.gun || p.hook != .NONE || !p.grounded;
    if busy  p.emote = .NONE;
    if down & .EMOTE && !busy && in.part > 0 && in.part < EMOTES  p.emote = xx in.part;
}

player_controls :: (w: *World, i: int, in: Input, server: bool) {
    p := *w.players[i];
    p.yaw = in.yaw;
    p.pitch = clampf(in.pitch, -1.55, 1.55);

    down := in.buttons & ~p.held;
    p.used = false;

    if !p.alive {
        p.dead_for += 1;
        if p.dead_for > 300 || (p.dead_for > 45 && down & .RESPAWN)  spawn_player(w, i);
        return;
    }

    if p.hurt_for > 0  p.hurt_for -= 1;
    p.tool = xx min(cast(int)in.tool, TOOLS);
    emote_step(p, in, down);
    if server {
        craft_step(p, in, down);
        if down & .FILL  fill_tank(p, player_ship(w, p));
        if down & .WEAR { if in.turn  keep(p, in.turn - 1, in.part);  else  wear(p, in.part); }
        keep_follow(p);
        if down & .LEARN { if in.part < FIRST_PLAN  open_kind(p, in.part);  else  learn(p, in.part); }
        scan_step(w, i, in);
        if down & .INVITE invite(w, i, in.part);
        if down & .DROP { what, count := goods_order(in);  drop_stuff(w, p, what, count); }
    }
    if down & .TAKE {    // a count of 0 is all of it
        what, count := goods_order(in);
        take_from_chest(w, p, what, server, ifx count && what != TAKE_ALL then count else 30000);
    }
    if down & .PUT { what, count := goods_order(in);  put_in_chest(w, p, what, count, server); }
    if p.chest && down & .USE { p.chest = 0; p.used = true; }

    if p.ship && !w.ships[p.ship-1].live {
        p.pos = .{p.pos.x, p.pos.y, p.pos.z} + w.ships[p.ship-1].pos;
        p.vel = w.ships[p.ship-1].vel;
        p.ship = 0;
        p.helm = 0;
        p.gun = 0;
    }

    if hook_lost(w, p)  rope_drop(p);

    if p.helm {
        s := *w.ships[p.helm-1];

        if s.helm < 0 || s.pilot != i + 1 || down & .USE {
            if s.pilot == i + 1  leave_helm(w, p);
            else  p.helm = 0;

            p.used = true;
        } else {
            s.steer = toward(s.steer, in.side/127.0, 3.0*DT);
            s.throttle = clampf(s.throttle + in.forward/127.0*0.7*DT, -0.35, 1);

            if !in.forward && abs(s.throttle) < 0.04  s.throttle = 0;
            lift_step(s, in, down);

            return;
        }
    }

    if p.reload > 0  p.reload -= 1;
    if p.shot_wait   p.shot_wait -= 1;
    if p.heat > 0    p.heat -= 1;
    if p.heat < GUN_HOT*3/10  p.jammed = false;

    if p.gun {
        g := gun_of(w, p);

        if !g || down & .USE {
            p.gun = 0;
            p.used = true;
        } else {
            ready := !p.reload && !p.jammed && p.stock[CANNONBALLS] > 0;
            if in.buttons & .HOOK && ready  gun_fire(w, i, g.*);
            return;
        }
    }

    if down & .USE && !p.used { use_step(w, i, server); if p.helm || p.gun  return; }

    if down & .LIMP {
        if p.limp  get_up(p);
        else { p.limp = 255; p.loose = true; rope_drop(p); }
    }

    if down & (.HOOK | .THROW) {
        held := p.hook != .NONE;
        if held  rope_drop(p);

        if !held || down & .THROW {
            p.hook = .FLYING;
            get_up(p);    // a rope pulls anyone to their feet
            p.hook_ship = 0;
            p.hook_yard = 0;
            p.hook_beast = 0;
            p.bends = 0;
            p.hook_pos = player_eye(w, p);
            p.hook_vel = look(p.yaw, p.pitch)*HOOK_SPEED + player_speed(w, p);
            p.rope = 0;
        }
    }

    pistol_step(w, i, in, down);
    bomb_step(w, i, in);
    if server { player_builds(w, i, in, down); heal_step(p, in, down); }
}

get_up :: (p: *Player) {
    p.limp  = 0;
    p.loose = false;
}

player_builds :: (w: *World, i: int, in: Input, down: Button) {
    p := *w.players[i];
    eye := player_eye(w, p);
    d := look(p.yaw, p.pitch);

    if down & .PLACE  place_part(w, i, in);

    if in.buttons & .SALVAGE {
        h := ray_all(w, eye, d, MEND_REACH);

        if dismantle_loose(w, i, ifx h.yes then h.t else MEND_REACH) {
        } else if h.yes && h.prop >= 0 && !at_own_yard(w, i, h.t) {
            salvage(w, p, h);
        } else dismantle(w, i, h);
    } else if in.buttons & .MEND {
        h := ray_all(w, eye, d, MEND_REACH);
        if !h.yes || !h.ship || !mend(*w.ships[h.ship-1], h.part, p)  p.work = 0;
    } else if in.buttons & .USE  grow_step(w, i);
    else p.work = 0;
}

// The hook in flight, winding, and the rope lying over edges. The pull itself is in rope_hold.
rope_step :: (w: *World, p: *Player, in: Input) {
    if p.hook == .FLYING {
        p.hook_vel.y -= 6*DT;
        go := p.hook_vel*DT;
        l := vlen(go);
        h := ray_rope(w, p.hook_pos, go*(1/l), l);

        // The deck underfoot is not a target while the hook is still leaving the hand.
        if h.yes {
            at := p.hook_pos + go*(h.t/l);
            p.hook = .HELD;
            p.hook_ship = h.ship;
            p.hook_yard = h.yard;
            p.hook_beast = h.beast;
            p.bends = 0;

            p.rope = max(ROPE_MIN, vlen(at - player_eye(w, p)));
            p.hook_pos = ifx h.ship then ship_local(*w.ships[h.ship-1], at) else at;
            if h.beast  p.hook_pos = at - w.creatures[h.beast-1].pos;
            p.hook_vel = .{};
        } else {
            p.hook_pos += go;
            if vlen(p.hook_pos - player_eye(w, p)) > ROPE_MAX  rope_drop(p);
        }

        return;
    }

    if p.hook != .HELD  return;
    if hook_lost(w, p) { rope_drop(p); return; }
    if p.hook_yard {
        mid, size := bubble(w, p.hook_yard - 1);
        if !size { rope_drop(p); return; }    // the ship has left, and the bubble with it
    }
    me := player_eye(w, p);
    used := 0.0;
    from := hook_place(w, p);

    for 0..p.bends-1 {
        used += vlen(p.bend[it] - from);
        from = p.bend[it];
    }

    if in.buttons & .REEL  p.rope = max(ROPE_MIN, p.rope - REEL_IN*DT);
    if in.buttons & .PAY  p.rope = min(max(ROPE_MIN, ROPE_MAX - used), p.rope + PAY_OUT*DT);

    if p.bends > 0 {
        back := ifx p.bends > 1 then p.bend[p.bends-2] else hook_place(w, p);
        d := back - me;
        l := vlen(d);

        if l < 0.5 || !rope_cut(w, me, d*(1/l), l - 0.5).yes {
            p.rope += vlen(p.bend[p.bends-1] - back);
            p.bends -= 1;
        }
    }

    pivot := rope_pivot(w, p);
    d := pivot - me;
    l := vlen(d);

    if p.bends < BENDS && l > 1.5 {
        h := rope_cut(w, me, d*(1/l), l - 0.7);

        if h.yes && h.t > 0.7 {
            at := me + d*(h.t/l) + h.normal*0.3;
            left := p.rope - vlen(pivot - at);

            if left > ROPE_MIN && !(p.bends > 0 && vlen(at - pivot) < 0.7) {
                p.bend[p.bends] = at;
                p.bends += 1;
                p.rope = left;
            }
        }
    }

    // Reeling against a wall must not store up a yank for later.
    l = vlen(rope_pivot(w, p) - me);
    if p.rope < l - 0.8  p.rope = l - 0.8;
}

rope_cut :: (w: *World, o: Vector3, d: Vector3, far: float) -> Ray_Hit {
    // Leaves give way to a rope. Ground, trunks, rock and ruins turn it.
    if far <= 0.4  return .{};
    h := ray_land(w, o + d*0.4, d, far - 0.4, leaves = false);
    if h.yes  h.t += 0.4;
    return h;
}

// Bends the flight toward where the player pushes. Speed from a swing is kept through the turn
// and lost only by pushing against it. From a standstill it goes up to a run.
steer_in_air :: (v: *Vector3, wish: Vector3, top := RUN, push := AIR_PUSH) {
    flat  := Vector3.{v.x, 0, v.z};
    fast  := max(vlen(flat), top);
    d     := unit(wish)*fast - flat;
    speed := vlen(flat);
    if speed > top && dot(wish, flat) >= 0 {
        ahead := flat*(1/speed);
        d -= ahead*dot(d, ahead);    // only turn
    }
    l     := vlen(d);
    step  := push*vlen(wish)*DT;
    flat  += ifx l > step then d*(step/l) else d;

    after := vlen(flat);
    if after > fast  flat *= fast/after;
    v.x = flat.x;
    v.z = flat.z;
}

// A rope only ever pulls. Swings keep their speed, and winding in speeds them up.
// v is relative to base, the velocity of the frame the player is stored in.
rope_hold :: (w: *World, p: *Player, me: Vector3, v: *Vector3, base: Vector3,
    winding: bool, server: bool) -> bool {

    if p.hook != .HELD  return false;
    pivot := rope_pivot(w, p);
    ship: *Ship;
    if p.hook_ship  ship = *w.ships[p.hook_ship-1];

    pv := ifx !p.bends then hook_speed(w, p) else Vector3.{};
    rel := v.* + base - pv;
    arm := me - pivot;
    next := arm + rel*DT;
    l := vlen(next);
    if l <= p.rope || l < 0.01  return false;

    now := unit(arm);
    along := dot(rel, now);
    side := vlen(rel - now*along);

    after := (next*(p.rope/l) - arm)*TICKS;

    if !winding && vlen(arm) > p.rope - 0.05 {
        a := vlen(after);
        if a > 0.01 && a < side && a > side*0.9  after *= side/a;
    }

    dv := after - rel;
    m := vlen(dv);
    most := 140.0*DT + max(along, 0.0);
    if m > most  dv *= most/m;

    v.* += dv;
    if ship && ship.live && p.hook_ship != p.ship  ship_push(ship, pivot, dv*-PLAYER_MASS);
    if server && p.hook_beast {    // a client hears of it, and does not reckon it twice
        i := cast(int)p.hook_beast - 1;
        w.creatures[i].vel -= dv*(PLAYER_MASS/CREATURE_RULES[creature_kind(i)].mass);
    }
    return true;
}

// ahead and side are the keys, -1 to 1. It flies where one looks.
glide_air :: (v: *Vector3, yaw: float, ahead: float, side: float) {
    speed := vlen(v.*);
    flat  := vlen(.{v.x, 0, v.z});
    way   := ifx flat > 0.5 then atan2(v.x, -v.z) else yaw;
    climb := atan2(v.y, flat);

    way += clampf(wrap(yaw + side*0.9 - way)*3, -GLIDE_TURN, GLIDE_TURN)*DT;
    goal := -GLIDE_SINK;
    if ahead > 0  goal -= (GLIDE_DIVE - GLIDE_SINK)*ahead;
    else          goal -= (GLIDE_CLIMB + GLIDE_SINK)*ahead;
    grip := clamp01((speed - GLIDE_STALL)/5);
    goal  = goal*grip - 1.25*(1 - grip);
    climb += clampf((goal - climb)*4, -2.2, 2.2)*DT;

    speed = max(0.5, speed - (GRAVITY*sin(climb) + GLIDE_DRAG*speed*speed)*DT);
    v.* = look(way, climb)*speed;
}

CARRIED :: 0.45;    // a second
SHOVED  :: 0.045;

move_player :: (w: *World, p: *Player, in: Input, server: bool) {
    pressed := in.buttons & ~p.held;
    p.held = in.buttons;
    if !p.alive  return;
    if p.ghost { ghost_move(w, p, in); return; }
    if p.helm || p.gun || p.grounded || p.limp || p.hook == .HELD || p.back != GLIDER
        p.glide = false;
    was_climbing := p.climb;
    p.climb = false;
    if p.helm || p.gun  p.low = false;

    if p.helm {
        s := *w.ships[p.helm-1];

        if s.live && s.helm >= 0 {
            p.ship = p.helm;
            p.pos = helm_stand(s);
            p.vel = .{};
            p.grounded = true;
            p.air = 0;
            a := turn(s.rot, turn(part_turn(s.parts[s.helm]), .{0, 0, -1}));
            p.face = atan2(a.x, -a.z);
            if player_place(w, p).y < WORLD_FLOOR  kill(w, p);
            return;
        }

        p.helm = 0;
    }

    if p.gun {
        g := gun_of(w, p);

        if g {
            s := player_ship(w, p);
            p.pos = gun_stand(g.*);
            p.vel = .{};
            p.grounded = true;
            p.air = 0;
            a := turn(s.rot, turn(part_turn(g.*), gun_dir(s, g.*, p.yaw, p.pitch)));
            p.face = atan2(a.x, -a.z);
            if player_place(w, p).y < WORLD_FLOOR  kill(w, p);
            return;
        }

        p.gun = 0;
    }

    b: Walk_State;
    b.ship = p.ship;
    s := player_ship(w, p);

    if s {
        b.p = ship_point(s, p.pos);
        b.v = turn(s.rot, p.vel);
    } else {
        b.ship = 0;
        b.p = p.pos;
        b.v = p.vel;
    }

    f := Vector3.{sin(p.yaw), 0, -cos(p.yaw)};
    r := Vector3.{cos(p.yaw), 0, sin(p.yaw)};

    wish := f*(in.forward/127.0) + r*(in.side/127.0);
    wl := vlen(wish);
    if wl > 1  wish *= 1/wl;
    if p.loose && pressed & .JUMP { get_up(p); pressed &= ~.JUMP; }
    if p.limp {
        if !p.loose  p.limp -= 1;
        wish = .{};
        wl = 0;
        pressed &= ~.JUMP;
    }
    // The key opens and closes it. A press that was meant for the landing still jumps there.
    if pressed & .JUMP && !p.grounded && p.air >= JUMP_LATE && p.hook != .HELD && !p.limp
        && p.back == GLIDER
        p.glide = !p.glide;
    if p.glide  reframe(w, *b, 0);

    if p.climb_wait > 0  p.climb_wait -= 1;
    hold: Hold;
    near: Near = ---;
    near.count = 0;
    // A rope in the hands comes first, unless the key is pressed anew.
    if in.buttons & .CLIMB && !p.limp && !p.climb_wait
        && (p.hook != .HELD || pressed & .CLIMB) {
        gather_solids(w, b.p, BODY_H + BODY_R + 1, *near);
        hold = find_hold(w, b.p, p.grounded && !was_climbing, *near);
        if hold.yes {
            p.climb = true;
            p.glide = false;
            p.leap  = false;
            p.jump_due = 0;
            if p.hook == .HELD  rope_drop(p);
            reframe(w, *b, hold.ship);
            if pressed & .JUMP {
                p.climb = false;
                p.climb_wait = CLIMB_REST;
                if hold.n.y < 0.75 {    // on a floor it is a jump like any other
                    b.v += hold.n*CLIMB_LEAP + Vector3.{0, CLIMB_LEAP*0.8, 0};
                    p.grounded = false;
                    p.air = JUMP_LATE;
                    pressed &= ~.JUMP;
                }
            }
        }
    }

    // Crouched for as long as the key is held on the ground, and until there is room to get up.
    down := cast(bool)(in.buttons & .SINK) && p.air < JUMP_LATE && !p.climb && !p.limp
        && p.hook != .HELD;
    if down  p.low = true;
    else if p.low {
        near.count = 0;
        gather_solids(w, b.p, BODY_H + BODY_R + 1, *near);
        p.low = !can_stand(w, b, *near);
    }
    if p.low  b.top = LOW_TOP;

    fast := cast(bool)(in.buttons & .SPRINT) && wl > 0.1 && !p.low;
    p.sprint += ((ifx fast then 1.0 else 0.0) - p.sprint)*SPRINT_EASE;
    top := ifx p.low then SNEAK else WALK + (RUN - WALK)*p.sprint;

    was := p.grounded;
    jumped := false;
    quick := 1.0;

    // The body turns to where it is going, or to what it is working on. Looking around does not
    // turn it.
    if s  p.face -= s.spin.y*DT;
    to := p.face;
    pull := rope_pivot(w, p) - b.p;

    // not on the way back of a swing
    if p.glide  to = atan2(b.v.x, -b.v.z);
    else if p.climb {
        if abs(hold.n.y) < 0.8  to = atan2(-hold.n.x, hold.n.z);
        else if wl > 0.1        to = atan2(wish.x, -wish.z);
    }
    else if p.emote == .POINT  to = p.yaw;
    else if p.hook == .FLYING || p.shot_wait > 0
        || in.buttons & (.SALVAGE | .MEND | .PLACE | .SHOOT | .SCAN)  to = p.yaw;
    else if in.buttons & .AIM && wl < 0.1 { if abs(wrap(p.yaw - p.face)) > 1.0  to = p.yaw; }
    // the arm reaches that far by itself
    else if wl > 0.1 {
        to = atan2(wish.x, -wish.z);
        quick = 0.35 + 0.65*clamp01(cos(to - p.face));
    } else if was {
        if p.hook == .HELD && vlen(.{pull.x, 0, pull.z}) > 1  to = atan2(pull.x, -pull.z);
    } else if vlen(.{b.v.x, 0, b.v.z}) > 2 && b.v.x*sin(p.face) - b.v.z*cos(p.face) > 0
        to = atan2(b.v.x, -b.v.z);

    p.face = wrap(p.face + clampf(wrap(to - p.face)*0.2, -TURN*DT, TURN*DT));

    // In a wall the wind shoves whoever stands on deck, and carries off whoever leaves it.
    felt: Vector3;
    weather := weather_at(b.p);
    if weather.deep && !p.climb {
        felt = air_at(weather, b.p, w.tick) - frame_speed(w, b.ship, b.p) - b.v;
        if !was  b.v += felt*(CARRIED*DT);
    }

    if p.climb {
        speed := CLIMB + (CLIMB_FAST - CLIMB)*p.sprint;
        goal  := climb_way(hold.n, f, r, dot(wish, f), dot(wish, r))*speed
            - hold.n*clampf(hold.gap*9, 0.15, 3);
        d := goal - b.v;
        l := vlen(d);
        if l > CLIMB_GRIP*DT  d *= CLIMB_GRIP*DT/l;
        b.v += d;
        was = false;
    } else if was {
        goal := wish*top*quick + Vector3.{felt.x, 0, felt.z}*SHOVED;
        flat := Vector3.{b.v.x, 0, b.v.z};
        d := goal - flat;
        l := vlen(d);
        step := (ifx !b.ship && vlen(flat) > RUN + 0.5 then SLIDE
            else ifx vlen(goal) < vlen(flat) then BRAKE else GRIP)*DT;
        if p.limp {
            step = LIMP_SLIDE*DT;
            if !b.ship {
                // Nothing holds it on a slope.
                far, n := land_probe(*land, b.p - .{0, BODY_H + BODY_R, 0});
                if far < 0.4 && n.y > 0.2  b.v += Vector3.{n.x, 0, n.z}*(n.y*GRAVITY*DT);
            }
        }
        if l > step  d *= step/l;

        b.v.x += d.x;
        b.v.z += d.z;
    } else if p.glide {
        glide_air(*b.v, p.yaw, dot(wish, f), dot(wish, r));
        p.leap = false;
    } else {
        if p.hook == .HELD  b.v += wish*(SWAY*DT);
        else if wl > 0.01 && p.leap  steer_in_air(*b.v, wish, top, JUMP_PUSH);
        else if wl > 0.01            steer_in_air(*b.v, wish);
        speed := vlen(b.v);
        b.v -= b.v*min(0.0022*speed*DT, 0.5);
    }

    if pressed & .JUMP  p.jump_due = JUMP_EARLY;
    else if p.jump_due > 0  p.jump_due -= 1;

    if p.jump_due > 0 && p.air < JUMP_LATE && !p.limp {
        b.v.y = max(b.v.y, 0.0) + JUMP_SPEED;
        p.air = JUMP_LATE;
        p.jump_due = 0;
        p.leap = true;
        jumped = true;
    } else if pressed & .JUMP && p.hook == .HELD {
        pivot := rope_pivot(w, p);
        fly   := b.v + frame_speed(w, b.ship, b.p);
        if !p.bends  fly -= hook_speed(w, p);
        fly.y  = max(fly.y, 0.0);    // nobody is thrown down
        speed := vlen(fly);
        if speed > 0.5  b.v += fly*(min(speed*ROPE_BOOST, ROPE_MOST)/speed);
        b.v += unit(pivot - b.p)*ROPE_KICK + .{0, ROPE_UP, 0};
        rope_drop(p);
        p.jump_due = 0;
        jumped = true;
    }

    if !p.glide && !p.climb  b.v.y -= GRAVITY*DT;
    if p.hook == .HELD || p.limp  p.leap = false;
    if p.leap {
        if b.v.y > 0 { if !(in.buttons & .JUMP)  b.v.y -= JUMP_CUT*DT; }
        else if b.v.y > -JUMP_FAST  b.v.y -= JUMP_FALL*DT;
    }

    taut := rope_hold(w, p, b.p + .{0, eye_height(p), 0}, *b.v, frame_speed(w, b.ship, b.p),
        cast(bool)(in.buttons & .REEL), server);

    if taut && b.v.y > 1  was = false;
    near.count = 0;
    gather_solids(w, b.p, vlen(b.v)*DT + BODY_H + BODY_R + 1, *near);

    start := b;
    body_move(w, *b, DT, *near);
    if was && b.blocked && !jumped  body_step_up(w, start, *b, *near);
    body_crowd(w, p, *b);

    if was && !b.ground && !jumped && b.v.y < 2.5 {
        // Keep feet on the ground over a crest or down a step.
        try := b;
        try.shock = 0;

        for 1..3 {
            try.p.y -= 0.14;
            body_collide(w, *try, *near);
            if try.ground  break;
        }

        if try.ground  b = try;
    }

    if b.ground  reframe(w, *b, b.ground_ship);
    else if b.ship {
        k := *w.ships[b.ship-1];
        d := parts_probe(k, ship_local(k, b.p), 3.0);
        if d > 3 || (taut && p.hook_ship != b.ship)  reframe(w, *b, 0);
    }

    if p.limp && b.ground && b.shock > 4 {
        b.v.y  = max(b.v.y, min(b.shock*LIMP_BOUNCE, 6.0));
        jumped = true;
    }

    p.grounded = b.ground && !jumped;

    if p.grounded { p.air = 0; p.leap = false; }
    else if p.air < 1000  p.air += 1;

    p.ship = b.ship;
    if server && p.grounded  w.stood[p - w.players.data] = b.p;

    if b.ship {
        k := *w.ships[b.ship-1];
        p.pos = ship_local(k, b.p);
        p.vel = unturn(k.rot, b.v);
    } else {
        p.pos = b.p;
        p.vel = b.v;
    }

    if b.shock > SAFE_FALL && !p.loose
        p.limp = xx clampf(30 + (b.shock - SAFE_FALL)*7, 30, LIMP_MOST);
    if server && b.shock > SAFE_FALL  harm(w, p, (b.shock - SAFE_FALL)*7, .FALL);
    if server && p.alive && b.p.y < WORLD_FLOOR  kill(w, p);
}

HURT_KEPT :: 60*10;    // ticks for which a fall is still the doing of whoever hurt them before

// All harm to people comes through here. by: number+1 of whoever did it
harm :: (w: *World, p: *Player, amount: float, how: Death, by: u8 = 0) {
    if p.god  return;
    p.hp -= amount;
    if by { p.hurt_by = by; p.hurt_for = HURT_KEPT; }
    if p.hp <= 0  kill(w, p, how, by);
}

kill :: (w: *World, p: *Player, how := Death.STORM, by: u8 = 0) {
    p.death  = how;
    p.killer = ifx !by && (how == .STORM || how == .FALL) && p.hurt_for > 0 then p.hurt_by else by;
    leave_helm(w, p);
    drop_bag(w, p);
    at := player_place(w, p);
    p.ship = 0;
    p.pos = at;
    p.vel = .{};
    p.alive = false;
    p.glide = false;
    p.climb = false;
    p.low = false;
    p.emote = .NONE;
    p.hp = 0;
    p.dead_for = 0;
    p.gun = 0;
    get_up(p);
    rope_drop(p);
}
