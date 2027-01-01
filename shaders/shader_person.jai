//
// People
//

WHO_ROW  :: 234;    // after 78 bones: the place of this person's clothes in `cloth`
SKIN_ROW :: 235;
PART_ROW :: 236;    // w: 0 for a part that is not worn, or 1 and how many meters wider it is

Person_Corner :: struct {
    at:     Vector4;
    face:   Vector4;
    along:  Vector4;
    uv:     Vector2;
    bone:   [4] s32;
    weight: Vector4;
    who:    s32;
}

Person_Surface :: struct {
    screen:  Vector4;
    place:   Vector3;
    normal:  Vector3;
    tangent: Vector4;
    uv:      Vector2;
    tint:    Vector3;
    skin:    Vector3;
}

short_of :: (v: u32, which: u32) -> float {
    n := cast(s32)((v >> (which*16)) & 0xffff);
    if n > 32767  n -= 65536;
    return cast(float)n/32767;
}

// A vertex of a garment: `bone` is its cell of the grid, how far across and down it lies
// there, and how wide the grid is. grid_frame in cloth.jai does the same.
on_cloth :: (v: Person_Corner, wider: float) -> Person_Surface {
    out: Person_Surface;
    who   := person_rows[v.who*ROWS_EACH + WHO_ROW];
    first := cast(s32)(who.w)*SLOT_ROWS;
    x := cast(float)v.bone[1]/255;
    y := cast(float)v.bone[2]/255;
    ia := first + v.bone[0]*STATE_ROWS;
    ib := ia + STATE_ROWS;
    ic := ia + v.bone[3]*STATE_ROWS;
    id := ic + STATE_ROWS;

    a := cloth[ia].xyz;
    b := cloth[ib].xyz;
    c := cloth[ic].xyz;
    d := cloth[id].xyz;
    na := cloth[ia + 2].xyz;
    nb := cloth[ib + 2].xyz;
    nc := cloth[ic + 2].xyz;
    nd := cloth[id + 2].xyz;

    at := mix(mix(a, b, x), mix(c, d, x), y);
    n  := normalize(mix(mix(na, nb, x), mix(nc, nd, x), y));
    lift := na*(dot(a - at, na)*(1 - x)*(1 - y));
    lift += nb*(dot(b - at, nb)*x*(1 - y));
    lift += nc*(dot(c - at, nc)*(1 - x)*y);
    lift += nd*(dot(d - at, nd)*x*y);
    at += lift*0.6;

    t := mix(b - a, d - c, y);
    t = normalize(t - n*dot(t, n));
    s := cross(n, t);
    o := v.at.xyz*1.28;
    f := v.face.xyz;
    g := v.along.xyz;
    p := at + t*o.x + s*o.y + n*(o.z + wider);

    // The points are far apart, and a leg could show between them.
    room := wider + ifx v.bone[3] > 8 then 0.040 else 0.010;    // a cape lies over the other clothes
    for i: 0..LEGS-1 {
        leg := first + CLOTH_POINTS*STATE_ROWS + cast(s32)i*2;
        top  := cloth[leg];
        foot := cloth[leg + 1];
        line := foot.xyz - top.xyz;
        k := clamp(dot(p - top.xyz, line)/max(dot(line, line), 0.0001), 0, 1);
        off  := p - top.xyz - line*k;
        far  := length(off);
        wide := mix(top.w, foot.w, k) + room;
        if far < wide  p += off*((wide - far)/max(far, 0.0001));
    }
    out.place   = who.xyz + p;
    out.normal  = t*f.x + s*f.y + n*f.z;
    out.tangent = vec4(t*g.x + s*g.y + n*g.z, v.along.w);
    out.uv = v.uv;
    out.screen = to_screen(out.place);
    return out;
}

person_corner :: (vertex: int, thing: int) -> Person_Surface {
    r := person_vertices[person_indices[vertex]];
    v: Person_Corner;
    v.at     = .{short_of(r.at[0], 0), short_of(r.at[0], 1), short_of(r.at[1], 0), short_of(r.at[1], 1)};
    v.face   = signed_bytes(r.face);
    v.along  = signed_bytes(r.along);
    v.uv     = .{cast(float)(r.uv & 0xffff)/65535, cast(float)(r.uv >> 16)/65535};
    v.bone   = .[cast(s32)(r.bones & 255), cast(s32)((r.bones >> 8) & 255), cast(s32)((r.bones >> 16) & 255), cast(s32)(r.bones >> 24)];
    v.weight = bytes_of(r.parts);
    v.who    = cast(s32)thing;
    out: Person_Surface;
    part := person_rows[v.who*ROWS_EACH + PART_ROW + cast(s32)(v.at.w*32767 + 0.5)];
    if part.w < 0.5 { out.screen = vec4(0, 0, 0, 1); return out; }    // all in one spot: nothing

    if v.weight.x + v.weight.y + v.weight.z + v.weight.w < 0.5  out = on_cloth(v, part.w - 1);
    else                                                        out = on_bones(v, part.w - 1);
    out.tint = part.xyz;
    out.skin = person_rows[v.who*ROWS_EACH + SKIN_ROW].xyz;
    return out;
} @Vertices

on_bones :: (v: Person_Corner, wider: float) -> Person_Surface {
    out: Person_Surface;
    first := v.who*ROWS_EACH;
    b0 := first + v.bone[0]*3;
    b1 := first + v.bone[1]*3;
    b2 := first + v.bone[2]*3;
    b3 := first + v.bone[3]*3;
    w := v.weight;
    x := person_rows[b0]*w.x     + person_rows[b1]*w.y     + person_rows[b2]*w.z     + person_rows[b3]*w.w;
    y := person_rows[b0 + 1]*w.x + person_rows[b1 + 1]*w.y + person_rows[b2 + 1]*w.z + person_rows[b3 + 1]*w.w;
    z := person_rows[b0 + 2]*w.x + person_rows[b1 + 2]*w.y + person_rows[b2 + 2]*w.z + person_rows[b3 + 2]*w.w;

    n := v.face.xyz;
    p := vec4(v.at.xyz*1.28 + n*wider, 1);
    t := v.along.xyz;
    out.place   = vec3(dot(x, p), dot(y, p), dot(z, p));
    out.normal  = vec3(dot(x.xyz, n), dot(y.xyz, n), dot(z.xyz, n));
    out.tangent = vec4(dot(x.xyz, t), dot(y.xyz, t), dot(z.xyz, t), v.along.w);
    out.uv = v.uv;
    out.screen = to_screen(out.place);
    return out;
}

person_fragment :: (s: Person_Surface) -> Vector4 {
    paint := sample_color(s.uv);
    edge := clamp((paint.w - 0.5)/max(change(paint.w), 0.001) + 0.5, 0, 1);
    if edge < 0.5  discard();

    orm := sample_surface(s.uv);
    ao := orm.x;
    metal := orm.z;
    skin := 1 - smoothstep(0.3, 0.7, orm.w);
    sun := SUN_WAY;

    to_eye := frame.eye - s.place;
    far := length(to_eye);
    v := to_eye/far;
    flat := normalize(s.normal);
    g := normalize(cross(slope_x(s.place), slope_y(s.place)));
    if dot(g, v) < 0     g = -g;
    if dot(flat, g) < 0  flat = -flat;

    n := flat;
    if dot(s.tangent.xyz, s.tangent.xyz) > 0.01 {
        t := normalize(s.tangent.xyz - flat*dot(s.tangent.xyz, flat));
        b := cross(normalize(s.normal), t)*s.tangent.w;
        d := sample_normal(s.uv).xy*2 - vec2(1, 1);
        n = normalize(t*d.x + b*d.y + flat*sqrt(max(1 - dot(d, d), 0.05)));
    }

    // Toon light: a lit side, a narrow half tone and a shadow side with clean edges, so
    // that the planes of a face read.
    cloth := paint.xyz*s.tint;
    if s.tint.x < 0  cloth = s.tint*-sqrt(dot(paint.xyz, vec3(0.2126, 0.7152, 0.0722)));    // dyed
    base := mix(cloth, paint.xyz*s.skin, skin)*0.80;
    h := normalize(v + sun);
    nl := dot(n, sun);
    seen := 0.0;
    if nl > -0.05  seen = sun_seen(s.place, g, flat);

    soft := max(change(nl), 0.012);
    half := nl - mix(0.60, 0.40, skin);
    lit := (smoothstep(-soft, soft, nl - 0.06)*0.62
        + smoothstep(-soft, soft, half)*0.38)*smoothstep(0.35, 0.65, seen);

    sky := 0.5 + 0.5*smoothstep(-0.08, 0.08, n.y + 0.15);
    dark := mix(vec3(0.30, 0.27, 0.36), vec3(0.42, 0.43, 0.60), sky);
    dark *= mix(mix(0.72, 0.90, skin), 1.0, smoothstep(0.45, 0.65, ao));
    lit *= mix(1.0, smoothstep(0.40, 0.60, ao)*0.35 + 0.65, 1 - skin);

    c := base*(dark + vec3(1.50, 1.24, 0.98)*lit);
    c += base*vec3(0.20, 0.05, 0.02)*(skin*(1 - lit));
    c += (base*0.6 + 0.12)*(metal*smoothstep(0.90, 0.93, dot(n, h))*seen*1.1);
    rim := smoothstep(0.66, 0.72, 1 - max(dot(n, v), 0))*max(n.y*0.5 + 0.5, 0)*0.38;
    c += base*air(vec3(-v.x, 0.15, -v.z))*rim;
    return vec4(film(haze(c, s.place, far, v, 0)), 1);
} @Shader

