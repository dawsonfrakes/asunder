//
// Keys, and what they ask for. Every action has one key, which the page of settings can change. That, the belt and the outfit
// are kept on this computer, see Remembered.
//

Action :: enum {
    FORWARD;
    BACK;
    LEFT;
    RIGHT;
    JUMP;
    RUN;          // reels in on a rope, climbs at the helm
    SINK;         // crouches, pays out on a rope, sinks at the helm
    GRAPPLE;
    FIRE;         // a cannon, or places what is being built
    USE;
    INVENTORY;
    RELOAD;       // the pistol
    VIEW;
    RESPAWN;
    LIMP;         // lets the body fall, and gets it up again
    SLOT_1;       // of the belt: tools.jai
    SLOT_2;
    SLOT_3;
    SLOT_4;
    SLOT_5;
    EMOTE;        // held: the wheel of gestures
    CLIMB;        // on and off: along whatever is within reach
}

Group :: enum { MOVING; TOOLS; BELT; OTHER; }

Bindable :: struct {
    action:  Action;
    name:    string;    // as the menu and the file have it
    default: string;    // one of KEYS_KNOWN
    group:   Group;     // the tab of the menu it is on
}

BINDABLE :: Bindable.[
    .{.FORWARD,     "Forward",              "W", .MOVING},
    .{.BACK,        "Back",                 "S", .MOVING},
    .{.LEFT,        "Left",                 "A", .MOVING},
    .{.RIGHT,       "Right",                "D", .MOVING},
    .{.JUMP,        "Jump",                 "Space", .MOVING},
    .{.RUN,         "Run, reel in, climb",  "Shift", .MOVING},
    .{.SINK,        "Crouch, pay out, sink", "Ctrl", .MOVING},
    .{.GRAPPLE,     "Grapple",              "Mouse2", .TOOLS},
    .{.FIRE,        "Fire, place",          "Mouse1", .TOOLS},
    .{.USE,         "Use",                  "E", .TOOLS},
    .{.INVENTORY,   "Inventory",            "Tab", .TOOLS},
    .{.RELOAD,      "Reload",               "R", .TOOLS},
    .{.VIEW,        "Change view",          "V", .OTHER},
    .{.RESPAWN,     "Return after death",   "Enter", .OTHER},
    .{.LIMP,        "Go limp",              "G", .MOVING},
    .{.SLOT_1,      "Belt 1",               "1", .BELT},
    .{.SLOT_2,      "Belt 2",               "2", .BELT},
    .{.SLOT_3,      "Belt 3",               "3", .BELT},
    .{.SLOT_4,      "Belt 4",               "4", .BELT},
    .{.SLOT_5,      "Belt 5",               "5", .BELT},
    .{.EMOTE,       "Gestures (hold)",      "Y", .OTHER},
    .{.CLIMB,       "Climb, or let go",     "Q", .MOVING},
];


// What a key is called for the engine. 0 is none.
Key :: s32;
KEYS_KNOWN :: string.["", "Mouse1", "Mouse2", "Mouse3", "Space", "Ctrl", "Shift", "Alt", "Tab", "Enter", "Up", "Down", "Left", "Right",
    "Escape", "Backspace", "Delete", "Home", "End", "F5", "F6", "F7", "F8", "F9", "F10",
    "A", "B", "C", "D", "E", "F", "G", "H", "I", "J", "K", "L", "M", "N", "O", "P", "Q", "R", "S", "T", "U", "V", "W", "X", "Y", "Z",
    "0", "1", "2", "3", "4", "5", "6", "7", "8", "9"];
MOUSE_LEFT   :: 1;
MOUSE_RIGHT  :: 2;
MOUSE_MIDDLE :: 3;

keys: [BINDABLE.count] Key;

is_down :: (key: Key) -> bool { return key != 0 && key_down(KEYS_KNOWN[key]); }
is_held :: (a: Action)   -> bool { return is_down(keys[a]); }

key_called :: (name: string) -> Key {
    for KEYS_KNOWN  if it == name  return xx it_index;
    return 0;
}

key_name :: (key: Key) -> string {
    if key == MOUSE_LEFT    return "Left mouse";
    if key == MOUSE_RIGHT   return "Right mouse";
    if key == MOUSE_MIDDLE  return "Middle mouse";
    return KEYS_KNOWN[key];
}

default_keys :: () { for BINDABLE  keys[it_index] = key_called(it.default); }

// Two actions that would now share a key trade theirs.
bind_key :: (a: Action, key: Key) {
    for * keys  if it.* == key  it.* = keys[a];
    keys[a] = key;
}

// What this computer remembers of the player
Remembered :: struct {
    keys:   [BINDABLE.count] Key;
    slots:  [SLOTS] int;
    look:   u64;
    music, sounds: float;
}

my_look: u64;    // sent to the server with every word

load_keys :: () {
    default_keys();
    k := Remembered.{keys = keys, slots = slots, music = music_volume, sounds = sounds_volume};
    if !load("player", *k)  return;
    for k.keys  if it > 0 && it < KEYS_KNOWN.count  keys[it_index] = it;
    slots   = k.slots;
    my_look = k.look;
    music_volume  = clampf(k.music, 0, 2);
    sounds_volume = clampf(k.sounds, 0, 2);
}

save_keys :: () {
    k := Remembered.{keys, slots, my_look, music_volume, sounds_volume};
    save("player", *k);
}

//
// What happened since the last picture
//

caught       := true;     // the mouse looks round, and is not a pointer
pressed_left := false;    // in this picture
held_left    := false;
was_pointer: Vector2;

read_hands :: () {
    page := menu_open || pack_open || designing;
    caught = !page;
    free_mouse(page);
    pressed_left = false;
    if mouse.wheel > 0  wheel(true);
    if mouse.wheel < 0  wheel(false);
    for name, i: KEYS_KNOWN  if i && key_pressed(name) {
        key := cast(Key)i;
        if menu_open {
            if asking >= 0             answer_key(key);
            else if name == "Escape"   menu_back();
            else if key == MOUSE_LEFT  pressed_left = true;
        } else if name == "Escape" {
            if designing                                       designing = false;
            else if pack_open && splitting.how != .NONE        splitting = .{};
            else if pack_open                                  open_pack(false);
        } else press(key);
    }
    if key_pressed("F7") && !designing  { if menu_open && menu_page == .ADMIN  open_menu(false); else admin_open(); }
    if key_pressed("F6") && !designing  open_menu(!menu_open);

    held_left = is_down(MOUSE_LEFT);
    dx, dy := mouse.moved.x/MOUSE_STEP, mouse.moved.y/MOUSE_STEP;    // as steps of the mouse
    if page {
        dx = mouse.position.x - was_pointer.x;
        dy = mouse.position.y - was_pointer.y;
        was_pointer = mouse.position;
        pointer_x, pointer_y = mouse.position.x, mouse.position.y;
    }
    if menu_open  return;
    if aiming {
        if !caught || !client.now.players[client.id].alive  aiming = false;
        else if !is_held(.GRAPPLE) {
            aiming = false;
            thrown = true;
            tapped = clock_now - aim_since < 0.2;
        }
    }
    move_mouse(dx, dy);
}

MOUSE_STEP :: 0.0022;    // radians

next_input :: () -> Input { return make_input(); }

//
// What the player asks of the world
//

yaw, pitch: float;    // where the camera looks
aiming := false;      // the grapple button is held: the camera waits, the dot moves
aim_since: float64;
thrown, tapped: bool;
latched: Button;      // pressed since the last tick, however briefly
let_go := false;      // the click that closed a panel is not a shot

building := false;
picked   := cast(int)Part_Kind.WALL;
turned:  float;           // how far round the thing in the hand is, in radians
turn_due: float;          // what the wheel has still to turn it by
click_spent: bool;        // until the button is let go: a click that placed something fires no tool
stuff_for: [PARTS.count] int;
design_for: [PARTS.count] int;    // the design of each that is built

use_now: Use;    // what the use key would do, for the dot and the light round the thing. Each frame anew

first_person := false;
helm_outside := false;    // V at the helm: from behind the ship, not through the pilot's eyes

// Is the camera in the player's head, or on the gun?
in_eyes :: (me: *Player) -> bool {
    if !me.alive  return false;
    if me.gun     return true;
    if me.helm    return !helm_outside;
    return first_person && !me.emote;    // one sees one's own gestures
}


// From the head to what the dot covers, though the camera stands behind.
aim_at :: () -> yaw: float, pitch: float {
    me := *client.now.players[client.id];
    d := pointer_dir(cur_x, cur_y);
    if vlen(view_f) < 0.5  d = look(yaw, pitch);

    if building && fixed.on && !aiming  d = unit(lock_place(*client.now) - player_eye(*client.now, me));
    else if !in_eyes(me) {
        eye   := player_eye(*client.now, me);
        start := eye_at + d*max(0.0, dot(eye - eye_at, d));
        roping := !me.gun && (aiming || (!building && !is_held(.FIRE)));
        h: Ray_Hit;
        if roping  h = ray_rope(*client.now, start, d, 150);
        else       h = ray_all(*client.now, start, d, 150);
        // A shot goes to whoever is under the dot, and not to what stands behind them.
        if me.tool == .GUN || me.tool == .SCANNER {
            who, t := ray_people(*client.now, start, d, h.t, client.id);
            if who >= 0  h.t = t;
            beast, near := creature_on_way(*client.now, start, d, h.t);
            if beast >= 0  h.t = near;
        }
        // And a hand goes to the bag under it.
        bag, t := ray_bags(*client.now, start, d, h.t);
        if bag >= 0  h.t = t;
        to    := start + d*h.t - eye;
        if vlen(to) > 0.6  d = unit(to);
    }
    return atan2(d.x, -d.z), asin(clampf(d.y, -1, 1));
}

// Flies the rope ahead of time, a few ticks at a stride, the way rope_step will.
hook_would_hold :: (w: *World, p: *Player, yaw: float, pitch: float) -> bool {
    eye := player_eye(w, p);
    go  := player_speed(w, p);
    at  := eye;
    v   := look(yaw, pitch)*HOOK_SPEED + go;
    T :: 4*DT;
    for 1..14 {
        v.y -= 6*T;
        step := v*T;
        l := vlen(step);
        h := ray_rope(w, at, step*(1/l), l);
        eye += go*T;
        if h.yes  return vlen(at + step*(h.t/l) - eye) <= ROPE_MAX;
        at += step;
        if vlen(at - eye) > ROPE_MAX  return false;
    }
    return false;
}

// To the next material this part can be made of, those in hand first.
next_stuff :: (kind: int, by: int) {
    at := stuff_for[kind];
    for pass: 0..1  for 1..MATERIALS.count {
        j := (at + by*it + MATERIALS.count*8) % MATERIALS.count;
        if !fits_part(xx kind, j)  continue;
        if !pass && client.now.players[client.id].stock[j] <= 0  continue;
        stuff_for[kind] = j;
        return;
    }
}

choose_part :: (kind: int) {
    fixed.on = false;
    moved    = .{};
    picked = kind;
    k := stuff_for[kind];
    if !fits_part(xx kind, k) || client.now.players[client.id].stock[k] <= 0  next_stuff(kind, 1);
}

fit_input :: (in: *Input) {
    if moved.kind != .NONE && !(in.buttons & (.MAKE | .TAKE | .PUT | .INVITE | .EMOTE | .DROP | .LEARN | .WEAR | .EAT)) {
        move_input(in, moved);
        return;
    }
    if in.buttons & .MAKE {    // see craft_step
        in.part = xx ask_recipe;
        in.turn = xx (ask_stuff*16);
        return;
    }
    if in.buttons & .TAKE  { goods_input(in, ask_take, ask_take_count);  return; }
    if in.buttons & .PUT { goods_input(in, ask_put, ask_put_count); return; }
    if in.buttons & .INVITE { in.part = xx ask_invite; return; }
    if in.buttons & .EMOTE { in.part = xx ask_emote; return; }
    if in.buttons & .DROP  { goods_input(in, ask_drop, ask_drop_count); return; }
    if in.buttons & .LEARN { in.part = xx ask_learn; return; }
    if in.buttons & .WEAR { in.part = xx ask_wear; in.turn = xx ask_keep; ask_keep = 0; return; }
    if in.buttons & .EAT { in.part = xx ask_eat; ask_eat = 0; return; }
    design := design_for[picked];
    in.part = xx (picked + (design & 15)*16);
    in.turn = xx (stuff_for[picked]*16 + (design >> 4)*DESIGN_HIGH);
}

// One press of the key takes hold and another lets go. It also ends with a leap, and when there has
// been nothing to hold on to for a while.
climb_on:   bool;
climb_lost: int;     // ticks without a hold
CLIMB_FORGET :: 45;

keep_climbing :: (me: *Player) -> Button {
    if !climb_on  return 0;
    climb_lost = ifx me.climb then 0 else climb_lost + 1;
    if climb_lost > CLIMB_FORGET || !me.alive || me.helm || me.gun || building {
        climb_on = false;
        return 0;
    }
    if caught && !menu_open && !designing && is_held(.JUMP)  climb_on = false;    // the leap itself still needs it
    return .CLIMB;
}

make_input :: () -> Input {
    in: Input;
    me := *client.now.players[client.id];
    in.buttons = keep_climbing(me);
    in.yaw   = me.yaw;
    in.pitch = me.pitch;
    in.tool  = xx tool_now;
    if designing || menu_open {
        in.buttons |= latched & .INVITE;    // a button of the desk itself
        latched = 0;
        let_go  = true;
        if in.buttons & .INVITE  fit_input(*in);
        return in;
    }
    if let_go {
        if is_held(.FIRE) || is_held(.USE)  return in;
        let_go = false;
    }

    if caught {
        if is_held(.FORWARD)  in.forward += 127;
        if is_held(.BACK)     in.forward -= 127;
        if is_held(.RIGHT)    in.side    += 127;
        if is_held(.LEFT)     in.side    -= 127;
        if is_held(.JUMP)     in.buttons |= .JUMP;
        if is_held(.SINK)     in.buttons |= .SINK | .PAY;
        if is_held(.RUN) {
            if me.helm                in.buttons |= .JUMP;
            else if me.hook == .HELD  in.buttons |= .REEL | .SPRINT;
            else                      in.buttons |= .SPRINT;
        }
        if is_held(.RESPAWN)  in.buttons |= .RESPAWN;
    }
    if caught && !pack_open {
        if is_held(.USE)      in.buttons |= .USE;
        if aiming             in.buttons |= .AIM;
        if is_held(.FIRE) && !building && !click_spent {
            if me.gun         in.buttons |= .HOOK;
            else if tool_now == xx Tool.GUN      in.buttons |= .SHOOT;
            else if tool_now == xx Tool.BOMB     in.buttons |= .SHOOT;
            else if tool_now == xx Tool.MINER    in.buttons |= .SALVAGE;
            else if tool_now == xx Tool.REPAIR   in.buttons |= .MEND;
            else if tool_now == xx Tool.SCANNER  in.buttons |= .SCAN;
        }
    }
    if !is_held(.FIRE)  click_spent = false;
    in.buttons |= latched;
    latched = 0;
    fit_input(*in);
    in.yaw, in.pitch = aim_at();
    if in.buttons & .PLACE { in.yaw = placed_yaw; in.pitch = placed_pitch; in.spin = placed_spin; }

    // Letting go of the grapple button throws at the dot. On a rope, a tap lets go, and a held
    // aim swings on to the next hold if there is one.
    if thrown {
        thrown = false;
        if tapped && building  building = false;    // held, it aims the rope with the thing still in the hand
        else if !me.helm && !me.gun {
            again := !tapped && hook_would_hold(*client.now, me, in.yaw, in.pitch);
            if me.hook == .NONE || again  in.buttons |= .THROW;
            else if tapped                in.buttons |= .HOOK;
        }
    }

    // Walk by the camera, not by the aim, which swings about when the dot is on something near.
    if !me.helm && (in.forward || in.side) {
        a := atan2(xx in.side, xx in.forward) + yaw - in.yaw;
        in.forward = xx floor_int(cos(a)*127 + 0.5);
        in.side    = xx floor_int(sin(a)*127 + 0.5);
    }
    return in;
}

// A key went down. A press shorter than a tick still counts.
press :: (key: Key) {
    if key == MOUSE_LEFT  pressed_left = true;
    if pack_open && splitting.how != .NONE { split_key(key); return; }
    if designing {
        if KEYS_KNOWN[key] == "Z"      undo_draft();
        if key == keys[Action.USE]  designing = false;
        return;
    }
    if pack_open && key == MOUSE_RIGHT { turn_carried(); return; }
    if key == MOUSE_MIDDLE {    // the wheel, pushed in
        if pack_open  turn_carried();
        else if building && moved.kind == .NONE  next_stuff(picked, 1);
    }
    for bound, i: keys  if bound == key  act(xx i);
}

act :: (a: Action) {
    me := *client.now.players[client.id];
    if a == .INVENTORY {
        if me.alive  open_pack(!pack_open);
        aiming = false;
        return;
    }
    if pack_open {
        if me.chest && a == .USE  { open_pack(false); let_go = true; }
        if a == .JUMP  latched |= .JUMP;
        return;
    }
    if a == {
        case .JUMP;     latched |= .JUMP;
        case .RESPAWN;  latched |= .RESPAWN;
        case .VIEW;
            if me.helm      helm_outside = !helm_outside;
            else if !me.gun first_person = !first_person;
        case .RELOAD;   if tool_now == xx Tool.GUN  latched |= .RELOAD;

        case .USE;
            if use_now.kind == .DESK          design_open(use_now.id);
            else if use_now.kind == .STATION  { open_station(); let_go = true; }
            else                              latched |= .USE;

        case .FIRE;
            if me.gun         latched |= .HOOK;
            else if building  place_click();
            else if tool_now == xx Tool.GUN  latched |= .SHOOT;
            else if movable.kind != .NONE    begin_moving(movable);

        case .GRAPPLE;
            aiming = true;
            aim_since = clock_now;

        case .LIMP;        latched |= .LIMP;
        case .CLIMB;       if !building { climb_on = !climb_on; climb_lost = 0; }
        case .EMOTE;       if !me.helm && !me.gun  emote_open();

        case .SLOT_1; #through;
        case .SLOT_2; #through;
        case .SLOT_3; #through;
        case .SLOT_4; #through;
        case .SLOT_5; use_slot(cast(int)a - cast(int)Action.SLOT_1);

        case .FORWARD; #through;    // these only matter while they are held
        case .BACK;    #through;
        case .LEFT;    #through;
        case .RIGHT;   #through;
        case .RUN;     #through;
        case .SINK;    #through;
        case .INVENTORY;
    }
}

//
// Placing. The first click fixes where the thing goes, the mouse then turns it, and the second click
// sets it down. A tap of the right button ends it at any time, and holding it throws the rope as ever, so
// one can place things while hanging. A wall has only one way to go, and takes one click.
//

TURN_FAST  :: 2.6;      // times as far as the same move of the mouse would look round
TURN_WHEEL :: TAU/36;   // for each notch of the wheel
TURN_EASE  :: 18.0;     // how quickly it follows the wheel, per second

Fixed_Aim :: struct {
    on:    bool;
    ship:  u8;         // number+1 of the ship that `at` is in the frame of, or 0
    at:    Vector3;    // what the first click was on
    face:  float;      // how one looked then. On the ground it keeps to that, however one swings about
}
fixed: Fixed_Aim;

// Where the thing goes: what the first click was on, or else what the dot is on
place_aim :: () -> yaw: float, pitch: float {
    if !fixed.on  return aim_yaw_now, aim_pitch_now;
    d := unit(lock_place(*client.now) - player_eye(*client.now, *client.now.players[client.id]));
    return atan2(d.x, -d.z), asin(clampf(d.y, -1, 1));
}

// How far it is turned from what such an aim gives by itself
spin_wanted :: (aim: float) -> u16 {
    return as_spin(ifx fixed.on && !fixed.ship then turned + fixed.face - aim else turned);
}

ease_turn :: (dt: float) {
    step := turn_due*(1 - exp(-TURN_EASE*dt));
    turned    = wrap(turned + step);
    turn_due -= step;
}

placed_spin: u16;
placed_yaw, placed_pitch: float;    // the aim of the last click that placed something

lock_place :: (w: *World) -> Vector3 {
    return ifx fixed.ship then ship_point(*w.ships[fixed.ship-1], fixed.at) else fixed.at;
}

// The kind stays in the hand until it is put away. Without a shipyard it is always one of those.
begin_building :: (kind: int) {
    building = true;
    choose_part(kind);
}

// A part under the dot, clicked with nothing in the hand. It stays where it is until it is set down
// somewhere else, so nothing is lost when one thinks better of it.
moved:   Source;
movable: Source;    // what a click would take. Each frame anew

hand_is_empty :: (me: *Player) -> bool {
    return !tool_now || (tool_now == xx Tool.BOMB && !me.stock[EXPLOSIVE]);
}

begin_moving :: (from: Source) {
    building    = true;
    fixed.on    = false;
    turned      = 0;
    turn_due    = 0;
    moved       = from;
    click_spent = true;
    noise_here(.PICK);
}

place_click :: () {
    click_spent = true;
    turns := spot.kind != .WALL;
    if turns && !fixed.on {
        if spot.ok || spot.why == IN_THE_WAY || spot.why == SOMEONE_THERE  take_lock();    // turned another way it may well fit
        return;
    }
    if !spot.ok  return;
    latched |= .PLACE;
    placed_yaw, placed_pitch = place_aim();
    placed_spin = spin_wanted(placed_yaw);
    turn_due = 0;
    fixed.on = false;
    // One shipyard is all anyone has, so the job is done. Parts go on until the right button.
    if spot.kind == .YARD || spot.kind == .STATION || moved.kind != .NONE  building = false;
}

take_lock :: () {
    w  := *client.now;
    me := *w.players[client.id];
    eye := player_eye(w, me);
    d   := look(aim_yaw_now, aim_pitch_now);
    fixed = .{on = true, ship = spot.ship, face = aim_yaw_now};
    noise_here(.PIVOT);
    if spot.ship {
        s := *w.ships[spot.ship-1];
        o := ship_local(s, eye);
        l := unturn(s.rot, d);
        t := ray_solid_cells(s, o, l, REACH + 1);
        fixed.at = o + l*t;
    } else fixed.at = spot.at;
}

// The wheel goes through the parts while building, and else along the belt.
wheel :: (up: bool) {
    if pack_open && splitting.how != .NONE  split_step(ifx up then 1 else -1);
    else if designing {
        orbit_far = clampf(orbit_far*(ifx up then 0.9 else 1.11), 2.5, 45);
    } else if building && moved.kind != .NONE && !pack_open {
        turn_due += ifx up then TURN_WHEEL else -TURN_WHEEL;
    } else if building && !pack_open {
        n := PARTS.count - 1;
        k := picked;
        for 1..n {    // to the next that has been opened
            k = 1 + (k - 1 + n + (ifx up then -1 else 1)) % n;
            if !is_assembled(xx k)  break;
        }
        choose_part(k);
    } else if !pack_open {
        next_tool(ifx up then -1 else 1);
    }
}

move_mouse :: (dx: float, dy: float) {
    if designing  design_mouse(dx, dy);
    else if pack_open {
        carried_far += abs(dx) + abs(dy);
    } else if emoting  emote_mouse(dx, dy);
    else if building && fixed.on && !aiming  turned = wrap(turned + dx*MOUSE_STEP*TURN_FAST);
    else if aiming {
        cur_x = clampf(cur_x + dx, screen_w*-0.5 + 4, screen_w*0.5 - 4);
        cur_y = clampf(cur_y + dy, screen_h*-0.5 + 4, screen_h*0.5 - 4);
    } else {
        yaw   = wrap(yaw + dx*MOUSE_STEP);
        pitch = clampf(pitch - dy*MOUSE_STEP, -1.5, 1.5);
    }
}
