//
// The page of settings, under F6, and that of the outfit: sounds and looks. The world goes on meanwhile. Escape has the
// menu of the engine, with the keys, the mouse, the screen and the voices in its Options.
//

menu_open := false;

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
    aiming = false;
    if on  pack_open = false;
}

Menu_Page :: enum { SETTINGS; SOUND; OUTFIT; ADMIN; }
menu_page: Menu_Page;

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
}

menu :: () {
    if menu_page == .OUTFIT { outfit_page(); return; }
    if menu_page == .ADMIN  { admin_page();  return; }
    z := ui_scale();
    w := z*230;
    h := z*150;
    x := floor((screen_w - w)*0.5);
    y := floor((screen_h - h)*0.5);
    rect(0, 0, xx screen_w, xx screen_h, ink(0.04, 0.03, 0.09, 0.45));
    rect(x, y, w, h, PANEL);
    frame_rect(x, y, w, h, z, ink(0.98, 0.70, 0.38, 0.35));
    title := string.["SETTINGS", "SOUND", "", ""][menu_page];
    label_middle(title, x + w*0.5, y + z*12, z*2, WARM);

    in := x + z*14;
    wide := w - z*28;
    top := y + z*38;
    tall := z*20;
    line := z*24;
    if menu_page == {
        case .SETTINGS;
            if menu_button("Sound",  in, top,        wide, tall, z)  menu_page = .SOUND;
            if menu_button("Outfit", in, top + line, wide, tall, z)  menu_page = .OUTFIT;
            label_middle("The keys are in the menu, under Options", x + w*0.5, top + line*2 + z*4, z*0.75, DIM);

        case .SOUND;
            if stepper("Music", *music_volume, 0, 2, in, top, wide, z)  save_choices();
            top += line;
            if stepper("Sounds", *sounds_volume, 0, 2, in, top, wide, z)  save_choices();
    }
    if menu_button("Back", in, y + h - z*32, wide, tall, z)  menu_back();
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
    hit := (over && pressed_left);
    if hit  noise_here(.CLICK);
    return hit;
}

