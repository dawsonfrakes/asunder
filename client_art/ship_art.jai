// Ships as they are seen: ribs and stringers, planks or plates bent to the hull, and the
// things bolted on. Each is drawn in its own space with y out of the surface it stands on.
stuff_kind :: (stuff: int) -> Stuff { return ifx MATERIALS[stuff].metal then .METAL else .PLAIN; }

dice_at :: (a: int, n: int) -> float {
    return cast(float)(mix32(cast,trunc(u32)(a*151 + n*977 + 5000)) & 1023)/1023;
}

// u across the strip, v along the ship
on_cell :: (p: *[4] V3, u: float, v: float) -> V3 {
    return between3(between3(p.*[0], p.*[1], u), between3(p.*[3], p.*[2], u), v);
}

// Planks run along the ship and plates cover the whole cell, on both faces of the wall.
wall_mesh :: (m: *Mesh, ship: Stance, s: *Ship, c: int, stuff: int, plain: bool) {
    p: [4] V3 = ---;
    if !cell_points(s, c, *p)  return;
    n := cell_normal(p);
    metal := MATERIALS[stuff].metal;
    wide := (vlen(p[1] - p[0]) + vlen(p[2] - p[3]))*0.5;
    low: [3] V3 = ---;

    if cell_low_cap(s, c, *low)  for side: 0..1 {
        o := n*(ifx side then -0.05 else 0.05);

        tri3(m, apply(ship, low[0] + o), apply(ship, low[1] + o), apply(ship, low[2] + o),
            stuff_tone(stuff, 0.9), stuff_kind(stuff));
    }

    if plain {
        for side: 0..1 {
            o := n*(ifx side then -0.05 else 0.05);

            quad4(m, apply(ship, p[0] + o), apply(ship, p[1] + o), apply(ship, p[2] + o),
                apply(ship, p[3] + o), stuff_tone(stuff), stuff_kind(stuff));
        }

        return;
    }

    core := stuff_tone(stuff, 0.42);
    quad4(m, apply(ship, p[0]), apply(ship, p[1]), apply(ship, p[2]), apply(ship, p[3]), core);

    // so no light comes through the seams
    quad4(m, apply(ship, p[3]), apply(ship, p[2]), apply(ship, p[1]), apply(ship, p[0]), core);

    end := c >= CAPS;
    // Planks a hand wide and a stride long, laid so that no two joints meet. From afar, fewer.
    long := (vlen(p[3] - p[0]) + vlen(p[2] - p[1]))*0.5;
    if end  long = (vlen(p[3] - p[0]) + vlen(p[2] - p[1]) + vlen(p[1] - p[0]))*0.33;
    each_wide := ifx coarse then 0.28 else 0.13;
    rows := ifx metal then 1 else clamp(cast(int)(wide/each_wide + 0.5), 1, 48);

    for row: 0..rows-1 {
        u0 := cast(float)row/rows;
        u1 := cast(float)(row + 1)/rows;
        gap := ifx metal then 0.012 else 0.008/max(wide, 0.2);
        a := u0 + gap;
        b := u1 - gap;

        pieces := ifx metal || coarse then 1 else clamp(cast(int)(long/1.15 + 0.5), 1, 16);
        slip := ifx pieces > 1 then dice_at(c*8 + row, 1) else 0.0;
        each := 1.0/pieces;
        if pieces > 1  pieces += 1;    // the slip cuts one in two, at either end

        for h: 0..pieces-1 {
            v0 := max((h - slip)*each, 0.0);
            v1 := min((h + 1 - slip)*each, 1.0);
            if v1 - v0 < 0.01  continue;
            if v0 > 0  v0 += 0.004/max(long, 0.2);
            if v1 < 1  v1 -= 0.004/max(long, 0.2);

            shade := ifx metal then 0.96 + 0.08*dice_at(c, 3)
                else 0.84 + 0.28*dice_at(c*797 + row*17 + h, 2);

            tint := stuff_tone(stuff, shade);
            x0 := on_cell(*p, a, v0);
            x1 := on_cell(*p, b, v0);
            x2 := on_cell(*p, b, v1);
            x3 := on_cell(*p, a, v1);

            lift := 0.05 + 0.010*dice_at(c*16 + row, 4);

            for side: 0..1 {
                o := n*(ifx side then -lift else lift);

                quad4(m, apply(ship, x0 + o), apply(ship, x1 + o), apply(ship, x2 + o),
                    apply(ship, x3 + o), ifx side then shift(tint, 0.88)
                    else tint, stuff_kind(stuff));
            }
        }
    }

    if metal {
        iron := stuff_tone(stuff, 0.72);

        for v: 0..1  for i: 0..3 {
            u := (i + 0.5)/4;
            a := on_cell(*p, u, ifx v then 0.94 else 0.06);

            tube(m, apply(ship, a + n*0.05), apply(ship, a + n*0.075), 0.028, 0.016, 5, iron,
                .METAL);
        }

        for e: 0..1 {
            a := on_cell(*p, ifx e then 0.96 else 0.04, 0.02);
            b := on_cell(*p, ifx e then 0.96 else 0.04, 0.98);

            tube(m, apply(ship, a + n*0.055), apply(ship, b + n*0.055), 0.025, 0.025, 4, iron,
                .METAL, false);
        }
    } else if c < CAPS && c%STRIPS == DECK {
        for h: 0..2 {
            a := on_cell(*p, 0, 0.17 + h*0.33);
            b := on_cell(*p, 1, 0.17 + h*0.33);

            tube(m, apply(ship, a - n*0.10), apply(ship, b - n*0.10), 0.045, 0.045, 4,
                stuff_tone(stuff, 0.6), .PLAIN, false);
        }
    }
}

frame_mesh :: (m: *Mesh, ship: Stance, s: *Ship, plain: bool) {
    n := cast(int)s.hull.count;
    wood := stuff_tone(s.wood, 0.72);
    metal := stuff_tone(s.metal, 0.9);
    sides := ifx plain then 3 else 6;

    for i: 0..n-1 {
        r := s.rib[i];
        ends := i == 0 || i == n - 1;
        w := ifx ends then 0.085 else 0.070;

        for k: 0..7 {
            if k == 3  continue;
            a := r[k];
            b := r[(k + 1) & 7];
            tube(m, apply(ship, a), apply(ship, b), w, w, sides, wood, .PLAIN, false);
        }

        tube(m, apply(ship, r[2] - .{0, 0.10, 0}), apply(ship, r[5] - .{0, 0.10, 0}), 0.06, 0.06,
            sides, wood, .PLAIN, false);

        if !plain  for k: 0..7 {
            a := r[k];
            o := inside_of(ship, a);
            block(m, o, .{}, .{0.095, 0.095, 0.12}, 0.03, metal, .METAL);
        }

        if i < n - 1 {
            q := s.rib[i+1];

            for k: 0..7 {
                fat := ifx k == 0 || k == 7 then 0.10 else ifx k == 3 || k == 4 then 0.075
                    else 0.055;

                tube(m, apply(ship, r[k]), apply(ship, q[k]), fat, fat, sides, shift(wood, 1.08),
                    .PLAIN, false);
            }
        }
    }

    // Stem and stern post, carved a little past the rail.
    for e: 0..1 {
        r := s.rib[ifx e then n-1 else 0];
        z := ifx e then 0.10 else -0.16;
        keel := (r[0] + r[7])*0.5;
        deck := (r[2] + r[5])*0.5;

        tube(m, apply(ship, keel + .{0, -0.05, z*0.4}), apply(ship, deck + .{0, 0.05, z}), 0.10,
            0.09, sides, wood);

        if !e {
            top := (r[3] + r[4])*0.5;

            tube(m, apply(ship, deck + .{0, 0.05, z}), apply(ship, top + .{0, 0.18, z*2.6}), 0.09,
                0.05, sides, wood);
        }
    }
}

chest_pose :: (ship: Stance, k: Part) -> Stance {
    return inside_of(inside_of(ship, part_at(k), part_turn(k)), .{}, about(.{0, 1, 0}, PI));
}

part_mesh :: (m: *Mesh, ship: Stance, k: Part, s: *Ship, clock_now: float, plain: bool, aim_at :=
    V3.{0, 0, -1}, kick := 0.0, heat := 0.0) {
    o    := inside_of(ship, part_at(k), part_turn(k));
    own  := stuff_tone(k.stuff);
    lod  := ifx coarse then COARSE else FINE;
    info := PARTS[k.kind];
    look := ifx is_designed(k.kind) then design_model(k.kind, k.design) else Model.HELM;

    if plain {
        c := own;
        if k.kind == .CORE  c = tone(0.42, 0.90, 0.84, 0.62);
        if k.kind == .WING  c = tone(0.86, 0.80, 0.67);
        box(m, o, info.mid, info.half, c);
        return;
    }

    if k.kind == {
        case .CORE;
            from := m.count;
            if s.lift_cap < s.mass*GRAVITY  fitting_out = false;
            model_mesh(m, .HEARTGLASS, lod, o, 1, own);
            // It reddens when all of it together cannot carry the ship.
            if s.lift_cap < s.mass*GRAVITY  for from..m.count-1 {
                v := *m.data[it];
                if v.c >> 24 < 250  v.c = mixed(v.c, tone(1, 0.18, 0.12, 0.6), 0.8);
            }

        case .ENGINE;
            model_mesh(m, look, lod, o, 1, own);
            spin := ifx engines_run(s) || s.dock then clock_now*(2 + 26*s.throttle) else 0.0;
            q := inside_of(o, pivot(look), about(.{0, 0, 1}, spin));
            model_mesh(m, look, MOVING + lod, q, 1, own);

        case .WING;    // the same side of it is up on either side of the ship
            r    := unturn(part_turn(k), .{0, 1, 0});
            up   := ifx r.x < 0 then -1.0 else 1.0;
            side := ifx part_at(k).x < 0 then -1.0 else 1.0;
            tilt := (s.steer*side*0.16 + s.lift*0.11)*up;
            model_mesh(m, look, lod, inside_of(o, .{}, about(.{0, 1, 0}, tilt)), 1, own, up < 0);

        case .CANNON;
            model_mesh(m, look, lod, o, 1, own);
            g := Stance.{apply(o, pivot(look)), qmul(o.rot, frame_turn(aim_at, .{0, 1, 0}))};
            from := m.count;
            if heat > 0.25  fitting_out = false;
            model_mesh(m, look, MOVING + lod, inside_of(g, .{0, 0, kick*0.35}), 1, own);
            if heat > 0.25  for from..m.count-1 {    // red from the muzzle back
                v := *m.data[it];
                along := clamp01(-unturn(g.rot, v.p - g.at).z/BARREL_LONG);
                v.c = mixed(v.c, tone(1, 0.26, 0.08, 0.75), (heat - 0.25)*1.1*along);
            }

        case .ANCHOR;    // a plate on the deck, with a lamp in it. One's own shines
            mine := k.slot == client.id;
            lamp := ifx mine then V3.{0.35, 1.00, 0.90} else .{0.95, 0.62, 0.25};
            from := m.count;
            fitting_out = false;
            model_mesh(m, .ANCHOR, lod, o, 1, own);
            for from..m.count-1 {
                v := *m.data[it];
                if v.c >> 24 < 250  v.c = lit_tone(lamp, ifx mine then 1.0 else 0.35);
            }

        case .TANK;    // what is in it stands in a window at each end
            size := cast(Model)(cast(int)Model.FUEL_TANK_1 + min(part_level(k), TANK_LEVELS) - 1);
            model_mesh(m, size, lod, o, 1, own);
            full := clamp01(s.fuel/max(s.room, 1.0));
            if coarse  return;
            LOW  :: 0.27;    // of the glass
            TALL :: 0.38;
            h := TALL*0.5*full;
            glow := ifx full > 0.2 then tone(1.0, 0.56, 0.10, 0.45) else tone(1.0, 0.20, 0.10, 0.6);
            for g: -1..1  if g {
                end := g*ifx part_level(k) == TANK_LEVELS then 0.600 else 0.566;
                block(m, o, .{0, LOW + TALL*0.5, end}, .{0.062, TALL*0.5 + 0.02, 0.010}, 0.004, tone(0.07, 0.05, 0.08));
                if full > 0  block(m, o, .{0, LOW + h, end + g*0.008}, .{0.045, h, 0.008}, 0.003, glow);
            }

        case .SAIL;    // the canvas fills to the side the wind blows to, and swings with the boom
            model_mesh(m, .SAIL, lod, o, 1, own);
            if !k.slot { model_mesh(m, .SAIL_DOWN, lod, o, 1, own); return; }
            wind := unturn(o.rot, wind_blows(client.now.tick));
            side := ifx wind.x < 0 then -1.0 else 1.0;
            bow  := turn(ship.rot, .{0, 0, -1});
            full := sail_fills(bow, wind_blows(client.now.tick));
            flap := (1 - full)*0.10*sin(cast(float)round_and_round(clock_now*9, TAU));
            open := side*clampf(0.95*clamp01(-unit(wind).z*0.5 + 0.5) + 0.12, 0, 1.0) + flap;
            model_mesh(m, .SAIL_UP, lod, inside_of(o, .{}, about(.{0, 1, 0}, open)), 1, own, side < 0,
                stretch = .{0.35 + 0.65*full, 1, 1});

        case .CHEST;    // the lock towards whoever sets it down
            chest_body(m, chest_pose(ship, k), info.half, stuff_tone(k.stuff, 0.85), false);

        case .HELM;
            model_mesh(m, .HELM, lod, o, 1, own);
            q := inside_of(o, pivot(.HELM), about(.{0, 0, 1}, -s.steer*1.8));
            model_mesh(m, .HELM, MOVING + lod, q, 1, own);
            if !coarse  helm_instruments(m, o, s);
    }
}

// A round plate that faces along n
plate :: (m: *Mesh, at: V3, n: V3, size: float, thick: float, c: u32, stuff := Stuff.PLAIN) {
    tube(m, at, at + n*thick, size, size, 14, c, stuff);
}

// What a pilot needs to know, told by things on the helm. From the left: speed, the compass, the
// throttle, lift and fuel. Over them a ribbon in the wind that the ship feels.
helm_instruments :: (m: *Mesh, o: Stance, s: *Ship) {
    BRASS :: V3.{0.80, 0.62, 0.30};
    PALE  :: V3.{0.90, 0.86, 0.74};
    DARK  :: V3.{0.16, 0.15, 0.20};
    Y :: 1.33;
    Z :: -0.26;
    brass := tone3(BRASS);
    pale  := tone(PALE.x, PALE.y, PALE.z, 0.25);
    dark  := tone3(DARK);
    red   := tone(0.86, 0.16, 0.12, 0.35);

   
    tube(m, on(o, -0.40, Y - 0.10, Z), on(o, 0.49, Y - 0.10, Z), 0.022, 0.022, 6, brass, .METAL);
    tube(m, on(o, 0, Y - 0.36, Z), on(o, 0, Y - 0.08, Z), 0.035, 0.030, 6, brass, .METAL);

    // Speed: nothing at the lower left, 40 m/s at the lower right, a mark for every 5.
    face := unit(V3.{0, 0.38, 0.92});
    up   := unit(V3.{0, 0.92, -0.38});
    mid  := V3.{-0.30, Y, Z};
    hand :: (up: V3, k: float) -> V3 {
        a := (k*2 - 1)*2.2;
        return V3.{sin(a), 0, 0} + up*cos(a);
    }
    n := turn(o.rot, face);
    plate(m, apply(o, mid - face*0.030), n, 0.118, 0.028, brass, .METAL);
    plate(m, apply(o, mid - face*0.004), n, 0.102, 0.006, pale);
    for 0..8 {
        d := hand(up, it/8.0);
        c := ifx it >= 6 then red else dark;
        tube(m, apply(o, mid + d*0.076 + face*0.004), apply(o, mid + d*0.096 + face*0.004), 0.005,
            0.005, 4, c);
    }
    d := hand(up, clamp01(vlen(s.vel)/40));
    tube(m, apply(o, mid - d*0.015 + face*0.012), apply(o, mid + d*0.082 + face*0.012), 0.009,
        0.003, 4, red);

    // The compass: a card that lies level, its red end to the north.
    mid = V3.{0, Y - 0.02, Z};
    plate(m, apply(o, mid - face*0.040), n, 0.128, 0.040, brass, .METAL);
    plate(m, apply(o, mid - face*0.002), n, 0.112, 0.006, dark);
    north := unturn(o.rot, .{0, 0, -1});
    d = unit(V3.{north.x, 0, 0} - up*north.z);
    side := cross(face, d);
    tip := mid + face*0.010;
    tri3(m, apply(o, tip + side*0.024), apply(o, tip - side*0.024), apply(o, tip + d*0.100),
        red);
    tri3(m, apply(o, tip - side*0.024), apply(o, tip + side*0.024), apply(o, tip - d*0.100),
        pale);
    tube(m, on(o, 0, Y + 0.105, Z - 0.05), on(o, 0, Y + 0.145, Z - 0.066), 0.012, 0.004, 4, brass,
        .METAL);

    // The throttle: a lever, forward for ahead.
    a := s.throttle*0.85;
    foot := V3.{0.22, Y - 0.10, Z};
    top  := foot + V3.{0, cos(a), -sin(a)}*0.24;
    tube(m, apply(o, foot), apply(o, top), 0.013, 0.010, 6, brass, .METAL);
    blob(m, apply(o, top), .{0.030, 0.030, 0.030}, 0, red, red, 0, 1, 8, 6, .PLAIN);

    // Lift: a bead in a tube, in the middle at rest. It goes up while the pilot holds up, and down
    // while they hold down.
    tube(m, on(o, 0.36, Y - 0.10, Z), on(o, 0.36, Y - 0.07, Z), 0.032, 0.032, 8, brass, .METAL);
    tube(m, on(o, 0.36, Y + 0.23, Z), on(o, 0.36, Y + 0.26, Z), 0.032, 0.020, 8, brass, .METAL);
    tube(m, on(o, 0.36, Y - 0.07, Z - 0.022), on(o, 0.36, Y + 0.23, Z - 0.022), 0.008, 0.008, 4, pale);
    for 0..4 {
        y := Y - 0.045 + it*0.0625;
        out := ifx it == 2 then 0.318 else 0.335;    // the longest is the middle
        tube(m, on(o, out, y, Z), on(o, 0.355, y, Z), 0.004, 0.004, 4, brass, .METAL);
    }
    bead := tone(0.35, 0.95, 0.55, 0.8);
    blob(m, on(o, 0.36, Y + 0.08 + 0.125*s.lift, Z), .{0.027, 0.027, 0.027}, 0, bead, bead, 0, 1, 8, 6,
        .PLAIN);

    // Fuel: a glass column that sinks as the tank empties, and is red near the end.
    full := ifx s.tanks then clamp01(s.fuel/s.room) else 0.0;
    amber := ifx full > 0.2 then tone(1.0, 0.66, 0.20, 0.6) else tone(1.0, 0.24, 0.14, 0.8);
    tube(m, on(o, 0.46, Y - 0.10, Z), on(o, 0.46, Y - 0.06, Z), 0.036, 0.036, 10, brass, .METAL);
    tube(m, on(o, 0.46, Y + 0.23, Z), on(o, 0.46, Y + 0.26, Z), 0.036, 0.022, 10, brass, .METAL);
    tube(m, on(o, 0.46, Y - 0.06, Z - 0.030), on(o, 0.46, Y + 0.23, Z - 0.030), 0.010, 0.010, 4, pale);
    if full > 0  tube(m, on(o, 0.46, Y - 0.06, Z), on(o, 0.46, Y - 0.06 + 0.29*full, Z), 0.024, 0.024, 10, amber);
    for 0..4 {
        y := Y - 0.06 + it*0.0725;
        tube(m, on(o, 0.488, y, Z), on(o, 0.504, y, Z), 0.004, 0.004, 4, brass, .METAL);
    }

    // The ribbon
    pole := on(o, -0.40, Y + 0.34, Z);
    tube(m, on(o, -0.40, Y - 0.12, Z), pole, 0.012, 0.008, 5, brass, .METAL);
    felt  := wind_at(o.at) - s.vel;
    blow  := vlen(felt);
    along := unit(unit(felt)*min(blow*0.14, 1.6) + .{0, -0.55, 0});
    over  := unit(cross(along, .{0, 1, 0}));
    t := cast(float)round_and_round(clock_now, 60)*TAU;
    from := pole;
    for 0..6 {
        w := sin(t*(1.0 + floor_int(min(blow, 30.0)/10)) - it*1.1)*0.022*(it + 1)/3;
        to := pole + along*(0.055*(it + 1)) + over*w;
        wide := V3.{0, 0.028*(1 - it*0.08), 0};
        quad4(m, from - wide, to - wide, to + wide, from + wide, red);
        from = to;
    }
}

// Where the moving piece of a part sits
pivot :: (m: Model) -> V3 { return kit_mesh(m, MOVING).pivot; }

//
// Ribs and planks are made in the space of the ship and then kept, because most of the time nothing about them changes.
//

Hull_Kept :: struct {
    mark:  u64;       // what it was made from
    round: int;       // see hull_round
    first, count: u32;
}
HULL_LOOKS :: 3;      // in full, coarse, and plain
hulls_kept: [MAX_SHIPS] [HULL_LOOKS] Hull_Kept;
hull_round := 1;      // all before this one are gone: there was no room left, and it began at the front again
hull_used: int;
hulls_made: int;      // in this picture

Hull_Draw :: struct { first, count: u32; pose: Stance; reach: float; near: bool; }
hull_draws: [MAX_SHIPS] Hull_Draw;
hull_draw_count: int;

hull_mark :: (s: *Ship) -> u64 {
    h: u64 = 14695981039346656037;
    add :: (h: *u64, data: *void, size: int) {
        for 0..size/8-1 { h.* = cast,no_check(u64)((h.* ^ (cast(*u64)data)[it])*1099511628211); h.* ^= h.* >> 29; }
        for size/8*8..size-1  h.* = cast,no_check(u64)((h.* ^ (cast(*u8)data)[it])*1099511628211);
    }
    add(*h, *s.rib, size_of(type_of(s.rib)));
    add(*h, *s.walls, size_of(type_of(s.walls)));
    hurt: [MAX_CELLS] u8;
    for 0..MAX_CELLS-1  if s.walls[it] && wall_hurt(s, it)  hurt[it] = 1;
    add(*h, *hurt, MAX_CELLS);
    other := (cast(int)s.hull.count << 32) | (cast(int)s.wood << 16) | cast(int)s.metal;
    add(*h, *other, 8);
    return h;
}

hull_mesh :: (m: *Mesh, pose: Stance, s: *Ship, far: bool) {
    frame_mesh(m, pose, s, far);
    for c: 0..MAX_CELLS-1  if s.walls[c] {
        from := m.count;
        wall_mesh(m, pose, s, c, s.walls[c] - 1, far);
        if wall_hurt(s, c)  for from..m.count-1 {    // scorched
            v := *m.data[it];
            v.c = mixed(v.c, tone(0.07, 0.06, 0.07), 0.62);
        }
    }

    if !far  for bay: 0..s.hull.count-2 {
        c := cast(int)bay*STRIPS;
        if !s.walls[c]  wall_mesh(m, pose, s, c, s.wood, false);
    }
}

// The hull as the card has it, or it is made now. One that has changed waits for the next picture if another was made in
// this one, and is seen as it was.
show_hull :: (i: int, pose: Stance, s: *Ship, far: bool) {
    look := ifx far then 2 else ifx coarse then 1 else 0;
    k    := *hulls_kept[i][look];
    mark := hull_mark(s);
    here := k.round == hull_round && k.count;
    if !here || k.mark != mark {
        if !here && hulls_made >= 2  for 1..HULL_LOOKS-1 {    // another look of it is better than to wait
            other := *hulls_kept[i][(look + it) % HULL_LOOKS];
            if other.round == hull_round && other.mark == mark { k = other; here = true; break; }
        }
        if !here || hulls_made < 2 {
            for try: 1..2 {
                m := Mesh.{data = land_vertices.data + LAND_VERTICES + hull_used, capacity = HULL_VERTICES - hull_used};
                hull_mesh(*m, .{}, s, far);
                if m.dropped && hull_used { hull_round += 1; hull_used = 0; hull_draw_count = 0; continue; }
                k.* = .{mark, hull_round, xx (LAND_VERTICES + hull_used), xx m.count};
                upload("land_vertices", LAND_VERTICES + hull_used, m.count);
                hull_used  += m.count;
                hulls_made += 1;
                break;
            }
        }
    }
    hull_draws[hull_draw_count] = .{k.first, k.count, pose, s.reach + 2, vlen(pose.at - eye_at) < 300};
    hull_draw_count += 1;
}

ship_mesh :: (m: *Mesh, w: *World, i: int, pose: Stance, clock_now: float, far: bool) {
    s := *w.ships[i];
    whole := s.laid <= 0;    // or its triangles come out of nothing, one by one
    if whole  show_hull(i, pose, s, far);
    else      hull_mesh(m, pose, s, far);

    for j: 0..s.count-1 {
        if is_moving(.PART, j, i)  continue;
        lit := moved.kind == .NONE && movable.kind == .PART && movable.ship == i + 1 && movable.id == j;
        from := m.count;
        defer if lit  holo(m, from, tone(0.40, 0.95, 0.90), 0.10);
        d := V3.{0, 0, -1};
        kick, heat: float;

        if s.parts[j].kind == .CANNON
            for * p: w.players  if p.live && p.ship == i + 1 && p.gun == j + 1 {
                d = gun_dir(s, s.parts[j], p.yaw, p.pitch);
                kick = clamp01((p.reload - 14)/(GUN_AGAIN - 14.0));
                heat = clamp01(p.heat/cast(float)GUN_HOT);
            }

        fitting_out = whole && !lit;
        part_mesh(m, pose, s.parts[j], s, clock_now, far, d, kick, heat);
        fitting_out = false;
    }
}

// Paints what was just drawn as light: blue where it can go, red where it cannot.
holo :: (m: *Mesh, from: int, c: u32, glow: float) {
    for i: from..m.count-1 {
        v := *m.data[i];
        k := mixed(v.c, c, 0.45);
        v.c = (k & 0xffffff) | ((cast(u32)((1 - glow)*255)) << 24);
    }
}

// What is only half there: solid up to a plane that moves from lo to hi along a way, bright where the plane
// is, and beyond it a thin light.
materialize :: (m: *Mesh, from: int, at: V3, way: V3, lo: float, hi: float, done: float) {
    edge  := lo + (hi - lo)*clamp01(done);
    band  := max((hi - lo)*0.05, 0.08);
    ghost := tone(0.30, 0.85, 0.95);
    out   := from;
    i     := from;
    while i + 2 < m.count {
        mid   := (m.data[i].p + m.data[i+1].p + m.data[i+2].p)*(1/3.0);
        along := dot(mid - at, way);
        // Of what is still to come only every fourth piece shows, and flickers.
        shows := along < edge + band || (mix32(cast(u32)(i/3)) + cast(u32)(clock_now*6))%4 == 0;
        if shows  for k: 0..2 {
            v := m.data[i + k];
            if along > edge {
                near := ifx along < edge + band then 0.85 else 0.35;
                v.c = (mixed(v.c, ghost, 0.75) & 0xffffff) | ((cast(u32)((1 - near)*255)) << 24);
            }
            m.data[out] = v;
            out += 1;
        }
        i += 3;
    }
    m.count = out;
}

STATION_FINE :: 30.0;    // metres to which it is drawn in full

station_mesh :: (m: *Mesh, at: V3, yaw: float) {
    o := Stance.{at, about(.{0, 1, 0}, -yaw)};
    fitting_out = m == *moving;
    model_mesh(m, .STATION, ifx coarse || vlen(at - eye_at) > STATION_FINE then COARSE else FINE, o, 1, 0xffff_ffff);
    fitting_out = false;
}

bubble_mesh :: (m: *Mesh, mid: V3, size: float) {
    ROUND :: 64;
    HIGH  :: 32;

    corner :: (i: int, j: int) -> V3 {
        a := i*TAU/ROUND;
        b := j*PI/HIGH;
        return .{cos(a)*sin(b), cos(b), sin(a)*sin(b)};
    }

    if m.count + ROUND*HIGH*6 > m.capacity  return;
    c := tone(0.62, 0.90, 0.95);
    for j: 0..HIGH-1  for i: 0..ROUND-1 {
        n := V3.[corner(i, j), corner(i + 1, j), corner(i + 1, j + 1), corner(i, j + 1)];
        for k: int.[0, 1, 2, 0, 2, 3]  put(m, mid + n[k]*size, c, facing(n[k]));
    }
}

yard_mesh :: (m: *Mesh, y: Yard, clock_now: float) {
    o := Stance.{y.pos, about(.{0, 1, 0}, -y.yaw)};
    model_mesh(m, .SHIPYARD, ifx coarse then COARSE else FINE, o, 1, stuff_tone(CEDAR));
}
