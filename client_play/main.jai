//
// The player's side from the beginning to each picture.
//

at_menu := true;            // there is no world to see yet
screen_w, screen_h: float;
clock_now: float64;

client_load :: () {
    make_tables();
    music_begin();
    load_choices();
    find_art();
    noises_open();
    build_land(*land, SEED);
    scene_open();
    read_art();
    land_mesh();
}

client_frame :: () {
    screen_w, screen_h = screen.x, screen.y;
    dt := min(delta, 0.1);
    clock_now += dt;
    c := *client;
    was := at_menu;
    at_menu = !c.ready || !c.now.players[c.id].live;
    music_frame(*c.now, dt);
    sound_frame(*c.now, dt);
    noises_send();
    if at_menu  return;
    if was { yaw = c.now.players[c.id].yaw; pitch = -0.1; }
    read_hands();
    build_scene(clamp01(part_of_tick), dt);
}


client_draw :: () {
    screen_w, screen_h = screen.x, screen.y;
    paint.count = 0;
    if at_menu { loading_screen(1, "Joining"); return; }
    draw_screen(min(delta, 0.1));
    draw_pages();
}

client_stop :: () { save_choices(); }

// It can be asked for while client_load is at work.
client_loading :: (part: float) { loading_screen(part, "Making the islands"); }

loading_screen :: (part: float, what: string) {
    w, h := screen.x, screen.y;
    z := max(1.0, floor(h/360));
    draw_rectangle(0, 0, w, h, .{0.055, 0.040, 0.105, 1});

    // Dusk over the islands: a few bands of light that breathe
    for 0..23 {
        k := cast(float)it/23;
        top, low := floor(h*(0.42 + 0.58*it/24)), floor(h*(0.42 + 0.58*(it + 1)/24));
        draw_rectangle(0, top, w, low - top, .{0.98, 0.55, 0.30, 0.012 + 0.10*k*k*(0.85 + 0.15*sin(time*0.6 + k*4))});
    }
    for 0..39 {    // sparks that drift up
        a := fract_of(it*0.6180);
        s := fract_of(it*0.7549 + time*(0.010 + 0.012*a));
        size := z*(0.6 + 1.0*a);
        draw_rectangle(w*(a + 0.02*sin(time*0.5 + it)), h*(1 - s), size, size, .{1, 0.80, 0.55, 0.5*sin(s*PI)});
    }
    title := "ASUNDER";
    draw_text(title, (w - text_width(title, z*42))*0.5, h*0.36, z*42, .{0.98, 0.70, 0.38, 1});
    draw_text(what, (w - text_width(what, z*11))*0.5, h*0.36 + z*62, z*11, .{0.97, 0.92, 0.85, 0.65});
    wide := z*180;
    draw_rectangle((w - wide)*0.5, h*0.36 + z*84, wide, z*2, .{1, 1, 1, 0.12});
    draw_rectangle((w - wide)*0.5, h*0.36 + z*84, wide*clamp(part, 0, 1), z*2, .{0.98, 0.70, 0.38, 0.9});
}

fract_of :: (x: float) -> float { return x - floor(x); }

// So that numbers that only grow keep their fine steps
round_and_round :: (x: float64, lap: float64) -> float64 { return x - lap*cast(float64)cast(int)(x/lap); }

// An order needs a moment to the server and back. Until then the buttons wait.
ordered_at: float64 = -1;
order_is_free :: () -> bool { return clock_now > ordered_at + 0.4; }
