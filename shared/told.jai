//
// What everybody gets to know about the world, and from whom it comes.
//
// The rules in rules/sim.jai work on a World, which has all of it. The server keeps the true one for itself. After each tick
// it copies what others may know into the variables here, and the engine sends whatever has changed. Each client
// builds a World of its own out of that, and runs it ahead: client/ahead.jai.
//
// A player has two numbers. `who` is the one of the engine, for as long as they are here. Their place in the World
// stays theirs while they are away, and with it their ship: players[who].place.
//

SEED :: 7;    // of the islands

Person :: struct {
    #as using base: Base_Player;
    place: s32;                       // in World.players, + 1. 0 while there is none yet
    runs:  bool;                      // the server is theirs: they may use the menu of admin.jai
    words: [PLAYER_WORDS] s32;        // see wire.jai
}
players: [MOST_PLAYERS] Person;  @Networked

// What a player does in a tick. The names of the engine first, and then our own
Wish :: struct {
    #as using base: Base_Input;
    does:          Button;
    side, forward: s8;
    part, tool:    u8;
    turn, spin:    u16;
    look:          u64;               // what they wear
}
inputs: [MOST_PLAYERS] Wish;

input_of :: (k: *Wish) -> Input {
    in: Input;
    in.buttons, in.side, in.forward = k.does, k.side, k.forward;
    in.yaw, in.pitch = k.yaw, k.pitch;
    in.part, in.tool, in.turn, in.spin = k.part, k.tool, k.turn, k.spin;
    return in;
}

// Oneself, exactly as it is on the server
selves: [MOST_PLAYERS] Player;  @Networked @Owner

// Ships, balls and creatures. The engine sends what is near more often than what is far away.
Thing :: struct {
    active:   bool;
    hidden:   bool = true;            // from the engine. We draw them ourselves
    position: Vector3;
    sight:    float;
    words:    [SHIP_WORDS] s32;
}
FIRST_BALL     :: MAX_SHIPS;
FIRST_CREATURE :: FIRST_BALL + MAX_BALLS;
THINGS         :: FIRST_CREATURE + CREATURES;
entities: [THINGS] Thing;  @Networked

BALLS_FAR     :: 900.0;
CREATURES_FAR :: 420.0;

world_tick: u32;  @Networked           // of the world

// How each ship is built. It may arrive in pieces, so it is only believed when the mark fits.
Plan_Part :: struct { kind, stuff, design, slot, cell, spare: u8; at: [3] s16; turn: [4] s8; }

Plan :: struct {
    mark:    u32;
    version: u16;
    live:    bool;
    wood, metal, count: u8;
    hull:    Hull;
    walls:   [MAX_CELLS] u8;
    parts:   [MAX_PARTS] Plan_Part;
}
plans: [MAX_SHIPS] Plan;  @Networked

plan_of :: (s: *Ship) -> Plan {
    p: Plan;
    p.version = s.version;
    p.live    = s.live;
    if s.live {
        p.hull, p.wood, p.metal, p.walls = s.hull, s.wood, s.metal, s.walls;
        p.count = xx s.count;
        for 0..s.count-1 {
            a := *s.parts[it];
            p.parts[it] = .{kind = xx a.kind, stuff = a.stuff, design = a.design, slot = a.slot, cell = a.cell, at = a.at, turn = a.turn};
        }
    }
    p.mark = plan_mark(*p);
    return p;
}

plan_mark :: (p: *Plan) -> u32 {
    h: u32 = 2166136261;
    word := cast(*u32)p;
    for 1..size_of(Plan)/4-1  h = (h ^ word[it])*16777619;
    return h | 1;
}

take_plan :: (s: *Ship, p: *Plan) {
    s.hull, s.wood, s.metal, s.walls = p.hull, p.wood, p.metal, p.walls;
    s.count   = xx min(cast(int)p.count, MAX_PARTS);
    s.version = p.version;
    s.live    = p.live;
    s.mass    = 0;
    for * s.wall_hp  it.* = 255;
    for 0..s.count-1 {
        k := *p.parts[it];
        a: Part;
        a.kind = xx k.kind;
        a.stuff, a.design, a.slot, a.cell, a.at, a.turn = k.stuff, k.design, k.slot, k.cell, k.at, k.turn;
        a.hp   = 255;
        s.parts[it] = a;
    }
    if s.live  ship_measure(s);
}

// What seldom changes
told_names: [MOST_PLAYERS] Name;      @Networked
told_yards: [MOST_PLAYERS] Yard;      @Networked
told_gone:  [(MAX_PROPS + 31)/32] u32; @Networked
told_left:  [SHARDS*GROWN] u8;        @Networked
told_bags:  [BAGS] Bag;               @Networked
told_loose: [LOOSE] Loose;            @Networked

// A hull as text, for the command `order`: two letters for each byte
hull_letters :: (h: *Hull) -> string {
    room: [size_of(Hull)*2] u8;
    from := cast(*u8)h;
    for 0..size_of(Hull)-1 { room[it*2] = #char "a" + (from[it] >> 4); room[it*2 + 1] = #char "a" + (from[it] & 15); }
    s: string;
    s.data, s.count = room.data, room.count;
    return tprint("%", s);
}

hull_of_letters :: (text: string) -> Hull {
    h: Hull;
    to := cast(*u8)*h;
    if text.count == size_of(Hull)*2  for 0..size_of(Hull)-1  to[it] = cast(u8)(((text[it*2] - #char "a") & 15)*16 + ((text[it*2 + 1] - #char "a") & 15));
    return h;
}
