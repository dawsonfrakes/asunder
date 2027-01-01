//
// Every sound that is not music or a voice. They were computed once, and data/noises.bin has them all, one behind
// the other in the order of Noise. client_sound mixes them.
//

Noise :: enum u8 {
    STEP_GRASS; STEP_WOOD; STEP_STONE; GRAB; JUMP; LAND;
    SHOT; LOADING; LOADED; CANNON; HIT_WOOD; HIT_EARTH; BOOM; FUSE;
    HOOK_THROW; HOOK_BITE; HOOK_LET; WINCH;
    MINING; MENDING; SCANNING; SCANNED; CRACK_WOOD; CRACK_ROCK; LOG_LANDS; ROCK_LANDS; PIECE;
    CHEST; PICK; THUD; TINKER; MADE; EAT; BANDAGE; POUR; BUILD; RIP; CLICK;
    GLIDER_OPEN; GLIDER_SHUT; GLIDING; WIND; LEAVES; BIRD; RAIN; SAND; RUMBLE; THUNDER;
    ENGINE; CREAK; HELM; HURT; CLAP;
    BUZZ; MANTA_CALL;
    PIVOT;
}

Noise_Rule :: struct {
    long:  float;      // seconds
    takes: int;        // how many different ones there are
    loud:  float;      // at arm's length
    far:   float;      // metres until nothing is heard
    loop:  bool = false;
}

RULES :: Noise_Rule.[
    // long takes loud  far
    .{0.22, 3, 0.10, 28, false}, .{0.26, 3, 0.13, 34, false}, .{0.20, 3, 0.12, 32, false}, .{0.20, 3, 0.10, 22, false},
    .{0.25, 2, 0.08, 22, false}, .{0.40, 2, 0.26, 45, false},

    .{0.90, 3, 0.80, 420, false}, .{0.35, 1, 0.16, 18, false}, .{0.25, 1, 0.20, 18, false}, .{1.90, 2, 0.95, 1100, false},
    .{0.40, 3, 0.40, 160, false}, .{0.32, 3, 0.28, 110, false}, .{2.80, 2, 1.00, 1300, false}, .{1.00, 1, 0.14,  40, true},

    .{0.40, 2, 0.26, 60, false}, .{0.45, 2, 0.34, 90, false}, .{0.26, 1, 0.16, 35, false}, .{1.00, 1, 0.13,  35, true},

    .{1.50, 1, 0.17,  55, true}, .{1.60, 1, 0.15,  50, true}, .{2.00, 1, 0.09,  35, true},
    .{0.60, 1, 0.16, 30, false}, .{1.40, 2, 0.60, 220, false}, .{1.10, 2, 0.60, 220, false}, .{0.50, 3, 0.34, 110, false},
    .{0.45, 3, 0.34, 110, false}, .{0.35, 3, 0.26, 45, false},

    .{0.80, 1, 0.26, 30, false}, .{0.22, 3, 0.15, 20, false}, .{0.35, 2, 0.24, 40, false}, .{0.30, 3, 0.13, 20, false},
    .{0.50, 1, 0.20, 22, false}, .{0.55, 1, 0.18, 16, false}, .{0.75, 1, 0.15, 16, false}, .{1.00, 1, 0.20, 25, false},
    .{0.45, 2, 0.32, 70, false}, .{0.60, 2, 0.34, 80, false}, .{0.05, 1, 0.14, 10, false},

    .{0.45, 1, 0.30, 60, false}, .{0.35, 1, 0.22, 50, false}, .{3.00, 1, 0.30,  60, true}, .{4.50, 1, 0.55, 100, true},
    .{4.00, 1, 0.045, 100, true}, .{0.90, 3, 0.11, 110, false}, .{2.50, 1, 0.42, 100, true},
    .{3.00, 1, 0.48, 100, true}, .{4.50, 1, 0.55, 100, true}, .{4.50, 2, 0.95, 4000, false},

    .{2.00, 1, 0.34, 190, true}, .{0.90, 3, 0.16, 45, false}, .{0.55, 1, 0.18, 25, false}, .{0.35, 2, 0.30, 30, false},
    .{0.12, 3, 0.26, 50, false},

    .{3.00, 1, 0.07, 26, true}, .{1.60, 2, 0.42, 240, false},
    .{0.30, 2, 0.26, 20, false},
];


SOUNDS_AT_ONCE :: 48;
SPEED_OF_SOUND :: 340.0;

Playing :: struct {
    live:  bool;
    loop:  bool = false;
    kind:  Noise;
    take:  int;
    id:    int;           // of a loop
    at:    float64;       // in samples
    rate:  float;
    wait:  float;         // samples until it gets here
    l, r:  float;         // how loud on each side, now
    to_l, to_r: float;    // and at the end of the block
    dull:  float;         // 0 to 1: how much of the brightness the distance took
    low:   float;
}

// How loud something is on each side, from where it is
noise_heard :: (kind: Noise, at: Vector3, loud: float) -> l: float, r: float, dull: float, far: float {
    rule := RULES[kind];
    away := at - eye_at;
    far  := vlen(away);
    k := clamp01(1 - far/rule.far);
    near := 4 + rule.far*0.12;    // where it has lost half
    k *= rule.loud*loud*near/(near + far);
    l, r := k;
    if far > 0.4 {
        side := dot(away, view_r)/far*clamp01((far - 0.4)/2);
        if side > 0  l *= 1 - side*0.75;
        else         r *= 1 + side*0.75;
    }
    return l, r, clamp01(far/rule.far)*0.92, far;
}

noise_play :: (kind: Noise, at: Vector3, loud := 1.0, rate := 1.0) {
    l, r, dull, far := noise_heard(kind, at, loud*between(*noise_dice, 0.88, 1.0));
    if max(l, r) < 0.0008  return;
    noise_ask(.{live = true, kind = kind, rate = rate*between(*noise_dice, 0.95, 1.05), l = l, r = r,
        to_l = l, to_r = r, dull = dull, wait = far/SPEED_OF_SOUND*NOISE_HZ});
}

// Not from anywhere: one's own hands, and the menu
noise_here :: (kind: Noise, loud := 1.0, rate := 1.0) {
    k := RULES[kind].loud*loud;
    noise_ask(.{live = true, kind = kind, rate = rate*between(*noise_dice, 0.97, 1.03), l = k, r = k,
        to_l = k, to_r = k});
}

// Goes on for as long as it is asked for in every frame. id: which one it is
noise_loop :: (id: int, kind: Noise, loud: float, rate := 1.0) {
    k := RULES[kind].loud*loud;
    if k < 0.0008  return;
    noise_ask(.{live = true, loop = true, id = id*64 + cast(int)kind, kind = kind, rate = rate, to_l = k, to_r = k});
}

noise_loop_at :: (id: int, kind: Noise, at: Vector3, loud: float, rate := 1.0) {
    l, r, dull := noise_heard(kind, at, loud);
    if max(l, r) < 0.0008  return;
    noise_ask(.{live = true, loop = true, id = id*64 + cast(int)kind, kind = kind, rate = rate, to_l = l,
        to_r = r, dull = dull});
}

// Adds a block to out, which has frames*2 samples.
noises_mix :: (out: *float, frames: int) {
    for * p: noises.list  if p.live {
        if p.wait >= cast(float)frames { p.wait -= frames; continue; }
        from := cast(int)p.wait;
        p.wait = 0;
        sound := bank_room.data + bank_from[p.kind][p.take];
        long  := bank_long[p.kind];
        step_l := (p.to_l - p.l)/frames;
        step_r := (p.to_r - p.r)/frames;
        keep   := p.dull*p.dull*0.985;
        for i: from..frames-1 {
            n := cast(int)p.at;
            if n >= long - 1 {
                if !p.loop { p.live = false; break; }
                p.at -= long - 1;
                n = cast(int)p.at;
            }
            k := cast(float)(p.at - n);
            x := sound[n] + (sound[n+1] - sound[n])*k;
            p.low += (x - p.low)*(1 - keep);
            y := p.low*noises.volume;
            out[i*2]   += y*p.l;
            out[i*2+1] += y*p.r;
            p.l += step_l;
            p.r += step_r;
            p.at += p.rate;
        }
        if p.loop && p.to_l == 0 && p.to_r == 0 && max(p.l, p.r) < 0.0005  p.live = false;
    }
}

// Loud things together are pressed down instead of cut off.
soften :: (x: float) -> float {
    EDGE :: 22000.0;
    a := abs(x);
    if a <= EDGE  return x;
    room := 32700 - EDGE;
    y := EDGE + room*(1 - exp(-(a - EDGE)/room));
    return ifx x < 0 then -y else y;
}
