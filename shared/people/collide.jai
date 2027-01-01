//
// Bodies against the world.
//
// A body is a standing capsule, tested as three balls. The ground is tested against the
// very triangles that land_art.jai draws, cut off at the rim of the island where the drawing
// is cut off, so what you see is what you bump into. Trees, rocks and ruins are the Solids
// of world.jai, which are likewise the shapes that get drawn.
//

BODY_R   :: 0.4;    // three balls of BODY_R: at the middle, and BODY_H above and below it
BODY_H   :: 0.5;
LOW_TOP  :: -0.1;   // where the top ball is of somebody who crouches: 1.2 m tall, not 1.8
STEP_UP  :: 0.42;   // the highest edge that feet climb without a jump
WALKABLE :: 0.62;   // the least upward part of a normal that still counts as floor
SHOULDER :: 0.34;   // half the room that two people keep between them

Walk_State :: struct {
    p, v:        Vector3;
    ship:        u8;       // the ship whose space the speed is measured in, plus one
    ground:      bool;
    ground_ship: u8;
    shock:       float;    // the hardest knock of this tick, in m/s
    blocked:     bool;     // something too steep to walk on stopped it
    top := BODY_H;         // the height of the top ball
}

Touch :: struct {
    yes:    bool;
    deep:   float = -1000;
    normal: Vector3;
}

nearest_on_triangle :: (p: Vector3, a: Vector3, b: Vector3, c: Vector3) -> Vector3 {
    ab := b - a;
    ac := c - a;

    ap := p - a;
    d1 := dot(ab, ap);
    d2 := dot(ac, ap);
    if d1 <= 0 && d2 <= 0  return a;

    bp := p - b;
    d3 := dot(ab, bp);
    d4 := dot(ac, bp);
    if d3 >= 0 && d4 <= d3  return b;

    vc := d1*d4 - d3*d2;
    if vc <= 0 && d1 >= 0 && d3 <= 0  return a + ab * (d1 / (d1 - d3));

    cp := p - c;
    d5 := dot(ab, cp);
    d6 := dot(ac, cp);
    if d6 >= 0 && d5 <= d6  return c;

    vb := d5*d2 - d1*d6;
    if vb <= 0 && d2 >= 0 && d6 <= 0  return a + ac * (d2 / (d2 - d6));

    va := d3*d6 - d5*d4;
    if va <= 0 && d4 >= d3 && d5 >= d6 {
        return b + (c - b) * ((d4 - d3) / ((d4 - d3) + (d5 - d6)));
    }

    scale := 1 / (va + vb + vc);
    return a + ab * (vb*scale) + ac * (vc*scale);
}

// One island against a ball. Inside the rock the way out is the nearer face.
ground_touch :: (s: *Shard, at: Vector3, r: float, touch: *Touch) {
    q := at - s.center;
    if q.y > s.radius*0.5 + 40 || q.y < -s.depth*1.6 - 40  return;

    inside, top, bottom, tdx, tdz, bdx, bdz := shard_heights(s, q.x, q.z);
    if inside && q.y < top && q.y > bottom {
        up   := 1 / sqrt(1 + tdx*tdx + tdz*tdz);
        down := 1 / sqrt(1 + bdx*bdx + bdz*bdz);

        to_top    := (top - q.y) * up;
        to_bottom := (q.y - bottom) * down;

        touch.yes = true;
        if to_top < to_bottom {
            touch.deep   = r + to_top;
            touch.normal = .{-tdx*up, up, -tdz*up};
        } else {
            touch.deep   = r + to_bottom;
            touch.normal = .{bdx*down, -down, bdz*down};
        }
        return;
    }

    i0 := max(floor_int((q.x - r)/s.cell + CELLS*0.5), 0);
    i1 := min(floor_int((q.x + r)/s.cell + CELLS*0.5), CELLS - 1);
    j0 := max(floor_int((q.z - r)/s.cell + CELLS*0.5), 0);
    j1 := min(floor_int((q.z + r)/s.cell + CELLS*0.5), CELLS - 1);

    for j: j0..j1  for i: i0..i1  for half: 0..1 {
        // The same split of a cell as shard_heights and the drawing.
        ci := int.[i + half, i + 1, i];
        cj := int.[j + half, j,     j + 1];

        tops:    [4] Vector3 = ---;
        bottoms: [4] Vector3 = ---;
        count := cut_at_rim(s, ci, cj, *tops, *bottoms);

        for k: 1..count-2 {
            touch_triangle(q, r, tops[0], tops[k], tops[k+1], touch);
            touch_triangle(q, r, bottoms[0], bottoms[k], bottoms[k+1], touch);
        }
    }
}

// The part of one triangle of the height grid where there is any rock between top and bottom.
cut_at_rim :: (s: *Shard, ci: [3] int, cj: [3] int, tops: *[4] Vector3, bottoms: *[4] Vector3)
    -> count: int {
    x, z, top, bottom: [3] float = ---;
    for 0..2 {
        n := cj[it]*SIDE + ci[it];
        x[it] = (ci[it] - CELLS*0.5) * s.cell;
        z[it] = (cj[it] - CELLS*0.5) * s.cell;
        top[it]    = s.top[n];
        bottom[it] = s.bottom[n];
    }

    count := 0;
    keep :: (tops: *[4] Vector3, bottoms: *[4] Vector3, count: *int, px: float, pz: float, pt: float, pb: float) {
        tops.*[count.*]    = .{px, pt, pz};
        bottoms.*[count.*] = .{px, pb, pz};
        count.* += 1;
    }

    for a: 0..2 {
        b := (a + 1) % 3;
        thick_a := top[a] - bottom[a];
        thick_b := top[b] - bottom[b];

        if thick_a >= 0  keep(tops, bottoms, *count, x[a], z[a], top[a], bottom[a]);
        if (thick_a >= 0) != (thick_b >= 0) {
            t := thick_a / (thick_a - thick_b);
            y := top[a] + (top[b] - top[a])*t;
            keep(tops, bottoms, *count, x[a] + (x[b] - x[a])*t, z[a] + (z[b] - z[a])*t, y, y);
        }
    }
    return count;
}

touch_triangle :: (q: Vector3, r: float, a: Vector3, b: Vector3, c: Vector3, touch: *Touch) {
    away := q - nearest_on_triangle(q, a, b, c);
    l := vlen(away);
    if l >= r || l < 0.0001 || r - l <= touch.deep  return;

    touch.yes    = true;
    touch.deep   = r - l;
    touch.normal = away * (1/l);
}

frame_speed :: (w: *World, ship: u8, at: Vector3) -> Vector3 {
    if !ship  return .{};
    return ship_velocity(*w.ships[ship-1], at);
}

reframe :: (w: *World, b: *Walk_State, ship: u8) {
    if b.ship == ship  return;
    b.v += frame_speed(w, b.ship, b.p) - frame_speed(w, ship, b.p);
    b.ship = ship;
}

body_contact :: (w: *World, b: *Walk_State, n: Vector3, deep: float, on: u8) {
    slip := frame_speed(w, on, b.p) - frame_speed(w, b.ship, b.p);
    into := dot(b.v - slip, n);
    b.shock = max(b.shock, -into);

    if n.y > WALKABLE {
        // On a floor only height gives way, so nobody creeps down a slope.
        b.p.y += deep / n.y;
        if into < 0  b.v.y -= into / n.y;
        b.ground = true;
        b.ground_ship = on;
        return;
    }

    b.p += n * deep;
    if into >= 0  return;

    if n.y > -0.2 && n.y < 0.5  b.blocked = true;
    if b.ground && n.y > 0 {
        // Feet on the floor do not ride up a wall that merely leans.
        flat := Vector3.{n.x, 0, n.z};
        m := dot(flat, flat);
        if m > 0.01 { b.v -= flat * (into / m); return; }
    }
    b.v -= n * into;
}

// Pushes a body out of everything it is in. Returns how deep it still was in the last round.
body_collide :: (w: *World, b: *Walk_State, near: *Near) -> float {
    worst := 0.0;
    for round: 0..5 {
        worst = 0;
        for ball: -1..1 {
            lift := Vector3.{0, min(BODY_H*ball, b.top), 0};    // b.p moves with every push

            for * s, k: w.ships  if is_solid(s) && vlen(s.pos - (b.p + lift)) < s.reach + 1 {
                d, n := parts_probe(s, ship_local(s, (b.p + lift)), BODY_R);
                if d >= BODY_R  continue;
                worst = max(worst, BODY_R - d);
                body_contact(w, b, turn(s.rot, n), BODY_R - d, xx (k+1));
            }

            for * s: land.shards {
                dx := b.p.x - s.center.x;
                dz := b.p.z - s.center.z;
                reach := s.radius * 1.8;
                if dx*dx + dz*dz > reach*reach  continue;

                touch: Touch;
                ground_touch(s, (b.p + lift), BODY_R, *touch);
                if !touch.yes  continue;
                worst = max(worst, touch.deep);
                body_contact(w, b, touch.normal, touch.deep, 0);
            }

            // What stands about on the ground is round and flat on top.
            drum :: (w: *World, b: *Walk_State, lift: Vector3, at: Vector3, r: float, h: float) {
                g := b.p + lift - at;
                l := sqrt(g.x*g.x + g.z*g.z);
                if g.y > -0.4 && g.y < h + BODY_R && l < r + BODY_R {
                    if g.y > h - 0.1  body_contact(w, b, .{0, 1, 0}, h + BODY_R - g.y, 0);
                    else              body_contact(w, b, unit(.{g.x, 0, g.z}), r + BODY_R - l, 0);
                }
            }
            for * y: w.yards  if y.live {
                drum(w, b, lift, y.pos, DESK_R, DESK_H);
                if y.bench  drum(w, b, lift, y.bench_pos, BENCH_R, BENCH_H);
            }
            for * l: w.loose  if l.live && !l.top
                drum(w, b, lift, l.pos, part_wide(l.part.kind)*0.8, PARTS[l.part.kind].half.y*2);

            for 0..near.count-1 {
                s := near.list[it];
                g := (b.p + lift) - s.mid;
                if dot(g, g) > (s.size + BODY_R)*(s.size + BODY_R)  continue;
                d, n := solid_probe(s, (b.p + lift));
                if d >= BODY_R  continue;
                worst = max(worst, BODY_R - d);
                body_contact(w, b, n, BODY_R - d, 0);
            }
        }
        if worst < 0.002  break;
    }
    return worst;
}

// Is there room overhead for somebody who crouches to get up?
can_stand :: (w: *World, b: Walk_State, near: *Near) -> bool {
    try := b;
    try.top = BODY_H;
    left := body_collide(w, *try, near);
    return left < 0.03 && vlen(try.p - b.p) < 0.12;
}

// People step aside for one another. Each moves only itself, so the server and
// everybody's prediction agree whichever is worked out first.
body_crowd :: (w: *World, me: *Player, b: *Walk_State) {
    for * o, i: w.players {
        if o == me || !o.live || !o.alive  continue;

        g := b.p - player_place(w, o);
        if abs(g.y) > BODY_H + BODY_R + 0.7  continue;
        l := sqrt(g.x*g.x + g.z*g.z);
        if l >= SHOULDER*2  continue;

        n := ifx l > 0.01 then Vector3.{g.x/l, 0, g.z/l}
             else ifx me < o then Vector3.{1, 0, 0} else .{-1, 0, 0};
        b.p += n * min((SHOULDER*2 - l)*0.5, 0.06);

        slip := player_speed(w, o) - frame_speed(w, b.ship, b.p);
        into := dot(b.v - slip, n);
        if into < 0  b.v -= n * (into * 0.5);
    }
}

// Moves a body by its speed for `time`, in steps too short to pass through anything.
body_move :: (w: *World, b: *Walk_State, time: float, near: *Near) {
    travel := vlen(b.v) * time;
    steps  := clamp(cast(int)(travel/0.25) + 1, 1, 16);

    for 1..steps {
        before := b.p;
        b.p += b.v * (time/steps);
        left := body_collide(w, b, near);

        if left > 0.10 {
            // Wedged between two things. Better to stay than to be squeezed through one of them.
            try := b.*;
            try.p = before;
            left = body_collide(w, *try, near);
            if left <= 0.10   { b.p = try.p; b.v *= 0.5; }
            else if !b.ship  body_free(w, b, near);
        }
    }
}

// Where stones or branches meet at a sharp angle a body can be stuck fast. It then steps to the
// nearest place with room for it, upward before sideways.
body_free :: (w: *World, b: *Walk_State, near: *Near) {
    for far: 1..5  for lift: 0..2  for turn: 0..7 {
        if lift == 0 && turn  continue;    // straight up once
        a  := turn*TAU/8;
        up := 1 - lift*0.5;
        flat := sqrt(1 - up*up);
        try := b.*;
        try.p += Vector3.{cos(a)*flat, up, sin(a)*flat}*(far*0.35);
        there := try.p;
        if body_collide(w, *try, near) > 0.01 || vlen(try.p - there) > 0.05  continue;
        b.p = there;
        b.v *= 0.3;
        return;
    }
}

// Feet climb a low edge: up, forward, and down again, if that gets further than walking did.
body_step_up :: (w: *World, start: Walk_State, b: *Walk_State, near: *Near) {
    flat := Vector3.{start.v.x, 0, start.v.z};
    want := vlen(flat);
    if want < 0.5  return;
    ahead := flat * (1/want);

    try := start;
    try.p.y += STEP_UP;
    try.blocked = false;
    if body_collide(w, *try, near) > 0.01 || vlen(try.p - start.p - .{0,STEP_UP,0}) > 0.02  return;

    try.v = flat;
    body_move(w, *try, DT + 0.05/want, near);
    if try.blocked  return;

    try.ground = false;
    for 1..6 {
        try.p.y -= STEP_UP / 5;
        body_collide(w, *try, near);
        if try.ground  break;
    }
    if !try.ground || try.p.y < start.p.y + 0.03  return;
    if dot(try.p - start.p, ahead) <= dot(b.p - start.p, ahead) + 0.01  return;

    try.v = flat;
    try.shock = b.shock;
    b.* = try;
}
