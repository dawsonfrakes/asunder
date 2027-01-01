//
// The true world: who has which place in it, what the others get to know, and what is kept until the next time.
//

world: World;
world_inputs: [MOST_PLAYERS] Input;

// Whose each place in the world is: their player_id(), or 0. And what they had when they left, for when they come back.
Seats :: struct {
    ids:   [MOST_PLAYERS] int;
    away:  [MOST_PLAYERS] Player;
    seen:  [MOST_PLAYERS] u32;        // the tick at which they were last here
    seed:  u32;
    land:  u32;                       // land_mark() of the islands that all this stands on
}
seats: Seats;
here:  [MOST_PLAYERS] bool;           // each place: is somebody in it now?

SAVE_EVERY :: 60*30;                  // ticks

server_load :: () {
    make_tables();
    build_land(*land, SEED);
    open_world();
}

server_tick :: () {
    for * players  if it.connected && it.place {
        in := *inputs[it_index];
        world_inputs[it.place-1]       = moves[it_index];
        world.players[it.place-1].look = in.look;
        seats.seen[it.place-1]         = world.tick;
        moves[it_index].buttons       &= ~presses[it_index];
    }
    world_step(*world, *world_inputs, true);
    tell_everybody();
    if world.tick % SAVE_EVERY == 0  save_world();
}

server_stop :: () { save_world(); }

// What each player did last. The rules see one input for each tick, so if two arrive at once, a press in the first
// one still counts.
moves:   [MOST_PLAYERS] Input;
presses: [MOST_PLAYERS] Button;       // those that came only from the first of two

player_move :: (person: *Person, wish: *Wish) {
    who   := person - players.data;
    was   := moves[who].buttons;
    fresh := moved_at[who] != ticks;
    moves[who]   = input_of(wish);
    presses[who] = 0;
    if !fresh {
        presses[who]        = was & ~moves[who].buttons;
        moves[who].buttons |= was;
    }
    moved_at[who] = ticks;
}
moved_at: [MOST_PLAYERS] int;

//
// Coming and going
//

player_joined :: (who: int) {
    id := player_id(who);
    at := -1;
    known := false;
    for seats.ids  if it && it == id && !here[it_index] { at = it_index; known = true; break; }
    if at < 0  for seats.ids  if !it && !here[it_index] { at = it_index; break; }
    if at < 0 {    // the place of whoever has been away the longest
        for seats.seen  if !here[it_index] && (at < 0 || it < seats.seen[at])  at = it_index;
        if at < 0  return;
        forget_place(at);
    }

    twice := false;    // the same person in two windows: the second is somebody new, and leaves nothing behind
    for seats.ids  if it == id && here[it_index]  twice = true;
    seats.ids[at] = ifx twice then 0 else id;
    here[at]      = true;
    world_inputs[at] = .{};
    moves[who]       = .{};
    presses[who]     = 0;
    p := *world.players[at];
    if known && seats.away[at].live  come_back(at);
    else {
        p.* = .{};
        spawn_player(*world, at);
        p.stock[CEDAR] = 60;
        p.stock[IRON]  = 40;
    }
    name: Name;
    for 0..NAME_ROOM-2  { if !players[who].name[it]  break; name[it] = players[who].name[it]; }
    world.names[at]    = clean_name(name);
    players[who].place = xx (at + 1);
    players[who].runs  = runs_server(who);
    tell_seat(who);
}

player_left :: (who: int) {
    at := players[who].place - 1;
    if at < 0  return;
    players[who].place = 0;
    seats.away[at] = world.players[at];
    seats.seen[at] = world.tick;
    here[at]       = false;
    remove_player(*world, at);
    if !seats.ids[at]  forget_place(at);
}

// Somebody who has been here before finds everything as they left it.
come_back :: (i: int) {
    w := *world;
    p := *w.players[i];
    p.* = seats.away[i];
    p.live  = true;
    p.helm  = 0;
    p.gun   = 0;
    p.chest = 0;
    p.held  = 0;
    p.limp  = 0;
    p.loose = false;
    p.climb = false;
    p.low   = false;
    p.emote = .NONE;
    p.vel   = .{};
    rope_drop(p);
    if !p.alive || (p.ship && !w.ships[p.ship-1].live)  spawn_player(w, i);
}

// A place goes to somebody else.
forget_place :: (i: int) {
    w := *world;
    take_anchor(w, i);
    for * w.ships  if it.live && it.owner == i + 1 {
        it.live = false;
        it.version += 1;
    }
    w.yards[i] = .{};
    for * w.ships {    // what others have there is let go
        if it.berth == i + 1 { it.berth = 0; it.dock = false; }
        if it.left  == i + 1  it.left  = 0;
        if it.flown == i + 1  it.flown = 0;
    }
    for * w.loose  if it.yard == i + 1  it.* = .{};
    w.loose_version += 1;
    for * w.yards  let_help(it, i, false);
    w.yards_version += 1;
    w.players[i] = .{};
    empty: Name;
    w.names[i]    = empty;
    seats.away[i] = .{};
    seats.ids[i]  = 0;
}

//
// Telling
//

told_versions: [MAX_SHIPS] u16;
Page_Versions :: struct { yards, gone, bags, loose: u16; any: bool; }
pages_told: Page_Versions;

tell_seat :: (who: int) {
    person := *players[who];
    i  := person.place - 1;
    p  := *world.players[i];
    at := player_place(*world, p);
    person.position = at;
    person.yaw      = p.yaw;
    person.pitch    = p.pitch;
    write_player(person.words.data, p, world_inputs[i]);
    selves[who] = p.*;
}

tell_everybody :: () {
    w := *world;
    world_tick = w.tick;
    for * players  if it.connected && it.place  tell_seat(it_index);
    for * w.ships {
        e := *entities[it_index];
        if !it.live && !e.active && it.version == told_versions[it_index]  continue;
        e.active   = it.live;
        e.position = it.pos;
        write_ship(e.words.data, it);
        if it.version != told_versions[it_index] {
            told_versions[it_index] = it.version;
            plans[it_index] = plan_of(it);
        }
    }
    for * w.balls {
        e := *entities[FIRST_BALL + it_index];
        if !it.live && !e.active  continue;
        e.active   = it.live;
        e.position = ball_place(w, it);
        e.sight    = BALLS_FAR;
        write_ball(e.words.data, it);
    }
    for * w.creatures {
        e := *entities[FIRST_CREATURE + it_index];
        if !it.live && !e.active  continue;
        write_creature(e.words.data, it);
        e.active   = e.words[0] != 0;
        e.position = it.pos;
        e.sight    = CREATURES_FAR;
    }

    seen := *pages_told;
    if w.tick % 30 == 0  told_names = w.names;
    if !seen.any || seen.yards != w.yards_version {
        for * w.yards { y := it.*; y.stuff = 0; y.bench_stuff = 0; told_yards[it_index] = y; }
    }
    if !seen.any || seen.gone != w.gone_version { told_gone = w.gone; told_left = w.left; }
    if !seen.any || seen.bags != w.bags_version  for * w.bags { b := it.*; b.until = 0; told_bags[it_index] = b; }
    if !seen.any || seen.loose != w.loose_version  told_loose = w.loose;
    seen.yards, seen.gone, seen.bags, seen.loose, seen.any = w.yards_version, w.gone_version, w.bags_version, w.loose_version, true;
}

//
// Asking for what no key is for
//

// From the drawing board: 1 build, 2 scrap, 3 grow, 4 assemble, 5 stop. The hull comes as letters, see hull_letters()
order :: (what: int, wood: int, metal: int, hull := "") {
    if caller < 0 || !players[caller].place || what <= 0 || what > cast(int)Order.STOP  return;
    do_order(*world, players[caller].place - 1, xx what, hull_of_letters(hull), wood, metal);
} @Command @Everyone

// What the menu on F1 does, for whoever runs the server
admin :: (what: int, who: int, other := 0, item := 0, count := 0) {
    if what <= 0 || what > cast(int)Admin_What.HEAL || who < 0 || who >= MOST_PLAYERS || other < 0 || other > 255 || item < 0 || item > 255  return;
    do_admin(*world, .{what = xx what, who = xx who, other = xx other, item = xx item, count = xx clamp(count, -30000, 30000)});
} @Command

//
// The database of this gamemode, see save() in api/game.jai
//

save_world :: () {
    // Those who are here now would otherwise come back as they were the last time.
    for here  if it  seats.away[it_index] = world.players[it_index];
    save("world", *world);
    save("seats", *seats);
}

open_world :: () {
    if !load("world", *world) || !load("seats", *seats) {
        world = .{};
        seats = .{};
        seats.seed, seats.land = SEED, land_mark();
        return;
    }
    w := *world;
    same := seats.seed == SEED && seats.land == land_mark();
    if !same {    // other islands: the ships and all that people have stay, and what lay on the land does not
        memset(*w.gone, 0, size_of(type_of(w.gone)));
        memset(*w.left, 0, size_of(type_of(w.left)));
        memset(*w.hoards, 0, size_of(type_of(w.hoards)));
        memset(*w.growth, 0, size_of(type_of(w.growth)));
        memset(*w.yards, 0, size_of(type_of(w.yards)));
        memset(*w.loose, 0, size_of(type_of(w.loose)));
        memset(*w.creatures, 0, size_of(type_of(w.creatures)));
        for * ship: w.ships  if ship.live {
            ship.dock  = false;
            ship.berth = 0;
            ship.left  = 0;
            ship.laid  = 0;
            for 1..60 {    // out of any island that is there now
                if land_probe(*land, ship.pos) > ship.reach + 2  break;
                ship.pos.y += 10;
            }
        }
        for * seats.away  it.alive = false;    // which has them set down anew
        seats.seed, seats.land = SEED, land_mark();
    }
    for * w.ships    if it.live { it.pilot = 0; hull_fix(*it.hull); ship_measure(it); }
    for * w.players  it.* = .{};
    w.gone_version  = max(w.gone_version,  1);
    w.yards_version = max(w.yards_version, 1);
    w.bags_version  = max(w.bags_version,  1);
    w.loose_version = max(w.loose_version, 1);
}

land_mark :: () -> u32 {
    h: u32 = 1;
    for * p: land.props {
        h = mix32(h ^ (cast(u32)p.kind) ^ ((cast(u32)p.stuff) << 8));
        h = mix32(h ^ cast,no_check(u32)cast(s32)(p.at.x*8));
        h = mix32(h ^ cast,no_check(u32)cast(s32)(p.at.y*8));
        h = mix32(h ^ cast,no_check(u32)cast(s32)(p.at.z*8));
    }
    return h;
}
