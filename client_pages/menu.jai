//
// The page of settings, under F6, and that of the outfit: keys, sounds and looks. The world goes on meanwhile. Escape has the
// menu of the engine, with the mouse, the screen and the voices in it.
//

menu_open := false;
asking    := -1;    // the action waiting for its new key

pointer_x, pointer_y: float;    // for the menu and the pack, in pixels from the top left

ui_scale :: () -> float { return max(1.0, cast(float)floor_int(screen_h/360.0)); }

outfit_from_pack := false;    // so that Escape goes back there

open_outfit_from_pack :: () {
    open_menu(true);
    menu_page = .OUTFIT;
    outfit_from_pack = true;
}

open_menu :: (on: bool) {
    outfit_from_pack = false;
    menu_open = on;
    menu_page = .SETTINGS;
    asking = -1;
    aiming = false;
    if on  pack_open = false;
}

// The next key pressed belongs to the action that was clicked. Escape changes nothing.
answer_key :: (key: Key) {
    if KEYS_KNOWN[key] != "Escape" {
        bind_key(xx asking, key);
        save_keys();
    }
    asking = -1;
}

Menu_Page :: enum { SETTINGS; KEYS; SOUND; OUTFIT; ADMIN; }
menu_page: Menu_Page;
key_group: Group;     // which tab of the keys

// What Escape does: up one page, and from the first page into the game.
menu_back :: () {
    if menu_page == .OUTFIT && outfit_from_pack {
        open_menu(false);
        open_pack(true);
        return;
    }
    if menu_page == {
        case .ADMIN;     open_menu(false);
        case .SETTINGS;  open_menu(false);
        case;            menu_page = .SETTINGS;
    }
    asking = -1;
}

GROUP_NAMES :: string.["Moving", "Tools", "Belt", "Other"];

menu :: () {
    if menu_page == .OUTFIT { outfit_page(); return; }
    if menu_page == .ADMIN  { admin_page();  return; }
    z := ui_scale();
    w := z*230;
    h := ifx menu_page == .KEYS then z*252 else z*174;
    x := floor((screen_w - w)*0.5);
    y := floor((screen_h - h)*0.5);
    rect(0, 0, xx screen_w, xx screen_h, ink(0.04, 0.03, 0.09, 0.45));
    rect(x, y, w, h, PANEL);
    frame_rect(x, y, w, h, z, ink(0.98, 0.70, 0.38, 0.35));
    title := string.["SETTINGS", "KEYS", "SOUND", "", ""][menu_page];
    label_middle(title, x + w*0.5, y + z*12, z*2, WARM);

    in := x + z*14;
    wide := w - z*28;
    top := y + z*38;
    tall := z*20;
    line := z*24;
    if menu_page == {
        case .SETTINGS;
            if menu_button("Keys",   in, top,          wide, tall, z)  menu_page = .KEYS;
            if menu_button("Sound",  in, top + line,   wide, tall, z)  menu_page = .SOUND;
            if menu_button("Outfit", in, top + line*2, wide, tall, z)  menu_page = .OUTFIT;

        case .KEYS;
            keys_page(in, top, wide, z);

        case .SOUND;
            if stepper("Music", *music_volume, 0, 2, in, top, wide, z)  save_keys();
            top += line;
            if stepper("Sounds", *sounds_volume, 0, 2, in, top, wide, z)  save_keys();
    }
    if menu_button("Back", in, y + h - z*32, wide, tall, z)  menu_back();
}

// One tab for each group, and below it the keys of the one chosen.
keys_page :: (x: float, y: float, w: float, z: float) {
    gap := z*3;
    tab := (w - gap*(GROUP_NAMES.count - 1))/GROUP_NAMES.count;
    for GROUP_NAMES
        if menu_button(it, x + it_index*(tab + gap), y, tab, z*16, z*0.75,
            key_group == cast(Group)it_index)  key_group = xx it_index;

    row := z*15;
    by := y + z*22;
    for BINDABLE  if it.group == key_group {
        label(it.name, x, by + z*3, z*0.85, WHITE);
        name := ifx asking == it_index then "Press a key" else key_name(keys[it_index]);
        if menu_button(name, x + w - z*84, by, z*84, row - z*2, z*0.85, asking == it_index)
            asking = it_index;
        by += row;
    }
    by = y + z*160;
    label("Click one, then press its new key", x, by + z*4, z*0.75, DIM);
    if menu_button("Default", x + w - z*50, by, z*50, row - z*2, z*0.75) {
        default_keys();
        save_keys();
    }
}

// A number between two buttons, shown in hundredths
stepper :: (name: string, v: *float, low: float, high: float, x: float, y: float, w: float,
    z: float) -> changed: bool {
    label(name, x, y + z*6, z, WHITE);
    label_middle(tprint("%", floor_int((v.*)*100 + 0.5)), x + w - z*42, y + z*6, z, WHITE);
    step := 0.0;
    if menu_button("-", x + w - z*84, y, z*20, z*20, z)  step = -0.1;
    if menu_button("+", x + w - z*20, y, z*20, z*20, z)  step =  0.1;
    if !step  return false;
    v.* = clampf(v.* + step, low, high);
    return true;
}

menu_button :: (s: string, x: float, y: float, w: float, h: float, z: float, on := false) -> bool {
    over := pointer_x >= x && pointer_x < x + w && pointer_y >= y && pointer_y < y + h;
    c := ink(1, 1, 1, 0.10);
    if over  c = ink(0.45, 0.95, 0.92, 0.30);
    if on    c = ink(0.98, 0.70, 0.38, 0.42);
    rect(x, y, w, h, c);
    label_middle(s, x + w*0.5, y + (h - 7*z)*0.5, z, WHITE);
    hit := (over && pressed_left && asking < 0);
    if hit  noise_here(.CLICK);
    return hit;
}

