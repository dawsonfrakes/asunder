//
// How bees and mantas look, and what is heard of them
//

BEE_WING_AT :: V3.{0.14, 0.14, -0.14};
CREATURE_BLUE :: V3.{0.25, 0.62, 1.00};
CREATURE_RED  :: V3.{1.00, 0.16, 0.08};

Creature_Seen :: struct {
    live:  bool;
    hp:    float;
    at:    V3;
    yaw, pitch, bank: float;
    red:   float;    // from 0 to 1
    beat:  float;    // of its wings, in turns
    cried: float;    // seconds until it may be heard again
}

creatures_seen: [CREATURES] Creature_Seen;

draw_creatures :: (now: *World, dt: float) {
    for * c, i: now.creatures {
        s    := *creatures_seen[i];
        kind := creature_kind(i);
        if !c.live { s.live = false; continue; }

        if c.hp <= 0 {
            if s.live && s.hp > 0 && vlen(s.at - eye_at) < 400 {
                size := ifx kind == .BEE then 0.35 else 1.1;
                add_burst(s.at, .{}, size);
                for 1..6  add_smoke(s.at + scatter(size), scatter(1.5) + .{0, 1, 0}, size*0.6, 1.8, 0.2);
                noise_play(.THUD, s.at, 1.3, 0.8);
            }
            s.hp   = 0;
            s.live = false;
            continue;
        }
        if !s.live {
            s.* = .{live = true, hp = c.hp, at = c.pos, yaw = atan2(c.vel.x, -c.vel.z), red = ifx c.angry then 1.0 else 0.0};
        }
        if c.hp < s.hp  for 1..3  add_smoke(s.at, scatter(1.2) + .{0, 0.6, 0}, 0.12, 0.7, 0.3);
        s.hp = c.hp;

        s.at += c.vel*dt;
        s.at += (c.pos - s.at)*(1 - exp(-9*dt));
        ease(*s.red, ifx c.angry then 1.0 else 0.0, 7, dt);
        pace := vlen(c.vel);
        if vlen(.{c.vel.x, 0, c.vel.z}) > 0.4 {
            off := wrap(atan2(c.vel.x, -c.vel.z) - s.yaw);
            s.yaw = wrap(s.yaw + off*(1 - exp(-5*dt)));
            ease(*s.bank, clampf(-off*1.3, -0.8, 0.8), 4, dt);
        }
        ease(*s.pitch, ifx pace > 0.5 then clampf(asin(clampf(c.vel.y/pace, -1, 1)), -0.9, 0.9)*0.8 else 0.0, 4, dt);
        s.beat  += dt*(ifx kind == .BEE then 19.0 else 0.35 + pace*0.035);
        s.cried -= dt;
        if s.beat > 1000  s.beat -= 1000;

        far := vlen(s.at - eye_at);
        if kind == .BEE && far < 60
            noise_loop_at(4000 + i, .BUZZ, s.at, 1 + s.red*0.8, 1 + s.red*0.35 + pace*0.01);
        if kind == .MANTA && far < 260 && s.cried <= 0 {
            if s.cried > -1  noise_play(.MANTA_CALL, s.at, ifx c.angry then 1.6 else 0.7, ifx c.angry then 1.25 else 0.85);
            s.cried = (ifx c.angry then 3.0 else 12.0)*(0.7 + chance());
        }

        if far > 420 || !in_view(s.at, 4) || (kind == .BEE && far > 200)  continue;
        rot  := qmul(about(.{0, 1, 0}, -s.yaw), qmul(about(.{1, 0, 0}, s.pitch), about(.{0, 0, 1}, s.bank)));
        pose := Stance.{s.at, rot};
        lit  := between3(CREATURE_BLUE, CREATURE_RED, s.red);
        glow := tone(lit.x, lit.y, lit.z, 0.9);
        if kind == .BEE  bee_mesh(*moving, pose, s, glow, ifx far < 25 then FINE else COARSE);
        else             manta_mesh(*moving, pose, s, glow, ifx far < 60 then FINE else COARSE);
    }
}

recolor :: (m: *Mesh, from: int, c: u32) {
    for from..m.count-1  m.data[it].c = c;
}

bee_mesh :: (m: *Mesh, o: Stance, s: *Creature_Seen, glow: u32, lod: int) {
    model_mesh(m, .BEE, lod, o, 1, NO_TINT);
    from := m.count;
    model_mesh(m, .BEE, MOVING, inside_of(o, pivot(.BEE)), 1, NO_TINT);
    recolor(m, from, glow);
    flap := 0.25 + sin(s.beat*TAU)*0.65;
    for 0..1 {
        side := ifx it then -1.0 else 1.0;
        at   := V3.{BEE_WING_AT.x*side, BEE_WING_AT.y, BEE_WING_AT.z};
        model_mesh(m, .BEE_WING, lod, inside_of(o, at, about(.{0, 0, 1}, flap*side)), 1, NO_TINT, it == 1);
    }
}

// Its wings are bent and not turned: the further out, the more, and later.
manta_mesh :: (m: *Mesh, o: Stance, s: *Creature_Seen, glow: u32, lod: int) {
    from := m.count;
    model_mesh(m, .MANTA, lod, .{}, 1, NO_TINT);
    spots := m.count;
    model_mesh(m, .MANTA, MOVING, .{pivot(.MANTA), .{0, 0, 0, 1}}, 1, NO_TINT);
    recolor(m, spots, glow);
    for from..m.count-1 {
        v   := *m.data[it];
        out := abs(v.p.x);
        a   := s.beat*TAU - out*0.55;
        way := ifx v.p.x < 0 then -1.0 else 1.0;
        tilt := out*0.20*sin(a) - out*out*0.055*cos(a);    // how it slopes there
        v.p.y += out*out*0.10*sin(a);
        if v.p.z > 1.0  v.p.x += sin(s.beat*TAU*0.7 - v.p.z*0.6)*(v.p.z - 1)*0.10;    // the tail
        n := unit(V3.{unpack(v.n), unpack(v.n >> 8), unpack(v.n >> 16)} - V3.{tilt*way, 0, 0});
        v.n = (v.n & 0xff00_0000) | (facing(turn(o.rot, n)) & 0x00ff_ffff);
        v.p = apply(o, v.p);
    }
}

//
// The name of whoever is close, above their head
//

NAME_FAR  :: 18.0;    // metres
NAME_FADE :: 4.0;     // of these, over which it goes

draw_names :: (now: *World) {
    z := ui_scale();
    for * p, i: now.players  if p.live && p.alive && i != client.id {
        head := see_player(i, 1) + .{0, eye_height(p) + 0.55, 0};
        way  := head - eye_at;
        far  := vlen(way);
        if far > NAME_FAR || far < 0.3  continue;
        x, y, ok := on_screen(head);
        if !ok  continue;
        d := way*(1/far);
        if ray_all(now, eye_at, d, far - 0.2).yes  continue;    // someone in hiding stays hidden
        k := clamp01((NAME_FAR - far)/NAME_FADE);
        name := called(now, i);
        label(name, floor(screen_w*0.5 + x - wide_of(name, z)*0.5), floor(screen_h*0.5 + y - z*8), z, ink(1, 0.96, 0.88, 0.95*k));
    }
}
