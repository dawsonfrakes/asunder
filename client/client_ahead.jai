//
// The world as this player sees it, ahead of what the server has said.
//
// There are two worlds. `known` is the last thing the server said. `now` is that, run forward through the inputs that
// the server has not had yet. Everything near is predicted together, so a hook thrown at a moving ship meets it where it is seen.
//

Client_Side :: struct {
    known, now, before: World;
    inputs, others: [MOST_PLAYERS] Input;
    id:     int;           // our place in the world
    ready:  bool;          // there is something to see
    seq:    int;           // ticks that we have played

    // How far the picture is from the truth after a correction. It fades within a tenth of a second.
    slip:       Vector3;
    slip_ship:  u8;
    ship_slip:  [MAX_SHIPS] Vector3;
    ship_twist: [MAX_SHIPS] Quaternion;

    replayed: bool;        // the server has said something, and the ticks since then are being played again
    fresh:    bool;        // it is the first time
    new_tick: bool;        // the next tick is one that was not played before
    was:      Player;      // oneself, before that
    was_at:   Vector3;
    was_ships: [MAX_SHIPS] Ship_Was;
}
Ship_Was :: struct { live: bool; version: u16; pos: Vector3; rot: Quaternion; }

client: Client_Side;

// What was taken over already
seen_people:  [MOST_PLAYERS] [PLAYER_WORDS] s32;
seen_things:  [THINGS] [SHIP_WORDS] s32;
seen_active:  [THINGS] bool;
quiet_people: [MOST_PLAYERS] s16;      // ticks for which nothing new was said
quiet_things: [THINGS] s16;
plan_marks:   [MAX_SHIPS] u32;
seen_bags:    [BAGS] Bag;
seen_yards:   [MOST_PLAYERS] Yard;
seen_loose:   [LOOSE] Loose;

QUIET_TICKS :: 24;      // after which what the server said last is how it is: it stands still there

client_news :: () {
    c := *client;
    k := *c.known;
    if !world_tick || !players[me].place  return;
    if !k.tick {
        c.fresh = true;
        for * c.ship_twist  it.* = .{0, 0, 0, 1};
    }
    c.id = players[me].place - 1;
    if world_tick < k.tick  return;
    behind := cast(int)(world_tick - k.tick);
    if k.tick && behind <= 30  for 1..behind  world_step(k, *c.others, false, c.id);
    k.tick = world_tick;

    // People
    live: [MOST_PLAYERS] bool;
    for * p: players {
        i := p.place - 1;
        if !p.connected || i < 0  continue;
        live[i] = true;
        if !news_of(p.words.data, seen_people[it_index].data, PLAYER_WORDS, *quiet_people[it_index], behind) && k.players[i].live  continue;
        read_player(p.words.data, *k.players[i], *c.others[i]);
    }
    for * k.players  if !live[it_index]  it.live = false;
    k.players[c.id] = selves[me];

    // Ships
    for 0..MAX_SHIPS-1 {
        s := *k.ships[it];
        p := *plans[it];
        fits := true;
        if p.mark != plan_marks[it] {
            fits = plan_mark(p) == p.mark;    // not all of it has arrived otherwise
            if fits { take_plan(s, p); plan_marks[it] = p.mark; quiet_things[it] = QUIET_TICKS; }
        }
        e := *entities[it];
        if !e.active || !(e.words[0] & 1) { s.live = false; continue; }
        if news_of(e.words.data, seen_things[it].data, SHIP_WORDS, *quiet_things[it], behind)  read_ship(e.words.data, s);
    }
    for * b: k.balls {
        i := FIRST_BALL + it_index;
        e := *entities[i];
        if !e.active { b.live = false; quiet_things[i] = QUIET_TICKS; continue; }
        if news_of(e.words.data, seen_things[i].data, BALL_WORDS, *quiet_things[i], behind)  read_ball(e.words.data, b);
    }
    for * b: k.creatures {
        i := FIRST_CREATURE + it_index;
        e := *entities[i];
        if !e.active { b.live = false; quiet_things[i] = QUIET_TICKS; continue; }
        if news_of(e.words.data, seen_things[i].data, CREATURE_WORDS, *quiet_things[i], behind)  read_creature(e.words.data, b);
    }

    // And the rest
    k.names = told_names;
    if differs(*seen_yards, *told_yards, size_of(type_of(seen_yards))) { seen_yards = told_yards; k.yards = told_yards; k.yards_version += 1; }
    if differs(*seen_bags,  *told_bags,  size_of(type_of(seen_bags)))  { seen_bags  = told_bags;  k.bags  = told_bags;  k.bags_version  += 1; }
    if differs(*seen_loose, *told_loose, size_of(type_of(seen_loose))) { seen_loose = told_loose; k.loose = told_loose; k.loose_version += 1; }
    if differs(*k.gone, *told_gone, size_of(type_of(k.gone))) || differs(*k.left, *told_left, size_of(type_of(k.left))) {
        k.gone = told_gone;
        k.left = told_left;
        k.gone_version += 1;
    }

    // From here on the engine plays the ticks again that the server did not know.
    if !c.replayed {
        c.was    = c.now.players[c.id];
        c.was_at = player_place(*c.now, *c.was);
        for * c.now.ships  c.was_ships[it_index] = .{it.live, it.version, it.pos, it.rot};
    }
    c.now      = c.known;
    c.before   = c.known;
    c.replayed = true;
    c.ready    = true;
}

differs :: (a: *void, b: *void, bytes: int) -> bool { return memcmp(a, b, bytes) != 0; }

// Has the server said something new about it? What it repeats is believed as well, once it has done so for a while.
news_of :: (now: *s32, seen: *s32, count: int, quiet: *s16, ticks: int) -> bool {
    if memcmp(now, seen, count*4) != 0 {
        memcpy(seen, now, count*4);
        quiet.* = 0;
        return true;
    }
    quiet.* = xx min(quiet.* + ticks, QUIET_TICKS);
    return quiet.* >= QUIET_TICKS;
}

// All that was not known to the server is played again. What is seen goes on from where it was, and drifts to where it should be.
end_of_replay :: () {
    c := *client;
    if !c.replayed  return;
    c.replayed = false;
    if c.fresh { c.fresh = false; return; }

    w := *c.now;
    a := *c.was;
    b := *w.players[c.id];
    if a.alive && b.alive {
        d := ifx a.ship == b.ship then a.pos - b.pos else c.was_at - player_place(w, b);
        if a.ship != b.ship {
            if b.ship  d = unturn(w.ships[b.ship-1].rot, d);
            c.slip = .{};
        }
        c.slip += d;
        if vlen(c.slip) > 4  c.slip = .{};
        c.slip_ship = b.ship;
    }
    for * s, i: w.ships {
        o := *c.was_ships[i];
        if !s.live || !o.live || s.version != o.version {
            c.ship_slip[i]  = .{};
            c.ship_twist[i] = .{0, 0, 0, 1};
            continue;
        }
        c.ship_slip[i] += o.pos - s.pos;
        if vlen(c.ship_slip[i]) > 12  c.ship_slip[i] = .{};
        c.ship_twist[i] = qunit(qmul(c.ship_twist[i], qmul(o.rot, flip(s.rot))));
    }
}

// Before each new tick
client_input :: (wish: *Wish) {
    end_of_replay();
    c := *client;
    if !c.ready  return;
    in := next_input();
    wish.does, wish.side, wish.forward = in.buttons, in.side, in.forward;
    wish.yaw, wish.pitch = in.yaw, in.pitch;
    wish.part, wish.tool, wish.turn, wish.spin = in.part, in.tool, in.turn, in.spin;
    wish.look  = my_look;
    c.new_tick = true;
    c.seq     += 1;
}

// A tick of our own. The world goes on as a whole, with everything near.
player_move :: (person: *Person, wish: *Wish) {
    c := *client;
    if !c.ready  return;
    ship := c.now.players[c.id].ship;
    old  := ifx ship then heading(c.now.ships[ship-1].rot) else 0.0;
    c.before = c.now;
    c.inputs = c.others;
    c.inputs[c.id] = input_of(wish);
    world_step(*c.now, *c.inputs, false, c.id);
    if !c.new_tick  return;
    c.new_tick = false;

    for * c.now.ships {
        c.ship_slip[it_index] *= 0.86;
        q := c.ship_twist[it_index];
        if q.w < 0  q = .{-q.x, -q.y, -q.z, -q.w};
        c.ship_twist[it_index] = qunit(.{q.x*0.86, q.y*0.86, q.z*0.86, q.w});
    }
    c.slip *= 0.82;
    if ship && c.now.players[c.id].ship == ship  yaw = wrap(yaw + wrap(heading(c.now.ships[ship-1].rot) - old));    // the view turns with the deck
}

// Asking the server for what no key is for: see server_rules.jai
client_order :: (what: Order, hull := Hull.{}, wood := 0, metal := 0) {
    ordered_at = clock_now;
    h := hull;
    if what == .BUILD  run_command(tprint("order % % % %", cast(int)what, wood, metal, hull_letters(*h)));
    else               run_command(tprint("order % % %", cast(int)what, wood, metal));
}

client_admin :: (ask: Admin_Ask) {
    run_command(tprint("admin % % % % %", cast(int)ask.what, ask.who, ask.other, ask.item, ask.count));
}
