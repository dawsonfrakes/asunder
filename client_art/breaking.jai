//
// Trees, spires and ruins as they come apart: the pieces tumble from where they were to where the
// game says that they lie, and dust and leaves fly.
//

Fall :: struct {
    prop:  int = -1;
    since: float;    // seconds
    landed: u8;      // a bit for each piece that has hit the ground
}

falls: [16] Fall;
fall_next: int;
seen_left: [SHARDS*GROWN] u8;
seen_gone: [(MAX_PROPS + 31)/32] u32;
seen_version: u16;
seen_land: u32;

PIECE_FALL :: 0.62;    // seconds, and a little longer for what starts higher
PIECE_SEEN :: 170.0;

step_breaking :: (now: *World, dt: float) {
    for * falls  if it.prop >= 0 {
        it.since += dt;
        if it.since > 3  it.prop = -1;
    }
    if seen_land != land.seed || !seen_version {    // the first look at a world
        seen_land = land.seed;
        seen_version = now.gone_version;
        seen_left = now.left;
        seen_gone = now.gone;
        return;
    }
    if seen_version == now.gone_version  return;
    seen_version = now.gone_version;

    for now.left {
        i := it_index/GROWN*PROPS_PER_SHARD + it_index % GROWN;
        p := *land.props[i];
        was := seen_left[it_index];
        whole := !((seen_gone[i >> 5] >> cast(u32)(i & 31)) & 1);
        if it && whole {
            falls[fall_next] = .{prop = i};
            fall_next = (fall_next + 1) % falls.count;
            noise_play(ifx p.kind == .TREE then .CRACK_WOOD else .CRACK_ROCK, p.at + .{0, 1.5, 0});
            for 1..10  add_smoke(p.at + scatter(0.8) + .{0, 0.7, 0}, scatter(1.6) + .{0, 0.8, 0}, 0.45, 1.6, 0.15);
            if p.kind == .TREE  for 1..22    // its leaves
                add_puff(.{p.at + .{0, p.height*(0.45 + 0.5*chance()), 0} + scatter(p.height*0.22),
                    scatter(1.5) + .{0, -1.2, 0}, 0, 1.2 + 1.4*chance(), 0.10 + 0.12*chance(), 0.05,
                    .{0.62, 0.50, 0.22}, 0.9, false});
        } else if was & ~it  for k: 0..p.pieces-1  if (was & ~it) & cast(u8)(1 << k) {
            s := land.solids[p.first_piece + k];
            noise_play(.PIECE, s.mid);
            for 1..5  add_smoke(s.mid + scatter(0.25), scatter(0.8) + .{0, 0.6, 0}, 0.16, 0.8, 0.1);
        }
    }
    seen_left = now.left;
    seen_gone = now.gone;
}

draw_pieces :: (now: *World) {
    for now.left  if it {
        i := it_index/GROWN*PROPS_PER_SHARD + it_index % GROWN;
        if !prop_gone(now, i)  continue;
        p := *land.props[i];
        if vlen(p.at - eye_at) > PIECE_SEEN || !in_view(p.at, PIECES_FAR + p.height)  continue;
        since := 100.0;
        fall: *Fall;
        for * falls  if it.prop == i { fall = it; since = it.since; }

        for k: 0..p.pieces-1  if it & cast(u8)(1 << k) {
            s := *land.solids[p.first_piece + k];
            high := p.height*(0.72*(k + 0.5)/p.pieces);
            long := PIECE_FALL + 0.028*high;
            u := clamp01(since/long);
            // It hops once after it lands.
            hop := 0.0;
            v := (since - long)/0.28;
            if v > 0 && v < 1  hop = 0.5*v*(1 - v);
            if fall && u >= 1 && !(fall.landed & cast(u8)(1 << k)) {
                fall.landed |= cast(u8)(1 << k);
                noise_play(ifx s.kind == .LIMB then .LOG_LANDS else .ROCK_LANDS, s.mid);
                for 1..3  add_smoke(s.mid + scatter(0.4), scatter(1.3) + .{0, 0.5, 0}, 0.28, 1.1, 0.12);
            }
            down := u*u;
            over := smooth01(u);
            start := p.at + .{0, high, 0};
            if s.kind == .LIMB {
                half := vlen(s.b - s.a)*0.5;
                mid  := (s.a + s.b)*0.5;
                at   := V3.{start.x + (mid.x - start.x)*over, start.y + (mid.y - start.y)*down + hop,
                    start.z + (mid.z - start.z)*over};
                way  := unit(between3(V3.{0, 1, 0}, unit(s.b - s.a), over));    // it tips over
                log_mesh(*moving, at - way*half, at + way*half, s.ra, piece_stuff(p, k));
            } else {
                at := V3.{start.x + (s.a.x - start.x)*over, start.y + (s.a.y - start.y)*down + hop,
                    start.z + (s.a.z - start.z)*over};
                lump_mesh(*moving, s, at, s.yaw + (1 - over)*4, piece_stuff(p, k));
            }
        }
    }
}
