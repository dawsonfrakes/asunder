//
// What is in the left hand: how it looks, what it lights up, what the scanner reads, and the belt
// and health at the foot of the screen.
//

tool_now := cast(int)Tool.MINER;    // the one chosen on the belt

choose_tool :: (which: int) {
    tool_now = ifx which == tool_now then 0 else which;    // its own key puts it away
    building = false;
}

// Does anybody else see it raised?
tool_in_use :: (p: *Player) -> bool {
    if p.helm || p.gun  return false;
    return p.shot_wait > 0 || p.held & (.SALVAGE | .MEND | .SCAN | .SHOOT) != 0;
}

// F mines with whatever is in the hand.
tool_shown :: (p: *Player) -> Tool {
    if p.helm || p.gun || p.limp || p.glide || p.climb || p.emote  return .NONE;
    // What others carry is not known here, so only one's own hand can be seen to be empty.
    mine := p == *client.now.players[client.id];
    if p.tool == .BOMB && mine && !p.stock[EXPLOSIVE] && !(p.held & .SALVAGE)  return .NONE;
    if p.held & .MEND  return .REPAIR;
    return ifx p.held & .SALVAGE then .MINER else p.tool;
}

//
// The tools themselves. The grip is at the middle, -z points ahead and y up.
//

BRASS  :: cast(u32)0xff45_94c7;    // tone(0.78, 0.58, 0.27)
STEEL  :: cast(u32)0xff6b_5c57;    // tone(0.34, 0.36, 0.42)
GRIP_WOOD :: cast(u32)0xff21_386b;    // tone(0.42, 0.22, 0.13)
MINE_GLOW :: V3.{1.00, 0.42, 0.16};
SCAN_GLOW :: V3.{1.00, 0.86, 0.32};
MEND_GLOW :: V3.{0.45, 1.00, 0.55};

TOOL_TIP :: V3.[.{}, .{0, 0.075, -0.30}, .{0, 0.055, -0.27}, .{0, 0.075, -0.17}, .{}, .{0, 0.055, -0.20}];

//
// The belt: five slots that players fill themselves, with tools and with things that can be used.
// Only this computer knows it, and it is kept in the same file as the keys.
//

SLOTS :: 5;
GOODS_SLOT :: 10;    // a slot holds 0 for nothing, the number of a tool, or this and the stock number

slots: [SLOTS] int = .[xx Tool.GUN, xx Tool.MINER, xx Tool.REPAIR, xx Tool.SCANNER, 0];

// always carried
OWN_TOOLS  :: Tool.[.GUN, .MINER, .REPAIR, .SCANNER];
TOOL_NAMES :: string.["Pistol", "Mining tool", "Scanner", "Explosive in hand", "Repair tool"];

belt_takes :: (stuff: int) -> bool {
    return stuff == BANDAGE || stuff == BERRIES || stuff == STEW || stuff == FUEL
        || stuff == EXPLOSIVE || stuff == GLIDER;
}

slot_name :: (v: int) -> string {
    if !v  return "Nothing";
    return ifx v < GOODS_SLOT then TOOL_NAMES[v - 1] else stock_name(v - GOODS_SLOT);
}

// What comes into the hand for it, if anything does
slot_tool :: (v: int) -> int {
    return ifx v < GOODS_SLOT then v else ifx v == GOODS_SLOT + EXPLOSIVE then cast(int)Tool.BOMB else 0;
}

// How many there are, or -1 where that means nothing
slot_count :: (p: *Player, v: int) -> int {
    if v == xx Tool.GUN  return p.rounds;
    if v < GOODS_SLOT    return -1;
    return p.stock[v - GOODS_SLOT];
}

use_slot :: (i: int) {
    v := slots[i];
    if !v  return;
    if slot_tool(v)  choose_tool(slot_tool(v));
    else             use_material(*client.now.players[client.id], v - GOODS_SLOT);
}

// Along the belt to the next thing that is held
next_tool :: (by: int) {
    at := -1;
    for slots  if it && slot_tool(it) == tool_now  at = it_index;
    if at < 0  at = ifx by > 0 then SLOTS - 1 else 0;
    for 1..SLOTS {
        at = (at + by + SLOTS) % SLOTS;
        if slot_tool(slots[at]) { tool_now = slot_tool(slots[at]); return; }
    }
}

// Nothing is on the belt twice. What was in the slot goes to where the new thing came from.
fill_slot :: (i: int, v: int, from := -1) {
    was := slots[i];
    for * slots  if it.* == v  it.* = 0;
    slots[i] = v;
    if from >= 0 && from != i  slots[from] = was;
    save_keys();
}

empty_slot :: (i: int) {
    if slot_tool(slots[i]) == tool_now  tool_now = 0;
    slots[i] = 0;
    save_keys();
}

draw_slot :: (v: int, x: float, y: float, size: float, c: u32 = 0xffff_ffff) {
    if !v  return;
    if v >= GOODS_SLOT { draw_icon_in(v - GOODS_SLOT, x, y, size, c); return; }
    tx, ty := tool_tile(v);
    picture(tile_place(tx, ty, 1), x, y, size, size, false, c);
}

// Three sticks strapped round a clockwork fuse. lit: how bright its lamp is
bomb_mesh :: (m: *Mesh, o: Stance, lit: float) {
   
    red := tone(0.72, 0.20, 0.14);
    for 0..2 {
        a := it*TAU/3 + 0.5;
        x, z := cos(a)*0.052, sin(a)*0.052;
        tube(m, on(o, x, -0.13, z), on(o, x, 0.12, z), 0.046, 0.046, 10, red);
        tube(m, on(o, x, 0.12, z),  on(o, x, 0.135, z), 0.034, 0.026, 8, BRASS, .METAL);
    }
    for -1..1  if it  tube(m, on(o, 0, it*0.075 - 0.012, 0), on(o, 0, it*0.075 + 0.012, 0), 0.105, 0.105, 14,
        STEEL, .METAL);
    tube(m, on(o, 0, 0.12, 0), on(o, 0, 0.165, 0), 0.050, 0.044, 12, BRASS, .METAL);
    glow := lit_tone(.{1.0, 0.45, 0.15}, 0.3 + 0.7*lit);
    r := 0.022 + 0.014*lit;
    blob(m, on(o, 0, 0.180, 0), .{r, r, r}, 0, glow, glow, 0, 1, 8, 6, .PLAIN);
}

tool_mesh :: (m: *Mesh, o: Stance, tool: Tool, lit: float) {
   
    tilted := inside_of(o, .{0, -0.01, 0.015}, about(.{1, 0, 0}, -0.25));

    if tool == {
        case .GUN;
            block(m, tilted, .{}, .{0.016, 0.055, 0.023}, 0.008, GRIP_WOOD);
            block(m, o, .{0, 0.068, -0.03}, .{0.021, 0.026, 0.075}, 0.008, STEEL, .METAL);
            tube(m, on(o, 0, 0.075, -0.08), on(o, 0, 0.075, -0.27), 0.017, 0.015, 10, BRASS, .METAL);
            tube(m, on(o, 0, 0.075, -0.265), on(o, 0, 0.075, -0.30), 0.022, 0.022, 10, STEEL, .METAL);
            tube(m, on(o, 0, 0.075, -0.30), on(o, 0, 0.075, -0.301), 0.013, 0.013, 8, tone(0, 0, 0));
            tube(m, on(o, -0.030, 0.066, -0.05), on(o, 0.030, 0.066, -0.05), 0.027, 0.027, 10, BRASS,
                .METAL);    // the drum
            tube(m, on(o, 0, 0.09, 0.035), on(o, 0, 0.125, 0.055), 0.008, 0.006, 6, STEEL, .METAL);
            tube(m, on(o, 0, 0.035, -0.045), on(o, 0, 0.015, -0.03), 0.005, 0.005, 5, BRASS, .METAL);

        case .MINER;
            glow := tone3(MINE_GLOW*(0.55 + 0.45*lit));
            block(m, tilted, .{}, .{0.017, 0.055, 0.024}, 0.008, GRIP_WOOD);
            tube(m, on(o, 0, 0.055, 0.07), on(o, 0, 0.055, -0.11), 0.036, 0.042, 10, STEEL, .METAL);
            tube(m, on(o, 0, 0.055, -0.02), on(o, 0, 0.055, -0.05), 0.047, 0.047, 10, BRASS, .METAL);
            tube(m, on(o, 0, 0.055, -0.11), on(o, 0, 0.055, -0.18), 0.024, 0.018, 10, BRASS, .METAL);
            for 0..2 {    // three claws round the light
                a := it*TAU/3 + PI*0.5;
                x, y := cos(a), sin(a);
                tube(m, on(o, x*0.036, 0.055 + y*0.036, -0.10), on(o, x*0.058, 0.055 + y*0.058, -0.19),
                    0.011, 0.009, 5, STEEL, .METAL);
                tube(m, on(o, x*0.058, 0.055 + y*0.058, -0.19), on(o, x*0.022, 0.055 + y*0.022, -0.27),
                    0.009, 0.003, 5, STEEL, .METAL);
            }
            r := 0.020 + 0.012*lit;
            blob(m, on(o, 0, 0.055, -0.21), .{r, r, r}, 0, lit_tone(MINE_GLOW, 0.6 + 0.4*lit),
                lit_tone(MINE_GLOW, 0.6 + 0.4*lit), 0, 1, 8, 6, .PLAIN);
            tube(m, on(o, 0, 0.10, 0.02), on(o, 0, 0.10, -0.06), 0.012, 0.012, 6, glow);

        case .SCANNER;
            block(m, tilted, .{}, .{0.016, 0.055, 0.022}, 0.008, GRIP_WOOD);
            block(m, o, .{0, 0.075, -0.01}, .{0.046, 0.034, 0.055}, 0.012, BRASS, .METAL);
            block(m, o, .{0, 0.078, 0.047}, .{0.034, 0.022, 0.004}, 0.002,
                lit_tone(SCAN_GLOW, 0.35 + 0.6*lit));    // its window, toward the holder
            tube(m, on(o, 0, 0.075, -0.06), on(o, 0, 0.075, -0.13), 0.030, 0.052, 12, STEEL, .METAL);
            tube(m, on(o, 0, 0.075, -0.131), on(o, 0, 0.075, -0.136), 0.044, 0.040, 12,
                lit_tone(SCAN_GLOW, 0.4 + 0.6*lit));
            tube(m, on(o, 0.036, 0.10, 0.03), on(o, 0.036, 0.20, 0.045), 0.004, 0.003, 5, STEEL, .METAL);
            blob(m, on(o, 0.036, 0.20, 0.045), .{0.009, 0.009, 0.009}, 0, lit_tone(SCAN_GLOW, 0.8),
                lit_tone(SCAN_GLOW, 0.8), 0, 1, 6, 5, .PLAIN);

        case .REPAIR;
            from := m.count;
            model_mesh(m, .REPAIR_TOOL, FINE, o, 1, 0xffff_ffff);
            for from..m.count-1 {    // its head shines while it works
                v := *m.data[it];
                if v.c >> 24 < 250  v.c = mixed(v.c, lit_tone(MEND_GLOW, 1), 0.75*lit);
            }

        case .BOMB;
            bomb_mesh(m, inside_of(o, .{0, 0.03, -0.02}, about(.{1, 0, 0}, -0.3)), lit*0.4);
    }
}

//
// The glider: a backpack with a small bat's wing in each side, modeled by Astra. It hangs from the
// shoulders, so everything is in the space of the chest, whose back is +z. It is data/glider.bin.
//

SLOT_OUT    :: 0.10;    // where the wing begins, to the side of the spine
WING_BACK   :: 0.205;   // and how far behind it
WING_TILT   :: 0.60;    // how far its front edge is lifted into the wind, in radians

glider_mesh :: (m: *Mesh, o: Stance, open: float) {
    pack   := cast(int)glider_head.pack;
    wing   := cast(int)glider_head.wing;

    way :: (n: u32) -> V3 {
        part :: (n: u32, s: u32) -> float { return cast(float)cast,trunc(s8)((n >> s) & 255)/127; }
        return .{part(n, 0), part(n, 8), part(n, 16)};
    }
    for 0..pack-1 {
        v := *glider_vertices[it];
        put(m, apply(o, v.p), v.c, facing(turn(o.rot, way(v.n)), xx ((v.n >> 24) & 15)));
    }

    // The wing slides out of its slot and spreads as it comes: near the slot it is still gathered.
    k := smooth01(open);
    if k < 0.02  return;
    for side: 0..1  for 0..wing-1 {
        // the left one is the right one in a mirror, so its corners go the other way round
        v := *glider_vertices[pack + ifx side then it else (it/3)*3 + 2 - it % 3];
        s := ifx side then 1.0 else -1.0;
        p := v.p;
        n := way(v.n);
        p.x = s*(SLOT_OUT + (p.x - SLOT_OUT)*k);
        p.y *= 0.55 + 0.45*k;
        n.x *= s;

        // It is level where it leaves the slot, and twists as it goes out.
        lift := about(.{1, 0, 0}, WING_TILT*k*smooth01((s*p.x - SLOT_OUT)*5));
        root := V3.{0, 0, WING_BACK};
        p = root + turn(lift, p - root);
        n = turn(lift, n);
        put(m, apply(o, p), v.c, facing(turn(o.rot, n), xx ((v.n >> 24) & 15)));
    }
}

// Before the pilot's own eyes there is no body, only the tool.
tool_in_view :: (p: *Player) -> Stance {
    kick := kick_of(p);
    at := eye_at + view_r*0.19 - view_u*(0.21 - 0.03*kick) + view_f*(0.46 - 0.08*kick);
    return .{at, frame_turn(view_f + view_u*0.25*kick - view_r*0.03, view_u)};
}

kick_of :: (p: *Player) -> float {
    k := clamp01((p.shot_wait - (SHOT_TICKS - 14))/14.0);
    return ifx p.tool == .GUN then k*k else 0.0;
}

//
// The light a tool throws, for everybody to see
//

draw_work :: (m: *Mesh, now: *World, p: *Player, hand: Stance) {
    tool := tool_shown(p);
    if tool != .MINER && tool != .REPAIR && tool != .SCANNER  return;
    if !(p.held & (.SALVAGE | .MEND | .SCAN))  return;
    tip := apply(hand, TOOL_TIP[tool]);
    eye := player_eye(now, p);
    d   := look(p.yaw, p.pitch);
    beat := sin(cast(float)round_and_round(clock_now, 60)*17);

    if tool == .SCANNER {
        if !(p.held & .SCAN)  return;
        h  := ray_all(now, eye, d, SCAN_FAR);
        at := eye + d*(ifx h.yes then h.t else SCAN_FAR);
        side := unit(cross(d, .{0.01, 1, 0}));
        up   := cross(side, d);
        r := 0.10 + 0.012*vlen(at - eye);
        for 0..5 {    // a fan of thin lines that turns
            a := it*TAU/6 + cast(float)round_and_round(clock_now*2.2, TAU);
            tube(m, tip, at + (side*cos(a) + up*sin(a))*r, 0.003, 0.008, 4,
                lit_tone(SCAN_GLOW, 0.95), .PLAIN, false);
        }
        return;
    }

    h := ray_all(now, eye, d, MEND_REACH);
    if !h.yes || (!h.ship && h.prop < 0)  return;
    c := MINE_GLOW;
    if tool == .MINER {
        if h.ship && !may_dismantle(now, p - now.players.data, h)  return;
    } else {
        if !h.ship || h.part < 0  return;
        s := *now.ships[h.ship-1];
        hurt := ifx h.part >= WALL_ID then wall_hurt(s, h.part - WALL_ID)
            else part_hurt(s.parts[h.part]);
        if !hurt && !p.work  return;
        c = MEND_GLOW;
    }
    at := eye + d*h.t;
    pulse := 1 + 0.25*beat;
    light := lit_tone(c, 1);
    tube(m, tip, at, 0.012, 0.030*pulse, 6, light);
    blob(m, at, .{0.11, 0.11, 0.11}*pulse, 0, light, light, 0.3, 3, 8, 6, .PLAIN);
}

//
// The bag of the dead
//

bag_mesh :: (m: *Mesh, o: Stance, near: float) {
    cloth := tone(0.62, 0.47, 0.30);
    dark  := tone(0.44, 0.31, 0.20);
    loft(m, o, .[
        flat_ring(-0.30, 0.17, 0.15, dark),
        flat_ring(-0.22, 0.30, 0.27, dark),
        flat_ring(-0.04, 0.36, 0.32, cloth, 0.01),
        flat_ring( 0.12, 0.27, 0.25, cloth, 0.02),
        flat_ring( 0.22, 0.12, 0.11, cloth, 0.03),
        flat_ring( 0.26, 0.09, 0.09, dark,  0.03),
        flat_ring( 0.36, 0.17, 0.14, cloth, 0.05),
    ], 9);
    tube(m, apply(o, .{0.03, 0.225, 0}), apply(o, .{0.03, 0.265, 0}), 0.125, 0.115, 10,
        tone(0.70, 0.18, 0.14));
    block(m, o, .{-0.05, -0.02, -0.33}, .{0.09, 0.08, 0.02}, 0.01, shift(cloth, 0.8));
    // A light swings from its neck, so that it is found at dusk and among grass.
    lamp := apply(o, .{0.17, 0.10, -0.24});
    tube(m, apply(o, .{0.10, 0.24, -0.08}), lamp, 0.008, 0.008, 4, dark);
    k := 0.7 + 0.3*near;
    r := 0.045 + 0.02*near;
    blob(m, lamp, .{r, r, r}, 0, lit_tone(.{0.45, 0.95, 0.90}, k), lit_tone(.{0.6, 1, 0.95}, k), 0,
        1, 8, 6, .PLAIN);
}

draw_bags :: (now: *World, me: *Player) {
    mine := ifx use_now.kind == .BAG then use_now.id else -1;
    for * b, i: now.bags  if b.live {
        at: V3;
        if b.ship {
            if !now.ships[b.ship-1].live  continue;
            at = apply(seen[b.ship-1].pose, b.pos);
        } else at = b.pos;
        far := vlen(at - eye_at);
        if far > 400 || !in_view(at, 1)  continue;
        t := cast(float)round_and_round(clock_now + i*1.7, 3600);
        near := ifx i == mine then 0.7 + 0.3*sin(t*7) else 0.0;
        coarse = far > 40;
        bag_mesh(*moving, .{at + .{0, 0.06*sin(t*1.3) - 0.1, 0},
            qmul(about(.{0, 1, 0}, t*0.35), about(.{1, 0, 0}, 0.06*sin(t*0.9)))}, near);
        coarse = false;
    }
}

//
// The scanner reads what the dot is on, after a moment. The card is only of the picture. What is learned
// by it the server decides: see knowledge.jai.
//

SCAN_TIME  :: SCAN_TICKS/60.0;
SCAN_STAYS :: 5.0;    // seconds the card is left up

scan_at, scanned: Target;
scan_done: float;     // 0 to 1
card_left: float;     // seconds
scan_new, scanned_new: int = -1;    // what was not known yet when the scanner came to it: see find_of

same_target :: (a: Target, b: Target) -> bool {
    return a.kind == b.kind && a.id == b.id && a.part == b.part;
}

step_scan :: (now: *World, me: *Player, dt: float) {
    card_left = max(card_left - dt, 0.0);
    if me.tool != .SCANNER || !(me.held & .SCAN) || !me.alive || me.helm || me.gun {
        scan_done = 0;
        scan_at = .{};
        if me.tool != .SCANNER  card_left = 0;
        return;
    }
    t := aimed_at(now, client.id, aim_yaw_now, aim_pitch_now);
    if !same_target(t, scan_at) {
        scan_at   = t;
        scan_done = 0;
        scan_new  = find_of(now, t);
        if scan_new >= 0 && has_found(me, scan_new)  scan_new = -1;
    }
    if t.kind == .NONE  return;
    if scan_done < 1  scan_done = min(1.0, scan_done + dt/SCAN_TIME);
    if scan_done == 1 { scanned = t; scanned_new = scan_new; card_left = SCAN_STAYS; }
}

// How far a held action has got, for the ring round the dot.
work_done :: (me: *Player) -> float {
    if me.load && me.tool == .BOMB        return cast(float)me.load/BOMB_PLACE;
    if me.load                            return 1 - cast(float)me.load/LOAD_TICKS;
    if me.mend                            return 1 - cast(float)me.mend/me.mend_all;
    if me.held & .USE && me.work > 6      return clamp01(cast(float)me.work/GROW_TICKS);
    if me.held & .MEND && me.work > 0     return clamp01(cast(float)me.work/MEND_TICKS);
    if me.held & .SALVAGE && me.work > 0 {
        h := ray_all(*client.now, player_eye(*client.now, me), look(me.yaw, me.pitch), MEND_REACH);
        all := ifx h.yes && h.prop >= 0 then cast(float)work_needed(*client.now, h) else xx DISMANTLE;
        return clamp01(me.work/all);
    }
    return ifx scan_done < 1 then scan_done else 0.0;
}

Card :: struct {
    title: string;
    lines: [STOCK + 1] string;
    count: int;
    stuff: int = -1;    // whose qualities to show
}

card_line :: (c: *Card, s: string) {
    if c.count == c.lines.count  return;
    c.lines[c.count] = s;
    c.count += 1;
}

fill_card :: (now: *World, t: Target) -> Card {
    c: Card;
    if t.kind == {
        case .NONE;
        case .PROP;
            k := *land.props[t.id];
            if prop_gone(now, t.id) {
                left := pieces_left(now, t.id);
                if !t.part || !left || !(left.* & cast(u8)(1 << (t.part - 1)))  return c;
                stock: [STOCK] s16;
                piece_holds(t.id, t.part - 1, *stock);
                c.title = ifx k.kind == .TREE then "Log" else ifx k.kind == .SPIRE then "Lump of ore"
                    else "Rubble";
                if k.kind != .RUIN  c.stuff = k.stuff;
                for stock  if it  card_line(*c, tprint("% %", it, stock_name(it_index)));
                return c;
            }
            c.stuff = k.stuff;
            if k.kind == {
                case .TREE;
                    c.title = tprint("% tree", MATERIALS[k.stuff].name);
                    card_line(*c, tprint("Gives %", cast(int)(k.height*2)));
                case .SPIRE;
                    c.title = tprint("% ore", MATERIALS[k.stuff].name);
                    card_line(*c, tprint("Gives %", cast(int)(8 + k.height)));
                case .RUIN;
                    c.title = "Ruin";
                    c.stuff = -1;
                    card_line(*c, tprint("12 %", MATERIALS[k.stuff].name));
                    card_line(*c, tprint("12 %", MATERIALS[k.stuff2].name));
                    card_line(*c, "4 cloth");
                    card_line(*c, "5 fuel");
                case .FUEL;
                    c.title = "Fuel canister";
                    c.stuff = -1;
                    card_line(*c, tprint("Gives %", FUEL_POUR));
                case .CHEST;
                    c.title = ifx k.stuff then "Large chest" else "Chest";
                    c.stuff = -1;
                    card_line(*c, tprint("% opens it", key_name(keys[Action.USE])));
                    card_line(*c, ZONES[zone_of(shard_of(t.id))]);
            }
        case .ROCK;
            c.title = tprint("%, %", ISLAND_NAMES[t.part], REGIONS[region_of_shard(t.part)].name);
            card_line(*c, ZONES[zone_of(t.part)]);
            read, all := banks_read(*now.players[client.id], t.part), land.shards[t.part].banks;
            card_line(*c, ifx read == all then "Every knowledge bank here is read"
                else tprint("Knowledge banks: % of % found", read, all));
            if t.id  card_line(*c, "Spawn tower: the dead wake at the nearest one");
        case .BANK;
            c.title = "Knowledge bank";
            shard  := t.id/MOST_BANKS;
            card_line(*c, "The old sky people kept what they knew in these");
            card_line(*c, tprint("% of % read on %", banks_read(*now.players[client.id], shard),
                land.shards[shard].banks, ISLAND_NAMES[shard]));
        case .SHIP;
            s := *now.ships[t.id];
            if !s.live  return c;
            if t.part >= WALL_ID {
                k := t.part - WALL_ID;
                stuff := cast(int)ifx s.walls[k] then s.walls[k] - 1 else s.wood;
                c.title = tprint("% wall", MATERIALS[stuff].name);
                if s.walls[k] && wall_hurt(s, k)  card_line(*c, "Badly damaged");
            } else if t.part >= 0 && t.part < s.count {
                q := s.parts[t.part];
                c.title = tprint("% %", MATERIALS[q.stuff].name, part_name(q.kind, q.design));
                if q.kind == .ANCHOR {
                    card_line(*c, ifx q.slot == client.id then "Yours" else tprint("Of %", called(now, q.slot)));
                    if q.slot != client.id  card_line(*c, tprint("% makes it yours", key_name(keys[Action.USE])));
                }
                use := key_name(keys[Action.USE]);
                if q.kind == .TANK  card_line(*c, tprint("% pours fuel in", use));
                if q.kind == .SAIL  card_line(*c, tprint("% % it", use, ifx q.slot then "furls" else "sets"));
                if levels_of(q.kind) > 1 {
                    level := part_level(q);
                    if level == levels_of(q.kind)  card_line(*c, tprint("Level %, fully grown", level));
                    else card_line(*c, tprint("Hold % for level %: % of one metal", use, level + 1,
                        level_cost(q.kind, level + 1)));
                }
                if is_designed(q.kind)  card_line(*c, tprint("%, %", GRADES[grade_of_design(q.design)].name,
                    MAKES[q.design % MAKES.count].name));
                if part_hurt(q)  card_line(*c, "Badly damaged");
            }
            card_line(*c, ifx s.owner == client.id + 1 then "You build on this ship"
                else ifx s.owner then tprint("% builds on this ship", called(now, s.owner - 1))
                else "Dock it to build on it");
            card_line(*c, tprint("Weighs % of % kg", floor_int(s.mass),
                floor_int(s.lift_cap/GRAVITY)));
            card_line(*c, tprint("Engines %, heartglass level %", s.engines, s.cores));
            if s.tanks  card_line(*c, tprint("Fuel of the ship: % of %", cast(int)(s.fuel + 0.99),
                cast(int)s.room));
            else if s.engines  card_line(*c, "No fuel tank: the engines stand still");
        case .PERSON;
            p := *now.players[t.id];
            if !p.live || !p.alive  return c;
            c.title = called(now, t.id);
            card_line(*c, tprint("Health %", cast(int)p.hp));
            if p.tool == .GUN  card_line(*c, "Armed");
        case .BAG;
            b := *now.bags[t.id];
            if !b.live  return c;
            c.title = "Bag";
            for b.stock  if it > 0
                card_line(*c, tprint("% %", it, stock_name(it_index)));
            card_line(*c, tprint("% takes it", key_name(keys[Action.USE])));
        case .CREATURE;
            b    := *now.creatures[t.id];
            rule := CREATURE_RULES[creature_kind(t.id)];
            if !b.live || b.hp <= 0  return c;
            c.title = rule.name;
            card_line(*c, tprint("Health % of %", cast(int)b.hp, cast(int)rule.hp));
            card_line(*c, ifx b.angry then "Angry" else ifx creature_kind(t.id) == .BEE
                then "Leaves you alone unless one is hurt" else "Goes for whoever it sees close by");
            card_line(*c, tprint("Drops % %", rule.count, stock_name(rule.drops)));
    }
    return c;
}

draw_card :: (now: *World, x: float, y: float) {
    if card_left <= 0  return;
    c := fill_card(now, scanned);
    if !c.title  return;
    if scanned_new >= 0 {
        worth := find_worth(scanned_new);
        card_line(*c, ifx has_found(*now.players[client.id], scanned_new) then tprint("+% knowledge", worth)
            else tprint("New to you: % knowledge", worth));
    }
    z := ui_scale();
    k := clamp01(card_left*2);
    wide := wide_of(c.title, z);
    for 0..c.count-1  wide = max(wide, wide_of(c.lines[it], z*0.75));
    if c.stuff >= 0  wide = max(wide, z*84);
    w := wide + z*12;
    h := z*17 + c.count*z*9 + ifx c.stuff >= 0 then z*28 else 0.0;
    left := floor(min(x + z*22, screen_w - w - z*6));
    top  := floor(clampf(y - h*0.5, z*6, screen_h - h - z*50));

    rect(left, top, w, h, ink(0.05, 0.03, 0.10, 0.78*k));
    rect(left, top, z, h, ink(SCAN_GLOW.x, SCAN_GLOW.y, SCAN_GLOW.z, k));
    label(c.title, left + z*6, top + z*5, z, ink(1, 0.86, 0.45, k));
    ly := top + z*15;
    for 0..c.count-1 {
        label(c.lines[it], left + z*6, ly, z*0.75, ink(0.97, 0.92, 0.85, k));
        ly += z*9;
    }
    if c.stuff < 0  return;
    mat := MATERIALS[c.stuff];
    bar :: (name: string, v: float, x: float, y: float, z: float, k: float) {
        label(name, x, y, z*0.75, ink(0.97, 0.92, 0.85, 0.7*k));
        rect(x + z*44, y + z, z*40, z*3, ink(1, 1, 1, 0.14*k));
        rect(x + z*44, y + z, z*40*clamp01(v), z*3, ink(1, 0.86, 0.45, k));
    }
    bar("Weight",   mat.weight/WEIGHT_MOST,   left + z*6, ly,        z, k);
    bar("Strength", mat.strength/STRENGTH_MOST, left + z*6, ly + z*9,  z, k);
    bar("Conducts", mat.conducts/CONDUCTS_MOST, left + z*6, ly + z*18, z, k);
}

//
// The foot of the screen: health, and beneath it the belt
//

hp_shown := 100.0;    // falls slowly to what is left, so that a hit can be read
hp_was   := 100.0;
hp_seen:   float;     // seconds that the health is still shown. It comes up when one is hurt, and when one heals

HP_STAYS :: 4.0;
HP_FADES :: 0.6;      // of these
SLOT :: 16.0;

belt_place :: () -> x: float, y: float, w: float, z: float, gap: float {
    z   := ui_scale();
    gap := floor(z*1.5);
    w   := SLOT*z*SLOTS + gap*(SLOTS - 1);
    return floor((screen_w - w)*0.5), screen_h - z*(SLOT + 5), w, z, gap;
}

health_bar :: (me: *Player, dt: float) {
    x, y, w, z := belt_place();

    hp := clampf(me.hp, 0, 100);
    if hp_shown < hp  hp_shown = hp;
    else              ease(*hp_shown, hp, 2.5, dt);
    if hp < hp_was - 0.01 || me.mend  hp_seen = HP_STAYS;
    hp_was  = hp;
    hp_seen = max(hp_seen - dt, 0.0);
    k := clamp01(hp_seen/HP_FADES);
    if k > 0 {
        by   := floor(y - z*5);
        tall := floor(z*2.5);
        edge := floor(max(z*0.5, 1.0));
        rect(x - edge, by - edge, w + edge*2, tall + edge*2, ink(0.05, 0.03, 0.10, 0.62*k));
        rect(x, by, w*hp_shown/100, tall, ink(1, 0.92, 0.80, 0.75*k));
        c := ifx hp > 60 then ink(0.52, 0.85, 0.42, k) else ifx hp > 30 then ink(0.98, 0.72, 0.30, k)
            else ink(0.95, 0.28, 0.22, k);
        rect(x, by, w*hp/100, tall, c);
    }
}

belt :: (me: *Player, dt: float) {
    health_bar(me, dt);
    x, y, w, z, gap := belt_place();
    if me.helm || me.gun  return;    // both hands are busy
    for v, i: slots {
        sx := x + i*(SLOT*z + gap);
        n  := slot_count(me, v);
        on := v && slot_tool(v) == tool_now && !building;
        rect(sx, y, SLOT*z, SLOT*z, ink(0.05, 0.03, 0.10, ifx on then 0.80 else 0.52));
        c := ifx on then cast(u32)0xffff_ffff else ifx n != 0 then cast(u32)0xb0ff_ffff else 0x50ff_ffff;
        draw_slot(v, sx + z, y + z, SLOT*z - z*2, c);
        if on  frame_rect(sx, y, SLOT*z, SLOT*z, max(floor(z*0.5), 1.0), WARM);
        key := key_name(keys[cast(int)Action.SLOT_1 + i]);
        if key.count <= 2  label(key, sx + z*1.5, y + z*1.5, z*0.6, ifx on then WARM else DIM);
        if n >= 0 {
            count := tprint("%", n);
            label(count, sx + SLOT*z - wide_of(count, z*0.6) - z*1.5, y + SLOT*z - z*5.5, z*0.6,
                ifx n != 0 then WHITE else BAD);
        }
    }
}

// Part of a ring, from the top and clockwise.
ring_part :: (x: float, y: float, from: float, to: float, k: float, c: u32) {
    SIDES :: 40;
    n := cast(int)(SIDES*k + 0.5);
    for 0..n-1 {
        a := it*TAU/SIDES - PI*0.5;
        b := (it + 1)*TAU/SIDES - PI*0.5;
        ca, sa := cos(a), sin(a);
        cb, sb := cos(b), sin(b);
        flat_triangle(x + ca*from, y + sa*from, x + ca*to, y + sa*to, x + cb*to, y + sb*to, c);
        flat_triangle(x + ca*from, y + sa*from, x + cb*to, y + sb*to, x + cb*from, y + sb*from, c);
    }
}
