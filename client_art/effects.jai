//
// Smoke, fire and sparks: what is seen through and soon gone. Only the picture knows of them.
//

Puff :: struct {
    at, vel: V3;
    age, life: float;    // seconds. It is gone when age reaches life
    size, grow: float;   // metres, and metres a second
    color: V3;
    thick: float;
    fire:  bool;
}

PUFFS :: 400;
puffs: [PUFFS] Puff;
puff_next := 0;
puff_dice: u32 = 1;

Ball_Seen :: struct { live, small, bomb: bool; at, vel: V3; }
balls_seen: [MAX_BALLS] Ball_Seen;

chance :: () -> float {    // 0 to 1
    puff_dice += 1;
    return cast(float)(mix32(puff_dice) & 0xffff)/0xffff;
}

scatter :: (k: float) -> V3 {
    return V3.{chance()*2 - 1, chance()*2 - 1, chance()*2 - 1}*k;
}

add_puff :: (p: Puff) {
    puffs[puff_next] = p;
    puff_next = (puff_next + 1) % PUFFS;
}

add_smoke :: (at: V3, vel: V3, size: float, life: float, dark: float) {
    c := V3.{0.62, 0.60, 0.62}*(1 - dark) + V3.{0.10, 0.09, 0.10}*dark;
    add_puff(.{at, vel, 0, life*(0.7 + 0.6*chance()), size*(0.7 + 0.6*chance()), size*0.9, c,
        0.75, false});
}

add_burst :: (at: V3, vel: V3, size: float) {
    for 1..5  add_puff(.{at + scatter(size*0.35), vel + scatter(size*2.5), 0, 0.14 + 0.20*chance(),
        size*(0.35 + 0.4*chance()), size*2.2, .{1, 0.62 + 0.25*chance(), 0.26}, 0.95, true});
}

near_a_ship :: (now: *World, at: V3) -> bool {
    for * s: now.ships  if s.live && vlen(s.pos - at) < s.reach + 2 {
        if parts_probe(s, ship_local(s, at), 1.5) < 1.5  return true;
    }
    return false;
}

step_effects :: (now: *World, dt: float) {
    for * p: puffs  if p.life > 0 {
        p.age += dt;
        if p.age >= p.life { p.life = 0; continue; }
        p.at   += p.vel*dt;
        p.vel  += (wind_at(p.at)*0.6 + .{0, 1.2, 0} - p.vel)*(1 - exp(-1.6*dt));
        p.size += p.grow*dt*(1 - p.age/p.life);
    }

    // A ball leaves a gun in smoke and flame, and ends in fire with black smoke over it.
    for * b, i: now.balls {
        o := *balls_seen[i];
        if b.live && !o.live && b.age < 20 && !b.small && !b.bomb {
            d := unit(b.vel);
            from := b.pos - b.vel*(b.age*DT);
            push := V3.{};
            if b.ship  push = now.ships[b.ship-1].vel;
            add_burst(from + d*0.4, push + d*7, 0.8);
            noise_play(.CANNON, from);
            for 1..7  add_smoke(from + d*(0.3 + chance()), push + d*(2 + 7*chance()) + scatter(0.8),
                0.32, 1.1, 0.1);
        }
        if b.live && !o.live && b.small && b.age < 20  noise_play(.SHOT, b.pos - b.vel*(b.age*DT));
        if !b.live && o.live {
            if o.bomb        noise_play(.BOOM, o.at);
            else if o.small  noise_play(ifx near_a_ship(now, o.at) then .HIT_WOOD else .HIT_EARTH, o.at, 0.55, 1.35);
            else             noise_play(ifx near_a_ship(now, o.at) then .HIT_WOOD else .HIT_EARTH, o.at, 1.5, 0.75);
        }
        if !b.live && o.live && o.bomb {
            if vlen(o.at - eye_at) < 900 {
                for 1..3  add_burst(o.at + scatter(0.9), scatter(3), 2.6);
                for 1..16 add_smoke(o.at + scatter(1.6), scatter(5) + .{0, 3, 0}, 1.1, 3.2, 0.7);
            }
        } else if !b.live && o.live && o.small {
            add_burst(o.at, .{}, 0.18);
            for 1..3  add_smoke(o.at, scatter(0.9) + .{0, 0.6, 0}, 0.09, 0.8, 0.4);
        } else if !b.live && o.live && vlen(o.at - eye_at) < 900 {
            add_burst(o.at, .{}, 1.5);
            for 1..6  add_smoke(o.at + scatter(0.7), scatter(1.4) + .{0, 1, 0}, 0.6, 2.0, 0.85);
        }
        o.* = .{b.live, b.small, b.bomb, ball_place(now, b), b.vel};
    }

    // Each hurt engine leaves its own line of smoke, a dry one coughs, and an overheated gun steams.
    for * s, i: now.ships  if s.live && vlen(s.pos - eye_at) < 1500 {
        for k: 0..s.count-1 {
            p := s.parts[k];
            if p.kind == .ENGINE && !engines_run(s) && abs(s.throttle) > 0.1 && chance() < dt*2.5
                add_smoke(apply(seen[i].pose, part_middle(p)) + scatter(0.2), s.vel*0.9 + .{0, 0.8, 0},
                    0.20, 1.2, 0.25);
            if !part_hurt(p) || p.kind == .WING  continue;
            if chance() > dt*(ifx p.kind == .ENGINE then 14.0 else 5.0)  continue;
            at := apply(seen[i].pose, part_middle(p)) + scatter(0.15);
            add_smoke(at, s.vel*0.85 + .{0, 1.5, 0} + scatter(0.4),
                ifx p.kind == .ENGINE then 0.42 else 0.22, 2.6, 0.8);
        }
    }
    for * p: now.players  if p.live && p.gun && p.jammed && chance() < dt*16 {
        g := gun_of(now, p);
        if !g  continue;
        s := *now.ships[p.ship-1];
        at := gun_muzzle(s, g.*, gun_dir(s, g.*, p.yaw, p.pitch));
        add_smoke(at + scatter(0.08), s.vel + .{0, 1.8, 0}, 0.14, 1.0, 0);
    }
}

draw_puffs :: (m: *Mesh) {
    for * p: puffs  if p.life > 0 {
        k := p.age/p.life;
        a := p.thick*(1 - k*k)*min(1.0, p.age*12 + 0.3);
        if vlen(p.at - eye_at) < p.size + 0.3 || !in_view(p.at, p.size)  continue;
        c := tone3(p.color, a);
        blob(m, p.at, .{p.size, p.size, p.size}, p.life*40, c, c, 0, 1, 10, 7,
            ifx p.fire then Stuff.FIRE else .SMOKE);
    }
}
