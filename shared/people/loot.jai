//
// What the hands hold, the pistol, explosives, the bag that is left where somebody dies, chests,
// crafting, bandages and food, and how the islands grow back.
//

Tool :: enum u8 { NONE; GUN; MINER; SCANNER; BOMB; REPAIR; }
TOOLS :: 5;

ROUNDS       :: 10;       // in a full pistol
LOAD_TICKS   :: 90;
SHOT_TICKS   :: 45;       // between shots
BULLET_SPEED :: 170.0;
BULLET_FALL  :: 4.0;
BULLET_HURT  :: 26.0;     // a person
BULLET_WEAR  :: 14.0;     // a part or wall

BAGS      :: 96;
BAG_REACH :: 3.2;
BAG_TICKS :: 60*60*10;    // how long one waits
BAG_R     :: 0.42;

// It hangs where its owner died, in the space of the ship they were on.
Bag :: struct {
    live:  bool;
    ship:  u8;            // number+1, or 0
    pos:   Vector3;
    stock: [STOCK] s16;
    until: u32;           // server only
}

bag_place :: (w: *World, b: *Bag) -> Vector3 {
    return ifx b.ship then ship_point(*w.ships[b.ship-1], b.pos) else b.pos;
}

//
// The belt: a few stacks that stay with their owner through death.
//

KEEP_NOTHING :: 255;

kept_of :: (p: *Player, stuff: int) -> int {
    for p.kept  if it.count && it.stuff == stuff  return it.count;
    return 0;
}

// The rest of the pack
loose_stock :: (p: *Player) -> [STOCK] s16 {
    loose := p.stock;
    for p.kept  if it.count  loose[it.stuff] = xx max(cast(int)loose[it.stuff] - it.count, 0);
    return loose;
}

// What has been used up hangs there no longer.
keep_follow :: (p: *Player) {
    for * p.kept  if it.count  it.count = min(it.count, p.stock[it.stuff]);
}

stacks_fit :: (stock: [STOCK] s16) -> bool {
    materials, goods := 0;
    for stock {
        n := (it + STACK - 1)/STACK;
        if it_index >= CLOTH  goods += n;  else  materials += n;
    }
    return materials <= MATERIAL_STACKS && goods <= GOOD_STACKS;
}

// Hangs a stack on one place of the belt, or takes off what is there. The same thing never hangs in
// two places. What hung there goes back into the pack, if that has room.
keep :: (p: *Player, place: int, what: int) {
    if place < 0 || place >= KEEPS  return;
    was := p.kept;
    p.kept[place] = .{};
    if what < STOCK {
        n: int;
        for * was  if it.count && it.stuff == what { n = it.count; p.kept[it_index] = .{}; }
        n = min(cast(int)p.stock[what], ifx n && was[place].stuff != what then n else STACK);
        if n > 0  p.kept[place] = .{xx what, xx n};
    }
    if !stacks_fit(loose_stock(p))  p.kept = was;
}

// Everything in the pack goes in. The tools are kept, the rounds in the pistol, and what hangs on the belt.
drop_bag :: (w: *World, p: *Player) {
    if p.back  p.stock[p.back] += 1;
    p.back = 0;
    keep_follow(p);
    loose := loose_stock(p);
    any := false;
    for loose  if it > 0  any = true;
    if !any  return;

    b := new_bag(w);
    b.* = .{live = true, ship = p.ship, pos = p.pos, stock = loose, until = w.tick + BAG_TICKS};
    for * p.stock  it.* -= loose[it_index];

    // Nobody could fetch it from below the clouds, so it stays where they last had ground.
    if bag_place(w, b).y < WORLD_FLOOR + 20 {
        b.ship = 0;
        b.pos  = w.stood[p - w.players.data] + .{0, 0.4, 0};
    }
    w.bags_version += 1;
}

// Out of the pack, to the ground before one's feet or onto the deck, for anybody to take. More of
// it goes into the bag that is there already.
DROP_FAR :: 1.3;

drop_stuff :: (w: *World, p: *Player, what: int, count: int) {
    if what < 0 || what >= STOCK  return;
    n := min(count, cast(int)p.stock[what] - kept_of(p, what));
    if n <= 0  return;
    eye   := player_eye(w, p);
    flat  := look(p.yaw, 0);
    ahead := ray_all(w, eye, flat, DROP_FAR);
    from  := eye + flat*(max(ahead.t - 0.3, 0.1));
    h     := ray_all(w, from, .{0, -1, 0}, 4);
    at    := from - Vector3.{0, ifx h.yes then h.t - 0.45 else 1.0, 0};

    b: *Bag;
    for * w.bags  if it.live && vlen(bag_place(w, it) - at) < 1.2 && it.stock[what] + n < 30000  b = it;
    if !b {
        b  = new_bag(w);
        on := ifx h.yes then h.ship else p.ship;
        b.* = .{live = true, ship = on, pos = ifx on then ship_local(*w.ships[on-1], at) else at};
    }
    b.until = w.tick + BAG_TICKS;
    b.stock[what] += xx n;
    p.stock[what] -= xx n;
    w.bags_version += 1;
}

// What is worn is out of the pack. It only comes off if the pack has room for it.
wear :: (p: *Player, what: int) {
    if what && (what != GLIDER || p.stock[what] <= 0)  return;
    if p.back {
        had := p.stock[p.back];
        give(p, p.back, 1);
        if p.stock[p.back] == had  return;
        p.back = 0;
    }
    if !what  return;
    p.stock[what] -= 1;
    p.back = xx what;
}

new_bag :: (w: *World) -> *Bag {
    b := *w.bags[0];
    for * w.bags {
        if !it.live { b = it; break; }
        if it.until < b.until  b = it;    // none free: the oldest
    }
    return b;
}

// A bag opens like a chest. The number in Player.chest is above those of the islands.
BAG_BASE :: 20000;

is_bag :: (chest: s16) -> bool { return chest >= BAG_BASE; }

open_bag :: (w: *World, p: *Player, which: int) {
    p.chest = xx (BAG_BASE + which);
    p.holds = w.bags[which].stock;
}

// Empties one stock into a pack. False if some of it did not fit.
give_all :: (p: *Player, stock: *[STOCK] s16) -> bool {
    all := true;
    for * stock.* {
        stuff := it_index;
        before := p.stock[stuff];
        give(p, stuff, it.*);
        it.* -= p.stock[stuff] - before;
        if it.* > 0  all = false;
    }
    return all;
}

//
// Chests and berries. Each island has one large chest and a few small, and some of its bushes bear
// fruit. They come back when the island does.
//

CHEST_REACH :: 2.4;

// What is in one is thrown when somebody first opens it, and stays until it is taken.
Hoard :: struct {
    known: bool;
    stock: [STOCK] s16;
}

hoard_of :: (w: *World, prop: int) -> *Hoard {
    return *w.hoards[shard_of(prop)*CHESTS + prop % PROPS_PER_SHARD - GROWN];
}

// The four tiers of the sky, each richer than the one before. storms.jai has the map.
ZONES :: string.["Meadow sky", "Open sky", "Broken sky", "Burnt sky"];

zone_of :: (shard: int) -> int { return REGIONS[region_of_shard(shard)].tier; }

// How often a blueprint found there is of each grade. The first common design needs none.
PLAN_ODDS :: ([GRADES.count] float).[
    .[0.55, 0.37, 0.08, 0.00, 0.00],
    .[0.18, 0.42, 0.31, 0.09, 0.00],
    .[0.03, 0.18, 0.40, 0.33, 0.06],
    .[0.00, 0.05, 0.25, 0.42, 0.28],
];
PLAN_SMALL :: 0.20;                            // how often a small chest has one. A large one always does
PLAN_TWO   :: float.[0.00, 0.20, 0.35, 0.50];  // and a second one, by the zone

throw_plan :: (d: *Dice, zone: int) -> int {
    kind := cast(int)FIRST_DESIGNED + min(cast(int)(roll(d)*DESIGNED), DESIGNED - 1);
    k := roll(d);
    grade := 0;
    for PLAN_ODDS[zone] {
        if it > 0  grade = it_index;
        k -= it;
        if k < 0  break;
    }
    first := ifx grade then 0 else 1;
    make  := first + min(cast(int)(roll(d)*(MAKES.count - first)), MAKES.count - first - 1);
    return plan_for(xx kind, grade*MAKES.count + make);
}

// What is in it: mostly what its island does not have, so that opening one is worth the walk.
chest_holds :: (which: int, tick: u32) -> [STOCK] s16 {
    d := Dice.{mix32(cast(u32)which*2654435 + tick)};
    stock: [STOCK] s16;
    some :: (d: *Dice, low: int, high: int) -> s16 {
        return xx (low + cast(int)(roll(d)*(high - low + 0.99)));
    }
    if land.props[which].kind == .BERRIES { stock[BERRIES] = some(*d, 4, 7); return stock; }
    large := land.props[which].stuff == 1;
    zone := zone_of(shard_of(which));
    own: [MATERIALS.count] bool;
    first := shard_of(which)*PROPS_PER_SHARD;
    for first..first+GROWN-1  if land.props[it].kind != .NONE  own[land.props[it].stuff] = true;

    for 1..ifx large then 2 else 1 {
        kind: int;
        for 1..40 {
            kind = ifx roll(*d) < 0.35 then throw_wood(*d) else throw_metal(*d, zone);
            if !own[kind] && !stock[kind]  break;
        }
        stock[kind] += ifx large then some(*d, 45, 80) else some(*d, 18, 35);
    }
    stock[CLOTH] = ifx large then some(*d, 10, 16) else some(*d, 4, 8);
    if large {
        stock[BANDAGE] = some(*d, 2, 4);
        stock[BULLETS] = some(*d, 10, 20);
        if roll(*d) < 0.5  stock[CANNONBALLS] = some(*d, 4, 8);
        stock[FUEL] = some(*d, 15, 30);
        if roll(*d) < 0.25  stock[GLIDER] = 1;
    } else {
        if roll(*d) < 0.35  stock[BANDAGE] = 1;
        if roll(*d) < 0.35  stock[BULLETS] = some(*d, 5, 10);
        if roll(*d) < 0.35  stock[FUEL]    = some(*d, 8, 15);
    }

    if large || roll(*d) < PLAN_SMALL           stock[throw_plan(*d, zone)] += 1;
    if large && roll(*d) < PLAN_TWO[zone]       stock[throw_plan(*d, zone)] += 1;
    return stock;
}

// Fruit is picked at once.
pick_berries :: (w: *World, p: *Player, which: int) {
    stock := chest_holds(which, w.tick);
    if give_all(p, *stock)  take_prop(w, which);
}

// Several people may have the same one open.
open_chest :: (w: *World, p: *Player, which: int) {
    h := hoard_of(w, which);
    if !h.known  h.* = .{known = true, stock = chest_holds(which, w.tick)};
    p.chest = xx (which + 1);
    p.holds = h.stock;
}

//
// The chests of ships. What is in one stays with the ship. When the chest is taken off or shot away, it
// falls out as a bag. In a berth only those open it who may build there, and elsewhere whoever is aboard.
//

Store :: struct {
    used:  bool;
    at:    Vector3;    // where it was last seen
    stock: [STOCK] s16;
}

store_of :: (w: *World, chest: s16) -> *Store { return *w.stores[-cast(int)chest - 1]; }

store_name :: (ship: int, slot: int) -> s16 { return xx -(ship*SHIP_CHESTS + slot + 1); }

may_open :: (w: *World, i: int, s: *Ship) -> bool { return !s.dock || may_build(w, i, s); }

open_store :: (w: *World, p: *Player, ship: int, part: int) {
    p.chest = store_name(ship, w.ships[ship].parts[part].slot);
    p.holds = store_of(w, p.chest).stock;
}

// A place for a new chest. There is one, because find_spot counts them.
free_slot :: (w: *World, ship: int) -> u8 {
    for 0..SHIP_CHESTS-1  if !w.stores[ship*SHIP_CHESTS + it].used {
        w.stores[ship*SHIP_CHESTS + it] = .{used = true};
        return xx it;
    }
    return 0;
}

stores_step :: (w: *World) {
    for * s, i: w.ships {
        there: [SHIP_CHESTS] bool;
        if s.live  for j: 0..s.count-1  if s.parts[j].kind == .CHEST {
            slot := s.parts[j].slot;
            c := *w.stores[i*SHIP_CHESTS + slot];
            there[slot] = true;
            c.used = true;
            c.at   = ship_point(s, part_middle(s.parts[j]));
        }
        for 0..SHIP_CHESTS-1 {
            c := *w.stores[i*SHIP_CHESTS + it];
            if !c.used || there[it]  continue;
            any := false;
            for c.stock  if it > 0  any = true;
            if any && c.at.y > WORLD_FLOOR {
                b := new_bag(w);
                b.* = .{live = true, pos = c.at, stock = c.stock, until = w.tick + BAG_TICKS};
                if s.live { b.ship = xx (i + 1); b.pos = ship_local(s, c.at); }
                w.bags_version += 1;
            }
            c.* = .{};
        }
    }
}

// Orders about goods name the thing in the low seven bits of `part`, and a count of up to 511 in `turn` and
// the last bit of `part`. What stands for several things has a number that no thing has.
TAKE_ALL      :: 255;

goods_input :: (in: *Input, what: int, count: int) {
    in.part = xx (what | (ifx count > 255 then 128 else 0));
    in.turn = xx (count & 255);
}

goods_order :: (in: Input) -> what: int, count: int {
    if in.part == TAKE_ALL  return in.part, STACK;
    return in.part & 127, cast(int)in.turn + (ifx in.part & 128 then 256 else 0);
}

open_stock :: (w: *World, p: *Player) -> *[STOCK] s16 {
    if is_bag(p.chest)  return *w.bags[p.chest - BAG_BASE].stock;
    return ifx p.chest < 0 then *store_of(w, p.chest).stock else *hoard_of(w, p.chest - 1).stock;
}

// The client does this too, so that what is clicked is in the pack at once.
take_from_chest :: (w: *World, p: *Player, what: int, server: bool, count := 30000) {
    if !p.chest  return;
    if server  p.holds = open_stock(w, p).*;
    for * p.holds  if it.* > 0 && (what == TAKE_ALL || what == it_index) {
        had := p.stock[it_index];
        give(p, it_index, min(count, cast(int)it.*));
        it.* -= p.stock[it_index] - had;
    }
    if server { open_stock(w, p).* = p.holds; if is_bag(p.chest)  w.bags_version += 1; }
}

put_in_chest :: (w: *World, p: *Player, what: int, count: int, server: bool) {
    if p.chest >= 0 && !is_bag(p.chest)  return;    // the chests of the islands only give
    if server  p.holds = open_stock(w, p).*;
    loose := loose_stock(p);
    for * p.stock  if loose[it_index] > 0 && what == it_index {
        had := p.holds[it_index];
        have := cast(int)loose[it_index];
        give(*p.holds, it_index, min(count, have));
        it.* -= p.holds[it_index] - had;
    }
    if server { open_stock(w, p).* = p.holds; if is_bag(p.chest)  w.bags_version += 1; }
}

CHEST_LEAVE :: 1.2;    // farther than CHEST_REACH, and it closes

chests_step :: (w: *World) {
    stores_step(w);
    for * p, i: w.players  if p.live && p.chest < 0 {
        k  := (-cast(int)p.chest - 1)/SHIP_CHESTS;
        c  := store_of(w, p.chest);
        if !c.used || !p.alive || !may_open(w, i, *w.ships[k])
            || vlen(c.at - player_place(w, p)) > CHEST_REACH + CHEST_LEAVE  p.chest = 0;
        else  p.holds = c.stock;
    }
    for * b, i: w.bags  if b.live {
        empty := true;
        for b.stock  if it > 0  empty = false;
        if empty { b.* = .{}; w.bags_version += 1; }
    }
    for * p: w.players  if p.live && is_bag(p.chest) {
        b := *w.bags[p.chest - BAG_BASE];
        if !b.live || !p.alive || vlen(bag_place(w, b) - player_place(w, p)) > BAG_REACH + CHEST_LEAVE
            p.chest = 0;
        else { p.holds = b.stock; b.until = max(b.until, w.tick + 60*TICKS); }    // it waits for its reader
    }
    for * p: w.players  if p.live && p.chest > 0 && !is_bag(p.chest) {
        which := cast(int)p.chest - 1;
        h := hoard_of(w, which);
        empty := true;
        for h.stock  if it > 0  empty = false;
        if empty && h.known && !prop_gone(w, which) {    // and with nothing in it, it is gone
            take_prop(w, which);
            h.known = false;
        }
        far := vlen(land.props[which].mid - player_place(w, p));
        if prop_gone(w, which) || !h.known || !p.alive || far > CHEST_REACH + CHEST_LEAVE  p.chest = 0;
        else  p.holds = h.stock;
    }
}

// Takes something off an island, and with it any rope that hung there.
take_prop :: (w: *World, which: int) {
    bit: u32 = 1;
    w.gone[which >> 5] |= bit << cast(u32)(which & 31);
    w.gone_version += 1;
    for * o: w.players  if o.live && o.hook == .HELD && !o.hook_ship && !o.hook_beast
        && prop_probe(*land.props[which], o.hook_pos) < 0.4
        rope_drop(o);
}

// It falls apart where it stood, and each piece can be taken by itself.
break_prop :: (w: *World, which: int) {
    take_prop(w, which);
    left := pieces_left(w, which);
    if left  left.* = cast,trunc(u8)((1 << land.props[which].pieces) - 1);
}

// Its share of the whole. The shares of all pieces add up to it.
piece_holds :: (which: int, piece: int, stock: *[STOCK] s16) {
    all: [STOCK] s16;
    prop_holds(which, *all);
    n := cast(int)land.props[which].pieces;
    for all  stock.*[it_index] += xx (it*(piece + 1)/n - it*piece/n);
}

take_piece :: (w: *World, which: int, piece: int) {
    left := pieces_left(w, which);
    left.* &= ~cast(u8)(1 << piece);
    w.gone_version += 1;
    s := *land.solids[land.props[which].first_piece + piece];
    for * o: w.players  if o.live && o.hook == .HELD && !o.hook_ship && !o.hook_beast
        && solid_probe(s, o.hook_pos) < 0.4
        rope_drop(o);
}

WORK_PROP  :: 32;    // ticks to break something
WORK_PIECE :: 14;    // to take a piece of it
WORK_FIND  :: 36;    // for whatever comes away whole

work_needed :: (w: *World, h: Ray_Hit) -> s16 {
    if h.piece >= 0  return WORK_PIECE;
    return ifx land.props[h.prop].pieces then cast(s16)WORK_PROP else WORK_FIND;
}

salvage :: (w: *World, p: *Player, h: Ray_Hit) {
    on := h.prop*8 + h.piece + 1;
    if work_moved(p, on)  p.work = 0;
    p.work += 1;
    if p.work < work_needed(w, h)  return;
    p.work = 0;
    if land.props[h.prop].kind == .CHEST { open_chest(w, p, h.prop); return; }
    if h.piece < 0 && land.props[h.prop].pieces { break_prop(w, h.prop); return; }

    stock: [STOCK] s16;
    had := p.stock;
    if h.piece >= 0  piece_holds(h.prop, h.piece, *stock);
    else             prop_holds(h.prop, *stock);
    all := give_all(p, *stock);
    same := true;
    for had  if it != p.stock[it_index]  same = false;
    if !all && same  return;    // no room at all
    if h.piece >= 0  take_piece(w, h.prop, h.piece);
    else             take_prop(w, h.prop);
}

// What salvaging it gives
prop_holds :: (which: int, stock: *[STOCK] s16, times := 1) {
    k := land.props[which];
    if k.kind == {
        case .TREE;  stock.*[k.stuff] += xx (cast(int)(k.height*2)*times);
        case .SPIRE; stock.*[k.stuff] += xx (cast(int)(8 + k.height)*times);
        case .FUEL;  stock.*[FUEL]    += xx (FUEL_POUR*times);
        case .RUIN;
            stock.*[k.stuff]  += xx (12*times);
            stock.*[k.stuff2] += xx (12*times);
            stock.*[CLOTH]    += 4;    // what its people left
            stock.*[FUEL]     += 5;
    }
}

//
// Crafting: what hands alone can make. It takes a while, and goes on with the pack closed.
//

ANY_METAL  :: -1;
MAKE_QUEUE :: 9;    // most that can be asked for at once

Recipe :: struct {
    makes, count: int;
    needs, cost:  int;    // a thing in the stock, or ANY_METAL, all of one kind
    also, also_cost: int;    // and something else, if also_cost is not 0
    ticks: s16;
    group: string;
}

RECIPES :: Recipe.[
    .{BULLETS,     10, ANY_METAL, 10, 0,     0,  180, "Weapons"},
    .{CANNONBALLS, 10, ANY_METAL, 20, 0,     0,  180, "Weapons"},
    .{EXPLOSIVE,    1, ANY_METAL, 20, FUEL,  20, 180, "Weapons"},
    .{BANDAGE,      1, CLOTH,      2, 0,     0,  120, "Health"},
    .{STEW,         1, BERRIES,    6, FUEL,  2,  600, "Health"},
    .{GLIDER,       1, ANY_METAL, 40, CLOTH, 20, 300, "Gear"},
];

recipe_takes :: (which: int, stuff: int) -> bool {
    r := RECIPES[which];
    if r.needs == ANY_METAL  return stuff < MATERIALS.count && MATERIALS[stuff].metal;
    return stuff == r.needs;
}

// Nothing is used up before it is done, so stopping or dying wastes nothing.
craft_step :: (p: *Player, in: Input, down: Button) {
    if down & .UNMAKE  stop_making(p);
    if down & .MAKE && in.part < RECIPES.count {
        which := cast(int)in.part;
        stuff := cast(int)(in.turn >> 4);
        same  := p.make == which + 1 && p.make_of == stuff;
        have  := ifx stuff < STOCK then cast(int)p.stock[stuff] else 0;
        free := (!p.make || same) && p.make_count < MAKE_QUEUE;
        if free && stuff < STOCK && recipe_takes(which, stuff)
            && have >= RECIPES[which].cost*(p.make_count + 1)
            && p.stock[RECIPES[which].also] >= RECIPES[which].also_cost*(p.make_count + 1) {
            if !p.make  p.make_left = RECIPES[which].ticks;
            p.make       = xx (which + 1);
            p.make_of    = xx stuff;
            p.make_count += 1;
        }
    }
    if !p.make  return;

    r := RECIPES[p.make-1];
    if p.stock[p.make_of] < r.cost || p.stock[r.also] < r.also_cost {    // spent on something else
        stop_making(p);
        return;
    }
    p.make_left -= 1;
    if p.make_left > 0  return;

    was := p.stock;
    give(p, p.make_of, -r.cost);
    give(p, r.also, -r.also_cost);
    give(p, r.makes, r.count);
    if p.stock[r.makes] - was[r.makes] < r.count {    // no room
        p.stock = was;
        stop_making(p);
        return;
    }
    p.make_count -= 1;
    p.make_left = r.ticks;
    if !p.make_count  stop_making(p);
}

stop_making :: (p: *Player) {
    p.make = 0;
    p.make_of = 0;
    p.make_count = 0;
    p.make_left = 0;
}

//
// Bandages and food. One at a time, and never on somebody who is whole.
//

WHOLE_HP       :: 99.5;
BANDAGE_TICKS  :: 90;
BANDAGE_HEALTH :: 30.0;    // from one, over that time
BERRY_TICKS    :: 45;
BERRY_HEALTH   :: 8.0;
STEW_TICKS     :: 180;
STEW_HEALTH    :: 50.0;

// Why a bandage or food would do nothing now, or ""
no_healing :: (p: *Player) -> string {
    if p.hp >= WHOLE_HP  return "You are not hurt";
    if p.mend         return "One at a time";
    return "";
}

heal_step :: (p: *Player, in: Input, down: Button) {
    use :: (p: *Player, good: int, health: float, ticks: u8) {
        if p.stock[good] <= 0 || no_healing(p)  return;
        p.stock[good] -= 1;
        p.mend     = ticks;
        p.mend_all = ticks;
        p.mend_by  = health/ticks;
    }
    if down & .BANDAGE  use(p, BANDAGE, BANDAGE_HEALTH, BANDAGE_TICKS);
    if down & .EAT {
        what := cast(int)in.part;
        if what != BERRIES && what != STEW    // the stew is for when it is needed
            what = ifx p.stock[STEW] > 0 && (p.hp < 65 || !p.stock[BERRIES]) then STEW else BERRIES;
        if what == STEW  use(p, STEW, STEW_HEALTH, STEW_TICKS);
        else             use(p, BERRIES, BERRY_HEALTH, BERRY_TICKS);
    }
    if p.mend {
        p.mend -= 1;
        p.hp = min(100.0, p.hp + p.mend_by);
    }
}

//
// Explosives. One takes a while to set down, sticks to what it is set on, and leaves time to run.
//

BOMB_PLACE  :: 120;      // ticks
BOMB_FUSE   :: 240;
BOMB_REACH  :: 3.2;
BLAST_FAR   :: 7.0;      // people
BLAST_HURT  :: 130.0;    // at its middle, and nothing at that distance
BLAST_THROW :: 15.0;     // m/s
BLAST_BREAK :: 5.0;      // ships
BLAST_WEAR  :: 330.0;
BLAST_MINE  :: 2.5;      // trees, ore and ruins, from their skin

bomb_step :: (w: *World, i: int, in: Input) {
    p := *w.players[i];
    if p.tool != .BOMB  return;
    h: Ray_Hit;
    eye := player_eye(w, p);
    d   := look(p.yaw, p.pitch);
    if in.buttons & .SHOOT && p.stock[EXPLOSIVE] > 0 && !p.limp && !p.glide
        h = ray_all(w, eye, d, BOMB_REACH);
    if !h.yes { p.load = 0; return; }
    p.load += 1;
    if p.load < BOMB_PLACE  return;

    p.load = 0;
    at := eye + d*h.t;
    if h.ship  at = ship_local(*w.ships[h.ship-1], at);
    for * b: w.balls  if !b.live {
        b.* = .{live = true, owner = xx (i + 1), ship = h.ship, bomb = true, pos = at + h.normal*0.14};
        p.stock[EXPLOSIVE] -= 1;
        break;
    }
}

ball_place :: (w: *World, b: *Ball) -> Vector3 {
    return ifx b.bomb && b.ship then ship_point(*w.ships[b.ship-1], b.pos) else b.pos;
}

bomb_waits :: (w: *World, b: *Ball, server: bool) {
    b.age += 1;
    if b.ship && !w.ships[b.ship-1].live { b.pos = ball_place(w, b); b.ship = 0; }
    if b.age < BOMB_FUSE  return;
    at := ball_place(w, b);
    by := b.owner;
    b.* = .{};
    blast(w, at, server, by);
}

blast :: (w: *World, at: Vector3, server: bool, by: u8 = 0) {
    for * p: w.players  if p.live && p.alive {
        away := player_place(w, p) - at;
        k := 1 - vlen(away)/BLAST_FAR;
        if k <= 0  continue;
        if !p.helm && !p.gun {
            throw := unit(away + .{0, 1.2, 0})*(BLAST_THROW*k);
            s := player_ship(w, p);
            p.vel += ifx s then unturn(s.rot, throw) else throw;
            p.grounded = false;
            p.air  = JUMP_LATE;
            p.leap = false;
            if k > 0.3 && !p.loose  p.limp = 60;
        }
        if !server  continue;
        harm(w, p, BLAST_HURT*k, .BLAST, by);
    }

    for * s: w.ships  if is_solid(s) && vlen(s.pos - at) < s.reach + BLAST_BREAK {
        ship_push(s, at, unit(s.pos - at)*2500);
        if !server  continue;
        l := ship_local(s, at);
        for 0..s.count-1 {
            k := 1 - vlen(part_middle(s.parts[it]) - l)/BLAST_BREAK;
            if k > 0  damage(s, xx it, BLAST_WEAR*k);
        }
        q: [4] Vector3 = ---;
        for c: 0..MAX_CELLS-1  if s.walls[c] && cell_points(s, c, *q) {
            k := 1 - vlen((q[0] + q[1] + q[2] + q[3])*0.25 - l)/BLAST_BREAK;
            if k > 0  damage(s, xx (WALL_ID + c), BLAST_WEAR*k);
        }
        sweep_dead_parts(s);
    }
    if !server  return;
    creatures_blast(w, at);

    // It breaks ore out better than any tool. What falls lies in a bag.
    stock: [STOCK] s16;
    any := false;
    for * p, i: land.props {
        if p.kind == .NONE || p.kind == .CHEST || p.kind == .BERRIES  continue;
        if prop_gone(w, i) {
            left := pieces_left(w, i);
            if left && left.* && vlen(p.at - at) < PIECES_FAR + BLAST_MINE
                for 0..p.pieces-1  if left.* & cast(u8)(1 << it)
                    && solid_probe(*land.solids[p.first_piece + it], at) < BLAST_MINE {
                        piece_holds(i, it, *stock);
                        take_piece(w, i, it);
                        any = true;
                    }
            continue;
        }
        if vlen(p.mid - at) > p.size + BLAST_MINE || prop_probe(p, at) > BLAST_MINE  continue;
        // It falls into its pieces. Out of ore a blast gets as much again, which lands in a bag.
        if p.pieces {
            break_prop(w, i);
            if p.kind != .SPIRE  continue;
        } else take_prop(w, i);
        prop_holds(i, *stock);
        any = true;
    }
    if !any  return;
    b := new_bag(w);
    b.* = .{live = true, pos = at + .{0, 0.5, 0}, stock = stock, until = w.tick + BAG_TICKS};
    w.bags_version += 1;
}

//
// The islands grow back, each by its own clock. The more of one is taken, the faster its clock goes: bare,
// it is whole again after REGROW_FAST, and with hardly anything missing after REGROW_SLOW. Nothing grows
// where somebody could see it appear or where it would stand in a ship.
//

REGROW_SLOW  :: 60*60*20;
REGROW_FAST  :: 60*60*3;
REGROW_FAR   :: 90.0;    // from people, whatever they look at
REGROW_NEAR  :: 30.0;    // and this far when it is behind their backs

regrow_ticks :: (share: float) -> float {
    return REGROW_SLOW*pow(cast(float)REGROW_FAST/REGROW_SLOW, share);
}

// How much of an island is taken, from 0 to 1
taken_of :: (w: *World, i: int) -> float {
    all, taken := 0;
    for k: i*PROPS_PER_SHARD..(i + 1)*PROPS_PER_SHARD-1  if land.props[k].kind != .NONE {
        all += 1;
        if prop_gone(w, k)  taken += 1;
    }
    return ifx all then cast(float)taken/all else 0.0;
}

regrow :: (w: *World) {
    i := cast(int)(w.tick % SHARDS);    // one island each tick
    share  := taken_of(w, i);
    opened := false;
    for k: 0..CHESTS-1  if w.hoards[i*CHESTS + k].known  opened = true;
    if !share && !opened { w.growth[i] = 0; return; }
    w.growth[i] += SHARDS/regrow_ticks(share);
    if w.growth[i] < 1  return;
    if regrow_shard(w, i)  w.growth[i] = 0;    // or else it tries again in a moment
}

unseen :: (w: *World, at: Vector3, size: float) -> bool {
    for * p: w.players  if p.live {
        to  := at - player_place(w, p);
        far := vlen(to) - size;
        if far > REGROW_FAR  continue;
        if far < REGROW_NEAR || dot(to, look(p.yaw, p.pitch)) > -0.25*vlen(to)  return false;
    }
    return true;
}

// What was left lying in a chest is thrown anew. Whether anything came back
regrow_shard :: (w: *World, i: int) -> bool {
    any, shown := false;
    for k: 0..CHESTS-1 {
        h := *w.hoards[i*CHESTS + k];
        if h.known && unseen(w, land.props[i*PROPS_PER_SHARD + GROWN + k].mid, 0) { h.known = false; any = true; }
    }
    for k: i*PROPS_PER_SHARD..(i + 1)*PROPS_PER_SHARD-1 {
        if !prop_gone(w, k)  continue;
        p := *land.props[k];
        clear := unseen(w, p.mid, p.size);
        for * w.ships    if it.live && vlen(it.pos - p.mid) < it.reach + p.size + 8  clear = false;
        for w.yards      if it.live && vlen(it.pos - p.mid) < 25 + p.size  clear = false;
        if !clear  continue;
        bit: u32 = 1;
        w.gone[k >> 5] &= ~(bit << cast(u32)(k & 31));
        left := pieces_left(w, k);
        if left  left.* = 0;
        any   = true;
        shown = true;
    }
    if shown  w.gone_version += 1;
    return any;
}

bags_step :: (w: *World) {
    for * b: w.bags  if b.live {
        if b.ship && !w.ships[b.ship-1].live {
            b.pos  = bag_place(w, b);
            b.ship = 0;
            w.bags_version += 1;
        }
        if w.tick > b.until || bag_place(w, b).y < WORLD_FLOOR {
            b.* = .{};
            w.bags_version += 1;
        }
    }
}

pistol_step :: (w: *World, i: int, in: Input, down: Button) {
    p := *w.players[i];
    if p.tool == .BOMB  return;
    if p.tool != .GUN || p.limp || p.glide { p.load = 0; return; }

    if p.load {
        p.load -= 1;
        if p.load  return;
        n := min(ROUNDS - cast(int)p.rounds, cast(int)p.stock[BULLETS]);
        p.stock[BULLETS] -= xx n;
        p.rounds         += xx n;
        return;
    }

    empty := !p.rounds && in.buttons & .SHOOT;
    if (empty || down & .RELOAD) && p.rounds < ROUNDS && p.stock[BULLETS] > 0 {
        p.load = LOAD_TICKS;
        return;
    }
    if !(in.buttons & .SHOOT) || p.shot_wait || !p.rounds  return;

    p.rounds   -= 1;
    p.shot_wait = SHOT_TICKS;
    for * b: w.balls  if !b.live {
        b.* = .{live = true, owner = xx (i + 1), small = true, pos = player_eye(w, p),
            vel = look(p.yaw, p.pitch)*BULLET_SPEED + player_speed(w, p)};
        break;
    }
}

// The first person a ray meets
ray_people :: (w: *World, o: Vector3, d: Vector3, far: float, skip: int) -> who: int, t: float {
    who  := -1;
    best := far;
    for * p, i: w.players  if p.live && p.alive && i != skip {
        q := player_place(w, p) - o;
        k := dot(q, d);
        if k <= 0 || k >= best  continue;
        e := q - d*k;
        if e.x*e.x + e.z*e.z < 0.16 && e.y < 0.95
            && e.y > (ifx p.low then -0.35 else -0.95) { best = k; who = i; }
    }
    return who, best;
}
