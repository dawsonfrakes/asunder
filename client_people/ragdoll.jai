//
// A limp body: fifteen joints with weight, held together by sticks, that fall and knock against
// things. Only the picture knows of them. Where the player is, everybody still agrees on, and the
// joints are drawn after that place. person.jai turns the joints into bones.
//

DOLL :: 15;
DOLL_PELVIS :: 0;
DOLL_CHEST  :: 1;
DOLL_HEAD   :: 2;
DOLL_ARM    :: 3;     // shoulder, elbow, hand: the left of each, then the right
DOLL_LEG    :: 9;     // hip, knee, foot

DOLL_BONE :: int.[PELVIS, CHEST, HEAD, UPPERARM, UPPERARM + 1, FOREARM, FOREARM + 1, HAND, HAND + 1,
    THIGH, THIGH + 1, SHIN, SHIN + 1, FOOT, FOOT + 1];
DOLL_FAT  :: float.[0.13, 0.15, 0.13, 0.08, 0.08, 0.06, 0.06, 0.06, 0.06, 0.09, 0.09, 0.07, 0.07,
    0.08, 0.08];

Doll :: struct {
    live: bool;
    p, was: [DOLL] V3;    // in the world, now and one step ago
    left: float;          // time not stepped yet
}

dolls: [MOST_PLAYERS] Doll;

// The sticks. `least` is how near the two may come, as a share of how far apart they start.
Stick :: struct { a, b: s8; least: float; }
STICKS :: Stick.[
    .{0, 1, 1},   .{1, 2, 1},                                   // the back and the neck
    .{1, 3, 1},   .{1, 4, 1},   .{3, 4, 1},                     // shoulders
    .{0, 9, 1},   .{0, 10, 1},  .{9, 10, 1},                    // hips
    .{0, 3, 1},   .{0, 4, 1},   .{1, 9, 1},   .{1, 10, 1},      // the trunk keeps its shape
    .{2, 3, 0.8}, .{2, 4, 0.8}, .{0, 2, 0.85},                  // the head stays upright
    .{3, 5, 1},   .{4, 6, 1},   .{5, 7, 1},   .{6, 8, 1},       // arms
    .{9, 11, 1},  .{10, 12, 1}, .{11, 13, 1}, .{12, 14, 1},     // legs
    .{3, 7, 0.4}, .{4, 8, 0.4}, .{9, 13, 0.45}, .{10, 14, 0.45},    // elbows and knees fold so far
    .{1, 11, 0.55}, .{1, 12, 0.55},                             // and thighs
];

doll_rest :: (kit: *Person_Head, i: int) -> V3 {
    r := *kit.rest[DOLL_BONE[i]];
    return .{r.x, r.y - 0.9, r.z};
}

step_doll :: (d: *Doll, now: *World, p: *Player, kit: *Person_Head, at: V3, yaw: float, dt: float) {
    STEP_TIME :: 1.0/120;
    speed := player_speed(now, p);

    if !d.live || vlen(d.p[0] - at) > 4 {
        d.live = true;
        d.left = 0;
        r := about(.{0, 1, 0}, -yaw);
        for 0..DOLL-1 {
            q := doll_rest(kit, it);
            d.p[it] = at + turn(r, q);
            // It starts to topple forward, each side a little differently.
            push := turn(r, V3.{0.4*sign(q.x), 0, -1.6})*(q.y + 0.9);
            d.was[it] = d.p[it] - (speed + push)*STEP_TIME;
        }
    }

    carry := frame_speed(now, p.ship, at);    // a deck takes the body along
    near: Near = ---;
    near.count = 0;
    gather_solids(now, at, 2.5, *near);

    d.left = min(d.left + dt, 0.05);
    while d.left >= STEP_TIME {
        d.left -= STEP_TIME;

        // To where the player is. That moves the whole, so it adds no speed.
        to := at - V3.{0, ifx p.grounded then 0.62 else 0.0, 0};
        off := to - d.p[0];
        move := V3.{off.x, 0, off.z}*0.10;
        if abs(off.y) > 0.35  move.y = off.y*0.10;
        move += carry*STEP_TIME;

        for 0..DOLL-1 {
            v := (d.p[it] - d.was[it])*0.994;
            d.was[it] = d.p[it] + move;
            d.p[it]  += move + v - .{0, GRAVITY*STEP_TIME*STEP_TIME, 0};
        }

        for round: 1..6 {
            for s: STICKS {
                a := doll_rest(kit, s.a);
                b := doll_rest(kit, s.b);
                full := vlen(b - a);
                g := d.p[s.b] - d.p[s.a];
                l := max(vlen(g), 0.0001);
                want := clampf(l, full*s.least, full);
                g *= (l - want)/l*0.5;
                d.p[s.a] += g;
                d.p[s.b] -= g;
            }
            doll_joints(d);
        }
        for 0..DOLL-1  doll_touch(d, it, now, *near, carry*STEP_TIME);
    }
}

// Knees only bend forward, and elbows back.
doll_joints :: (d: *Doll) {
    across := unit(d.p[DOLL_LEG + 1] - d.p[DOLL_LEG]);
    front  := unit(cross(d.p[DOLL_CHEST] - d.p[DOLL_PELVIS], across));
    for side: 0..1  for leg: 0..1 {
        first := ifx leg then DOLL_LEG else DOLL_ARM;
        a := d.p[first + side];
        b := *d.p[first + 2 + side];
        c := d.p[first + 4 + side];
        way  := ifx leg then front else front*-1;
        bent := dot(b.* - (a + c)*0.5, way);
        if bent >= 0.01  continue;
        fix := way*((0.01 - bent)*0.5);
        b.* += fix;
        d.p[first + side]     -= fix*0.5;
        d.p[first + 4 + side] -= fix*0.5;
    }
}

doll_touch :: (d: *Doll, i: int, now: *World, near: *Near, carry: V3) {
    r := DOLL_FAT[i];
    hit :: (d: *Doll, i: int, r: float, carry: V3, far: float, n: V3) {
        if far < r {
            d.p[i] += n*min(r - far, 0.25);
            v := d.p[i] - d.was[i] - carry;
            v  = (v - n*dot(v, n))*0.90;    // it slides on, slower, and does not spring back
            d.was[i] = d.p[i] - v - carry;
        }
    }
    far, n := land_probe(*land, d.p[i]);
    hit(d, i, r, carry, far, n);
    for 0..near.count-1 {
        s := near.list[it];
        g := d.p[i] - s.mid;
        if dot(g, g) > (s.size + r)*(s.size + r)  continue;
        far2, m := solid_probe(s, d.p[i]);
        hit(d, i, r, carry, far2, m);
    }
    for * s: now.ships  if s.live && vlen(s.pos - d.p[i]) < s.reach + 1 {
        far2, m := parts_probe(s, ship_local(s, d.p[i]), r);
        hit(d, i, r, carry, far2, turn(s.rot, m));
    }
}

// Puts the joints in place of the pose, or part of the way there while the body gets up.
BONE_FROM: [CAPE] s8;    // made by make_tables()

bone_parents :: () -> [CAPE] s8 {
    from: [CAPE] s8;
    from[SPINE] = PELVIS;
    from[CHEST] = SPINE;
    from[NECK]  = CHEST;
    from[HEAD]  = NECK;
    for 0..1 {
        from[LID + it]      = HEAD;
        from[EYES + it]     = HEAD;
        from[CLAVICLE + it] = CHEST;
        from[UPPERARM + it] = xx (CLAVICLE + it);
        from[FOREARM + it]  = xx (UPPERARM + it);
        from[HAND + it]     = xx (FOREARM + it);
        from[THIGH + it]    = PELVIS;
        from[SHIN + it]     = xx (THIGH + it);
        from[FOOT + it]     = xx (SHIN + it);
        from[TOE + it]      = xx (FOOT + it);
    }
    for f: 0..4  for k: 0..2  for side: 0..1
        from[FINGERS + f*6 + k*2 + side] = xx (ifx k then FINGERS + f*6 + (k-1)*2 + side
            else HAND + side);
    return from;
}

// R and P are in the space of o, which comes to lie along the world.
doll_bones :: (kit: *Person_Head, d: *Doll, k: float, o: *Stance, R: *[BONES] Quaternion,
    P: *[BONES] V3) {

    way  :: (d: *Doll, a: int, b: int) -> V3 { return unit(d.p[b] - d.p[a]); }
    away :: (kit: *Person_Head, a: int, b: int) -> V3 { return unit(joint(kit, b) - joint(kit, a)); }

    hips  := aim(away(kit, PELVIS, CHEST), away(kit, THIGH, THIGH + 1), way(d, 0, 1), way(d, 9, 10));
    chest := aim(away(kit, PELVIS, CHEST), away(kit, UPPERARM, UPPERARM + 1), way(d, 0, 1), way(d, 3, 4));
    head  := aim(away(kit, CHEST, HEAD), away(kit, UPPERARM, UPPERARM + 1), way(d, 1, 2), way(d, 3, 4));
    front := turn(hips, .{0, 0, -1});

    from := BONE_FROM;
    new: [CAPE] Quaternion = ---;
    for 0..CAPE-1  new[it] = chest;
    new[ROOT]   = hips;
    new[PELVIS] = hips;
    new[SPINE]  = blend_of(hips, chest, 0.5);
    new[NECK]   = blend_of(chest, head, 0.5);
    new[HEAD]   = head;
    for side: 0..1 {
        new[LID + side]  = head;
        new[EYES + side] = head;
        ahead := V3.{0, 0, -1};
        back  := V3.{0, 0, 1};
        a := DOLL_ARM + side;
        l := DOLL_LEG + side;
        up := turn(chest, back);
        new[UPPERARM + side] = aim(away(kit, UPPERARM + side, FOREARM + side), back, way(d, a, a + 2), up);
        new[FOREARM + side]  = aim(away(kit, FOREARM + side, HAND + side), back, way(d, a + 2, a + 4), up);
        new[HAND + side]     = new[FOREARM + side];
        for f: 0..4  for j: 0..2  new[FINGERS + f*6 + j*2 + side] = new[HAND + side];
        new[THIGH + side] = aim(away(kit, THIGH + side, SHIN + side), ahead, way(d, l, l + 2), front);
        new[SHIN + side]  = aim(away(kit, SHIN + side, FOOT + side), ahead, way(d, l + 2, l + 4), front);
        new[FOOT + side]  = qmul(new[SHIN + side], about(.{1, 0, 0}, -0.7));    // toes hang
        new[TOE + side]   = new[FOOT + side];
    }

    middle := apply(o.*, P.*[PELVIS]);
    middle += (d.p[0] - middle)*k;
    for 0..CAPE-1  R.*[it] = blend_of(qmul(o.rot, R.*[it]), new[it], k);
    o.rot = .{0, 0, 0, 1};
    P.*[PELVIS] = middle - o.at;
    for PELVIS+1..CAPE-1 {
        up := from[it];
        P.*[it] = P.*[up] + turn(R.*[up], joint(kit, it) - joint(kit, up));
    }
}

//
// Hanging from a rope: the body swings from the hand, the thighs from the body and the shins from
// the thighs, each a little later than what it hangs from. Only for the eye. The rope itself, and
// where the player is, are walker.jai's.
//

Swing :: struct {
    live: bool;
    vel:  V3;          // of the player, smoothed, to tell what pulls on them
    way:  [3] V3;      // which way the body, the thighs and the shins hang, in the world
    pace: [3] V3;
    load: float;       // 0 is what they weigh at rest
    load_pace:  float;
    twist: float;      // about the rope
    twist_pace: float;
}

SWING_RATE  :: float.[7.5, 7.0, 8.0];       // how quickly each comes round, in radians a second
SWING_CALM  :: float.[0.50, 0.32, 0.28];    // 1 would stop it without overshooting
LOAD_RATE   :: 11.0;
TWIST_RATE  :: 3.2;
TWIST_CALM  :: 0.16;
TWIST_MOST  :: 0.55;
AIR_ON_BODY :: 0.55;    // how much the wind of the flight pushes, a second
SWING_MOST  :: float.[0.55, 0.60, 0.75];    // radians from the rope, the body and the thighs
PULL_MOST   :: 28.0;    // a sudden stop throws the limbs about no harder than this

// The direction, brought to within `most` radians of another.
within :: (v: V3, of: V3, most: float) -> V3 {
    k := dot(v, of);
    if k >= cos(most)  return v;
    side := v - of*k;
    l := vlen(side);
    if l < 0.001  return of;
    return of*cos(most) + side*(sin(most)/l);
}

// rope: which way it leads from the player
step_swing :: (s: *Swing, now: *World, p: *Player, rope: V3, yaw: float, dt: float) {
    speed := player_speed(now, p);
    down  := V3.{0, -1, 0};
    if !s.live {
        s.* = .{live = true, vel = speed};
        for * s.way  it.* = down;
    }

    SMOOTH :: 14.0;
    change := (speed - s.vel)*SMOOTH;
    s.vel += (speed - s.vel)*(1 - exp(-SMOOTH*dt));
    l := vlen(change);
    if l > PULL_MOST  change *= PULL_MOST/l;

    // What a weight in the hand would feel
    pull := down*GRAVITY - change - speed*AIR_ON_BODY;
    hard := vlen(pull);

    step := min(dt, 0.03);
    want := ifx hard > 2 then pull*(1/hard) else s.way[0];
    for 0..2 {
        rate := SWING_RATE[it];
        s.pace[it] += ((want - s.way[it])*(rate*rate) - s.pace[it]*(2*SWING_CALM[it]*rate))*step;
        next := unit(s.way[it] + s.pace[it]*step);
        // from the rope while it holds, and one from the other
        of := ifx it then s.way[it-1] else ifx p.hook == .HELD then rope*-1 else next;
        kept := within(next, of, SWING_MOST[it]);
        if dot(kept, next) < 0.99999  s.pace[it] *= 0.6;    // at the end of what the joint allows
        next = kept;
        s.pace[it] -= next*dot(s.pace[it], next);
        s.way[it] = next;
        want = unit(next*0.6 + want*0.4);    // from what it hangs on, and by its own weight
    }

    want_load := clampf(hard/GRAVITY - 1, -1, 1.5);
    s.load_pace += ((want_load - s.load)*(LOAD_RATE*LOAD_RATE) - s.load_pace*(0.7*LOAD_RATE))*step;
    s.load = clampf(s.load + s.load_pace*step, -1.2, 1.8);

    // One hand holds, off the middle, so that every tug from the side turns them.
    side := change.x*cos(yaw) + change.z*sin(yaw);
    s.twist_pace += (side*0.16 - s.twist*(TWIST_RATE*TWIST_RATE)
        - s.twist_pace*(2*TWIST_CALM*TWIST_RATE))*step;
    s.twist = clampf(s.twist + s.twist_pace*step, -TWIST_MOST, TWIST_MOST);
}
