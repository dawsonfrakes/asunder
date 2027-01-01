//
// The instruments of the music, and the hall they stand in. Every note is a sum of pure tones that
// start, waver and die away each in its own time: nothing is read from a file.
//

MUSIC_HZ    :: 48000.0;
MUSIC_STEP  :: 64;       // samples between two looks at the envelopes
MOST_NOTES  :: 48;
TONES       :: 14;

Instrument :: enum u8 { PIANO; PAD; BOW; BELL; PLUCK; DRUM; }

Sound :: struct {
    tones:   int;
    attack:  float;    // seconds
    release: float;
    detune:  float;    // cents between left and right
    dry, wet, echo: float;
}

SOUNDS :: Sound.[
    .{14, 0.014, 0.90, 1.6, 0.66, 0.66, 0.18},    // a piano with felt before the strings
    .{ 9, 2.200, 3.20, 7.0, 0.42, 0.55, 0.00},
    .{12, 1.100, 1.60, 4.0, 0.36, 0.80, 0.05},
    .{ 6, 0.004, 2.00, 2.0, 0.20, 1.00, 0.45},
    .{11, 0.004, 0.40, 1.2, 0.62, 0.55, 0.42},
    .{ 3, 0.012, 0.30, 0.0, 0.80, 0.22, 0.00},
];

Note :: struct {
    live: bool;
    kind: Instrument;
    hz, loud: float;
    age:  float;      // seconds
    left: float;      // until it is let go
    fade: float;      // 1 until then
    gl, gr: float;    // where it stands
    was: float;       // the envelope at the end of the last step
    noise, noise_dies, noise_low: float;
    turn_l, turn_r: [TONES] Vector2;    // how far a tone goes round in a sample
    at_l, at_r:     [TONES] Vector2;
    quick, slow:    [TONES] float;      // what is left of the two halves of each tone
    quick_dies, slow_dies: [TONES] float;    // in a step
    ratio, waver: [TONES] float;
    amp: [TONES] float;                 // at the end of the last step
}

Synth :: struct {
    notes: [MOST_NOTES] Note;
    dice:  Dice;
    lost:  int;    // notes cut off to make room. The test wants none
    clock: float;

    echo_l, echo_r: [ECHO_ROOM] float;
    echo_at: int;
    echo_low: Vector2;
    echo_wait: int;

    hall: [LINES] [LINE_ROOM] float;
    hall_low: [LINES] float;
    hall_at: int;
    smear: [2] [4] [1024] float;
    smear_at: int;
    air_l, air_r, air_low_l, air_low_r: float;
    block_l, block_r: Vector2;    // keeps out what is too low to hear
}

ECHO_ROOM :: 65536;
LINES     :: 8;
LINE_ROOM :: 8192;
LINE_LONG :: int.[1931, 2311, 2741, 3163, 3593, 4153, 4691, 5297];
SMEAR     :: int.[229, 347, 523, 757];
HALL_SECS :: 4.6;       // until it is quiet

note_start :: (y: *Synth, kind: Instrument, pitch: float, loud: float, long: float, pan: float) {
    n := *y.notes[0];
    quietest := 1.0e9;
    for * y.notes {
        if !it.live { n = it; quietest = 0; break; }
        q := it.was*it.loud*(ifx it.left <= 0 then 0.1 else 1.0);
        if q < quietest { quietest = q; n = it; }
    }
    if n.live  y.lost += 1;

    n.* = .{live = true, kind = kind, loud = loud, left = long, fade = 1};
    n.hz = 440*pow(2.0, (pitch - 69)/12);
    n.gl = cos((pan + 1)*PI*0.25);
    n.gr = sin((pan + 1)*PI*0.25);
    d := *y.dice;
    s := SOUNDS[kind];
    low := 262/n.hz;
    step := MUSIC_STEP/MUSIC_HZ;

    for i: 0..s.tones-1 {
        k := cast(float)(i + 1);
        ratio := k;
        amp, quick, slow, share: float;    // the last three: lives in seconds, and the slow part
        if kind == {
            case .PIANO;
                ratio = k*sqrt(1 + 0.00035*k*k*sqrt(1/low));
                amp   = pow(k, -1.25)*exp(-k*n.hz/(750 + 1500*loud))*(0.25 + abs(sin(k*PI*0.127)));
                quick = 1.3*pow(low, 0.45)/(1 + 0.22*i);
                slow  = quick*4.2;
                share = 0.22;
            case .PLUCK;
                ratio = k*sqrt(1 + 0.0001*k*k);
                amp   = pow(k, -1.0)*exp(-k*n.hz/(1500 + 2200*loud))*abs(sin(k*PI*0.21));
                quick = 0.55*pow(low, 0.5)/(1 + 0.35*i);
                slow  = quick*3;
                share = 0.30;
            case .PAD;
                amp   = pow(k, -1.5)*exp(-k*n.hz/1100);
                share = 1;
            case .BOW;
                // Two humps, as a wooden body has them
                f := k*n.hz;
                body := 0.35 + exp(-pow((f - 480)/260, 2.0)) + 0.7*exp(-pow((f - 1150)/420, 2.0));
                amp   = pow(k, -0.95)*body*exp(-f/2100);
                share = 1;
            case .BELL;
                ratio = float.[1.0, 2.003, 2.76, 4.07, 5.42, 8.1][i];
                amp   = float.[1.0, 0.45, 0.38, 0.14, 0.12, 0.04][i];
                quick = float.[2.6, 1.8, 1.2, 0.7, 0.45, 0.2][i];
                slow  = quick*2;
                share = 0.3;
            case .DRUM;
                ratio = float.[1.0, 1.59, 2.30][i];
                amp   = float.[1.0, 0.30, 0.10][i];
                quick = float.[0.30, 0.13, 0.06][i];
                slow  = quick*2;
                share = 0.1;
        }
        if n.hz*ratio > 9000  amp = 0;
        n.ratio[i] = ratio;
        n.waver[i] = roll(d)*TAU;
        n.quick[i] = amp*(1 - share);
        n.slow[i]  = amp*share;
        n.quick_dies[i] = ifx quick > 0 then exp(-step/quick) else 1.0;
        n.slow_dies[i]  = ifx slow  > 0 then exp(-step/slow)  else 1.0;
        a := roll(d)*TAU;
        if kind != .PAD && kind != .BOW  a = 0;    // struck: all begin from rest
        n.at_l[i] = .{cos(a), sin(a)};
        n.at_r[i] = n.at_l[i];
    }

    // The felt, the finger, the rosin
    if kind == .PIANO { n.noise = 0.055*(0.4 + loud); n.noise_dies = exp(-step/0.030); }
    if kind == .PLUCK { n.noise = 0.040*(0.3 + loud); n.noise_dies = exp(-step/0.010); }
    if kind == .BOW   { n.noise = 0.012;              n.noise_dies = 1; }
    if kind == .DRUM  { n.noise = 0.050;              n.noise_dies = exp(-step/0.018); }
    note_tune(n);
}

// Sets how fast each tone goes round
note_tune :: (n: *Note) {
    s := SOUNDS[n.kind];
    bend := 0.0;    // cents
    if n.kind == .BOW   bend = 6*smooth01((n.age - 0.9)/1.4)*sin(n.age*TAU*4.9);
    if n.kind == .PAD   bend = 3.5*sin(n.age*0.9 + n.waver[0]);
    if n.kind == .DRUM  bend = 700*exp(-n.age/0.035);
    for 0..s.tones-1 {
        f := TAU*n.hz*n.ratio[it]/MUSIC_HZ;
        l := f*(1 + (bend + s.detune*0.5*(1 + 0.3*it))*0.000578);
        r := f*(1 + (bend - s.detune*0.5*(1 + 0.3*it))*0.000578);
        n.turn_l[it] = .{cos(l), sin(l)};
        n.turn_r[it] = .{cos(r), sin(r)};
    }
}

note_play :: (y: *Synth, n: *Note, left: *float, right: *float) {
    s := SOUNDS[n.kind];
    step := MUSIC_STEP/MUSIC_HZ;
    moves := n.kind == .BOW || n.kind == .PAD || (n.kind == .DRUM && n.age < 0.3);
    if moves  note_tune(n);

    n.age  += step;
    n.left -= step;
    if n.left <= 0  n.fade *= exp(-step*3/s.release);
    now := smooth01(n.age/s.attack)*n.fade*n.loud;
    if n.kind == .BOW  now *= 0.85 + 0.15*sin(n.age*TAU*0.23 + n.waver[1]);

    most := 0.0;
    for i: 0..s.tones-1 {
        n.quick[i] *= n.quick_dies[i];
        n.slow[i]  *= n.slow_dies[i];
        a := (n.quick[i] + n.slow[i])*now;
        if n.kind == .PAD  a *= 0.62 + 0.38*sin(n.age*(0.31 + 0.13*i) + n.waver[i]);
        from := n.amp[i];
        n.amp[i] = a;
        most = max(most, a);
        if from < 0.000002 && a < 0.000002  continue;
        up := (a - from)/MUSIC_STEP;

        l, r := n.at_l[i], n.at_r[i];
        tl, tr := n.turn_l[i], n.turn_r[i];
        gl, gr := n.gl, n.gr;
        for k: 0..MUSIC_STEP-1 {
            l = .{l.x*tl.x - l.y*tl.y, l.x*tl.y + l.y*tl.x};
            r = .{r.x*tr.x - r.y*tr.y, r.x*tr.y + r.y*tr.x};
            left[k]  += l.y*from*gl;
            right[k] += r.y*from*gr;
            from += up;
        }
        l *= 1.5 - 0.5*(l.x*l.x + l.y*l.y);    // rounding must not make it grow
        r *= 1.5 - 0.5*(r.x*r.x + r.y*r.y);
        n.at_l[i] = l;
        n.at_r[i] = r;
    }

    if n.noise > 0.00001 {
        k := min(0.6, n.hz*3/MUSIC_HZ*TAU*0.5);
        if n.kind == .DRUM  k = 0.02;
        g := n.noise*ifx n.kind == .BOW then now else n.loud*n.fade*smooth01(n.age/0.004);
        for 0..MUSIC_STEP-1 {
            n.noise_low += ((roll(*y.dice)*2 - 1) - n.noise_low)*k;
            left[it]  += n.noise_low*g*n.gl;
            right[it] += n.noise_low*g*n.gr;
        }
        n.noise *= n.noise_dies;
    }
    n.was = most;
    if (n.left <= 0 || n.age > 1) && most < 0.00002  n.live = false;
}

// One step of everything, in stereo pairs, about -1 to 1. `air`: the faint noise behind it all.
synth_step :: (y: *Synth, out: *float, air: float) {
    dry_l, dry_r, wet_l, wet_r, ech_l, ech_r: [MUSIC_STEP] float;
    y.clock += MUSIC_STEP/MUSIC_HZ;
    for * n: y.notes  if n.live {
        l, r: [MUSIC_STEP] float;
        note_play(y, n, l.data, r.data);
        s := SOUNDS[n.kind];
        for 0..MUSIC_STEP-1 {
            dry_l[it] += l[it]*s.dry;   dry_r[it] += r[it]*s.dry;
            wet_l[it] += l[it]*s.wet;   wet_r[it] += r[it]*s.wet;
            ech_l[it] += l[it]*s.echo;  ech_r[it] += r[it]*s.echo;
        }
    }

    sway_a := 9*sin(y.clock*0.71);
    sway_b := 9*sin(y.clock*0.53 + 2);
    breath := 0.0011*air*(0.7 + 0.3*sin(y.clock*0.37));
    for k: 0..MUSIC_STEP-1 {
        // Air
        y.air_low_l += ((roll(*y.dice)*2 - 1) - y.air_low_l)*0.05;
        y.air_low_r += ((roll(*y.dice)*2 - 1) - y.air_low_r)*0.05;

        // The echo goes from side to side, duller each time.
        at := y.echo_at;
        el := y.echo_l[(at - y.echo_wait) & (ECHO_ROOM - 1)];
        er := y.echo_r[(at - y.echo_wait) & (ECHO_ROOM - 1)];
        y.echo_low.x += (el - y.echo_low.x)*0.22;
        y.echo_low.y += (er - y.echo_low.y)*0.22;
        y.echo_l[at] = ech_l[k] + y.echo_low.y*0.42;
        y.echo_r[at] = ech_r[k] + y.echo_low.x*0.42;
        y.echo_at = (at + 1) & (ECHO_ROOM - 1);
        el = y.echo_low.x;
        er = y.echo_low.y;

        // The hall: first smeared, then eight long lines that feed each other
        in: [2] float;
        in[0] = wet_l[k] + el*0.7;
        in[1] = wet_r[k] + er*0.7;
        for side: 0..1  for 0..3 {
            old := *y.smear[side][it][(y.smear_at - SMEAR[it] - side*17) & 1023];
            v := old.* - in[side]*0.62;
            y.smear[side][it][y.smear_at & 1023] = in[side] + v*0.62;
            in[side] = v;
        }
        y.smear_at += 1;

        q: [LINES] float = ---;
        for 0..LINES-1 {
            sway := ifx it == 2 then sway_a else ifx it == 5 then sway_b else 0.0;
            back := LINE_LONG[it] + sway;
            whole := floor(back);
            part := back - whole;
            i := y.hall_at - cast(int)whole;
            v := y.hall[it][i & (LINE_ROOM - 1)]*(1 - part)
                + y.hall[it][(i - 1) & (LINE_ROOM - 1)]*part;
            y.hall_low[it] += (v - y.hall_low[it])*0.42;
            q[it] = y.hall_low[it]*HALL_KEEPS[it];
        }
        hl := (q[0] + q[2] - q[4] + q[6])*0.30;
        hr := (q[1] - q[3] + q[5] + q[7])*0.30;
        for j: int.[1, 2, 4]  for i: 0..LINES-1  if !(i & j) {
            a, b := q[i], q[i + j];
            q[i]     = (a + b)*cast(float)0.70710678;
            q[i + j] = (a - b)*cast(float)0.70710678;
        }
        for 0..LINES-1
            y.hall[it][y.hall_at & (LINE_ROOM - 1)] = q[it] + in[it & 1]*0.5;
        y.hall_at += 1;

        l := dry_l[k] + el*0.6 + hl + y.air_low_l*breath;
        r := dry_r[k] + er*0.6 + hr + y.air_low_r*breath;
        y.block_l = .{l, l - y.block_l.x + 0.9965*y.block_l.y};
        y.block_r = .{r, r - y.block_r.x + 0.9965*y.block_r.y};
        out[2*k]     = soft_top(y.block_l.y);
        out[2*k + 1] = soft_top(y.block_r.y);
    }
}

HALL_KEEPS: [LINES] float;

hall_open :: () { for LINE_LONG  HALL_KEEPS[it_index] = pow(10.0, -3.0*it/(HALL_SECS*MUSIC_HZ)); }

// Straight up to half, then bending, never past 1
soft_top :: (x: float) -> float {
    a := abs(x);
    if a <= 0.5  return x;
    b := 1 - 0.5*exp(-(a - 0.5)*2);
    return ifx x < 0 then -b else b;
}
