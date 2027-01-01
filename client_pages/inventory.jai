//
// The pack and what can be made from it, opened with Tab. On the right a grid that things lie in,
// with what is worn on the back and the belt beneath. On the left a list of all that can be made, and what the chosen one needs.
//
// Only the arrangement of the grid is kept here. How much there is of anything is the server's
// business, and this follows it.
//

PACK_W     :: 10;
PACK_H     :: 14;
MOST_LINES :: MATERIAL_STACKS + GOOD_STACKS;

Stack :: struct {
    live:  bool;
    stuff: s8;
    x, y:  s8;
    tall:  bool;    // a material that stands on its end
    count: s16;
}

stacks: [MOST_LINES] Stack;

CLICK_LONGEST :: 0.35;    // seconds

pack_open  := false;
carried    := -1;    // the stack on the pointer
carried_dx, carried_dy: float;
carried_far: float;  // how far it was dragged, to tell a drag from a click
carried_at:  float64;
carried_tall: bool;
carried_part: bool;  // Shift: only some of it

// What the pointer asked to be made. fit_input in controls.jai sends it.
ask_recipe, ask_stuff: int;
ask_eat: int;    // the food that was clicked, or 0
ask_drop, ask_drop_count: int;
pointed := -1;    // the stack under the pointer
ask_take, ask_take_count: int;   // out of the open chest
ask_learn: int;  // a blueprint, or a kind of part to open
ask_wear: int;   // what goes on the back, or 0 to take it off
ask_keep: int;   // or which place of the belt it is for, from 1

chosen: int;    // of all that can be made: the recipes, then the parts of a ship

// Materials are 4 by 2 squares, goods 2 by 2.
stack_size :: (stuff: int, tall: bool) -> w: int, h: int {
    if stuff >= CLOTH  return 2, 2;
    return ifx tall then 2 else 4, ifx tall then 4 else 2;
}

// What is on the pointer, stood on its end or laid down again. It turns about the point it is held by.
turn_carried :: () {
    if carried < 0 || splitting.how != .NONE || stacks[carried].stuff >= CLOTH  return;
    carried_tall = !carried_tall;
    carried_dx, carried_dy = carried_dy, carried_dx;
}

fits_at :: (which: int, x: int, y: int, tall: bool) -> bool {
    w, h := stack_size(stacks[which].stuff, tall);
    if x < 0 || y < 0 || x + w > PACK_W || y + h > PACK_H  return false;
    for s, i: stacks  if s.live && i != which {
        sw, sh := stack_size(s.stuff, s.tall);
        if x < s.x + sw && s.x < x + w && y < s.y + sh && s.y < y + h  return false;
    }
    return true;
}

// Materials fill the grid from the left and goods from the right, so that they rarely mix.
find_room :: (which: int) -> bool {
    s := *stacks[which];
    good := s.stuff >= CLOTH;
    for tall: 0..ifx good then 0 else 1  for y: 0..PACK_H-1  for i: 0..PACK_W-1 {
        x := ifx good then PACK_W - 1 - i else i;
        if !fits_at(which, x, y, tall == 1)  continue;
        s.x = xx x;
        s.y = xx y;
        s.tall = tall == 1;
        return true;
    }
    return false;
}

// Lays everything out afresh, for when dragging has left no gap wide enough. Two columns of
// materials, and goods down the right side and along the foot, hold all that MATERIAL_STACKS and
// GOOD_STACKS allow.
tidy_pack :: () {
    materials, goods := 0;
    for * stacks  if it.live {
        it.tall = false;
        if it.stuff >= CLOTH {
            it.x = xx ifx goods < 7 then 8 else 6 - (goods - 7)*2;
            it.y = xx ifx goods < 7 then goods*2 else 12;
            goods += 1;
        } else {
            it.x = xx ((materials % 2)*4);
            it.y = xx ((materials/2)*2);
            materials += 1;
        }
    }
    carried = -1;
}

used_stack := -1;    // the one that something was last taken out of

// Adds as much of it as there is room for, or takes away. What is left over
change_stack :: (i: int, by: int) -> int {
    s   := *stacks[i];
    was := cast(int)s.count;
    s.count = xx clamp(was + by, 0, STACK);
    if !s.count {
        s.live = false;
        if carried == i  carried = -1;
    }
    return by - (s.count - was);
}

// Puts together what was split. Whether that freed any
join_stacks :: () -> bool {
    freed := false;
    for * a, i: stacks  if a.live  for j: i+1..stacks.count-1 {
        b := *stacks[j];
        if !b.live || b.stuff != a.stuff || a.count >= STACK  continue;
        n := min(cast(int)b.count, STACK - a.count);
        a.count += xx n;
        change_stack(j, -n);
        if !b.live  freed = true;
    }
    return freed;
}

// Makes the stacks agree with what the server says is in the pack.
follow_stock :: (stock: [] s16) {
    for have, stuff: stock {
        // Each stack keeps what it has. What is gone went out of the one last used, or else out of the
        // last ones, and what is new fills up the first.
        left := cast(int)have;
        for stacks  if it.live && it.stuff == stuff  left -= it.count;
        if left < 0 && used_stack >= 0 && stacks[used_stack].live && stacks[used_stack].stuff == stuff
            left = change_stack(used_stack, left);
        for < i: 0..stacks.count-1  if left < 0 && stacks[i].live && stacks[i].stuff == stuff
            left = change_stack(i, left);
        for i: 0..stacks.count-1    if left > 0 && stacks[i].live && stacks[i].stuff == stuff
            left = change_stack(i, left);
        while left > 0 {
            free := -1;
            alike := 0;
            for stacks {
                if !it.live  free = it_index;
                else if (it.stuff >= CLOTH) == (stuff >= CLOTH)  alike += 1;
            }
            if free < 0 || alike >= ifx stuff >= CLOTH then GOOD_STACKS else MATERIAL_STACKS {
                if !join_stacks()  break;    // room is counted as if nothing had been split
                continue;
            }
            s := *stacks[free];
            s.* = .{live = true, stuff = xx stuff, count = xx min(left, STACK)};
            left -= s.count;
            if !find_room(free)  tidy_pack();
        }
    }
}

// The list of all that can be made is in two halves: what hands can make, in the pack, and the parts of
// ships, at an assembly station.
at_station := false;

is_listed :: (i: int) -> bool { return at_station == (is_part(i) && is_assembled(part_kind(i))); }

open_station :: () {
    open_pack(true);
    at_station = true;
    if !is_listed(chosen)  chosen = last_assembled;
    pick_metal();
}

last_assembled := RECIPES.count + cast(int)Part_Kind.HELM - 1;

open_pack :: (on: bool) {
    at_station = false;
    if !on && pack_open && client.now.players[client.id].chest  latched |= .USE;    // which shuts it
    pack_open = on;
    carried = -1;
    splitting = .{};
    if !on  return;
    pointer_x = screen_w*0.5;
    pointer_y = screen_h*0.5;
    if building && moved.kind == .NONE  chosen = RECIPES.count + picked - 1;
    if !is_listed(chosen)  chosen = 0;
    pick_metal();
}

// The pack opens and closes with the chest. Called for every frame.
chest_seen: s16;

follow_chest :: (me: *Player) {
    if at_station && pack_open && station_near(*client.now, client.id) < 0 { open_pack(false); let_go = true; }
    if me.chest == chest_seen  return;
    if me.chest && !pack_open       open_pack(true);
    else if !me.chest && pack_open  { pack_open = false; let_go = true; }
    splitting  = .{};
    chest_seen = me.chest;
}

// To the ground
ask_to_drop :: (what: int, count: int) {
    ask_drop = what;
    ask_drop_count = count;
    latched |= .DROP;
}

outside_window :: () -> bool {
    return !pointer_in(window_box.x, window_box.y, window_box.w, window_box.h)
        && slot_under_pointer() < 0;
}

ask_put, ask_put_count: int;

ask_to_put :: (what: int, count: int) {
    ask_put = what;
    ask_put_count = count;
    latched |= .PUT;
}

ask_to_take :: (what: int, count := 0) {    // 0: all of it
    ask_take = what;
    ask_take_count = count;
    latched |= .TAKE;
}

Box :: struct { yes: bool; x, y, w, h: float; }
grid_box, belt_box, window_box, chest_box: Box;    // where they were drawn last

CELL_SIZE :: 18.0;
PACK_WIDE :: PACK_W*CELL_SIZE + 16;
PACK_TALL :: 416.0;
TAB_OUT   :: 4.0;      // how far the open tab stands out above it
PACK_MOST :: 604.0;    // of the whole window, where the screen is wide enough
HEAD_TALL :: 20.0;     // the bar with the tabs

inventory :: () {
    me := *client.now.players[client.id];
    follow_stock(loose_stock(me));

    z := min(ui_scale(), screen_h/(PACK_TALL + TAB_OUT*2 + 4));    // all of it fits any screen
    w := min(PACK_MOST*z, screen_w - z*12);
    h := PACK_TALL*z;
    x := floor((screen_w - w)*0.5);
    y := floor((screen_h - h)*0.5);
    rect(0, 0, xx screen_w, xx screen_h, ink(0.04, 0.03, 0.09, 0.28));

    pw := PACK_WIDE*z;
    lw := w - pw - z*6;
    slot_box = .{};
    if carried >= 0 { slot_drag = 0; keep_drag = -1; }
    if me.chest {    // only the two, side by side
        x = floor((screen_w - pw*2 - z*6)*0.5);
        w = pw*2 + z*6;
        chest_window(x, y, pw, h, z, me);
    } else craft_window(x, y, lw, h, z, me);
    window_box = .{true, x, y - TAB_OUT*z, w, h + TAB_OUT*z};
    pack_window(x + w - pw, y, pw, h, z, me);
    drop_slot(z, me);
    drop_keep(z, me);
    split_window(z, me);
}

draw_icon :: (stuff: int, x: float, y: float, w: float, h: float, tall := false,
    c: u32 = 0xffff_ffff) {
    if stuff >= FIRST_PLAN { draw_plan_in(stuff, x, y, w, c); return; }
    tx, ty, wide := material_tile(stuff);
    picture(tile_place(tx, ty, wide), x, y, w, h, tall, c);
}

// The same, fitted into a square
draw_icon_in :: (stuff: int, x: float, y: float, size: float, c: u32 = 0xffff_ffff) {
    if stuff >= FIRST_PLAN { draw_plan_in(stuff, x, y, size, c); return; }
    tx, ty, wide := material_tile(stuff);
    h := size/wide;
    picture(tile_place(tx, ty, wide), x, y + (size - h)*0.5, size, h, false, c);
}

// A blueprint: the part drawn on it, and a frame in the color of its grade
draw_plan_in :: (stuff: int, x: float, y: float, size: float, c: u32) {
    kind, design := plan_of(stuff);
    picture(tile_place(PLAN_TILE, 8, 1), x, y, size, size, false, c);
    tx, ty := part_tile(kind, design);
    in := size*0.20;
    picture(tile_place(tx, ty, 1), x + in, y + in, size - in*2, size - in*2, false, c);
    frame_rect(x, y, size, size, max(size*0.03, 1.0), GRADE_INK[grade_of_design(design)]);
}

GRADE_INK :: u32.[0xffc2_d1db, 0xff61_db7a, 0xffff_a859, 0xffff_75c2, 0xff38_bdff];

// A click on something in the pack or a key of the belt: a bandage is put on, food is eaten, fuel
// goes into the ship underfoot, an explosive into the hand, a glider on the back, and a material
// into the open plan.
use_material :: (me: *Player, stuff: int) {
    if heals(stuff) && no_healing(me) {    // the bar comes up, to show why
        hp_seen = HP_STAYS;
        noise_here(.CLICK, 0.8, 0.6);
        return;
    }
    if stuff == {
        case BANDAGE;   latched |= .BANDAGE;
        case FUEL;      latched |= .FILL;
        case GLIDER;    ask_to_wear(ifx me.back then 0 else GLIDER);
        case EXPLOSIVE; tool_now = xx Tool.BOMB;
        case BERRIES;   #through;
        case STEW;      latched |= .EAT; ask_eat = stuff;
        case;
            if stuff < FIRST_PLAN { choose_material(stuff); return; }
            ask_learn = stuff;
            latched |= .LEARN;
            kind, design := plan_of(stuff);    // and it is ready to be built
            last_assembled = RECIPES.count + cast(int)kind - 1;
            if at_station  chosen = last_assembled;
            design_for[kind] = design;
            pick_metal();
    }
}

BODY_INK  :: cast(u32)0xe64d_2b33;    // ink(0.20, 0.17, 0.30, 0.90)
BOX_INK   :: cast(u32)0xb830_1a1f;    // ink(0.12, 0.10, 0.19, 0.72)
ROW_INK   :: cast(u32)0xd973_6175;    // ink(0.46, 0.38, 0.45, 0.85)
PICK_INK  :: cast(u32)0xf294_879e;    // ink(0.62, 0.53, 0.58, 0.95)
PEACH     :: cast(u32)0xf773_abe8;    // ink(0.91, 0.67, 0.45, 0.97)
PALE      :: cast(u32)0xf7a3_ccf5;    // ink(0.96, 0.80, 0.64, 0.97)
BROWN     :: cast(u32)0xff21_335c;    // ink(0.36, 0.20, 0.13)
THREAD    :: cast(u32)0x8cc7_e0f7;    // ink(0.97, 0.88, 0.78, 0.55)
LINE_INK  :: cast(u32)0x1ad9_ebf7;    // ink(0.97, 0.92, 0.85, 0.10)
CELL_INK  :: cast(u32)0x4d00_0000;    // ink(0, 0, 0, 0.30)
UNDER_INK :: cast(u32)0x38eb_f273;    // ink(0.45, 0.95, 0.92, 0.22)

pointer_in :: (x: float, y: float, w: float, h: float) -> bool {
    return pointer_x >= x && pointer_x < x + w && pointer_y >= y && pointer_y < y + h;
}

// Free to be pressed: nothing is being dragged.
over_box :: (x: float, y: float, w: float, h: float) -> bool {
    return carried < 0 && !slot_drag && keep_drag < 0 && splitting.how == .NONE && pointer_in(x, y, w, h);
}

say_hover :: (name: string, note: string, z: float) {
    w := max(wide_of(name, z), wide_of(note, z*0.75)) + z*10;
    x := min(pointer_x + z*12, screen_w - w);
    y := max(pointer_y - z*20, 0.0);
    hover = .{true, x, y, w, name, note};
}

heals :: (stuff: int) -> bool { return stuff == BANDAGE || stuff == BERRIES || stuff == STEW; }

say_stock :: (me: *Player, stuff: int, z: float) {
    note := stock_note(stuff);
    if stuff >= FIRST_PLAN {
        kind, design := plan_of(stuff);
        if knows(me, kind, design)
            note = tprint("% blueprint. You know this one", GRADES[grade_of_design(design)].name);
    }
    if heals(stuff) && no_healing(me)  note = no_healing(me);
    say_hover(stock_name(stuff), note, z);
}

press_button :: (s: string, x: float, y: float, w: float, h: float, z: float, able: bool) -> bool {
    over := able && over_box(x, y, w, h);
    rect(x, y, w, h, ifx !able then BOX_INK else ifx over then PALE else PEACH);
    size := z*0.95;
    middle_text(s, x + w*0.5, y + (h - size*7)*0.5, size, ifx able then BROWN else DIM);
    hit := (over && pressed_left);
    if hit  noise_here(.CLICK);
    return hit;
}

//
// An open chest, to the left of the pack. What is clicked goes over, as much of it as there is room for.
//

CHEST_ROWS :: 10;
CHEST_MOST :: 20;    // squares each way when there is most in it

// Squares each way, so that all there is in a chest shows: smaller ones when there are many kinds
chest_squares :: (holds: [STOCK] s16) -> int {
    materials, goods := 0;
    for holds  if it > 0 { if it_index >= CLOTH  goods += 1;  else  materials += 1; }
    for n: int.[CHEST_ROWS, 14] {
        a, b := n/2, n/4;    // goods and materials that lie side by side
        if (goods + a - 1)/a + (materials + b - 1)/b <= n/2  return n;
    }
    return CHEST_MOST;
}

chest_window :: (x: float, y: float, w: float, h: float, z: float, me: *Player) {
    cell := CELL_SIZE*z;
    bag  := is_bag(me.chest);
    own  := me.chest < 0 || bag;    // where things go in as well
    name := ifx bag then "BAG" else "SHIP CHEST";
    zone := "";
    if !own {
        name = ifx land.props[me.chest - 1].stuff then "LARGE CHEST" else "CHEST";
        zone = ZONES[zone_of(shard_of(me.chest - 1))];
    }
    chest_box = .{own, x, y, w, h};
    rect(x, y, w, h, BODY_INK);
    rect(x, y, w, HEAD_TALL*z, PEACH);
    text(name, x + z*8, y + z*6.5, z, BROWN);
    text(zone, x + w - z*8 - wide_of(zone, z*0.85), y + z*7, z*0.85, BROWN);

    gx := x + z*8;
    gy := y + (HEAD_TALL + 6)*z;
    all := cell*CHEST_ROWS;
    side := chest_squares(me.holds);
    cell  = all/side;
    rect(gx, gy, all, all, CELL_INK);
    for 0..side  rect(gx + it*cell, gy, max(z*0.5, 1.0), all, LINE_INK);
    for 0..side  rect(gx, gy + it*cell, all, max(z*0.5, 1.0), LINE_INK);

    // Blueprints lie first, then goods, then materials. Each keeps its size from the pack.
    used: [CHEST_MOST] [CHEST_MOST] bool;
    kinds := 0;
    for back: 0..STOCK-1 {
        stuff := STOCK - 1 - back;
        n := cast(int)me.holds[stuff];
        if n <= 0  continue;
        kinds += 1;
        sw, sh := stack_size(stuff, false);
        for cy: 0..side-sh  for cx: 0..side-sw {
            free := true;
            for j: cy..cy+sh-1  for i: cx..cx+sw-1  if used[j][i]  free = false;
            if !free  continue;
            for j: cy..cy+sh-1  for i: cx..cx+sw-1  used[j][i] = true;

            sx, sy := gx + cx*cell, gy + cy*cell;
            over := over_box(sx, sy, sw*cell, sh*cell);
            s := Stack.{live = true, stuff = xx stuff, count = xx n};
            draw_stack(*s, sx, sy, cell, z, over, false);
            if over  say_stock(me, stuff, z);
            if over && pressed_left {
                if key_down("Shift") && n > 1 {
                    split_open(.TAKE, -1, stuff, n);
                    pressed_left = false;
                } else ask_to_take(stuff);
            }
            break cy;
        }
    }

    ty := gy + all + z*8;
    note := "Click a thing to move it into your pack, or with Shift a part of it. What you leave stays in the chest.";
    if own  note = "Click a thing on either side to move it across, or with Shift a part of it. It stays with the ship.";
    if bag  note = "Click a thing on either side to move it across, or with Shift a part of it. An empty bag is gone.";
    label_lines(note, gx, ty, w - z*16, z*0.85, z*10, WHITE);

    by   := y + h - z*28;
    half := (w - z*20)*0.5;
    shut := tprint("Close  %", key_name(keys[Action.USE]));
    if press_button("Take all", gx, by, half, z*20, z, kinds > 0)  ask_to_take(TAKE_ALL);
    if press_button(shut, gx + half + z*4, by, half, z*20, z, true) { open_pack(false); let_go = true; }
}

//
// The pack, on the right
//

pack_window :: (x: float, y: float, w: float, h: float, z: float, me: *Player) {
    cell := CELL_SIZE*z;
    rect(x, y, w, h, BODY_INK);
    rect(x, y, w, HEAD_TALL*z, PEACH);
    text("PACK", x + z*8, y + z*6.5, z, BROWN);

    gx := x + z*8;
    gy := y + (HEAD_TALL + 6)*z;
    by := gy + PACK_H*cell + z*4;
    rect(x, by, w, z*2, PEACH);
    draw_back(gx, by + z*5, cell, z, me);
    draw_keeps(gx, by + z*5 + cell*2 + z*6, cell, z, me);
    draw_belt(gx, by + z*5 + cell*4 + z*12, cell, z, me);
    draw_grid(gx, gy, cell, z, me);
}

// The one place to wear something that does something. A click on the slot, the button, or dropping
// the thing there puts it on, and another click takes it off. Beside it the tools, which are always
// carried, to be dragged to the belt.
draw_back :: (x: float, y: float, cell: float, z: float, me: *Player) {
    side := cell*2;
    rect(x, y, cell*PACK_W, side, CELL_INK);
    back_box = .{true, x, y, side, side};
    worn := cast(int)me.back;
    have := me.stock[GLIDER] > 0;
    over := pointer_in(x, y, side, side);
    rect(x + z, y + z, side - z*2, side - z*2, ifx over then UNDER_INK else BOX_INK);
    frame_rect(x + z, y + z, side - z*2, side - z*2, z*0.75, ifx worn then WARM else THREAD);
    draw_icon_in(ifx worn then worn else GLIDER, x + z*2, y + z*2, side - z*4,
        ifx worn then cast(u32)0xffff_ffff else 0x30ff_ffff);
    free := over_box(x, y, side, side);
    if free  say_hover(ifx worn then stock_name(worn) else "Back",
        ifx worn then stock_note(worn) else "A glider pack is worn here", z);

    text(ifx worn then "Worn" else "Back", x + side + z*4, y + z*6, z*0.85, WHITE);
    if free && pressed_left && (worn || have)
        ask_to_wear(ifx worn then 0 else GLIDER);

    small := cell*1.3;
    left  := x + cell*PACK_W - small*OWN_TOOLS.count - z*2;
    text("TOOLS", left + z*2, y + z*2, z*0.65, DIM);
    for tool: OWN_TOOLS {
        kind := cast(int)tool;
        sx := left + it_index*small;
        sy := y + side - small - z;
        under := over_box(sx, sy, small, small);
        rect(sx + z*0.5, sy, small - z, small - z, ifx under then UNDER_INK else BOX_INK);
        draw_slot(kind, sx + z*0.5, sy, small - z);
        if under {
            say_hover(TOOL_NAMES[kind - 1], tool_note(kind), z);
            if pressed_left  drag_slot(kind, -1);
        }
    }
}

//
// The belt: what hangs here stays with its owner through death. Stacks are dragged on and off it.
//

keep_box:  Box;
keep_drag := -1;    // the place whose stack is on the pointer
keep_x, keep_y: float;

ask_to_keep :: (place: int, what: int) {
    ask_wear = what;
    ask_keep = place + 1;
    latched |= .WEAR;
}

keep_under_pointer :: () -> int {
    if !pointer_in(keep_box.x, keep_box.y, keep_box.w, keep_box.h)  return -1;
    return clamp(cast(int)((pointer_x - keep_box.x)*KEEPS/keep_box.w), 0, KEEPS - 1);
}

draw_keeps :: (x: float, y: float, cell: float, z: float, me: *Player) {
    side := cell*2;
    left := x + cell*PACK_W - side*KEEPS;
    keep_box = .{true, left, y, side*KEEPS, side};
    rect(x, y, cell*PACK_W, side, CELL_INK);
    picture(tile_place(BELT_TILE, 8, 1), x + z*2, y + z*2, side - z*4, side - z*4);
    if over_box(x, y, side, side)  say_hover("Belt", "What hangs on it stays with you when you die", z);
    for k, i: me.kept {
        sx   := left + side*i;
        over := over_box(sx, y, side, side);
        lit  := (carried >= 0 || keep_drag >= 0) && keep_under_pointer() == i;
        rect(sx + z, y + z, side - z*2, side - z*2, ifx over || lit then UNDER_INK else BOX_INK);
        frame_rect(sx + z, y + z, side - z*2, side - z*2, z*0.75, ifx k.count then WARM else THREAD);
        if over && !k.count  say_hover("Empty", "Drag a stack here, and it stays with you when you die", z);
        if !k.count || keep_drag == i  continue;
        draw_kept(k, sx + z*2, y + z*2, side - z*4, z);
        if !over  continue;
        say_stock(me, k.stuff, z);
        if pressed_left { keep_drag = i; keep_x = pointer_x; keep_y = pointer_y; pressed_left = false; }
    }
}

draw_kept :: (k: Kept, x: float, y: float, size: float, z: float) {
    draw_icon_in(k.stuff, x, y, size);
    count := tprint("%", k.count);
    label(count, x + size - wide_of(count, z*0.8) - z, y + size - z*7, z*0.8, WHITE);
}

// Let go over the pack or anywhere else, it hangs there no longer. A click uses it.
drop_keep :: (z: float, me: *Player) {
    if keep_drag < 0  return;
    k := me.kept[keep_drag];
    if !k.count { keep_drag = -1; return; }
    size := CELL_SIZE*2*z;
    draw_kept(k, pointer_x - size*0.5, pointer_y - size*0.5, size, z);
    if held_left  return;
    to := keep_under_pointer();
    if abs(pointer_x - keep_x) + abs(pointer_y - keep_y) < z*3  use_material(me, k.stuff);
    else if to >= 0 { if to != keep_drag  ask_to_keep(to, k.stuff); }
    else if belt_takes(k.stuff) && slot_under_pointer() >= 0  fill_slot(slot_under_pointer(), GOODS_SLOT + k.stuff);
    else  ask_to_keep(keep_drag, KEEP_NOTHING);
    keep_drag = -1;
}

ask_to_wear :: (what: int) {
    ask_keep = 0;
    ask_wear = what;
    latched |= .WEAR;
}

tool_note :: (kind: int) -> string {
    return string.["Loads from the bullets in the pack",
        "Breaks trees and ore, and takes ships apart. Half comes back.", "Says what a thing is", "",
        "Mends ships with the material they are made of"][kind - 1];
}

//
// The belt can be filled from the pack and from the tools above it. A slot dragged off it is empty.
//

slot_drag: int;           // what is on the pointer, as slots has it, or 0
slot_from: int;           // the slot it came from, or -1
drag_x, drag_y: float;    // where it was taken

drag_slot :: (v: int, from: int) {
    slot_drag = v;
    slot_from = from;
    drag_x = pointer_x;
    drag_y = pointer_y;
    pressed_left = false;
}

slot_under_pointer :: () -> int {
    if !pointer_in(belt_box.x, belt_box.y, belt_box.w, belt_box.h)  return -1;
    return clamp(cast(int)((pointer_x - belt_box.x)*SLOTS/belt_box.w), 0, SLOTS - 1);
}

drop_slot :: (z: float, me: *Player) {
    if !slot_drag  return;
    size := CELL_SIZE*2*z;
    draw_slot(slot_drag, pointer_x - size*0.5, pointer_y - size*0.5, size);
    if held_left  return;
    to    := slot_under_pointer();
    still := abs(pointer_x - drag_x) + abs(pointer_y - drag_y) < z*3;
    if still {
        if slot_from >= 0  use_slot(slot_from);
        else               choose_tool(slot_drag);
    } else if to >= 0         fill_slot(to, slot_drag, slot_from);
    else if slot_from >= 0  empty_slot(slot_from);
    slot_drag = 0;
}

draw_belt :: (x: float, y: float, cell: float, z: float, me: *Player) {
    side := cell*2;
    belt_box = .{true, x, y, side*SLOTS, side};
    rect(x, y, side*SLOTS, side, CELL_INK);
    dragged := slot_drag != 0 || (carried >= 0 && belt_takes(stacks[carried].stuff));
    for v, i: slots {
        sx   := x + side*i;
        on   := v && slot_tool(v) == tool_now;
        over := over_box(sx, y, side, side);
        lit  := over || (dragged && slot_under_pointer() == i);
        rect(sx + z, y + z, side - z*2, side - z*2, ifx on || lit then UNDER_INK else BOX_INK);
        if on            frame_rect(sx + z, y + z, side - z*2, side - z*2, z*0.75, WARM);
        else if dragged  frame_rect(sx + z, y + z, side - z*2, side - z*2, z*0.75, THREAD);
        n := slot_count(me, v);
        if !slot_drag || slot_from != i
            draw_slot(v, sx + z*2, y + z*2, side - z*4, ifx n then cast(u32)0xffff_ffff else 0x50ff_ffff);
        text(tprint("%", i + 1), sx + z*3, y + z*3, z*0.75, ifx on then WARM else DIM);
        if n >= 0 {
            count := tprint("%", n);
            label(count, sx + side - wide_of(count, z*0.8) - z*3, y + side - z*9, z*0.8,
                ifx n then WHITE else BAD);
        }
        if !over  continue;
        if v >= GOODS_SLOT  say_stock(me, v - GOODS_SLOT, z);
        else if v           say_hover(slot_name(v), tool_note(v), z);
        else  say_hover("Empty", "Drag a tool, food, fuel or an explosive here", z);
        if v && pressed_left  drag_slot(v, i);
    }
}

draw_grid :: (gx: float, gy: float, cell: float, z: float, me: *Player) {
    grid_box = .{true, gx, gy, PACK_W*cell, PACK_H*cell};
    rect(gx, gy, PACK_W*cell, PACK_H*cell, CELL_INK);
    for 0..PACK_W  rect(gx + it*cell, gy, max(z*0.5, 1.0), PACK_H*cell, LINE_INK);
    for 0..PACK_H  rect(gx, gy + it*cell, PACK_W*cell, max(z*0.5, 1.0), LINE_INK);

    under := -1;
    for * s, i: stacks  if s.live && i != carried {
        sw, sh := stack_size(s.stuff, s.tall);
        sx := gx + s.x*cell;
        sy := gy + s.y*cell;
        if over_box(sx, sy, sw*cell, sh*cell)  under = i;
        draw_stack(s, sx, sy, cell, z, under == i, s.tall);
    }

    pointed = under;
    if carried < 0 {
        if under < 0  return;
        s := *stacks[under];
        if pressed_left {
            carried = under;
            carried_dx = pointer_x - gx - s.x*cell;
            carried_dy = pointer_y - gy - s.y*cell;
            carried_far = 0;
            carried_at  = clock_now;
            carried_tall = s.tall;
            carried_part = key_down("Shift");
        }
        say_stock(me, s.stuff, z);
        return;
    }

    s := *stacks[carried];
    tall := carried_tall;
    left := pointer_x - carried_dx;
    top  := pointer_y - carried_dy;
    cx := floor_int((left - gx)/cell + 0.5);
    cy := floor_int((top  - gy)/cell + 0.5);
    onto := -1;    // another stack of the same, to add it to
    for o, i: stacks  if o.live && i != carried && o.stuff == s.stuff && o.count < STACK {
        ow, oh := stack_size(o.stuff, o.tall);
        if pointer_in(gx + o.x*cell, gy + o.y*cell, ow*cell, oh*cell)  onto = i;
    }
    part := (carried_part || key_down("Shift")) && s.count > 1;
    fits := onto >= 0 || (ifx part then fits_new(cx, cy, s.stuff, tall) else fits_at(carried, cx, cy, tall));
    sw, sh := stack_size(s.stuff, tall);
    if cx >= 0 && cy >= 0 && cx + sw <= PACK_W && cy + sh <= PACK_H {
        c := ifx fits then UNDER_INK else ink(1, 0.35, 0.30, 0.30);
        rect(gx + cx*cell, gy + cy*cell, sw*cell, sh*cell, c);
    }
    draw_stack(s, left, top, cell, z, true, tall);
    out := carried_far >= z*3 && outside_window();
    if out  label("Drop", pointer_x + z*8, pointer_y + z*10, z*0.9, WARM);
    if held_left  return;

    into := chest_box.yes && me.chest && pointer_in(chest_box.x, chest_box.y, chest_box.w, chest_box.h);
    // A hand is never quite still: a quick click that ends where it began is one too
    quick := clock_now - carried_at < CLICK_LONGEST
        && abs(left - gx - s.x*cell) + abs(top - gy - s.y*cell) < cell*0.5;
    still := (carried_far < z*3 || quick) && tall == s.tall;
    store := me.chest < 0 || is_bag(me.chest);
    in_grid := !still && !into && !out && keep_under_pointer() < 0 && slot_under_pointer() < 0;
    used_stack = carried;
    if part && ((still && store) || into)  split_open(.PUT, carried, s.stuff, s.count);
    else if part && out                    split_open(.DROP, carried, s.stuff, s.count);
    else if part && still { if split_room(carried)  split_open(.PACK, carried, s.stuff, s.count); }
    else if part && in_grid {
        if fits {
            split_open(.PACK, carried, s.stuff, s.count);
            splitting.cx, splitting.cy = cx, cy;
            splitting.tall = tall;
            splitting.onto = onto;
        }
    }
    else if onto >= 0 && in_grid {
        n := min(cast(int)s.count, STACK - stacks[onto].count);
        stacks[onto].count += xx n;
        change_stack(carried, -n);
    }
    else if still {
        if store  ask_to_put(s.stuff, s.count);
        else  use_material(me, s.stuff);
    }
    else if keep_under_pointer() >= 0  ask_to_keep(keep_under_pointer(), s.stuff);
    else if into  ask_to_put(s.stuff, s.count);
    else if out  ask_to_drop(s.stuff, s.count);
    else if slot_box.yes && pointer_in(slot_box.x, slot_box.y, slot_box.w, slot_box.h)
        choose_material(s.stuff);
    else if s.stuff == GLIDER && pointer_in(back_box.x, back_box.y, back_box.w, back_box.h)
        ask_to_wear(GLIDER);
    else if belt_takes(s.stuff) && slot_under_pointer() >= 0
        fill_slot(slot_under_pointer(), GOODS_SLOT + s.stuff);
    else if fits {
        s.x = xx cx;
        s.y = xx cy;
        s.tall = tall;
    }
    carried = -1;
}

//
// Shift and a drag, or a click, move only some of a stack: a prompt asks how many. Digits write the number,
// the first one afresh, the wheel and the arrows change it, and Enter moves them.
//

Split :: struct {
    how: Split_How;
    from:  int;       // the stack, for all but TAKE
    stuff: int;
    most:  int;
    count: int;
    typed: bool;
    x, y:  float;
    cx, cy: int;      // PACK: where in the grid the new stack goes
    tall:  bool;
    onto := -1;       // or which stack it is added to
}

splitting: Split;

split_open :: (how: Split_How, from: int, stuff: int, most: int) {
    n := min(most, STACK);
    splitting = .{how = how, from = from, stuff = stuff, most = n, count = max(n/2, 1), x = pointer_x, y = pointer_y,
        cx = splitting.cx, cy = splitting.cy, tall = splitting.tall};
}

// Room for a new stack anywhere, for a click that does not say where
split_room :: (from: int) -> bool {
    s := stacks[from];
    for tall: 0..ifx s.stuff >= CLOTH then 0 else 1  for y: 0..PACK_H-1  for x: 0..PACK_W-1
        if fits_new(x, y, s.stuff, tall == 1) {
            splitting.cx, splitting.cy = x, y;
            splitting.tall = tall == 1;
            return true;
        }
    return false;
}

fits_new :: (x: int, y: int, stuff: int, tall: bool) -> bool {
    w, h := stack_size(stuff, tall);
    if x < 0 || y < 0 || x + w > PACK_W || y + h > PACK_H  return false;
    alike := 0;
    for s: stacks  if s.live {
        if (s.stuff >= CLOTH) == (stuff >= CLOTH)  alike += 1;
        sw, sh := stack_size(s.stuff, s.tall);
        if x < s.x + sw && s.x < x + w && y < s.y + sh && s.y < y + h  return false;
    }
    return alike < ifx stuff >= CLOTH then GOOD_STACKS else MATERIAL_STACKS;
}

split_step :: (by: int) {
    splitting.count = clamp(splitting.count + by, 1, splitting.most);
    splitting.typed = false;
}

split_key :: (key: Key) {
    s := *splitting;
    name := KEYS_KNOWN[key];
    if name == "Enter"                         split_do();
    else if name == "Backspace"                { s.count /= 10; s.typed = true; }
    else if name == "Left"  || name == "Down"  split_step(-1);
    else if name == "Right" || name == "Up"    split_step(1);
    else if name.count == 1 && name[0] >= #char "0" && name[0] <= #char "9" {
        s.count = min((ifx s.typed then s.count*10 else 0) + cast(int)(name[0] - #char "0"), s.most);
        s.typed = true;
    }
}

split_do :: () {
    s := splitting;
    splitting = .{};
    n := s.count;
    if n <= 0  return;
    if s.how != .TAKE {
        if !stacks[s.from].live || stacks[s.from].stuff != s.stuff  return;
        n = min(n, cast(int)stacks[s.from].count);
        used_stack = s.from;
    }
    if s.how == {
        case .NONE;
        case .PUT;  ask_to_put(s.stuff, n);
        case .TAKE; ask_to_take(s.stuff, n);
        case .DROP; ask_to_drop(s.stuff, n);
        case .PACK;
            if s.onto >= 0 {
                if !stacks[s.onto].live || stacks[s.onto].stuff != s.stuff  return;
                left := change_stack(s.onto, n);
                change_stack(s.from, left - n);
                return;
            }
            if n == stacks[s.from].count || !fits_new(s.cx, s.cy, s.stuff, s.tall)  return;
            for * stacks  if !it.live {
                it.* = .{live = true, stuff = xx s.stuff, x = xx s.cx, y = xx s.cy, tall = s.tall, count = xx n};
                change_stack(s.from, -n);
                break;
            }
    }
}

split_window :: (z: float, me: *Player) {
    s := *splitting;
    if s.how == .NONE  return;
    have := ifx s.how == .TAKE then cast(int)me.holds[s.stuff] else cast(int)stacks[s.from].count;
    if have <= 0 || (s.how != .TAKE && stacks[s.from].stuff != s.stuff) { splitting = .{}; return; }
    s.most  = min(s.most, have);
    s.count = min(s.count, s.most);

    w := z*124;
    h := z*70;
    x := clampf(s.x - w*0.5, z*4, screen_w - w - z*4);
    y := clampf(s.y - h*0.5, z*4, screen_h - h - z*4);
    rect(x, y, w, h, ink(0.10, 0.08, 0.17, 0.97));
    frame_rect(x, y, w, h, z*0.75, PEACH);
    word := string.["", "Split off", "Put in", "Take", "Drop"][cast(int)s.how];
    middle_text(tprint("% how many?", word), x + w*0.5, y + z*6, z*0.85, WHITE);

    ny := y + z*19;
    rect(x + z*26, ny, w - z*52, z*18, CELL_INK);
    frame_rect(x + z*26, ny, w - z*52, z*18, z*0.5, WARM);
    middle_text(ifx s.count then tprint("%", s.count) else "_", x + w*0.5, ny + z*4, z*1.3, WHITE);
    for float.[z*6, w - z*24] {
        bx := x + it;
        over := pointer_in(bx, ny, z*18, z*18);
        rect(bx, ny, z*18, z*18, ifx over then PICK_INK else ROW_INK);
        middle_text(ifx it_index then "+" else "-", bx + z*9, ny + z*4, z*1.3, WHITE);
        if over && pressed_left  split_step(ifx it_index then 1 else -1);
    }
    middle_text(tprint("of %", s.most), x + w*0.5, ny + z*20.5, z*0.7, DIM);

    by := y + h - z*20;
    half := (w - z*16)*0.5;
    go, no := false;
    for 0..1 {
        bx := x + z*6 + (half + z*4)*it;
        over := pointer_in(bx, by, half, z*15);
        rect(bx, by, half, z*15, ifx over then PICK_INK else ROW_INK);
        middle_text(ifx it then "Cancel" else "OK", bx + half*0.5, by + z*4, z*0.85, WHITE);
        if over && pressed_left { if it  no = true; else go = true; }
    }
    if pressed_left && !pointer_in(x, y, w, h)  no = true;
    pressed_left = false;
    if go  split_do();
    else if no  splitting = .{};
}

draw_stack :: (s: *Stack, x: float, y: float, cell: float, z: float, lit: bool, tall: bool) {
    sw, sh := stack_size(s.stuff, tall);
    w := sw*cell;
    h := sh*cell;
    tint := ifx s.stuff < STUFF_TONE.count then STUFF_TONE[s.stuff] else V3.{0.20, 0.36, 0.62};
    rect(x + z, y + z, w - z*2, h - z*2, ink(tint.x, tint.y, tint.z, 0.24));
    if lit  rect(x + z, y + z, w - z*2, h - z*2, UNDER_INK);
    if s.stuff == made_of()  frame_rect(x + z, y + z, w - z*2, h - z*2, z*0.75, WARM);
    draw_icon(s.stuff, x + z, y + z, w - z*2, h - z*2, tall);
    if s.count == 1 && s.stuff >= FIRST_PLAN  return;
    count := tprint("%", s.count);
    label(count, x + w - wide_of(count, z*0.8) - z*3, y + h - z*9, z*0.8, WHITE);
}

//
// What can be made, on the left. The recipes come first, then the parts of a ship.
//

metal_for: int = IRON;    // what the recipes that take any metal are made of
fold_items, fold_parts: bool;

slot_box: Box;            // a material can be dropped here
back_box: Box;            // and what is worn on the back here

is_part   :: (i: int) -> bool      { return i >= RECIPES.count; }
part_kind :: (i: int) -> Part_Kind { return xx (i - RECIPES.count + 1); }

// The design of the chosen part: the first, if it has none or somebody else learned it
design_of :: (i: int) -> int {
    if !is_part(i)  return 0;
    kind := part_kind(i);
    if !knows(*client.now.players[client.id], kind, design_for[kind])  design_for[kind] = 0;
    return design_for[kind];
}

name_of :: (i: int) -> string {
    return ifx is_part(i) then PARTS[part_kind(i)].name else stock_name(RECIPES[i].makes);
}

takes :: (i: int, stuff: int) -> bool {
    if is_part(i)  return stuff < MATERIALS.count && fits_part(part_kind(i), stuff);
    return recipe_takes(i, stuff);
}

// The material of the chosen one
made_of :: () -> int {
    if is_part(chosen)  return stuff_for[part_kind(chosen)];
    r := RECIPES[chosen];
    return ifx r.needs == ANY_METAL then metal_for else r.needs;
}

choose_material :: (stuff: int) {
    if !takes(chosen, stuff)  return;
    if is_part(chosen)                             stuff_for[part_kind(chosen)] = stuff;
    else if RECIPES[chosen].needs == ANY_METAL     metal_for = stuff;
}

// The metal there is most of, if there is too little of the one chosen before, and for a part of a
// ship a material that suits it.
pick_metal :: () {
    me := *client.now.players[client.id];
    if is_part(chosen) {
        kind := part_kind(chosen);
        k := stuff_for[kind];
        if !fits_part(kind, k) || !me.stock[k]  next_stuff(xx kind, 1);
        return;
    }
    if me.stock[metal_for] >= 20  return;
    for MATERIALS  if it.metal && me.stock[it_index] > me.stock[metal_for]  metal_for = it_index;
}

choose_of_many :: (me: *Player, n: int, stuff: int, x: float, y: float, w: float, z: float) {
    a_row := (n + 1)/2;
    size  := (w - z*12)/a_row;
    tall  := z*15.5;
    k := 0;
    for 0..STOCK-1  if takes(chosen, it) {
        sx := x + z*6 + (k % a_row)*size;
        sy := y + z*13 + (k/a_row)*(tall + z);
        k += 1;
        over := over_box(sx, sy, size - z, tall);
        rect(sx, sy, size - z, tall, ifx over then UNDER_INK else CELL_INK);
        icon := min(size - z*3, z*20);
        draw_icon_in(it, sx + (size - z - icon)*0.5, sy + z*5 - icon*0.5, icon, ifx me.stock[it] then cast(u32)0xffff_ffff else 0x60ff_ffff);
        middle_text(tprint("%", me.stock[it]), sx + (size - z)*0.5, sy + z*10.5, z*0.6, WHITE);
        if it == stuff  frame_rect(sx, sy, size - z, tall, z*0.75, WARM);
        if over  say_hover(stock_name(it), stock_note(it), z);
        if over && pressed_left  choose_material(it);
    }
}

// The level of the Heartglass or the tank on the ship that is being built, or 0
level_now :: (kind: Part_Kind) -> int {
    k := work_ship(*client.now, client.id);
    if k < 0 || levels_of(kind) == 1  return 0;
    s := *client.now.ships[k];
    c := first_part(s, kind);
    return ifx c < 0 then 0 else part_level(s.parts[c]);
}

cost_of :: (i: int) -> int {
    if !is_part(i)  return RECIPES[i].cost;
    kind := part_kind(i);
    most := levels_of(kind);
    if most > 1  return level_cost(kind, min(level_now(kind) + 1, most));
    return part_cost(kind, design_of(i));
}

// Whether the pack has enough of any one thing for it, and of what else it needs
in_reach :: (i: int, me: *Player) -> bool {
    if is_part(i) && !is_open(me, part_kind(i))  return false;
    if !is_part(i) && me.stock[RECIPES[i].also] < RECIPES[i].also_cost  return false;
    for 0..STOCK-1  if takes(i, it) && me.stock[it] >= max(cost_of(i), 1)  return true;
    return false;
}

craft_window :: (x: float, y: float, w: float, h: float, z: float, me: *Player) {
    // The tabs. The open one stands out above the bar.
    tab := floor(w*0.5);
    rect(x, y + HEAD_TALL*z, w, h - HEAD_TALL*z, BODY_INK);
    rect(x, y, w, HEAD_TALL*z, PEACH);
    rect(x + tab, y - z*4, w - tab, (HEAD_TALL + 4)*z, PALE);
    if over_box(x, y, tab, HEAD_TALL*z) {
        rect(x, y, tab, HEAD_TALL*z, PALE);
        if pressed_left  open_outfit_from_pack();
    }
    middle_text("CHARACTER", x + tab*0.5, y + z*6.5, z, BROWN);
    middle_text("CRAFTING", x + tab + (w - tab)*0.5, y + z*4.5, z, BROWN);

    list := floor(clampf(w*0.37, z*96, z*150));
    draw_list(x + z*6, y + (HEAD_TALL + 6)*z, list, z, me);
    left := x + list + z*12;
    draw_plan(left, y + (HEAD_TALL + 6)*z, x + w - z*6 - left, h - (HEAD_TALL + 12)*z, z, me);
}

middle_text :: (s: string, x: float, y: float, size: float, c: u32) {
    text(s, x - wide_of(s, size)*0.5, y, size, c);
}

ROW_TALL :: 16.0;

draw_list :: (x: float, y: float, w: float, z: float, me: *Player) {
    ry := y;
    heading :: (name: string, first: int, last: int, folded: *bool, x: float, ry: *float, w: float,
        z: float, me: *Player) {
        y := ry.*;
        over := over_box(x, y, w, ROW_TALL*z - z);
        rect(x, y, w, ROW_TALL*z - z, ifx over then PALE else PEACH);
        text(name, x + z*5, y + z*4.2, z*0.9, BROWN);
        n := 0;
        all := 0;
        for first..last  if is_listed(it) { all += 1;  if in_reach(it, me)  n += 1; }
        count := tprint("%/%", n, all);
        text(count, x + w - z*15 - wide_of(count, z*0.9), y + z*4.2, z*0.9, BROWN);
        ax := x + w - z*8;
        ay := y + z*7.5;
        if folded.*  flat_triangle(ax - z*1.5, ay - z*3, ax + z*2, ay, ax - z*1.5, ay + z*3, BROWN);
        else         flat_triangle(ax - z*3, ay - z*1.5, ax + z*3, ay - z*1.5, ax, ay + z*2, BROWN);
        if over  say_hover(name, "How many there is enough in the pack for", z);
        if over && pressed_left  folded.* = !folded.*;
        ry.* += ROW_TALL*z;
    }

    if !at_station  heading("ITEMS", 0, RECIPES.count - 1, *fold_items, x, *ry, w, z, me);
    group := "";
    if !fold_items && !at_station  for RECIPES {
        if it.group != group {
            group = it.group;
            rect(x, ry, w, z*12, ROW_INK);
            text(group, x + z*5, ry + z*2.8, z*0.85, WHITE);
            ry += z*13;
        }
        draw_row(it_index, x, ry, w, z, me);
        ry += ROW_TALL*z;
    }
    first := RECIPES.count;
    last  := first + PARTS.count - 2;
    heading(ifx at_station then "SHIP PARTS" else "BUILDING", first, last, *fold_parts, x, *ry, w, z, me);
    if !fold_parts && at_station {
        rect(x, ry, w, z*12, ROW_INK);
        text("Knowledge", x + z*5, ry + z*2.8, z*0.85, WHITE);
        n := tprint("%", me.knowledge);
        text(n, x + w - z*5 - wide_of(n, z*0.85), ry + z*2.8, z*0.85, WARM);
        if over_box(x, ry, w, z*12)
            say_hover("Knowledge", "Scan what is new to you to earn it. It opens kinds of parts", z);
        ry += z*13;
    }
    if !fold_parts  for first..last  if is_listed(it) {
        draw_row(it, x, ry, w, z, me);
        ry += ROW_TALL*z;
    }
}

draw_row :: (i: int, x: float, y: float, w: float, z: float, me: *Player) {
    in   := z*20;
    tall := ROW_TALL*z - z;
    over := over_box(x, y, w, tall);
    rect(x + z*3, y, in - z*4, tall, BOX_INK);
    back := ifx i == chosen then PICK_INK else ifx over then UNDER_INK else ROW_INK;
    rect(x + in, y, w - in, tall, back);
    c := ifx in_reach(i, me) then cast(u32)0xffff_ffff else 0x90ff_ffff;
    draw_made(i, x + z*4, y + z*0.5, tall - z, c);
    text(name_of(i), x + in + z*5, y + z*4.3, z*0.85, ifx in_reach(i, me) then WHITE else DIM);
    if is_part(i) && !is_open(me, part_kind(i)) {    // what it costs to open
        price := PART_PRICE[part_kind(i)];
        n := tprint("%", price);
        text(n, x + w - z*5 - wide_of(n, z*0.85), y + z*4.3, z*0.85, ifx me.knowledge >= price then WARM else DIM);
    }
    if over && pressed_left { chosen = i; if at_station  last_assembled = i; pick_metal(); }
}

// A picture of what comes out
draw_made :: (i: int, x: float, y: float, size: float, c: u32 = 0xffff_ffff) {
    if !is_part(i) { draw_icon_in(RECIPES[i].makes, x, y, size, c); return; }
    // As it will look, made of what is chosen for it
    kind := part_kind(i);
    tone := STUFF_TONE[stuff_for[kind]];
    c2 := ink(tone.x, tone.y, tone.z, (c >> 24)/255.0);
    dye := dye_of(kind);
    tx, ty := part_tile(kind, design_of(i));
    picture(tile_place(tx, ty, 1), x, y, size, size, false, ifx dye == .NONE then c else c2, dye);
}

draw_plan :: (x: float, y: float, w: float, h: float, z: float, me: *Player) {
    part  := is_part(chosen);
    stuff := made_of();
    cost  := cost_of(chosen);
    have  := cast(int)me.stock[stuff];

    rect(x, y, w, z*16, BOX_INK);
    designed := part && is_designed(part_kind(chosen));
    design   := design_of(chosen);
    grade    := grade_of_design(design);
    quality_of := design_quality(design);
    if !designed  text(name_of(chosen), x + z*6, y + z*4.5, z, WHITE);
    else {
        text(part_name(part_kind(chosen), design), x + z*6, y + z*4.5, z, GRADE_INK[grade]);
        word := GRADES[grade].name;
        text(word, x + w - z*6 - wide_of(word, z*0.85), y + z*5, z*0.85, GRADE_INK[grade]);
    }

    // What goes in on the left, a thread to what comes out in the middle, and what it is like.
    top  := y + z*18;
    tall := z*112;
    rect(x, top, w, tall, BOX_INK);
    big := z*62;
    mx  := x + floor(max((w - big)*0.5, z*78));
    my  := top + z*24;

    needs := "Material";
    if !part && RECIPES[chosen].needs == ANY_METAL  needs = "Any metal";
    if !part && RECIPES[chosen].needs != ANY_METAL  needs = stock_name(RECIPES[chosen].needs);
    if part && PARTS[part_kind(chosen)].of == .METAL  needs = "Any metal";
    if part && PARTS[part_kind(chosen)].of == .WOOD   needs = "Any wood";
    sy := my + z*21;
    text(needs, x + z*6, sy - z*9, z*0.75, WHITE);
    slot_box = .{true, x + z*6, sy, z*62, z*20};
    lit := carried >= 0 && takes(chosen, stacks[carried].stuff);
    rect(slot_box.x, sy, z*20, z*20, CELL_INK);
    draw_icon_in(stuff, slot_box.x + z, sy + z, z*18);
    enough := have >= max(cost, 1);
    ok := ifx enough then WHITE else BAD;
    frame_rect(slot_box.x + z*20, sy, z*42, z*20, z*0.75, ifx lit then COLD else ok);
    amount := ifx cost then tprint("%/%", have, cost) else tprint("%", have);
    text(amount, slot_box.x + z*58 - wide_of(amount, z*0.8), sy + z*7.2, z*0.8, ok);
    if over_box(slot_box.x, sy, slot_box.w, slot_box.h)
        say_hover(stock_name(stuff), stock_note(stuff), z);
    dash := slot_box.x + slot_box.w + z;
    while dash < mx - z { rect(dash, sy + z*10, z*1.5, z*0.75, THREAD); dash += z*3; }

    // The second thing a recipe takes, below the first
    also_cost := ifx part then 0 else RECIPES[chosen].also_cost;
    also_have := 0;
    if also_cost {
        also := RECIPES[chosen].also;
        also_have = me.stock[also];
        y2 := sy + z*32;
        fine := ifx also_have >= also_cost then WHITE else BAD;
        text(stock_name(also), x + z*6, y2 - z*9, z*0.75, WHITE);
        rect(slot_box.x, y2, z*20, z*20, CELL_INK);
        draw_icon_in(also, slot_box.x + z, y2 + z, z*18);
        frame_rect(slot_box.x + z*20, y2, z*42, z*20, z*0.75, fine);
        n := tprint("%/%", also_have, also_cost);
        text(n, slot_box.x + z*58 - wide_of(n, z*0.8), y2 + z*7.2, z*0.8, fine);
        if over_box(slot_box.x, y2, slot_box.w, slot_box.h)
            say_hover(stock_name(also), stock_note(also), z);
    }

    working := !part && me.make == chosen + 1;
    now  := *client.now;
    yard := ifx at_station then station_near(now, client.id) else -1;
    on   := ifx yard >= 0 then on_station(now, yard) else null;
    here_part := part && is_assembled(part_kind(chosen));
    done := 0.0;
    above := "By hand";
    if !part {
        ticks := cast(int)RECIPES[chosen].ticks;
        if working { done = 1 - cast(float)me.make_left/ticks; ticks = me.make_left; }
        above = tprint("0:%", two_digits((ticks + TICKS - 1)/TICKS));
    }
    if here_part {    // the station makes one part at a time
        all := assemble_ticks(part_kind(chosen), design);
        n   := (all + TICKS - 1)/TICKS;
        if on && !is_whole(now, on) {
            n    = cast(int)(on.ready - now.tick + TICKS - 1)/TICKS;
            done = 1 - clamp01(cast(float)(on.ready - now.tick)/assemble_ticks(on.part.kind, on.part.design));
        }
        above = tprint("%:%", n/60, two_digits(n % 60));
    }
    rect(mx, my - z*16, big, z*14, CELL_INK);
    rect(mx, my - z*16, big*clamp01(done), z*14, ink(0.91, 0.67, 0.45, 0.55));
    middle_text(above, mx + big*0.5, my - z*12, z*0.85, WHITE);
    rect(mx, my, big, big, CELL_INK);
    draw_made(chosen, mx + z*3, my + z*3, big - z*6);
    if !part {
        n := tprint("x%", RECIPES[chosen].count);
        label(n, mx + big - wide_of(n, z*0.85) - z*4, my + big - z*10, z*0.85, WHITE);
    }
    rect(mx, my + big + z*2, big, z*14, CELL_INK);
    below: string;
    if part  below = tprint("% kg", floor_int(part_mass(.{kind = part_kind(chosen), stuff = xx stuff, design = xx design})));
    else     below = tprint("% in pack", me.stock[RECIPES[chosen].makes]);
    if part && PARTS[part_kind(chosen)].mass == 0  below = "By size";
    if part && (part_kind(chosen) == .YARD || part_kind(chosen) == .STATION)  below = "Stays put";
    level := ifx part then level_now(part_kind(chosen)) else 0;
    if level  below = ifx level == levels_of(part_kind(chosen)) then "Fully grown" else tprint("To level %", level + 1);
    middle_text(below, mx + big*0.5, my + big + z*5.8, z*0.8, WHITE);

    // How the material suits it, where there is room to say
    qx := mx + big + z*8;
    if part && part_kind(chosen) != .YARD && part_kind(chosen) != .STATION && x + w - qx > z*50 {
        quality :: (name: string, v: float, x: float, y: float, w: float, z: float) {
            text(name, x, y, z*0.75, DIM);
            rect(x, y + z*8, w, z*3, ink(1, 1, 1, 0.14));
            rect(x, y + z*8, w*clamp01(v), z*3, WARM);
        }
        m := MATERIALS[stuff];
        qw := min(x + w - qx - z*6, z*64);
        g := quality_of;
        step := ifx designed then z*(ifx part_kind(chosen) == .WING then 15 else 12) else z*18;
        quality("Weight",   m.weight*g.mass/(WEIGHT_MOST*ifx designed then 1.4 else 1.0), qx, my + z*4, qw, z);
        quality("Strength", m.strength*g.tough/(STRENGTH_MOST*ifx designed then 2.25 else 1.0), qx, my + z*4 + step, qw, z);
        quality("Conducts", m.conducts/CONDUCTS_MOST, qx, my + z*4 + step*2, qw, z);
        if designed {
            word := string.["Thrust", "Hold", "Power"][cast(int)part_kind(chosen) - cast(int)FIRST_DESIGNED];
            worth := g.worth/2.5;
            if part_kind(chosen) == .ENGINE  worth *= engine_worth(stuff)/1.34;
            quality(word, worth, qx, my + z*4 + step*3, qw, z);
            if part_kind(chosen) == .ENGINE  quality("Fuel use", g.appetite/1.3, qx, my + z*4 + step*4, qw, z);
            if part_kind(chosen) == .CANNON  quality("Heat",     g.appetite*gun_warms(stuff)/1.5, qx, my + z*4 + step*4, qw, z);
        }
    }

    ty := top + tall + z*2;
    rect(x, ty, w, z*30, BOX_INK);
    label_lines(about(chosen), x + z*6, ty + z*6, w - z*12, z*0.85, z*10, WHITE);

    // The materials to choose from
    ty += z*32;
    rect(x, ty, w, z*46, BOX_INK);
    text("Make it of", x + z*6, ty + z*5, z*0.75, DIM);
    n := 0;
    for 0..STOCK-1  if takes(chosen, it)  n += 1;
    if n > 8 { choose_of_many(me, n, stuff, x, ty, w, z); n = 0; }    // in two rows
    size := min((w - z*12)/max(n, 1), z*34);
    sx := x + z*6;
    if n  for 0..STOCK-1  if takes(chosen, it) {
        over := over_box(sx, ty + z*14, size - z*2, z*27);
        rect(sx, ty + z*14, size - z*2, z*27, ifx over then UNDER_INK else CELL_INK);
        c := ifx me.stock[it] then cast(u32)0xffff_ffff else 0x60ff_ffff;
        wide := min(size - z*4, z*30);
        icon := ifx it >= CLOTH then min(wide, z*18) else wide;
        draw_icon_in(it, sx + (size - z*2 - icon)*0.5, ty + z*23 - icon*0.5, icon, c);
        middle_text(tprint("%", me.stock[it]), sx + size*0.5 - z, ty + z*32.5, z*0.7, WHITE);
        if it == stuff  frame_rect(sx, ty + z*14, size - z*2, z*27, z*0.75, WARM);
        if over  say_hover(stock_name(it), stock_note(it), z);
        if over && pressed_left  choose_material(it);
        sx += size;
    }

    ty += z*48;
    if designed { draw_designs(part_kind(chosen), x, ty, w, z, me); ty += z*48; }

    // At the foot, how many are waiting, and the buttons
    foot := y + h - ty;
    rect(x, ty, w, foot, BOX_INK);
    by := y + h - z*26;
    half := (w - z*16)*0.5;
    if part && !is_open(me, part_kind(chosen)) {
        price := PART_PRICE[part_kind(chosen)];
        note  := tprint("Knowledge opens this kind of part for good. You have % of %. Scan what is new to you to earn it, above all the knowledge banks and ruins of the islands.",
            me.knowledge, price);
        label_lines(note, x + z*6, ty + z*6, w - z*12, z*0.75, z*9, DIM);
        if press_button(tprint("Open for %", price), x + z*6, by, half, z*20, z, me.knowledge >= price) {
            ask_learn = xx part_kind(chosen);
            latched  |= .LEARN;
        }
        return;
    }
    if here_part {
        why := assemble_why(now, client.id, part_kind(chosen), design, stuff);
        if on && !is_whole(now, on)  why = tprint("% is taking shape", part_name(on.part.kind, on.part.design));
        else if !why && level        why = "There is one on the ship already.";
        if why  label_lines(why, x + z*6, ty + z*6, w - z*12, z*0.75, z*9, DIM);
        can := order_is_free();
        if press_button("Make", x + z*6, by, half, z*20, z, can && (!why || level) && !assemble_why(now, client.id, part_kind(chosen), design, stuff))
            client_order(.ASSEMBLE, wood = stuff, metal = assembly_code(part_kind(chosen), design));
        if press_button("Stop", x + z*10 + half, by, half, z*20, z, can && on && !is_whole(now, on))
            client_order(.STOP);
        return;
    }
    if part {
        if level  label_lines(tprint("There is one on the ship. Look at it there and hold % to upgrade it.",
            key_name(keys[Action.USE])), x + z*6, ty + z*6, w - z*12, z*0.75, z*9, DIM);
        here := building && cast(Part_Kind)picked == part_kind(chosen);
        if press_button(ifx level then "Aboard" else "Place", x + z*6, by, half, z*20, z, !level) {
            keep := stuff_for[part_kind(chosen)];
            begin_building(xx part_kind(chosen));
            if me.stock[keep] > 0  stuff_for[part_kind(chosen)] = keep;
            open_pack(false);
            let_go = true;
        }
        if press_button("Stop building", x + z*10 + half, by, half, z*20, z, building)
            building = false;
        return;
    }

    step := (w - z*12)/MAKE_QUEUE;
    for 0..MAKE_QUEUE-1 {
        cx := x + z*6 + step*(it + 0.5);
        cy := ty + z*12;
        if it  rect(cx - step + z*7, cy - z*0.4, max(step - z*14, 0.0), z*0.8, THREAD);
        full := working && it < me.make_count;
        ring(cx, cy, z*4.4, z*5.4, ifx full then WARM else THREAD);
        if full && it  ring(cx, cy, 0, z*3.2, WARM);
        if full && !it  ring_part(cx, cy, 0, z*3.2, done, WARM);
    }
    count := ifx working then cast(int)me.make_count else 0;
    able := (!me.make || working) && count < MAKE_QUEUE && have >= cost*(count + 1)
        && also_have >= also_cost*(count + 1);
    if press_button("Make", x + z*6, by, half, z*20, z, able) {
        latched   |= .MAKE;
        ask_recipe = chosen;
        ask_stuff  = stuff;
    }
    if press_button("Stop", x + z*10 + half, by, half, z*20, z, me.make != 0)  latched |= .UNMAKE;
}

// The designs of a part that have been learned, the best last. Of the others one hears only that there
// are more.
draw_designs :: (kind: Part_Kind, x: float, y: float, w: float, z: float, me: *Player) {
    rect(x, y, w, z*46, BOX_INK);
    known: [DESIGNS] int;
    count := 0;
    for 0..DESIGNS-1  if knows(me, kind, it) { known[count] = it; count += 1; }
    text(ifx count == 1 then "Design. Blueprints from chests teach others" else "Design",
        x + z*6, y + z*5, z*0.75, DIM);
    n := tprint("%/%", count, DESIGNS);
    text(n, x + w - z*6 - wide_of(n, z*0.75), y + z*5, z*0.75, DIM);

    rows   := ifx count > DESIGNS/2 then 2 else 1;
    wide   := min((w - z*12)/ifx count > 5 then DESIGNS/2 else 5, z*34);
    tall   := z*29/rows;
    for 0..count-1 {
        design := known[it];
        grade  := grade_of_design(design);
        sx   := x + z*6 + (it % (DESIGNS/2))*wide;
        sy   := y + z*14 + (it/(DESIGNS/2))*(tall + z);
        over := over_box(sx, sy, wide - z*2, tall - z);
        rect(sx, sy, wide - z*2, tall - z, ifx over then UNDER_INK else CELL_INK);
        tx, ty := part_tile(kind, design);
        icon := min(wide - z*4, tall - z*3);
        own  := STUFF_TONE[stuff_for[kind]];
        dye  := dye_of(kind);
        c    := ifx dye == .NONE then cast(u32)0xffff_ffff else ink(own.x, own.y, own.z);
        picture(tile_place(tx, ty, 1), sx + (wide - z*2 - icon)*0.5, sy + (tall - z*2 - icon)*0.5, icon, icon,
            false, c, dye);
        rect(sx, sy + tall - z*2, wide - z*2, z, GRADE_INK[grade]);
        if design == design_for[kind]  frame_rect(sx, sy, wide - z*2, tall - z, z*0.75, WARM);
        of   := ifx PARTS[kind].of == .WOOD then "wood" else "metal";
        note := tprint("%, %: % of any %", GRADES[grade].name, MAKES[design % MAKES.count].name,
            part_cost(kind, design), of);
        if over  say_hover(part_name(kind, design), note, z);
        if over && pressed_left  design_for[kind] = design;
    }
}

about :: (i: int) -> string {
    if !is_part(i) {
        if RECIPES[i].makes == {
            case BULLETS;     return "For the pistol. It loads up to 10, or as many as there are.";
            case CANNONBALLS; return "For a ship's cannons. Every shot takes one from the gunner's pack.";
            case BANDAGE;
                return tprint("Gives back % health. Put it on the belt to have it at hand.", cast(int)BANDAGE_HEALTH);
            case EXPLOSIVE;
                return "Goes off 4 seconds after it is set down. Ore gives twice as much that way.";
            case STEW;
                return tprint("Gives back % health. Put it on the belt to have it at hand.", cast(int)STEW_HEALTH);
            case GLIDER;
                return tprint("Wear it on your back. % in the air opens it, % dives, % pulls up.",
                    key_name(keys[Action.JUMP]), key_name(keys[Action.FORWARD]),
                    key_name(keys[Action.BACK]));
        }
        return stock_note(RECIPES[i].makes);
    }
    if part_kind(i) == {
        case .NONE;
        case .STATION; return "The parts of ships are made here. It stands in the bubble of your shipyard.";
        case .YARD;   return "Ships are designed and built here.";
        case .WALL;   return "Closes one gap in the frame of a ship. It costs what its size needs.";
        case .HELM;   return "Steers the ship. There is one on each.";
        case .CORE;   return "Holds a ship up. There is one on each ship, and it can be upgraded: look at it and hold the use key.";
        case .ENGINE; return "Pushes the ship. It needs a fuel tank on the ship, with fuel in it.";
        case .WING;   return "Helps a ship to turn and to hold its course.";
        case .ANCHOR; return "You come back here after dying, and without one at the nearest spawn tower. Each player has one, and a new one replaces it. The use key claims that of another.";
        case .CHEST;  return "Holds as much as a pack. If it is shot away, a bag falls out of it.";
        case .TANK;   return "Feeds every engine of the ship. Look at it and press the use key to fill it, or hold the key to make it larger.";
        case .SAIL;   return "Pushes the ship without fuel, but never into the wind. Look at the mast and press the use key to set it.";
        case .CANNON; return "Fires cannonballs. Nickel, steel and tungsten keep it cool.";
    }
    return "";
}

Hover :: struct {
    yes: bool;
    x, y, w: float;
    name, note: string;
}

hover: Hover;    // drawn last, over everything

draw_hover :: () {
    if !hover.yes  return;
    z := ui_scale();
    rect(hover.x, hover.y, hover.w, z*23, ink(0.05, 0.03, 0.10, 0.94));
    frame_rect(hover.x, hover.y, hover.w, z*23, z*0.5, ink(0.98, 0.70, 0.38, 0.6));
    label(hover.name, hover.x + z*5, hover.y + z*4,  z, WHITE);
    label(hover.note, hover.x + z*5, hover.y + z*13, z*0.75, DIM);
    hover = .{};
}

Split_How :: enum u8 { NONE; PACK; PUT; TAKE; DROP; }
