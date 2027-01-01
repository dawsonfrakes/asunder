//
// The walls of weather. From outside they are sheets of cloud, one behind another, of which the first and
// the last stand exactly where the weather begins and ends. The graphics card moves them (`sheet` in shaders.jai). Inside, the air thickens and rain or sand flies past.
//

SHEETS     :: 5;
WALL_TOP   :: 1150.0;
WALL_FOOT  :: -330.0;
WALL_SEEN  :: 4200.0;

Sheet :: struct { border: int; off: float; far: float; face: bool; }

draw_walls :: (m: *Mesh) {
    sheets: [SHEETS*24] Sheet = ---;
    n := 0;
    for * b, i: borders {
        if i >= border_count  break;
        k := clamp01(dot(eye_at - b.a, b.b - b.a)/max(dot(b.b - b.a, b.b - b.a), 1.0));
        near := b.a + (b.b - b.a)*k - eye_at;
        near.y = 0;
        if vlen(near) > WALL_SEEN  continue;
        for 0..SHEETS-1 {
            if n == sheets.count  break;
            off := (it*2.0/(SHEETS - 1) - 1)*WALLS[b.kind].half;
            sheets[n] = .{i, off, vlen(near + b.side*off), it == 0 || it == SHEETS - 1};
            n += 1;
        }
    }

    // The farthest first. There are few, and mostly in order already.
    for i: 1..n-1 {
        s := sheets[i];
        j := i;
        while j > 0 && sheets[j-1].far < s.far { sheets[j] = sheets[j-1]; j -= 1; }
        sheets[j] = s;
    }

    for 0..n-1 {
        s := sheets[it];
        b := *borders[s.border];
        o := b.side*s.off;
        kind := cast(float)cast(int)b.kind*0.5;
        number := cast(float)((s.border*7 + cast(int)(s.off + 1000)) % 97)/97;
        face := ifx s.face then 1.0 else 0.0;
        up, down := V3.{0, WALL_TOP, 0}, V3.{0, WALL_FOOT, 0};

        // Both ends fade away into the next wall.
        long := unit(b.b - b.a);
        half := WALLS[b.kind].half;
        soft := min(half*1.5, vlen(b.b - b.a)*0.5);
        ends := V3.[b.a - long*half, b.a - long*half + long*soft, b.b + long*half - long*soft,
            b.b + long*half];
        n := facing(b.side, .STORM);
        for j: 0..2 {
            p, q := ends[j] + o, ends[j+1] + o;
            cp := tone(kind, number, face, ifx j == 0 then 1.0 else 0.0);
            cq := tone(kind, number, face, ifx j == 2 then 1.0 else 0.0);
            put(m, p + down, cp, n);
            put(m, q + down, cq, n);
            put(m, q + up,   cq, n);
            put(m, p + down, cp, n);
            put(m, q + up,   cq, n);
            put(m, p + up,   cp, n);
        }
    }
}

//
// Inside one
//

MURK_COLOR :: V3.[.{0.62, 0.67, 0.78}, .{0.017, 0.020, 0.036}, .{0.31, 0.145, 0.045}];
MURK_THICK :: float.[0.0016, 0.0095, 0.0165];

murk_color: V3;
murk_thick: float;
murk_flash: float;

see_weather :: (now: *World, dt: float) {
    air := weather_at(eye_at);
    if air.deep {
        ease(*murk_thick, MURK_THICK[air.kind]*air.full, 2, dt);
        murk_color = MURK_COLOR[air.kind];
    } else ease(*murk_thick, 0, 2, dt);
    if air.kind == .STORM && air.full > 0.3 && chance() < dt*0.45 {
        murk_flash = 0.4 + 0.6*chance();
        a := chance()*TAU;
        noise_play(.THUNDER, eye_at + V3.{cos(a), 0.3, sin(a)}*(250 + 900*chance()),
            loud_there(air)*(0.4 + 0.5*chance()), 0.7 + 0.3*chance());
    }
    ease(*murk_flash, 0, 7, dt);
    c := murk_color + V3.{0.30, 0.34, 0.48}*murk_flash;
    look_now[0].murk = .{c.x, c.y, c.z, murk_thick};
}

Bolt :: struct {
    ship: int;
    at:   V3;       // on the ship
    left: float;    // seconds
    seed: u32;
}

BOLT_STAYS :: 0.28;
bolts: [4] Bolt;
bolt_next: int;
bolts_until: u32;

find_bolts :: (now: *World) {
    if now.tick < bolts_until || now.tick - bolts_until > 30  bolts_until = now.tick;
    while bolts_until < now.tick {
        bolts_until += 1;
        for * s, i: now.ships  if s.live && !s.dock {
            yes, id := struck(now, i, bolts_until);
            if !yes  continue;
            at := V3.{0, 1, 0};
            if id >= WALL_ID {
                q: [4] Vector3;
                if cell_points(s, id - WALL_ID, *q)  at = (q[0] + q[1] + q[2] + q[3])*0.25;
            } else if id >= 0  at = part_middle(s.parts[id]);
            bolts[bolt_next] = .{i, at, BOLT_STAYS, mix32(bolts_until)};
            bolt_next = (bolt_next + 1) % bolts.count;
            murk_flash = 1.6;
            noise_play(.THUNDER, apply(seen[i].pose, at));
            add_burst(apply(seen[i].pose, at), s.vel, 0.7);
        }
    }
}

flying_drift: V3;

draw_weather :: (now: *World, dt: float) {
    find_bolts(now);
    for * b: bolts  if b.left > 0 {
        b.left -= dt;
        if !now.ships[b.ship].live  continue;
        foot := apply(seen[b.ship].pose, b.at);
        d := Dice.{b.seed};
        p := foot;
        k := smooth01(b.left/BOLT_STAYS*1.6);
        for 1..26 {
            to := foot + V3.{(roll(*d) - 0.5)*it*3.4, it*6.5 + roll(*d)*5, (roll(*d) - 0.5)*it*3.4};
            streak(p, to, 0.05 + it*0.012, tone(1.0, 1.0, 1.0, 1 - k));
            streak(p, to, 0.30 + it*0.06, tone(0.62, 0.70, 1.0, 1 - k*0.22));
            if it % 6 == 0 {    // a branch
                off := to + V3.{(roll(*d) - 0.5)*26, -roll(*d)*9, (roll(*d) - 0.5)*26};
                streak(to, off, 0.03 + it*0.007, tone(0.85, 0.90, 1.0, 1 - k*0.8));
            }
            p = to;
        }
    }

    air := weather_at(eye_at);
    if air.full < 0.05  return;
    me := *now.players[client.id];
    stream := air.along*(28.0 + 6.0*cast(int)air.kind);
    if air.kind == .STORM  stream.y = -24;
    else                   stream.y = -2;
    flying_drift += stream*dt;
    past := stream;
    if me.ship  past -= now.ships[me.ship-1].vel;

    MANY :: int.[70, 420, 520];
    ROOM :: 44.0;
    BLUR :: 0.06;    // seconds
    tint := V3.[.{0.95, 0.97, 1.0}, .{0.62, 0.68, 0.80}, .{0.95, 0.66, 0.34}][air.kind];
    alpha := float.[0.22, 0.34, 0.50][air.kind]*air.full;
    d := Dice.{77};
    for 1..MANY[air.kind] {
        around :: (x: float) -> float { return x - ROOM*floor(x/ROOM + 0.5); }
        q := V3.{roll(*d), roll(*d), roll(*d)}*ROOM + flying_drift - eye_at;
        at := V3.{around(q.x), around(q.y), around(q.z)};
        far := vlen(at);
        if far < 1.5 || far > ROOM*0.5 || dot(at, view_f) < 0  continue;
        fade := smooth01((ROOM*0.5 - far)/6)*smooth01((far - 1.5)/3);
        streak(eye_at + at, eye_at + at + past*BLUR, 0.010 + 0.0011*far,
            tone(tint.x, tint.y, tint.z, 1 - alpha*fade));
    }
}

// Turned to the eye
streak :: (a: V3, b: V3, wide: float, c: u32) {
    side := cross(b - a, a - eye_at);
    l := vlen(side);
    if l < 0.0001  return;
    side *= wide*0.5/l;
    quad4(*moving, a - side, a + side, b + side, b - side, c, .STREAK);
}
