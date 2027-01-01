// The shards as they are seen: turf over rock, trees, spires, ruins and grass.
// Whatever can be walked on is the collision grid itself. The rest is small dressing.
TURF_TONES :: ([2] V3).[    // by Look_Of_Land, in the hollows and where it is dry
    .[.{0.34, 0.45, 0.25}, .{0.52, 0.56, 0.33}],
    .[.{0.50, 0.46, 0.23}, .{0.72, 0.61, 0.33}],
    .[.{0.20, 0.42, 0.36}, .{0.38, 0.55, 0.42}],
    .[.{0.38, 0.33, 0.42}, .{0.60, 0.45, 0.59}],
    .[.{0.46, 0.30, 0.20}, .{0.67, 0.42, 0.25}],
    .[.{0.55, 0.56, 0.60}, .{0.77, 0.75, 0.76}],
    .[.{0.23, 0.33, 0.46}, .{0.37, 0.45, 0.60}],
    .[.{0.29, 0.26, 0.28}, .{0.46, 0.39, 0.37}],
];

turf_tone :: (s: *Shard, x: float, z: float) -> V3 {
    a := TURF_TONES[s.look][0];
    b := TURF_TONES[s.look][1];

    k := noise(x*0.045, z*0.045, s.seed + 21)*0.5 + 0.5;
    l := noise(x*0.17, z*0.17, s.seed + 22);
    return between3(a, b, smooth01(k*1.5 - 0.25))*(1 + 0.05*l);
}

grid_normal :: (h: [] float, i: int, j: int, cell: float, step := 1) -> V3 {
    l := max(i - step, 0);
    r := min(i + step, SIDE - 1);
    b := max(j - step, 0);
    t := min(j + step, SIDE - 1);

    return unit(.{-(h[j*SIDE+r] - h[j*SIDE+l])/((r - l)*cell),
        1, -(h[t*SIDE+i] - h[b*SIDE+i])/((t - b)*cell)});
}

// step: 1 for the ground as it is, or every so many corners of the grid, which is enough from afar
shard_mesh :: (m: *Mesh, si: int, step := 1) {
    w: Shard_Work = ---;
    shard_begin(*w, si, step);
    for 0..CELLS/step-1  shard_row(m, *w, it);
}

Corner :: struct {
    x, z, top, bottom: float;
    tn, bn: V3;
    c: u32;
}

// The ground of an island is made row by row, so that it can wait for the next picture in between.
Shard_Work :: struct {
    s:    *Shard;
    d:    Dice;
    step: int;
    row:  [2] [SIDE] Corner;    // the one before, and this one
}

shard_begin :: (w: *Shard_Work, si: int, step: int) {
    w.s    = *land.shards[si];
    w.d    = .{mix32(land.seed + cast(u32)si*31 + 7)};
    w.step = step;
    for 0..CELLS/step  w.row[0][it] = shard_corner(w.s, it, 0, step);
}

shard_corner :: (s: *Shard, col: int, line: int, step: int) -> Corner {
    i, j := col*step, line*step;
    k: Corner;
    k.x = (i - CELLS*0.5)*s.cell;
    k.z = (j - CELLS*0.5)*s.cell;
    n := j*SIDE + i;
    k.top = s.top[n];
    k.bottom = s.bottom[n];
    if k.top - k.bottom < -30  return k;

    k.tn = grid_normal(s.top, i, j, s.cell, step);
    k.bn = grid_normal(s.bottom, i, j, s.cell, step)*-1;
    shade := 1.0;

    if i > 0 && j > 0 && i < SIDE - 1 && j < SIDE - 1 {
        around := (s.top[n-1] + s.top[n+1] + s.top[n-SIDE] + s.top[n+SIDE])*0.25;
        shade = clampf(1 - (around - k.top)*0.55/s.cell*2, 0.45, 1);
    }

    k.c = tone3(turf_tone(s, k.x, k.z), shade);
    return k;
}

corner_between :: (p: Corner, q: Corner, k: float) -> Corner {
    return .{p.x + (q.x - p.x)*k, p.z + (q.z - p.z)*k, p.top + (q.top - p.top)*k,
        p.bottom + (q.bottom - p.bottom)*k, unit(between3(p.tn, q.tn, k)),
        unit(between3(p.bn, q.bn, k)), ifx k < 0.5 then p.c else q.c};
}

shard_row :: (m: *Mesh, w: *Shard_Work, j: int) {
    s     := w.s;
    step  := w.step;
    cells := CELLS/step;
    a := *w.row[j & 1];
    b := *w.row[(j + 1) & 1];
    for i: 0..cells  b.*[i] = shard_corner(s, i, j + 1, step);

    for i: 0..cells-1 {
        if a.*[i].top < a.*[i].bottom && a.*[i+1].top < a.*[i+1].bottom
            && b.*[i].top < b.*[i].bottom && b.*[i+1].top < b.*[i+1].bottom
            continue;

        for half: 0..1 {
            t: [3] Corner;

            if half {
                t[0] = b.*[i+1];
                t[1] = b.*[i];
                t[2] = a.*[i+1];
            } else {
                t[0] = a.*[i];
                t[1] = a.*[i+1];
                t[2] = b.*[i];
            }

            out: [4] Corner;
            n := 0;
            rim: [2] Corner;
            rims := 0;
            heart: V3;
            solid := 0;

            for k: 0..2 {
                p := t[k];
                q := t[(k + 1)%3];
                f := p.top - p.bottom;
                g := q.top - q.bottom;

                if f >= 0 {
                    out[n] = p;
                    n += 1;
                    heart += .{p.x, 0, p.z};
                    solid += 1;
                }

                if (f >= 0) != (g >= 0) {
                    out[n] = corner_between(p, q, f/(f - g));
                    if rims < 2  rim[rims] = out[n];
                    rims += 1;
                    n += 1;
                }
            }

            if n < 3  continue;

            add :: (m: *Mesh, s: *Shard, k: Corner, up: bool) {
                put(m, s.center + .{k.x, ifx up then k.top else k.bottom, k.z}, k.c,
                    facing(ifx up then k.tn else k.bn, .LAND));
            }

            for 1..n-2 {
                add(m, s, out[0], true);
                add(m, s, out[it], true);
                add(m, s, out[it+1], true);
                add(m, s, out[0], false);
                add(m, s, out[it], false);
                add(m, s, out[it+1], false);
            }

            // turf hangs over the edge
            if rims == 2 && solid && step == 1 {
                e := V3.{rim[1].x - rim[0].x, 0, rim[1].z - rim[0].z};
                l := vlen(e);
                if l < 0.05  continue;
                o := unit(.{e.z, 0, -e.x});
                p0 := V3.{rim[0].x, 0, rim[0].z};
                if dot(o, p0 - heart*(1.0/solid)) < 0  o *= -1;
                count := cast(int)(l/0.30) + 1;
                c := tone3(turf_tone(s, rim[0].x, rim[0].z));

                for leaf: 0..count-1 {
                    u := (leaf - 0.5)/count;
                    v := (leaf + 1.5)/count;
                    y0 := rim[0].top + (rim[1].top - rim[0].top)*u;
                    y1 := rim[0].top + (rim[1].top - rim[0].top)*v;
                    long := 0.18 + roll(*w.d)*roll(*w.d)*1.5;
                    if roll(*w.d) < 0.03  long += 1.6;

                    a := s.center + p0 + e*u + .{0, y0 + 0.12, 0};
                    b := s.center + p0 + e*v + .{0, y1 + 0.12, 0};

                    tip := between3(a, b, 0.3 + 0.4*roll(*w.d)) + o*(0.25 + 0.2*long)
                        - .{0, long, 0};

                    q := shift(c, 0.85 + 0.25*roll(*w.d));
                    f := facing(unit(o + .{0, 1.4, 0}), .LEAF);
                    put(m, a - o*0.4, q, f);
                    put(m, b - o*0.4, q, f);
                    put(m, tip, shift(q, 0.68), facing(unit(o + .{0, 0.5, 0}), .LEAF, 2));
                }
            }
        }
    }
}

shard_pebbles :: (m: *Mesh, w: *Shard_Work) {
    s := w.s;
    stone := tone(0.50, 0.475, 0.55);
    size := s.radius/70;

    // Pebbles. Everything larger is a model.
    for 1..cast(int)(70*size) {
        a := roll(*w.d)*TAU;
        r := sqrt(roll(*w.d))*s.radius*0.95;
        x := cos(a)*r;
        z := sin(a)*r;
        inside, top, bottom := shard_heights(s, x, z);
        if !inside || top - bottom < 4  continue;
        w := 0.08 + roll(*w.d)*roll(*w.d)*0.16;
        blob(m, s.center + .{x, top, z}, .{w*1.2, w*0.75, w}, a, shift(stone, 0.8),
            shift(stone, 1.12), 0.5, cast(u32)it + s.seed, 6, 5, .ROCK);
    }
}

crystals :: (m: *Mesh, at: V3, way: float, size: float, d: *Dice) {
    for 0..4 {
        a := roll(d)*TAU;
        lean := roll(d)*0.55;
        dir := unit(.{cos(a)*lean, way, sin(a)*lean});
        l := size*(0.7 + roll(d)*1.0);
        foot := at + .{cos(a)*size*0.28, -0.2*way, sin(a)*size*0.28};
        mid := foot + dir*l*0.7;
        w := size*(0.12 + 0.08*roll(d));
        c := tone(0.32, 0.72, 0.74, 0.22);
        tube(m, foot, mid, w*0.8, w, 5, c, .METAL, false);
        tube(m, mid, mid + dir*l*0.3, w, 0.001, 5, tone(0.52, 0.90, 0.86, 0.35), .METAL, false);
    }
}

// A traveler's chest. lit: only a lamp on its lock, for the one within reach.
chest_mesh :: (m: *Mesh, p: *Prop, lit: bool) {
    wood := ifx p.stuff then tone(0.47, 0.27, 0.22) else tone(0.58, 0.41, 0.27);
    chest_body(m, .{p.at, about(.{0, 1, 0}, CHEST_TURN*p.yaw)}, CHEST_HALF[p.stuff], wood, lit);
}

chest_body :: (m: *Mesh, o: Stance, h: V3, wood: u32, lit: bool) {
    glass := V3.{0.45, 0.95, 0.90};
    lock  := V3.{0, h.y*1.12, -h.z + 0.015};
    if lit {
        blob(m, apply(o, lock), .{0.075, 0.075, 0.04}, 0, lit_tone(glass, 1), lit_tone(glass, 1), 0, 1,
            8, 6, .PLAIN);
        return;
    }
    made :: V3.{0.62, 0.43, 0.40};    // half of the model, whose lock is at -z
    model_mesh(m, .CHEST, ifx coarse then COARSE else FINE, o, 1, wood,
        stretch = .{h.x/made.x, h.y/made.y, h.z/made.z});
}

// What lies on the islands to be found. lit: only what shines, brighter, for the one within reach
find_mesh :: (m: *Mesh, p: *Prop, lit: bool) {
    if p.kind == {
        case .CHEST;   chest_mesh(m, p, lit);
        case .FUEL;    canister_mesh(m, p);
        case .BERRIES; berries_mesh(m, p, lit);
    }
}

// A drum of fuel in an iron cradle, with a window that shows what is in it
canister_mesh :: (m: *Mesh, p: *Prop) {
    o := Stance.{p.at, about(.{0, 1, 0}, CHEST_TURN*p.yaw)};
    skin := tone(0.70, 0.36, 0.20);
    iron := tone(0.33, 0.33, 0.37);
    glow := lit_tone(.{1.0, 0.72, 0.25}, 0.85);
    loft(m, o, .[
        flat_ring(0.06, 0.20, 0.20, iron),        flat_ring(0.12, 0.30, 0.30, skin),
        flat_ring(0.20, 0.325, 0.325, skin),      flat_ring(0.80, 0.325, 0.325, shift(skin, 1.1)),
        flat_ring(0.88, 0.30, 0.30, shift(skin, 1.2)), flat_ring(0.94, 0.18, 0.18, shift(skin, 1.2)),
    ], 14, .METAL);
    for float.[0.24, 0.76]
        tube(m, apply(o, .{0, it - 0.025, 0}), apply(o, .{0, it + 0.025, 0}), 0.342, 0.342, 14, iron, .METAL);
    tube(m, apply(o, .{0, 0.94, 0}), apply(o, .{0, 1.0, 0}), 0.07, 0.07, 10, iron, .METAL);
    block(m, o, .{0, 0.5, -0.325}, .{0.05, 0.17, 0.02}, 0.01, glow);
    for 0..2 {    // its feet
        a := it*TAU/3 + 0.5;
        x, z := cos(a), sin(a);
        tube(m, apply(o, .{x*0.42, -0.10, z*0.42}), apply(o, .{x*0.33, 0.45, z*0.33}), 0.030, 0.024, 6, iron,
            .METAL);
    }
}

berries_mesh :: (m: *Mesh, p: *Prop, lit: bool) {
    d := Dice.{cast,trunc(u32)(cast(int)(p.at.x*13) + cast(int)(abs(p.at.z)*7))};
    c := tone(0.78, 0.07, 0.14, 0.18);
    if lit  c = lit_tone(.{1.0, 0.25, 0.32}, 0.7);
    for 1..10 {
        a := roll(*d)*TAU;
        h := 0.15 + 0.75*roll(*d);
        r := FRUIT_OUT*sqrt(max(0.0, 1 - h*h));
        at := p.at + V3.{cos(a)*r, h*FRUIT_UP, sin(a)*r}*p.scale;
        for 1..2 {
            s := ifx lit then 0.066 else 0.060;
            blob(m, at + V3.{roll(*d) - 0.5, roll(*d) - 0.5, roll(*d) - 0.5}*0.12, .{s, s, s}, 0, c, c, 0, 1,
                5, 4, .PLAIN);    // few corners: there are thousands of them
        }
    }
}

FRUIT_OUT :: 0.75;    // the leaves of a bush, as an egg
FRUIT_UP  :: 0.80;

CHEST_TURN :: -1.0;    // the solids turn the other way round from the poses

// The ore that shows in a spire or a ruin, and the heartglass at a spire's foot
prop_mesh :: (m: *Mesh, i: int) {
    p := *land.props[i];
    d := prop_dice(i);
    if p.kind >= .CHEST { find_mesh(m, p, false); return; }

    for p.first..p.first+p.solids-1 {
        k := *land.solids[it];
        if k.look != .ORE  continue;
        blob(m, k.a, k.b, k.yaw, stuff_tone(p.stuff, 0.8), stuff_tone(p.stuff, 1.25), k.ra, k.seed,
            LUMP_AROUND, LUMP_UP, .METAL);
    }
    if p.kind == .SPIRE {
        a := p.yaw + 1;
        foot := p.scale*1.9;
        crystals(m, p.at + .{cos(a)*foot, 0, sin(a)*foot}, 1, 0.6 + p.scale*0.6, *d);
    }
}

// A log of one of the woods. The model lies along x from -1 to 1, and is half as thick.
log_mesh :: (m: *Mesh, a: V3, b: V3, thick: float, stuff: int) {
    way  := b - a;
    long := vlen(way);
    n    := unit(way);
    side := unit(cross(n, .{0.3, 1, 0.2}));
    o    := Stance.{(a + b)*0.5, frame_turn(side, cross(n, side))};
    model_mesh(m, xx (cast(int)Model.CEDAR_LOG + min(stuff, FIRST_METAL - 1)), FINE, o, 1, 0xffff_ffff,
        stretch = .{long*0.5, thick*2, thick*2});
}

// A lump of rock with metal in it
lump_mesh :: (m: *Mesh, s: *Solid, at: V3, yaw: float, stuff: int) {
    stone := tone(0.50, 0.475, 0.55);
    blob(m, at, s.b, yaw, shift(stone, 0.78), shift(stone, 1.15), s.ra, s.seed, LUMP_AROUND, LUMP_UP, .ROCK);
    for 0..2 {
        a := yaw + it*2.1 + (s.seed % 7);
        out := V3.{cos(a)*s.b.x*0.72, s.b.y*(0.42 - 0.22*it), sin(a)*s.b.z*0.72};
        blob(m, at + out, s.b*(0.46 - 0.05*it), a, stuff_tone(stuff, 0.85), stuff_tone(stuff, 1.35), 0.4,
            s.seed + cast(u32)it, 7, 5, .METAL);
    }
}

// Of something broken: which number of its materials a piece shows
piece_stuff :: (p: *Prop, piece: int) -> int {
    return ifx p.kind == .RUIN && piece & 1 then p.stuff2 else p.stuff;
}

// Grass, planted in squares around whoever is looking and forgotten behind them.
PLOT        :: 8.0;
GRASS_FAR   :: 44.0;

Plot :: struct {
    shard: s32 = -1;
    x, z: s32;
    seen: int;
    count: u32;
    mid: V3;
}

plots: [GRASS_TILES] Plot;
plot_frame: int;
grass_runs: Runs;

plant :: (m: *Mesh, s: *Shard, px: int, pz: int) {
    d := Dice.{mix32(s.seed ^ mix32(cast,trunc(u32)(px*7919 + pz*104729)))};

    for 1..480 {
        x := (px + roll(*d))*PLOT;
        z := (pz + roll(*d))*PLOT;
        a := roll(*d)*TAU;
        k := roll(*d);
        big := roll(*d);
        inside, top, bottom, dx, dz := shard_heights(s, x, z);
        patch := noise(x*0.09, z*0.09, s.seed + 30)*0.9 + 0.62;

        if !inside || top - bottom < 0.8 || dx*dx + dz*dz > 0.42 || patch < k*0.75
            continue;

        foot := s.center + .{x, top - 0.03, z};
        up := unit(.{-dx, 1, -dz});
        c := tone3(turf_tone(s, x, z));
        tall := (0.17 + 0.25*big)*(0.7 + 0.5*clamp01(patch));
        n := facing(up, .GRASS);
        if big > 0.985 { tall *= 1.5; }

        for b: 0..3 {
            u := a + b*TAU/4 + big + k*2;
            o := V3.{cos(u), 0, sin(u)};
            side := V3.{-o.z, 0, o.x}*(0.016 + 0.012*k);
            at := foot + o*(0.05 + 0.09*k);
            high := tall*(0.75 + 0.10*b);
            sway := clamp(cast(int)(high/0.12 + 0.5), 1, 7);
            tip := at + o*(high*0.50) + .{0, high, 0};
            t := shift(c, 1.07 + 0.08*k);
            bloom := big > 0.988 && b < 3;
            if bloom  side *= 0.5;

            put(m, at - side, shift(c, 0.80), n);
            put(m, at + side, shift(c, 0.80), n);
            put(m, tip, t, facing(up, .GRASS, sway));

            if bloom {
                petal := ifx k < 0.4 then tone(0.92, 0.88, 0.80) else ifx k < 0.7
                    then tone(0.82, 0.52, 0.60) else tone(0.86, 0.70, 0.30);

                f := facing(up, .GRASS, sway);
                w := 0.030 + 0.016*k;

                for e: 0..4 {
                    v := e*TAU/5 + u;
                    h0 := V3.{cos(v)*w, 0.012, sin(v)*w};
                    h1 := V3.{cos(v + 0.95)*w, 0.012, sin(v + 0.95)*w};
                    put(m, tip - .{0, 0.008, 0}, shift(petal, 0.72), f);
                    put(m, tip + h0, petal, f);
                    put(m, tip + h1, petal, f);
                }
            }
        }
    }
}

grow_grass :: (eye: V3, dir: V3) {
    grass_runs.count = 0;
    plot_frame += 1;
    budget := ifx plot_frame < 3 then 170 else 5;

    for * s, si: land.shards {
        q := eye - s.center;

        if q.x*q.x + q.z*q.z > (s.radius*1.6 + GRASS_FAR)*(s.radius*1.6 + GRASS_FAR)
            || q.y > s.radius*0.4 + 70 || q.y < -s.depth - 20
            continue;

        cx := floor_int(q.x/PLOT);
        cz := floor_int(q.z/PLOT);

        for j: cz-6..cz+6  for i: cx-6..cx+6 {
            mx := (i + 0.5)*PLOT;
            mz := (j + 0.5)*PLOT;
            ex := mx - q.x;
            ez := mz - q.z;
            if ex*ex + ez*ez > GRASS_FAR*GRASS_FAR  continue;
            inside, top, bottom := shard_heights(s, mx, mz);
            if !inside || top - bottom < -7 || abs(top - q.y) > 75  continue;

            at := s.center + .{mx, top, mz};
            view := at - eye;
            along := dot(view, dir);
            if along < -9  continue;

            have := -1;
            old := -1;

            for * k, n: plots {
                if k.shard == si && k.x == i && k.z == j {
                    have = n;
                    break;
                }

                if k.seen < plot_frame - 3 && (old < 0 || k.seen < plots[old].seen)
                    old = n;
            }

            if have < 0 {
                if old < 0 || !budget  continue;
                budget -= 1;
                have = old;
                m := Mesh.{data = grass_vertices.data + have*GRASS_EACH, capacity = GRASS_EACH};
                plant(*m, s, i, j);
                c := m.count;
                if c  upload("grass_vertices", have*GRASS_EACH, c);

                plots[have] = .{xx si, xx i, xx j, 0, xx c, at};
            }

            plots[have].seen = plot_frame;

            if plots[have].count
                add_run(*grass_runs, .{xx (have*GRASS_EACH), plots[have].count});
        }
    }
}

forget_grass :: () {
    for * plots  it.shard = -1;
    plot_frame = 0;
}
