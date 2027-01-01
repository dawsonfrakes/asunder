//
// When a sound is heard. Once a frame this looks at what has changed in the world since the last one.
//

HEARD_FAR :: 60.0;    // people farther off than this make no small noises

Was_Heard :: struct {
    live, alive, grounded, glide, climb: bool;
    hook:    Hook;
    foot:    int;         // which one was last put down
    grab:    int;
    clap:    int;
    fall:    float;       // the fastest since it left the ground
    hp:      float;
    helm:    u8;
}

heard: [MOST_PLAYERS] Was_Heard;

Ship_Heard  :: struct { live: bool; solid: int; helm_at: float; creak: float; }
Loose_Heard :: enum u8 { NONE; FORMING; WHOLE; }

Heard_All :: struct {
    on:     bool;
    bags:   [BAGS] bool;
    ships:  [MAX_SHIPS] Ship_Heard;
    yards:  [MOST_PLAYERS] bool;
    benches: [MOST_PLAYERS] bool;
    loose:  [LOOSE] Loose_Heard;
    laid:   [MAX_SHIPS] bool;
    stock:  [STOCK] s16;
    rounds: int;
    load:   int;
    chest:  int;
    tool:   int;
    make:   int;
    pack:   bool;
    slot:   int;
    mend:   int;
    card:   float;
    bird, tinker, creak, picked: float;    // seconds until the next, or since the last
}
heard_all: Heard_All;

sound_frame :: (now: *World, dt: float) {
    if at_menu { heard_all.on = false; return; }
    fresh := !heard_all.on;    // a world just entered: what is there already makes no noise
    heard_all.on = true;
    me := *now.players[client.id];

    for * p, i: now.players  hear_person(now, p, i, *heard[i], fresh, dt);
    hear_hands(now, me, fresh, dt);
    hear_ships(now, fresh, dt);
    hear_things(now, fresh);
    if me.live  hear_air(now, me, dt);
}

Ground :: enum { GRASS; WOOD; STONE; }

under_foot :: (now: *World, p: *Player) -> Ground {
    if p.ship  return .WOOD;
    at := player_place(now, p);
    h  := ray_land(now, at, .{0, -1, 0}, 2);
    if h.yes && h.prop >= 0  return ifx land.props[h.prop].kind == .TREE then .WOOD else .STONE;
    if h.normal.y < 0.78  return .STONE;
    for * s, i: land.shards {
        g := at - s.center;
        if g.x*g.x + g.z*g.z > s.radius*s.radius*3.3  continue;
        inside, top := shard_heights(s, g.x, g.z);
        if inside && abs(at.y - h.t - s.center.y - top) < 0.15  return .GRASS;
    }
    return .STONE;    // on a boulder
}

hear_person :: (now: *World, p: *Player, i: int, h: *Was_Heard, fresh: bool, dt: float) {
    e  := *feel[i];
    at := see_player(i, 1);
    if !p.live || (p.alive && vlen(at - eye_at) > HEARD_FAR && i != client.id) || fresh || !h.live {
        h.* = .{live = p.live, alive = p.alive, grounded = p.grounded, glide = p.glide, climb = p.climb,
            hook = p.hook, hp = p.hp, helm = p.helm};
        return;
    }
    feet := at - .{0, 0.9, 0};
    pace := vlen(.{e.run.x, 0, e.run.z});

    if p.alive && !h.alive  h.hp = p.hp;
    if !p.alive && h.alive  noise_play(.HURT, at, 1.5, 0.7);
    else if p.hp < h.hp - 1  noise_play(.HURT, at, clampf((h.hp - p.hp)/25, 0.5, 1.4));
    h.alive = p.alive;
    h.hp    = p.hp;
    if !p.alive  return;

    // Feet, by what is under them
    foot := cast(int)(e.stride*2);
    if foot != h.foot && e.off == 0 && pace > 0.8 && !p.helm && !p.climb && !p.limp && p.grounded {
        kind := Noise.STEP_GRASS;
        ground := under_foot(now, p);
        if ground == .WOOD   kind = .STEP_WOOD;
        if ground == .STONE  kind = .STEP_STONE;
        noise_play(kind, feet, 0.45 + 0.55*clamp01((pace - 2)/4));
    }
    h.foot = foot;
    grab := cast(int)(e.climb_step*2);
    if p.climb && (!h.climb || (grab != h.grab && vlen(p.vel) > 0.5))  noise_play(.GRAB, at);
    h.grab  = grab;
    h.climb = p.climb;

    speed := player_speed(now, p) - ifx p.ship then ship_velocity(*now.ships[p.ship-1], at) else V3.{};
    if !p.grounded  h.fall = max(h.fall, -speed.y);
    if h.grounded && !p.grounded && speed.y > 3  noise_play(.JUMP, feet);
    if !h.grounded && p.grounded {
        if h.fall > 2.5  noise_play(.LAND, feet, clampf(h.fall/14, 0.3, 1.8), clampf(1.15 - h.fall*0.012, 0.75, 1.1));
        h.fall = 0;
    }
    h.grounded = p.grounded;

    if p.glide != h.glide  noise_play(ifx p.glide then .GLIDER_OPEN else .GLIDER_SHUT, at);
    h.glide = p.glide;
    if p.glide  noise_loop_at(i + 1, .GLIDING, at, clampf(vlen(p.vel)/22, 0.15, 1.3), clampf(0.7 + vlen(p.vel)/50, 0.7, 1.5));

    if p.hook != h.hook {
        if p.hook == .FLYING     noise_play(.HOOK_THROW, at);
        else if p.hook == .HELD  noise_play(.HOOK_BITE, see_hook(i, 1));
        else                     noise_play(.HOOK_LET, at);
    }
    h.hook = p.hook;
    if p.hook == .HELD && p.held & (.REEL | .PAY)
        noise_loop_at(i + 1, .WINCH, at, 1, ifx p.held & .REEL then 1.0 else 1.25);

    if p.helm != h.helm  noise_play(.HELM, at);
    h.helm = p.helm;

    tool := tool_shown(p);
    if p.held & .SALVAGE && tool == .MINER    noise_loop_at(i + 1, .MINING,   at, 1, 1 + min(p.work, 40)*0.004);
    if p.held & .MEND    && tool == .REPAIR   noise_loop_at(i + 1, .MENDING,  at, 1);
    if p.held & .SCAN    && tool == .SCANNER  noise_loop_at(i + 1, .SCANNING, at, 1);

    if p.emote == .CLAP && e.emote_time > 0.3 {    // hands meet twice in each turn of the gesture
        beat := cast(int)(e.emote_time*9/PI);
        if beat != h.clap  noise_play(.CLAP, at);
        h.clap = beat;
    }
}

// Food that went without a bag or a pot taking it
p_eats :: (me: *Player, was: [STOCK] s16) -> bool {
    if me.make || me.chest || latched_drop > 0  return false;
    return me.stock[BERRIES] == was[BERRIES] - 1 || me.stock[STEW] == was[STEW] - 1;
}

latched_drop: float;    // seconds since the pack threw something out

// What only its owner hears: the pack, the pistol, the workbench
hear_hands :: (now: *World, me: *Player, fresh: bool, dt: float) {
    a := *heard_all;
    a.picked += dt;
    latched_drop = ifx me.held & .DROP then 0.5 else max(latched_drop - dt, 0.0);
    if !fresh && me.alive {
        gained, lost := 0;
        for me.stock { if it > a.stock[it_index]  gained += 1; if it < a.stock[it_index]  lost += 1; }
        made := a.make && me.make_count < a.make;
        if made  noise_here(.MADE);
        else if gained && a.picked > 0.12 { noise_here(.PICK, 1.0); a.picked = 0; }
        if (me.chest < 0 || is_bag(me.chest)) && lost  noise_here(.THUD, 0.6);
        if p_eats(me, a.stock)  noise_here(.EAT);
        if me.stock[FUEL] < a.stock[FUEL] && !me.make && !me.chest && latched_drop == 0  noise_here(.POUR);
        if me.mend && !a.mend    noise_here(.BANDAGE);
        if me.load && !a.load    noise_here(.LOADING);
        if me.rounds > a.rounds  noise_here(.LOADED);
        if me.chest && !a.chest  noise_here(.CHEST);
        if pack_open != a.pack   noise_here(.PICK, 0.7, ifx pack_open then 1.1 else 0.9);
        if tool_now != a.tool    noise_here(.CLICK, 0.8, 0.8);
        if card_left > a.card + 0.5  noise_here(.SCANNED);
    }
    a.stock  = me.stock;
    a.mend   = me.mend;
    a.load   = me.load;
    a.rounds = me.rounds;
    a.chest  = me.chest;
    a.make   = me.make_count;
    a.pack   = pack_open;
    a.tool   = tool_now;
    a.card   = card_left;

    // Work goes on at the bench.
    if me.make_count {
        a.tinker -= dt;
        if a.tinker <= 0 { a.tinker = 0.35 + 0.4*chance(); noise_here(.TINKER, 0.5 + 0.5*chance()); }
    }
}

hear_ships :: (now: *World, fresh: bool, dt: float) {
    for * s, i: now.ships {
        a := *heard_all.ships[i];
        n := ifx s.live then solid_count(s) else 0;
        if !s.live || fresh || !a.live { a.live = s.live; a.solid = n; continue; }
        if vlen(s.pos - eye_at) > 260 { a.solid = n; continue; }
        pose := seen[i].pose;

        if n != a.solid {
            me := *now.players[client.id];
            mine := vlen(player_place(now, me) - s.pos) < s.reach + 6;
            at   := ifx mine then player_place(now, me) + look(yaw, pitch)*2.5 else pose.at;
            noise_play(ifx n > a.solid then .BUILD else .RIP, at);
        }
        a.solid = n;

        // The engines of a ship are heard as one, from the nearest of them.
        engines := 0;
        near := V3.{};
        best := 1.0e9;
        for 0..s.count-1  if s.parts[it].kind == .ENGINE {
            at := apply(pose, part_middle(s.parts[it]));
            engines += 1;
            if vlen(at - eye_at) < best { best = vlen(at - eye_at); near = at; }
        }
        k := abs(s.throttle);
        if engines && (k > 0.02 || !s.dock && s.pilot) {
            dry := !engines_run(s);
            if dry && k < 0.1  continue;    // it only coughs when it is asked to run
            loud := (0.25 + 0.75*k)*(0.65 + 0.12*min(engines, 6));
            if dry  loud *= 0.35 + 0.65*clamp01(noise(cast(float)round_and_round(clock_now*5, 1000), 3, 7)*3);
            noise_loop_at(1000 + i, .ENGINE, near, loud, ifx dry then 0.55 else 0.72 + 0.60*k);
        }

        // Timber works in a turn, in fast flight and in weather.
        a.creak -= dt;
        strain := vlen(s.spin)*1.6 + vlen(s.vel)*0.020 + 1.2*loud_there(weather_at(s.pos));
        if a.creak <= 0 && !s.dock && strain > 0.12 {
            a.creak = (1.2 + 5*chance())/(0.4 + strain);
            noise_play(.CREAK, pose.at + scatter(3), clampf(0.4 + strain*0.6, 0.4, 1.6), 0.8 + 0.4*chance());
        }
    }
}

hear_things :: (now: *World, fresh: bool) {
    a := *heard_all;
    for * b, i: now.bags {
        if b.live != a.bags[i] && !fresh && b.live  noise_play(.THUD, bag_place(now, b));
        a.bags[i] = b.live;
    }
    for * y, i: now.yards {
        if y.live && !a.yards[i] && !fresh  noise_play(.BUILD, y.pos);
        a.yards[i] = y.live;
        if y.live && y.bench && !a.benches[i] && !fresh  noise_play(.BUILD, y.bench_pos);
        a.benches[i] = y.live && y.bench;
    }
    // Parts and hulls that take shape hum, and end with a knock.
    for * l, i: now.loose {
        was := a.loose[i];
        a.loose[i] = ifx !l.live then .NONE else ifx is_whole(now, l) then .WHOLE else .FORMING;
        if a.loose[i] == .FORMING  noise_loop_at(3000 + i, .MENDING, l.pos, 0.8, 0.8);
        if a.loose[i] == .WHOLE && was == .FORMING && !fresh  noise_play(.MADE, l.pos);
        if a.loose[i] == .WHOLE && was == .NONE && !fresh      noise_play(.BUILD, l.pos);
    }
    for * s, i: now.ships {
        forming := s.live && s.laid > 0;
        if forming  noise_loop_at(4000 + i, .MENDING, s.pos, 1.6, 0.5);
        if a.laid[i] && !forming && s.live && !fresh  noise_play(.BUILD, s.pos, 1.4);
        a.laid[i] = forming;
    }
    for * b, i: now.balls  if b.live && b.bomb  noise_loop_at(2000 + i, .FUSE, ball_place(now, b), 1, 1 + b.age*0.0022);
}

// The wind in one's ears, the trees, birds, and what goes on inside a wall
hear_air :: (now: *World, me: *Player, dt: float) {
    a := *heard_all;
    wind := wind_at(eye_at);
    air  := weather_at(eye_at);
    // Standing still one barely hears it. It is one's own speed that makes it roar, or a wall of weather.
    fast := vlen(player_speed(now, me));
    if air.deep > 0  fast = max(fast, vlen(player_speed(now, me) - wind)*air.deep);
    k := clamp01((fast - 5)/40);
    noise_loop(1, .WIND, 0.025 + 1.0*pow(k, 1.3), 0.75 + 0.70*k);

    loud := loud_there(air);
    if loud > 0 {
        if air.kind == .STORM  noise_loop(1, .RAIN, loud);
        if air.kind == .SAND   noise_loop(1, .SAND, loud);
        noise_loop(1, .RUMBLE, loud*(ifx air.kind == .WIND then 0.5 else 1.0));
    }

    // On an island, near its ground
    for * s, i: land.shards {
        g := eye_at - s.center;
        flat := sqrt(g.x*g.x + g.z*g.z);
        if flat > s.radius + 30 || g.y < -s.depth || g.y > 90  continue;
        near := clamp01((s.radius + 30 - flat)/40)*clamp01((90 - g.y)/60);
        noise_loop(2, .LEAVES, near*(0.45 + 0.55*clamp01((vlen(wind) - 3)/8)));
        a.bird -= dt;
        if a.bird <= 0 && !air.deep {
            a.bird = 3 + 11*chance();
            which := -1;    // one of the trees within earshot
            n := 0;
            for i*PROPS_PER_SHARD..i*PROPS_PER_SHARD+GROWN-1 {
                p := *land.props[it];
                if p.kind != .TREE || prop_gone(now, it) || vlen(p.at - eye_at) > 90  continue;
                n += 1;
                if chance()*n < 1  which = it;
            }
            if which >= 0  noise_play(.BIRD, land.props[which].at + .{0, land.props[which].height*0.8, 0}, 1, 0.85 + 0.35*chance());
        }
        break;
    }
}
