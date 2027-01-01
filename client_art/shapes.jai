// Every shape and color of the islands and ships is made from code. Only the people come from a
// file (person.jai).
// This file has the tools: colors, faces, and smooth skins stretched over points.
V3 :: Vector3;

tone :: (r: float, g: float, b: float, glow := 0.0) -> u32 {
    q :: (x: float) -> u32 { return cast(u32)(clamp01(x)*255 + 0.5); }
    return q(r) | (q(g) << 8) | (q(b) << 16) | (q(1 - glow) << 24);
}

tone3 :: (c: V3, a := 1.0) -> u32 { return tone(c.x, c.y, c.z, 1 - a); }

shift :: (c: u32, k: float) -> u32 {
    r := cast(float)(c & 255)/255*k;
    g := cast(float)((c >> 8) & 255)/255*k;
    b := cast(float)((c >> 16) & 255)/255*k;
    return tone(r, g, b, 1 - cast(float)(c >> 24)/255);
}

mixed :: (a: u32, b: u32, k: float) -> u32 {
    o: u32;

    for 0..3 {
        s := cast(u32)it*8;
        x := cast(float)((a >> s) & 255);
        y := cast(float)((b >> s) & 255);
        v := cast(u32)(x + (y - x)*clamp01(k) + 0.5);
        o |= v << s;
    }

    return o;
}

// A stretch of land_vertices, or of others
Run :: struct { first, count: u32; }


// the numbers are those in world.frag
Stuff :: enum u8 {
    PLAIN;
    LAND;
    ROCK;
    LEAF;
    GRASS;
    METAL;
    SKIN;
    SMOKE;    // this and FIRE are seen through, and glow says how much
    FIRE;
    STORM;    // a sheet of a wall of weather. The red of its color is the kind
    STREAK;   // rain, sand and lightning, plain and see-through
}

facing :: (n: V3, stuff := Stuff.PLAIN, sway := 0) -> u32 {
    q :: (x: float) -> u32 {
        i := cast(s32)(clampf(x, -1, 1)*127);
        return cast(u32)(i & 255);
    }

    return q(n.x) | (q(n.y) << 8) | (q(n.z) << 16) | (
        ((cast(u32)sway)*16 + (cast(u32)stuff))*16777216);
}

put :: (m: *Mesh, p: V3, c: u32, n: u32) {
    if m.count >= m.capacity { m.dropped += 1; return; }
    v := m.data + m.count;
    m.count += 1;
    v.* = .{p, c, n};
}

tri3 :: (m: *Mesh, a: V3, b: V3, c: V3, col: u32, stuff := Stuff.PLAIN) {
    n := facing(unit(cross(b - a, c - a)), stuff);
    put(m, a, col, n);
    put(m, b, col, n);
    put(m, c, col, n);
}

quad4 :: (m: *Mesh, a: V3, b: V3, c: V3, d: V3, col: u32, stuff := Stuff.PLAIN) {
    n := facing(unit(cross(b - a, c - a)), stuff);
    put(m, a, col, n);
    put(m, b, col, n);
    put(m, c, col, n);
    put(m, a, col, n);
    put(m, c, col, n);
    put(m, d, col, n);
}

Stance :: struct {
    at: V3;
    rot: Quaternion = .{0, 0, 0, 1};
}

apply :: (p: Stance, v: V3) -> V3 { return p.at + turn(p.rot, v); }

inside_of :: (p: Stance, at: V3, rot := Quaternion.{0, 0, 0, 1}) -> Stance {
    return .{apply(p, at), qmul(p.rot, rot)};
}

// p, turned about a point of its own
hinged :: (p: Stance, pivot: V3, rot: Quaternion) -> Stance {
    q := qmul(p.rot, rot);
    return .{apply(p, pivot) - turn(q, pivot), q};
}

between3 :: (a: V3, b: V3, k: float) -> V3 { return a + (b - a)*k; }

on :: (o: Stance, x: float, y: float, z: float) -> V3 { return apply(o, .{x, y, z}); }

box :: (m: *Mesh, p: Stance, c: V3, h: V3, col: u32, stuff := Stuff.PLAIN) {
    v: [8] V3 = ---;

    for 0..7
        v[it] = apply(p, c + .{ifx it & 1 then h.x else -h.x, ifx it & 2 then h.y
            else -h.y, ifx it & 4 then h.z else -h.z});

    quad4(m, v[0], v[1], v[3], v[2], col, stuff);
    quad4(m, v[4], v[6], v[7], v[5], col, stuff);
    quad4(m, v[0], v[4], v[5], v[1], col, stuff);
    quad4(m, v[2], v[3], v[7], v[6], col, stuff);
    quad4(m, v[0], v[2], v[6], v[4], col, stuff);
    quad4(m, v[1], v[5], v[7], v[3], col, stuff);
}

// A box with its edges cut, so that light finds them.
block :: (m: *Mesh, p: Stance, c: V3, h: V3, cut: float, col: u32, stuff := Stuff.PLAIN) {
    k := min(cut, min(h.x, min(h.y, h.z))*0.6);
    s: [16] V3 = ---;

    for j: 0..1 {
        y := ifx j then h.y else -h.y;
        x := h.x - k;
        z := h.z - k;
        o := V3.[.{-x, y, -z}, .{x, y, -z}, .{x, y, z}, .{-x, y, z}];

        for 0..3 {
            s[j*8+it] = apply(p, c + o[it]);
            q := o[it];
            q.x = ifx q.x > 0 then h.x else -h.x;
            q.z = ifx q.z > 0 then h.z else -h.z;
            q.y = ifx j then h.y - k else k - h.y;
            s[j*8+4+it] = apply(p, c + q);
        }
    }

    quad4(m, s[0], s[1], s[2], s[3], col, stuff);
    quad4(m, s[8], s[9], s[10], s[11], col, stuff);

    for i: 0..3 {
        n := (i + 1) & 3;
        quad4(m, s[4+i], s[4+n], s[12+n], s[12+i], col, stuff);
        quad4(m, s[i], s[n], s[4+n], s[4+i], shift(col, 0.9), stuff);
        quad4(m, s[8+i], s[8+n], s[12+n], s[12+i], shift(col, 1.1), stuff);
    }
}

// A smooth skin over rows of points. Rows that shrink to a point close it.
sheet :: (m: *Mesh, p: [] V3, c: [] u32, nu: int, nv: int, stuff := Stuff.PLAIN, wrap := true,
    sway := 0) {

    ns: [1024] u32 = ---;
    assert(nu*nv <= 1024 && p.count >= nu*nv);

    for j: 0..nv-1  for i: 0..nu-1 {
        l := ifx i then i - 1 else ifx wrap then nu - 1 else 0;
        r := ifx i < nu - 1 then i + 1 else ifx wrap then 0 else i;
        b := max(j - 1, 0);
        t := min(j + 1, nv - 1);
        at := p[j*nu+i];

        du := p[j*nu+r] - p[j*nu+l];
        dv := p[t*nu+i] - p[b*nu+i];
        n := cross(du, dv);

        if dot(n, n) < 0.0000000001 {
            mid: V3;
            row := ifx j then j - 1 else 1;
            for 0..nu-1  mid += p[row*nu+it];
            n = at - mid*(1.0/nu);
        }

        ns[j*nu+i] = facing(unit(n), stuff, sway);
    }

    same :: (a: V3, b: V3) -> bool { return a.x == b.x && a.y == b.y && a.z == b.z; }

    for j: 0..nv-2  for i: 0..ifx wrap then nu-1 else nu-2 {
        e := (i + 1)%nu;
        a := j*nu + i;
        b := j*nu + e;
        d := a + nu;
        f := b + nu;

        if !same(p[a], p[b]) {
            put(m, p[a], c[a], ns[a]);
            put(m, p[b], c[b], ns[b]);
            put(m, p[f], c[f], ns[f]);
        }

        if !same(p[d], p[f]) {
            put(m, p[a], c[a], ns[a]);
            put(m, p[f], c[f], ns[f]);
            put(m, p[d], c[d], ns[d]);
        }
    }
}

// Ovals threaded on a line, skinned over: limbs, trunks, casings, spires.
Ring :: struct {
    at, x, z: V3;
    c: u32;
}

flat_ring :: (y: float, x: float, z: float, c: u32, mx := 0.0, mz := 0.0) -> Ring {
    return .{.{mx, y, mz}, .{x, 0, 0}, .{0, 0, z}, c};
}

coarse := false;    // for things far off: half the sides

loft :: (m: *Mesh, o: Stance, r: [] Ring, sides: int, stuff := Stuff.PLAIN, caps := true) {
    n := ifx coarse then max(4, sides/2) else sides;
    p: [512] V3 = ---;
    c: [512] u32 = ---;
    cs, sn: [32] float = ---;
    assert(n <= 32 && r.count*n <= 512);

    for 0..n-1 {
        cs[it] = cos(it*TAU/n);
        sn[it] = sin(it*TAU/n);
    }

    for * q, j: r {
        at := apply(o, q.at);
        x := turn(o.rot, q.x);
        z := turn(o.rot, q.z);

        for 0..n-1 {
            p[j*n+it] = at + x*cs[it] + z*sn[it];
            c[j*n+it] = q.c;
        }
    }

    sheet(m, p, c, n, r.count, stuff);

    if caps  for end: 0..1 {
        q := *r[ifx end then r.count-1 else 0];
        if vlen(q.x) < 0.004  continue;
        at := apply(o, q.at);
        k := ifx end then (r.count - 1)*n else 0;
        for 0..n-1  tri3(m, at, p[k+it], p[k+(it + 1)%n], q.c, stuff);
    }
}

tube :: (m: *Mesh, a: V3, b: V3, ra: float, rb: float, n: int, col: u32, stuff := Stuff.PLAIN,
    caps := true) {

    d := unit(b - a);
    s := unit(ifx abs(d.y) < 0.9 then cross(d, .{0, 1, 0}) else cross(d, .{1, 0, 0}));
    t := cross(d, s);
    loft(m, .{}, .[Ring.{a, s*ra, t*ra, col}, .{b, s*rb, t*rb, col}], n, stuff, caps);
}

// A lump: rough, squashed, dark beneath and light above.
blob :: (m: *Mesh, at: V3, size: V3, yaw: float, low: u32, high: u32, rough: float, seed: u32,
    nu: int, nv: int, stuff: Stuff, sway := 0) {

    p: [512] V3 = ---;
    c: [512] u32 = ---;
    cy := cos(yaw);
    sy := sin(yaw);

    for j: 0..nv-1 {
        v := (cast(float)j/(nv - 1) - 0.5)*PI;
        y := sin(v);
        r := cos(v);
        if j == 0 || j == nv - 1  r = 0;

        for i: 0..nu-1 {
            u := i*TAU/nu;
            x := cos(u)*r;
            z := sin(u)*r;
            k := lump_skin(.{x, y, z}, rough, seed);
            q := V3.{x*size.x, y*size.y, z*size.z}*k;
            p[j*nu+i] = at + .{q.x*cy - q.z*sy, q.y, q.x*sy + q.z*cy};
            c[j*nu+i] = mixed(low, high, y*0.5 + 0.5 + 0.25*(k - 1)/max(rough, 0.01));
        }
    }

    sheet(m, p, c, nu, nv, stuff, true, sway);
}

// The colors of the materials, in the order of MATERIALS.
STUFF_TONE :: V3.[
    .{0.66, 0.43, 0.29}, .{0.70, 0.60, 0.44}, .{0.62, 0.45, 0.26}, .{0.67, 0.55, 0.38},    // cedar to elm
    .{0.82, 0.76, 0.64}, .{0.77, 0.69, 0.55}, .{0.49, 0.36, 0.25}, .{0.41, 0.29, 0.20},    // birch to palm
    .{0.76, 0.76, 0.77}, .{0.56, 0.56, 0.60}, .{0.68, 0.67, 0.58}, .{0.43, 0.41, 0.39},    // aluminium to iron
    .{0.45, 0.52, 0.36}, .{0.70, 0.68, 0.62}, .{0.23, 0.21, 0.18}, .{0.38, 0.45, 0.43},    // bronze to epilar
    .{0.52, 0.50, 0.51}, .{0.43, 0.30, 0.56}, .{0.74, 0.43, 0.27}, .{0.36, 0.37, 0.43},    // steel to lead
    .{0.83, 0.83, 0.86}, .{0.29, 0.33, 0.43}, .{0.86, 0.66, 0.26},                         // silver to gold
    .{0.80, 0.70, 0.55}, .{0.90, 0.88, 0.82}, .{0.78, 0.58, 0.30},
    .{0.36, 0.36, 0.42}, .{0.80, 0.16, 0.26}, .{0.72, 0.42, 0.24}, .{0.95, 0.66, 0.24},
    .{0.72, 0.20, 0.14}, .{0.88, 0.76, 0.55}];    // and of GOODS

lit_tone :: (c: V3, k: float) -> u32 { return tone(c.x, c.y, c.z, k); }

stuff_tone :: (stuff: int, k := 1.0) -> u32 { return tone3(STUFF_TONE[stuff]*k); }

// Neighbours are drawn together.
add_run :: (l: *Runs, r: Run) {
    if !r.count  return;
    if l.count {
        p := *l.data[l.count-1];
        if p.first + p.count == r.first { p.count += r.count; return; }
    }
    list_add(l, r);
}
