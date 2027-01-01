//
// Islands, ships and everything else that is built from colored triangles
//

World_Vertex :: struct {
    at:     Vector3;
    color:  Vector4;
    facing: Vector4;    // the last: what it is made of, and how far the wind moves it
}

World_Surface :: struct {
    screen: Vector4;
    place:  Vector3;
    tint:   Vector4;
    normal: Vector3;
    stuff:  s32;
}

corner_of :: (v: Vertex) -> World_Vertex { return .{v.p, bytes_of(v.c), signed_bytes(v.n)}; }

moving_corner :: (vertex: int, thing: int) -> World_Surface { return stand(corner_of(moving_vertices[vertex])); } @Vertices
land_corner   :: (vertex: int, thing: int) -> World_Surface { return stand(corner_of(land_vertices[vertex])); } @Vertices
grass_corner  :: (vertex: int, thing: int) -> World_Surface { return stand(corner_of(grass_vertices[vertex])); } @Vertices

// The same for a model that stands in many places
model_corner :: (vertex: int, thing: int) -> World_Surface {
    place := stands[thing];
    pair  := model_indices[vertex >> 1];
    index := cast(s32)(ifx (vertex & 1) != 0 then pair >> 16 else pair & 0xffff);
    m := corner_of(model_vertices[place.first_vertex + index]);
    tint := bytes_of(place.tint);
    slope := place.slope;
    c := cos(place.yaw);
    s := sin(place.yaw);
    p := m.at*place.scale;
    n := m.facing;
    v: World_Vertex;
    at := vec3(p.x*c - p.z*s, p.y, p.x*s + p.z*c);
    k  := clamp(1 - m.at.y*0.25, 0, 1);
    at.y += (at.x*slope.x + at.z*slope.y)*k;
    v.at     = at + place.at;
    v.facing = vec4(n.x*c - n.z*s - slope.x*k*n.y, n.y, n.x*s + n.z*c - slope.y*k*n.y, n.w);

    // On all lands but the first only leaves take on the color, and rock. See land_tint in world.jai.
    stuff := (cast(s32)(n.w*127 + 0.5)) & 15;
    v.color = m.color*vec4(tint.xyz, 1);
    if tint.w < 0.99 {
        if stuff == OF_LEAF {
            gray := dot(m.color.xyz, vec3(0.30, 0.59, 0.11));
            v.color = vec4(tint.xyz*(gray*2.1), m.color.w);
        } else if stuff == OF_ROCK  v.color.w = tint.w;
        else  v.color = m.color;
    }
    return stand(v);
} @Vertices

placed :: (from: World_Vertex, b: Fitting) -> World_Surface {
    v := from;
    p := vec4(v.at, 1);
    v.at = vec3(dot(b.x, p), dot(b.y, p), dot(b.z, p));
    // What is stretched one way leans the other way, so each column counts by its length
    l := b.x.xyz*b.x.xyz + b.y.xyz*b.y.xyz + b.z.xyz*b.z.xyz;
    n := v.facing.xyz/l;
    v.facing = vec4(normalize(vec3(dot(b.x.xyz, n), dot(b.y.xyz, n), dot(b.z.xyz, n))), v.facing.w);
    return stand(v);
}

hull_corner :: (vertex: int, thing: int) -> World_Surface { return placed(corner_of(land_vertices[vertex]), fittings[thing]); } @Vertices

TINT_WOOD  :: 7;    // of a model: these take a color from the ship
TINT_METAL :: 8;

fitting_corner :: (vertex: int, thing: int) -> World_Surface {
    b     := fittings[thing];
    pair  := model_indices[vertex >> 1];
    index := cast(s32)(ifx (vertex & 1) != 0 then pair >> 16 else pair & 0xffff);
    v     := corner_of(model_vertices[b.first_vertex + index]);
    stuff := (cast(s32)(v.facing.w*127 + 0.5)) & 15;
    if stuff == TINT_WOOD || stuff == TINT_METAL {
        v.color    = vec4(v.color.xyz*bytes_of(b.tint).xyz, v.color.w);
        v.facing.w = (ifx stuff == TINT_METAL then cast(float)OF_METAL else 0.0)/127;
    }
    return placed(v, b);
} @Vertices

stand :: (v: World_Vertex) -> World_Surface {
    out: World_Surface;
    w := cast(s32)(v.facing.w*127 + 0.5);
    out.stuff = w & 15;
    sway := cast(float)(w >> 4);

    p := v.at;
    if out.stuff == OF_GRASS {
        // Grass shrinks into the ground where it ends.
        away := vec2(frame.eye.x - p.x, frame.eye.z - p.z);
        near := 1 - smoothstep(26, 43, length(away));
        p.y -= sway*0.12*(1 - near)*1.1;
    }
    if sway > 0 {
        t := look_now[0].time*1.7;
        gust := 0.6 + 0.4*sin(t*0.31 + v.at.x*0.031 + v.at.z*0.023);
        p.x += sin(t + v.at.x*0.42 + v.at.z*0.17)*sway*0.017*gust;
        p.z += cos(t*0.83 + v.at.z*0.39 + v.at.y*0.3)*sway*0.017*gust;
    }

    out.place = p;
    out.tint = v.color;
    out.normal = v.facing.xyz;
    out.screen = to_screen(p);
    return out;
}

world_fragment :: (s: World_Surface) -> Vector4 {
    to_eye := frame.eye - s.place;
    far := length(to_eye);
    v := to_eye/far;
    sun := SUN_WAY;

    g := normalize(cross(slope_x(s.place), slope_y(s.place)));
    if dot(g, v) < 0  g = -g;
    n := normalize(s.normal);
    if s.stuff != OF_LEAF && s.stuff != OF_GRASS && dot(n, g) < 0  n = -n;

    base := pow(s.tint.xyz, 2.2);
    glow := 1 - s.tint.w;
    ao := 1.0;

    if s.stuff == OF_LAND || s.stuff == OF_ROCK {
        turned := glow;    // of rock: which land it is on
        fine := 1 - smoothstep(40, 220, far);
        q := s.place*vec3(0.17, 0.30, 0.17);
        a := noised(q);
        b := noised(q*2.7 + 7);
        e := vec4(0.5, 0, 0, 0);
        if fine > 0  e = noised(q*8.3 + 3);

        slope := (slope_of(a)*0.221 + slope_of(b)*0.253)*vec3(1, 1.7, 1) + slope_of(e)*(fine*0.24);
        broken := a.x*0.45 + b.x*0.35 + e.x*0.20;

        soil := base;
        turf := smoothstep(0.60, 0.72, n.y + (broken - 0.5)*0.42);
        if s.stuff == OF_LAND { soil = vec3(0.232, 0.216, 0.258); glow = 0; }
        else { turf *= smoothstep(0.62, 0.8, n.y); glow = 0; }

        bump  := normalize(n - (slope - n*dot(slope, n))*0.42);
        ridge := smoothstep(0.22, 0.80, broken);
        rock  := mix(soil*0.80, soil*vec3(1.34, 1.28, 1.22), ridge);
        band  := smoothstep(0.5, 0.8, noised(s.place*vec3(0.02, 0.16, 0.02)).x)*0.6;
        rock = mix(rock, rock*vec3(1.16, 1.0, 0.86), band);

        grass := vec3(0.24, 0.36, 0.10);
        if s.stuff == OF_LAND  grass = base;
        else {
            k := turned*12.75;    // 255 to 20 for each
            if k > 0.5  grass = vec3(0.40, 0.29, 0.07);
            if k > 1.5  grass = vec3(0.07, 0.22, 0.13);
            if k > 2.5  grass = vec3(0.22, 0.12, 0.22);
            if k > 3.5  grass = vec3(0.30, 0.11, 0.05);
            if k > 4.5  grass = vec3(0.42, 0.42, 0.46);
            if k > 5.5  grass = vec3(0.08, 0.13, 0.24);
            if k > 6.5  grass = vec3(0.12, 0.09, 0.09);
        }
        grass *= 0.84 + 0.32*b.x + 0.10*(e.x - 0.5)*fine;

        ao = mix(0.78 + 0.22*ridge, 1.0, turf);
        if s.stuff == OF_LAND  ao *= mix(1.0, s.tint.w, 0.85);
        base = mix(rock, grass, turf);
        n = normalize(mix(bump, normalize(n - slope*0.07), turf));
    }

    leafy := s.stuff == OF_LEAF || s.stuff == OF_GRASS;
    nl  := dot(n, sun);
    lit := max(nl, 0);
    if leafy            lit = clamp(nl*0.72 + 0.28, 0, 1);
    if s.stuff == OF_SKIN  lit = clamp(nl*0.8 + 0.2, 0, 1);
    seen := 1.0;
    if lit > 0  seen = sun_seen(s.place, g, n);

    ambient := mix(vec3(0.24, 0.22, 0.28), vec3(0.40, 0.45, 0.63), n.y*0.5 + 0.5)*ao;
    c := base*(ambient + vec3(1.72, 1.42, 1.10)*(lit*seen*mix(1.0, ao, 0.5)));

    if leafy  c += base*vec3(1.1, 1.0, 0.35)*(pow(max(dot(-v, sun), 0), 3)*seen*0.45);
    if s.stuff == OF_METAL {
        h := normalize(v + sun);
        c += (base*0.5 + 0.10)*(pow(max(dot(n, h), 0), 28)*seen*2.2);
        c += base*air(reflect(-v, n))*0.38;
    }
    if s.stuff == OF_SKIN  c += base*vec3(0.50, 0.18, 0.10)*(pow(1 - abs(nl), 3)*0.35);

    c += base*air(vec3(-v.x, 0.15, -v.z))*(pow(1 - max(dot(n, v), 0), 4)*0.45*ao);
    c += base*(glow*(2.4 + 0.4*sin(look_now[0].time*1.7 + s.place.x*0.3)));
    return vec4(film(haze(c, s.place, far, v, glow)), 1);
} @Shader

// One of the sheets that a wall of weather is painted on. They stand one behind another, each with
// its own part of the painting at its own size, and slide along at different speeds.
// tint.x: 0 wind, 0.5 storm, 1 sand. tint.y: another number for each sheet. tint.z: 1 for the two faces,
// where the weather begins and ends. Those are firm to the last metre, and one flies through them.
sheet :: (s: World_Surface, n: Vector3, v: Vector3, far: float) -> Vector4 {
    storm := smoothstep(0.2, 0.4, s.tint.x) - smoothstep(0.6, 0.8, s.tint.x);
    sand  := smoothstep(0.6, 0.8, s.tint.x);
    wind  := 1 - storm - sand;
    t     := look_now[0].time;
    r     := fract(s.tint.y*7.31);
    along := s.place.x*n.z - s.place.z*n.x;
    face  := s.tint.z;
    speed := (26*wind + 13*storm + 20*sand)*(0.7 + 0.6*r)*(1 - 0.5*face);

    long := 2500*(0.85 + 0.45*r);
    high := 1380*(0.92 + 0.16*r);
    top  := 1010 + 130*(fract(s.tint.y*3.7) - 0.5);
    x := (along - t*speed)/long + s.tint.y*5;
    y := (top - s.place.y)/high;
    if y < 0.002 || y > 0.998  discard();
    layer := storm + sand*2;
    c := sample_color(vec2(x, (layer + y)/4.5));

    // From near by another painting lies over it, of 160 metres and not of two kilometres. It is 0.25 on
    // average, so it only adds strokes. It doesn't join top to bottom, and mirrored its rain would fall both
    // ways. So it is laid twice, half its height apart, and each is gone where it would end.
    near := 1 - smoothstep(40, 380, far);
    run  := (along - t*speed)/160;
    one  := fract(s.place.y/40);
    two  := fract(s.place.y/40 + 0.5);
    low  := 3 + layer*0.5;
    a := sample_color(vec2(run, (low + one*0.5)/4.5)).xyz;
    b := sample_color(vec2(run + 0.37, (low + two*0.5)/4.5)).xyz;
    touch := mix(a, b, smoothstep(0.30, 0.45, abs(one - 0.5)))*4;
    c = vec4(c.xyz*mix(vec3(1, 1, 1), clamp3(touch, vec3(0.35, 0.35, 0.35), vec3(2.2, 2.2, 2.2)), 0.8*near), c.w);

    // The painting of the wind has holes and is as pale as the sky. Haze fills the ones, and its
    // hollows are made deeper and bluer against the other.
    body  := smoothstep(0.02, 0.22, y)*(1 - smoothstep(0.72, 0.96, y));
    full  := max(min(c.w*1.5, 1), 0.72*body);
    paint := mix(vec3(0.40, 0.48, 0.61), c.xyz, clamp(c.w*1.6, 0, 1));
    light := dot(paint, vec3(0.3, 0.5, 0.2));
    gale  := paint*mix(vec3(0.50, 0.62, 0.86), vec3(1.02, 1.04, 1.06), smoothstep(0.45, 0.95, light));

    thick := 0.96*wind*full + 0.97*c.w*(storm + sand);
    color := (gale*wind + c.xyz*(0.95*storm + 1.05*sand))*(0.86 + 0.28*r);

    // Lightning inside it, now here and now there
    beat  := floor(t*1.6);
    where := chance3(vec3(beat, s.tint.y*7, 1.7));
    flash := smoothstep(0.80, 1.0, where)*pow(1 - fract(t*1.6), 5);
    spot  := noised(vec3(along*0.0040 + where*50, s.place.y*0.0040, beat)).x;
    color += vec3(0.75, 0.80, 1.10)*(storm*flash*smoothstep(0.45, 0.9, spot)*1.6);

    thick = mix(thick, max(thick, 0.90*body), face);    // no holes in a face
    thick *= mix(smoothstep(3, 90, far), 0.45 + 0.55*smoothstep(1, 40, far), face)*(0.35 + 0.65*exp(-far/3600))*s.tint.w;
    thick *= 1 - 0.35*wind*smoothstep(700, 3000, far);    // the sky shows a little through far wind
    thick *= smoothstep(0.02, mix(0.24, 0.08, face), abs(dot(n, v)));    // where it runs away to the horizon
    thick *= 1 - clamp(look_now[0].murk.w*90, 0, 0.75)*(1 - face);    // from inside there is the murk instead
    gray := haze(color, s.place, far*(0.50 - 0.22*(storm + sand)), v, 0);
    return vec4(film(gray), clamp(thick, 0, 0.97));
}

// A shipyard's bubble: clear in the middle, bright where it turns away, colors drifting over it.
veil_fragment :: (s: World_Surface) -> Vector4 {
    to_eye := frame.eye - s.place;
    far := length(to_eye);
    v := to_eye/far;
    n := normalize(s.normal);
    if s.stuff == OF_SMOKE || s.stuff == OF_FIRE {
        d := dot(n, v);
        if d <= 0  discard();
        base := pow(s.tint.xyz, 2.2);
        c := base*4;
        if s.stuff == OF_SMOKE  c = haze(base*(vec3(0.42, 0.42, 0.52)
            + vec3(1.2, 1.0, 0.8)*max(dot(n, SUN_WAY)*0.6 + 0.4, 0)), s.place, far, v, 0);
        torn := noised(s.place*2.3 + vec3(0, -look_now[0].time*0.5, 0)).x*0.65
            + noised(s.place*5.9).x*0.35;
        a := s.tint.w*pow(d, 1.7)*smoothstep(0.12, 0.62, torn + d*0.25);
        return vec4(film(c), clamp(a, 0, 1));
    }

    if s.stuff == OF_STREAK {
        lit := pow(s.tint.xyz, 2.2);
        return vec4(film(mix(lit, look_now[0].murk.xyz, 1 - exp(-far*look_now[0].murk.w*0.5))), s.tint.w);
    }
    if s.stuff == OF_STORM  return sheet(s, n, v, far);

    edge := 1 - abs(dot(n, v));

    t := look_now[0].time*0.22;
    film_thick := noised(s.place*0.22 + vec3(t*0.4, -t, 0)).x*0.8
        + noised(s.place*0.61 - vec3(0, t, t*0.7)).x*0.4;
    k := (film_thick + edge*0.9)*7;
    sheen := vec3(0.62, 0.80, 0.88) + vec3(sin(k), sin(k + 2.1), sin(k + 4.2))*0.16;

    h := normalize(v + SUN_WAY);
    spark := pow(max(abs(dot(n, h)), 0), 180)*0.5;
    a := 0.09 + pow(edge, 3)*0.50 + spark;
    c := haze(sheen + vec3(spark), s.place, far, v, 0.6);
    // From inside it is thicker, or nobody would see it.
    a += 0.30*smoothstep(0.02, -0.15, dot(n, v));
    return vec4(film(c), clamp(a, 0, 0.75));
} @Shader

