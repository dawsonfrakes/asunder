//
// Everything that moves, written down as a few whole numbers. This is what the engine sends to everybody: see told.jai.
//

PLAYER_WORDS   :: 37;
WALL_WORDS     :: (MAX_CELLS + 31)/32;
SHIP_WORDS     :: 26 + WALL_WORDS;
BALL_WORDS     :: 8;
CREATURE_WORDS :: 7;

// Metres and metres a second, in steps too small to see
STEP_FINE :: 1024.0;
STEP_MIDDLE :: 256.0;
STEP_COARSE :: 64.0;
STEP_TURNS :: 65536.0/TAU;
STEP_ROUND :: 32000.0;    // for a quaternion

in_steps :: (f: float, step: float) -> s32 {
    x := cast(float64)f*step;
    x += ifx x < 0 then -0.5 else 0.5;
    return cast(s32)ifx x < -2.0e9 then -2.0e9 else ifx x > 2.0e9 then 2.0e9 else x;
}

angle_of :: (a: float) -> s32 { return in_steps(wrap(a), STEP_TURNS); }

put_steps :: (w: *s32, v: Vector3, step: float) {
    w[0] = in_steps(v.x, step);
    w[1] = in_steps(v.y, step);
    w[2] = in_steps(v.z, step);
}

get_steps :: (w: *s32, step: float) -> Vector3 {
    return .{xx (w[0]/cast(float64)step), xx (w[1]/cast(float64)step), xx (w[2]/cast(float64)step)};
}

bits_of :: (v: s32) -> u32 { return cast,no_check(u32)v; }
as_word :: (v: u32) -> s32 { return cast,no_check(s32)v; }

// Every one of them starts with a word whose lowest bit says whether it is there at all.
write_player :: (w: *s32, q: *Player, in: Input) {
    memset(w, 0, PLAYER_WORDS*4);
    if !q.live  return;
    f: u32 = 1;
    if q.alive     f |= 2;
    if q.grounded  f |= 4;
    if q.limp      f |= 8;
    if q.glide     f |= 16;
    if q.climb     f |= 32;
    if q.low       f |= 64;
    if q.jammed    f |= 128;
    f |= (cast(u32)q.hook) << 8;
    f |= (cast(u32)q.bends) << 10;
    f |= (cast(u32)q.back) << 13;
    f |= (cast(u32)q.tool) << 21;
    f |= (cast(u32)q.emote) << 25;
    w[0] = as_word(f);
    w[1] = as_word(cast(u32)q.ship | ((cast(u32)q.helm) << 8) | ((cast(u32)q.gun) << 16)
        | ((cast(u32)clampf(q.hp, 0, 100)) << 24));
    put_steps(w + 2, q.pos, STEP_FINE);
    put_steps(w + 5, q.vel, STEP_MIDDLE);
    w[8]  = angle_of(q.yaw);
    w[9]  = angle_of(q.pitch);
    w[10] = angle_of(q.face);
    w[11] = as_word(cast(u32)q.held);
    w[12] = cast(s32)q.shot_wait + (cast(s32)min(cast(int)q.heat*100/GUN_HOT, 127) << 8);
    w[13] = q.air;
    w[14] = cast(s32)in.side + cast(s32)in.forward*256;
    w[15] = as_word(cast,trunc(u32)q.look);
    w[16] = as_word(cast,trunc(u32)(q.look >> 32));
    if q.hook == .NONE  return;
    w[17] = as_word(cast(u32)q.hook_ship | ((cast(u32)q.hook_yard) << 8) | ((cast(u32)q.hook_beast) << 16));
    put_steps(w + 18, q.hook_pos, STEP_FINE);
    w[21] = in_steps(q.rope, STEP_MIDDLE);
    if q.hook == .FLYING  put_steps(w + 22, q.hook_vel, STEP_COARSE);
    for 0..q.bends-1  put_steps(w + 25 + it*3, q.bend[it], STEP_FINE);
}

read_player :: (w: *s32, q: *Player, in: *Input) {
    f := bits_of(w[0]);
    if !(f & 1) { q.live = false; return; }
    if !q.live  q.* = .{};
    q.live     = true;
    q.alive    = f & 2 != 0;
    q.grounded = f & 4 != 0;
    q.limp     = ifx f & 8 then cast(u8)6 else 0;    // till the next word of them
    q.glide    = f & 16 != 0;
    q.climb    = f & 32 != 0;
    q.low      = f & 64 != 0;
    q.jammed   = f & 128 != 0;
    q.hook     = xx min(cast(int)((f >> 8) & 3), 2);
    q.bends    = xx min(cast(int)((f >> 10) & 7), BENDS);
    q.back     = xx ((f >> 13) & 255);
    q.tool     = xx min(cast(int)((f >> 21) & 15), TOOLS);
    q.emote    = xx min(cast(int)((f >> 25) & 15), EMOTES - 1);
    who := bits_of(w[1]);
    q.ship = xx min(who & 255, cast(u32)MAX_SHIPS);
    q.helm = xx min((who >> 8) & 255, cast(u32)MAX_SHIPS);
    q.gun  = ifx q.ship then cast(u8)((who >> 16) & 255) else 0;
    q.hp   = xx (who >> 24);
    q.pos  = get_steps(w + 2, STEP_FINE);
    q.vel  = get_steps(w + 5, STEP_MIDDLE);
    q.yaw   = w[8]/STEP_TURNS;
    q.pitch = w[9]/STEP_TURNS;
    q.face  = w[10]/STEP_TURNS;
    q.held  = xx bits_of(w[11]);
    q.shot_wait = xx (w[12] & 255);
    q.heat  = cast,no_check(s16)(cast(int)((w[12] >> 8) & 127)*GUN_HOT/100);
    q.air   = cast,no_check(s16)w[13];
    in.side    = cast,no_check(s8)(w[14] & 255);
    in.forward = cast,no_check(s8)((w[14] - in.side) >> 8);
    q.look  = cast(u64)bits_of(w[15]) | ((cast(u64)bits_of(w[16])) << 32);
    in.tool    = xx q.tool;
    in.buttons = q.held;
    in.yaw     = q.yaw;
    in.pitch   = q.pitch;
    if q.hook == .NONE { rope_drop(q); return; }
    q.hook_ship = xx min(w[17] & 255, cast(s32)MAX_SHIPS);
    q.hook_yard = xx min((w[17] >> 8) & 255, cast(s32)MOST_PLAYERS);
    q.hook_beast = xx min(bits_of(w[17]) >> 16, cast(u32)CREATURES);
    q.hook_pos  = get_steps(w + 18, STEP_FINE);
    q.rope      = w[21]/STEP_MIDDLE;
    if q.hook == .FLYING  q.hook_vel = get_steps(w + 22, STEP_COARSE);
    for 0..q.bends-1  q.bend[it] = get_steps(w + 25 + it*3, STEP_FINE);
}

write_ship :: (w: *s32, s: *Ship) {
    memset(w, 0, SHIP_WORDS*4);
    if !s.live  return;
    w[0] = 1 + (ifx s.dock then cast(s32)2 else 0) + ((cast(s32)s.owner) << 8) + ((cast(s32)s.pilot) << 16);
    w[1] = cast(s32)s.version + ((cast(s32)s.berth) << 16);
    put_steps(w + 2, s.pos, STEP_FINE);
    put_steps(w + 5, s.vel, STEP_FINE);
    put_steps(w + 8, s.spin, 16384);
    for 0..3  w[11 + it] = in_steps((*s.rot.x)[it], STEP_ROUND);
    w[15] = in_steps(s.throttle, STEP_FINE);
    w[16] = in_steps(s.steer, STEP_FINE);
    w[17] = in_steps(s.lift, STEP_FINE);
    w[18] = in_steps(s.fuel, 16);

    // What is hurt: a bit for each part, then for each wall.
    parts: u64;
    for 0..s.count-1  if part_hurt(s.parts[it])  parts |= (cast(u64)1) << cast(u64)it;
    w[19] = as_word(cast,trunc(u32)parts);
    w[20] = as_word(cast,trunc(u32)(parts >> 32));
    w[21] = s.laid;
    if s.berth {
        put_steps(w + 22, s.slip, STEP_FINE);
        w[25] = angle_of(s.slip_yaw);
    }
    for 0..MAX_CELLS-1  if wall_hurt(s, it)  w[26 + it/32] |= as_word((cast(u32)1) << cast(u32)(it & 31));
}

read_ship :: (w: *s32, s: *Ship) {
    f := w[0];
    // Its design may still be on the way.
    s.live = f & 1 != 0 && s.hull.count > 0 && s.mass > 0;
    if !(f & 1)  return;
    s.dock  = f & 2 != 0;
    s.owner = xx min((f >> 8) & 255, cast(s32)MOST_PLAYERS);
    s.pilot = xx min((f >> 16) & 255, cast(s32)MOST_PLAYERS);
    s.wire_version = cast,trunc(u16)bits_of(w[1]);
    s.berth        = xx min((bits_of(w[1]) >> 16) & 255, cast(u32)MOST_PLAYERS);
    s.slip         = get_steps(w + 22, STEP_FINE);
    s.slip_yaw     = w[25]/STEP_TURNS;
    s.pos  = get_steps(w + 2, STEP_FINE);
    s.vel  = get_steps(w + 5, STEP_FINE);
    s.spin = get_steps(w + 8, 16384);
    for 0..3 { (*s.rot.x)[it] = w[11 + it]/STEP_ROUND; }
    s.rot = qunit(s.rot);
    s.throttle = w[15]/STEP_FINE;
    s.steer    = w[16]/STEP_FINE;
    s.lift     = w[17]/STEP_FINE;
    s.fuel     = w[18]/16.0;
    s.laid     = cast,no_check(s16)w[21];
    if s.wire_version != s.version  return;    // it speaks of a design still on its way
    parts := cast(u64)bits_of(w[19]) | ((cast(u64)bits_of(w[20])) << 32);
    for 0..s.count-1  s.parts[it].hp = ifx (parts >> cast(u64)it) & 1 then cast(u8)1 else 255;
    for 0..MAX_CELLS-1
        s.wall_hp[it] = ifx (bits_of(w[26 + it/32]) >> cast(u32)(it & 31)) & 1 then cast(u8)1 else 255;
}

write_ball :: (w: *s32, b: *Ball) {
    memset(w, 0, BALL_WORDS*4);
    if !b.live  return;
    w[0] = 1 + (ifx b.small then cast(s32)2 else 0) + (ifx b.bomb then cast(s32)4 else 0)
        + ((cast(s32)b.owner) << 8) + ((cast(s32)b.ship) << 16);
    w[1] = b.age;
    put_steps(w + 2, b.pos, STEP_FINE);
    put_steps(w + 5, b.vel, STEP_MIDDLE);
}

read_ball :: (w: *s32, b: *Ball) {
    b.* = .{};
    f := w[0];
    if !(f & 1)  return;
    b.live  = true;
    b.small = f & 2 != 0;
    b.bomb  = f & 4 != 0;
    b.owner = xx min((f >> 8) & 255, cast(s32)MOST_PLAYERS);
    b.ship  = xx min((f >> 16) & 255, cast(s32)MAX_SHIPS);
    b.age   = cast,no_check(s16)w[1];
    b.pos   = get_steps(w + 2, STEP_FINE);
    b.vel   = get_steps(w + 5, STEP_MIDDLE);
}

write_creature :: (w: *s32, c: *Creature) {
    memset(w, 0, CREATURE_WORDS*4);
    if !c.live || (c.hp <= 0 && c.back <= CREATURE_BACK - CREATURE_GONE)  return;
    w[0] = 1 + (ifx c.angry then cast(s32)2 else 0) + ((cast(s32)clampf(-floor(-c.hp), 0, 255)) << 8);
    put_steps(w + 1, c.pos, STEP_MIDDLE);
    put_steps(w + 4, c.vel, STEP_COARSE);
}

read_creature :: (w: *s32, c: *Creature) {
    c.* = .{};
    if !(w[0] & 1)  return;
    c.live  = true;
    c.angry = w[0] & 2 != 0;
    c.hp    = xx ((w[0] >> 8) & 255);
    c.pos   = get_steps(w + 1, STEP_MIDDLE);
    c.vel   = get_steps(w + 4, STEP_COARSE);
}
