//
// Colors and light, and small tools for all other shaders.
//

SUN_WAY :: Vector3.{0.52256, 0.60295, -0.60295};

vec2 :: (x: float, y: float) -> Vector2 { return .{x, y}; }
vec3 :: (x: float) -> Vector3 { return .{x, x, x}; }
vec3 :: (x: float, y: float, z: float) -> Vector3 { return .{x, y, z}; }
vec4 :: (x: float) -> Vector4 { return .{x, x, x, x}; }
vec4 :: (a: Vector3, w: float) -> Vector4 { return .{a.x, a.y, a.z, w}; }
vec4 :: (x: float, y: float, z: float, w: float) -> Vector4 { return .{x, y, z, w}; }

most3  :: (a: Vector3, b: Vector3) -> Vector3 { return .{max(a.x, b.x), max(a.y, b.y), max(a.z, b.z)}; }
least3 :: (a: Vector3, b: Vector3) -> Vector3 { return .{min(a.x, b.x), min(a.y, b.y), min(a.z, b.z)}; }
clamp3 :: (a: Vector3, b: Vector3, c: Vector3) -> Vector3 { return least3(most3(a, b), c); }
pow   :: (a: Vector3, k: float) -> Vector3 { return .{pow(max(a.x, 0), k), pow(max(a.y, 0), k), pow(max(a.z, 0), k)}; }
floor :: (a: Vector3) -> Vector3 { return .{floor(a.x), floor(a.y), floor(a.z)}; }
fract :: (a: Vector3) -> Vector3 { return a - floor(a); }
operator / :: (a: Vector3, b: Vector3) -> Vector3 { return .{a.x/b.x, a.y/b.y, a.z/b.z}; }
operator + :: (a: Vector3, k: float) -> Vector3 #symmetric { return .{a.x + k, a.y + k, a.z + k}; }
operator - :: (k: float, a: Vector3) -> Vector3 { return .{k - a.x, k - a.y, k - a.z}; }
slope_x :: (a: Vector3) -> Vector3 { return .{change_x(a.x), change_x(a.y), change_x(a.z)}; }
slope_x :: (a: Vector2) -> Vector2 { return .{change_x(a.x), change_x(a.y)}; }
slope_y :: (a: Vector2) -> Vector2 { return .{change_y(a.x), change_y(a.y)}; }
slope_y :: (a: Vector3) -> Vector3 { return .{change_y(a.x), change_y(a.y), change_y(a.z)}; }

// The numbers in the last byte of a corner: Stuff in shapes.jai
OF_LAND  :: 1;
OF_ROCK  :: 2;
OF_LEAF  :: 3;
OF_GRASS :: 4;
OF_METAL :: 5;
OF_SKIN  :: 6;
OF_SMOKE :: 7;
OF_FIRE  :: 8;
OF_STORM :: 9;
OF_STREAK :: 10;

// Four bytes, from 0 to 1 and from -1 to 1
bytes_of :: (v: u32) -> Vector4 { return .{byte_of(v, 0), byte_of(v, 1), byte_of(v, 2), byte_of(v, 3)}; }
signed_byte :: (v: u32, which: u32) -> float {
    b := cast(s32)((v >> (which*8)) & 255);
    if b > 127  b -= 256;
    return max(cast(float)b/127, -1);
}
signed_bytes :: (v: u32) -> Vector4 { return .{signed_byte(v, 0), signed_byte(v, 1), signed_byte(v, 2), signed_byte(v, 3)}; }

film :: (color: Vector3) -> Vector3 {
    c := most3(color, vec3(0))*1.02;
    c = clamp3((c*(c*2.51 + 0.03))/(c*(c*2.43 + 0.59) + 0.14), vec3(0), vec3(1));
    c = pow(c, 1/2.2);
    c = mix(c, vec3(dot(c, vec3(0.3, 0.6, 0.1))), look_now[0].drain);
    return mix(c, vec3(1), look_now[0].flash);
}

// The color of the sky in a direction.
air :: (d: Vector3) -> Vector3 {
    c := mix(vec3(0.60, 0.62, 0.76), vec3(0.20, 0.37, 0.62), pow(clamp(d.y, 0, 1), 0.62));
    c = mix(c, vec3(0.50, 0.50, 0.66), smoothstep(0, 0.8, -d.y));
    s := max(dot(d, SUN_WAY), 0);
    return c + vec3(1, 0.72, 0.50)*(pow(s, 6)*0.16 + pow(s, 40)*0.22);
}

// Distance fades into the sky, and low ground into the sea of clouds.
haze :: (color: Vector3, place: Vector3, far: float, v: Vector3, glow: float) -> Vector3 {
    k := (place.y - frame.eye.y)/170;
    near_level := clamp(k, -3, 3);
    thick := exp(-clamp(frame.eye.y, -260, 500)/170);
    if abs(k) >= 0.01  thick *= (1 - exp(-near_level))/near_level;
    fog := 1 - exp(-pow(far*0.001, 1.25)*min(thick, 3));

    c := mix(color, air(vec3(-v.x, max(-v.y, -0.25), -v.z)), fog*(1 - glow*0.3));
    c = mix(c, vec3(0.56, 0.50, 0.62), smoothstep(-120, -255, place.y)*0.9);
    c = mix(c, look_now[0].murk.xyz, 1 - exp(-far*look_now[0].murk.w));
    return mix(vec3(dot(c, vec3(0.3, 0.6, 0.1))), c, 0.90);
}

chance3 :: (at: Vector3) -> float {
    p := fract(at*0.1031);
    p += dot(p, vec3(p.z, p.y, p.x) + 31.32);
    return fract((p.x + p.y)*p.z);
}

// Smooth noise: its value in x, its slope in yzw.
noised :: (x: Vector3) -> Vector4 {
    i := floor(x);
    w := fract(x);
    u := w*w*(3 - w*2);
    du := w*(1 - w)*6;

    a := chance3(i);
    b := chance3(i + vec3(1, 0, 0));
    c := chance3(i + vec3(0, 1, 0));
    d := chance3(i + vec3(1, 1, 0));
    e := chance3(i + vec3(0, 0, 1));
    f := chance3(i + vec3(1, 0, 1));
    g := chance3(i + vec3(0, 1, 1));
    h := chance3(i + vec3(1, 1, 1));

    k1 := b - a;
    k2 := c - a;
    k3 := e - a;
    k4 := a - b - c + d;
    k5 := a - c - e + g;
    k6 := a - b - e + f;
    k7 := b - a + c - d + e - f - g + h;

    value := a + k1*u.x + k2*u.y + k3*u.z + k4*u.x*u.y + k5*u.y*u.z + k6*u.z*u.x + k7*u.x*u.y*u.z;
    slope := du*vec3(k1 + k4*u.y + k6*u.z + k7*u.y*u.z,
                     k2 + k5*u.z + k4*u.x + k7*u.z*u.x,
                     k3 + k6*u.x + k5*u.y + k7*u.x*u.y);
    return vec4(value, slope.x, slope.y, slope.z);
}

slope_of :: (n: Vector4) -> Vector3 { return vec3(n.y, n.z, n.w); }

// How much of the sun arrives. The engine knows the shadows
sun_seen :: (place: Vector3, g: Vector3, n: Vector3) -> float {
    clear := 1 - clamp(look_now[0].murk.w*75, 0, 0.92);    // no sun gets into a storm
    if dot(n, SUN_WAY) < -0.4  return 0;
    return sunlight(place, g)*clear;
}
