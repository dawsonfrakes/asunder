//
// Cloth. Every point of every garment is worked on at once, in turns: cloth_begin, then for each step cloth_move and five
// times cloth_hold, which goes from `here` to `next` and back by turns, and cloth_end. See move_cloth in client_play/card.jai.
//

FALL        :: 11.0;
AIR_ACROSS  :: 0.55;    // how hard the air pushes on cloth that faces it
AIR_ALONG   :: 0.13;    // and drags on cloth it runs along
AIR_MOST    :: 95.0;
STRIP_AIR   :: 0.22;    // scarves and sashes are heavy for their size: they hang, and swing
STRIP_WIDE  :: 3.0;     // points across one. No other garment is so narrow
FASTEST     :: 16.0;    // relative to the wearer
SHEAR       :: 0.45;
BEND        :: 0.06;

// What the thread between two points asks of the first.
pull :: (p: Vector4, other: Vector4, length_wanted: float, strength: float) -> Vector4 {
    if other.w < -0.5  return vec4(0);
    d     := other.xyz - p.xyz;
    far   := max(length(d), 0.00001);
    share := ifx other.w > 0.5 then 0.5 else 1.0;
    return vec4(d*((far - length_wanted)/far*share*strength), strength);
}

// Which side the cloth turns outward, from its neighbours
facing_of :: (first: s32, i: s32, info: Vector4) -> Vector3 {
    x, y, nu, nv := cast(s32)info.x, cast(s32)info.y, cast(s32)info.z, cast(s32)info.w;
    l := ifx x > 0      then i - 1  else i;
    r := ifx x < nu - 1 then i + 1  else i;
    u := ifx y > 0      then i - nu else i;
    d := ifx y < nv - 1 then i + nu else i;
    n := cross(loom[first + r].here.xyz - loom[first + l].here.xyz, loom[first + d].here.xyz - loom[first + u].here.xyz);
    return n/max(length(n), 0.0000001);
}

// Out of the body, by the shortest way.
keep_out :: (at: Vector3, squeeze: float, thick: float, table: s32, bones: s32, stand: Vector3) -> Vector3 {
    p := at;
    for i: 0..BODY_SHAPES-1 {
        r := table + CLOTH_POINTS*POINT_ROWS + cast(s32)i*3;
        a := cloth_rest[r];
        if a.w <= 0  continue;
        end  := cloth_rest[r + 1];
        side := cloth_rest[r + 2];
        b := bones + cast(s32)end.w*3;
        x, y, z := person_rows[b], person_rows[b + 1], person_rows[b + 2];
        at_bone := vec3(x.w, y.w, z.w) - stand;
        d := p - at_bone;
        // where it would be in the pose the body was made in
        q := x.xyz*d.x + y.xyz*d.y + z.xyz*d.z;
        q.x *= side.x;
        ab  := end.xyz - a.xyz;
        k   := clamp(dot(q - a.xyz, ab)/max(dot(ab, ab), 0.000001), 0, 1);
        out := q - a.xyz - ab*k;
        far := length(out);
        wide := (mix(a.w, side.y, k) + thick)*squeeze;
        if far >= wide  continue;
        q += out*((wide - far)/max(far, 0.00001));
        q.x /= side.x;
        p = vec3(dot(x.xyz, q), dot(y.xyz, q), dot(z.xyz, q)) + at_bone;
    }
    return p;
}

cloth_begin :: (id: int) {
    who   := wearers[id/CLOTH_POINTS];
    i     := cast(s32)(id % CLOTH_POINTS);
    state := who.slot*SLOT_ROWS;
    table := who.kind*KIND_ROWS;
    bones := who.row*ROWS_EACH;

    // The legs, for on_cloth
    if i < LEGS {
        shape := table + CLOTH_POINTS*POINT_ROWS + (FIRST_LEG + i)*3;
        a, b  := cloth_rest[shape], cloth_rest[shape + 1];
        c := bones + cast(s32)b.w*3;
        x, y, z := person_rows[c], person_rows[c + 1], person_rows[c + 2];
        to := state + CLOTH_POINTS*STATE_ROWS + i*2;
        top, foot := vec4(a.xyz, 1), vec4(b.xyz, 1);
        cloth[to]     = vec4(vec3(dot(x, top),  dot(y, top),  dot(z, top))  - who.at, a.w);
        cloth[to + 1] = vec4(vec3(dot(x, foot), dot(y, foot), dot(z, foot)) - who.at, cloth_rest[shape + 2].y);
    }

    r    := table + i*POINT_ROWS;
    rest := cloth_rest[r];
    b    := cloth_rest[r + 1];
    w    := cloth_rest[r + 2];
    used := cloth_rest[r + 3].z;
    b0, b1, b2, b3 := bones + cast(s32)b.x*3, bones + cast(s32)b.y*3, bones + cast(s32)b.z*3, bones + cast(s32)b.w*3;
    x := person_rows[b0]*w.x     + person_rows[b1]*w.y     + person_rows[b2]*w.z     + person_rows[b3]*w.w;
    y := person_rows[b0 + 1]*w.x + person_rows[b1 + 1]*w.y + person_rows[b2 + 1]*w.z + person_rows[b3 + 1]*w.w;
    z := person_rows[b0 + 2]*w.x + person_rows[b1 + 2]*w.y + person_rows[b2 + 2]*w.z + person_rows[b3 + 2]*w.w;
    p := vec4(rest.xyz, 1);
    goal  := vec3(dot(x, p), dot(y, p), dot(z, p)) - who.at;
    start := cloth[state + i*STATE_ROWS].xyz;
    speed := cloth[state + i*STATE_ROWS + 1].xyz;
    if who.fresh > 0.5 { start = goal; speed = vec3(0); }
    kind := 1.0;
    if rest.w >= 1  kind = 0;
    if used < 1     kind = -1;
    loom[id].here  = vec4(start, kind);
    loom[id].goal  = vec4(goal, 0);
    loom[id].start = start;
    loom[id].speed = speed;
} @Compute

// The points are kept relative to the wearer, so only what they lag behind moves them.
carried_by :: (who: Wearer) -> Vector3 {
    if who.fresh > 0.5  return vec3(0);
    return who.moved/max(who.step*cast(float)who.steps, 0.0001);
}

cloth_move :: (id: int) {
    who  := wearers[id/CLOTH_POINTS];
    i    := cast(s32)(id % CLOTH_POINTS);
    info := cloth_rest[who.kind*KIND_ROWS + i*POINT_ROWS + 3];
    p    := loom[id].here;
    step := loom[id].goal.w + 1;
    loom[id].goal.w = step;
    loom[id].from   = p.xyz;
    dt   := who.step;
    if p.w > 0.5 {
        carried := carried_by(who);
        speed   := loom[id].speed;
        n := facing_of(cast(s32)id - i, i, info);

        // Eddies, carried along by the wind: this is what makes cloth flap.
        world  := who.at + p.xyz;
        t      := who.time;
        strong := length(who.wind);
        gust   := vec3(sin(world.y*5.3 + world.x*3.1 - t*7.9) + sin(world.z*8.7 - t*13.1)*0.6,
                       sin(world.x*4.7 + world.z*3.9 - t*9.7)*0.7,
                       sin(world.y*4.1 - world.x*6.3 - t*8.9) + sin(world.x*7.9 + t*11.7)*0.6);
        air := who.wind + gust*(strong*0.30) - speed;

        through := dot(air, n);
        push    := n*(through*abs(through)*AIR_ACROSS) + air*(length(air)*AIR_ALONG);
        if info.z == STRIP_WIDE  push = push*STRIP_AIR;
        push  = push*min(1.0, AIR_MOST/max(length(push), 0.001));
        speed = speed + (push - vec3(0, FALL, 0))*dt;

        slip := speed - carried;
        slip  = slip*(min(1.0, FASTEST/max(length(slip), 0.001))*exp(-dt*0.7));
        loom[id].speed = carried + slip;
        p = vec4(p.xyz + slip*dt, p.w);
    } else p = vec4(mix(loom[id].start, loom[id].goal.xyz, step/cast(float)who.steps), p.w);
    loom[id].next = p;
} @Compute

hold :: (id: int, back: bool) -> Vector4 {
    p := ifx back then loom[id].next else loom[id].here;
    if p.w <= 0.5  return p;
    who   := wearers[id/CLOTH_POINTS];
    i     := cast(s32)(id % CLOTH_POINTS);
    first := cast(s32)id - i;
    table := who.kind*KIND_ROWS;
    r     := table + i*POINT_ROWS;
    rest  := cloth_rest[r];
    info  := cloth_rest[r + 3];
    more  := cloth_rest[r + 4];
    x, y, nu, nv := cast(s32)info.x, cast(s32)info.y, cast(s32)info.z, cast(s32)info.w;

    sum := vec4(0);
    for k: 0..11 {
        dx, dy: s32;
        strength := 1.0;
        if k < 8 {    // the eight around it
            n := cast(s32)ifx k < 4 then k else k + 1;
            dx = n % 3 - 1;
            dy = n/3 - 1;
            if dx != 0 && dy != 0  strength = SHEAR;
        } else {      // and the next but one on each side
            strength = BEND;
            if k == 8   dx = -2;
            if k == 9   dx = 2;
            if k == 10  dy = -2;
            if k == 11  dy = 2;
        }
        if x + dx < 0 || x + dx >= nu || y + dy < 0 || y + dy >= nv  continue;
        o := i + dx + dy*nu;
        other := ifx back then loom[first + o].next else loom[first + o].here;
        sum += pull(p, other, length(cloth_rest[table + o*POINT_ROWS].xyz - rest.xyz), strength);
    }
    q := p.xyz + sum.xyz*(1.7/max(sum.w, 1));
    q  = mix(q, loom[id].goal.xyz, rest.w*0.35);

    // Never further from where it is sewn on than the cloth is long.
    top  := first + cast(s32)more.x;
    sewn := ifx back then loom[top].next.xyz else loom[top].here.xyz;
    line := q - sewn;
    far  := length(line);
    if far > more.y*1.02  q = sewn + line*(more.y*1.02/far);

    q   = keep_out(q, more.z, more.w, table, who.row*ROWS_EACH, who.at);
    q.y = max(q.y, who.floor + 0.015);
    return vec4(q, p.w);
}

cloth_hold      :: (id: int) { loom[id].here = hold(id, true); } @Compute
cloth_hold_back :: (id: int) { loom[id].next = hold(id, false); } @Compute

// After five rounds the points are in `here` again
cloth_slow :: (id: int) {
    who := wearers[id/CLOTH_POINTS];
    loom[id].speed = carried_by(who) + (loom[id].here.xyz - loom[id].from)/who.step;
} @Compute

cloth_end :: (id: int) {
    who  := wearers[id/CLOTH_POINTS];
    i    := cast(s32)(id % CLOTH_POINTS);
    info := cloth_rest[who.kind*KIND_ROWS + i*POINT_ROWS + 3];
    s    := who.slot*SLOT_ROWS + i*STATE_ROWS;
    cloth[s]     = loom[id].here;
    cloth[s + 1] = vec4(loom[id].speed, 0);
    n := vec3(0, 1, 0);
    if info.z > 0  n = facing_of(cast(s32)id - i, i, info);
    cloth[s + 2] = vec4(n, 0);
} @Compute
