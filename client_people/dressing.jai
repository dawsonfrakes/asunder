//
// The outfit page: who you are and what you wear, with the person standing beside it. In a game that
// is your own, where they stand.
//

dressing :: () -> bool {
    return menu_page == .OUTFIT && menu_open;
}

dress_turn: float;             // how far the camera has gone round
dress_dye:  int = xx Dye.SHOULDERS;    // the one the palette is for
drag_from:  float;
dragging:   bool;

NEAR_FAR   :: 2.65;    // from the camera to the person
NEAR_ASIDE :: 0.62;    // they stand to the right of the page

// A camera in front of whoever stands here, facing this way.
look_at_person :: (now: *World, middle: V3, face: float) {
    a := face + dress_turn;
    set_view(a + PI, -0.05);
    from := middle + .{0, 0.10, 0};
    back := view_f*-NEAR_FAR - view_r*NEAR_ASIDE;
    far  := vlen(back);
    h := ray_land(now, from, back*(1/far), far + 0.3);
    {
        g := ray_ships(now, from, back*(1/far), h.t);
        if g.yes  h = g;
    }
    eye_at = from + back*(clampf(h.t - 0.25, 0.8, far)/far);
}

//
// The page
//

Row :: struct { name: string; names: [] string; dye: int; }

ROWS :: Row.[
    .{"Body",      BODIES,    -1},
    .{"Skin",      .[],       xx Dye.SKIN},
    .{"Hair",      .[],       xx Dye.HAIR},
    .{"Head",      HEADS,     xx Dye.HEAD},
    .{"Shoulders", SHOULDERS, xx Dye.SHOULDERS},
    .{"Torso",     TORSOS,    xx Dye.TOP},
    .{"Sash",      .[],       xx Dye.SASH},
    .{"Skirts",    SKIRTS,    xx Dye.SKIRT},
    .{"Trousers",  .[],       xx Dye.LEGS},
    .{"Boots",     .[],       xx Dye.BOOTS},
];

outfit_page :: () {
    l := read_outfit(my_look, client.id);
    was := pack_outfit(l);

    z := ui_scale();
    w := z*200;
    h := z*286;
    x := z*14;
    y := floor((screen_h - h)*0.5);
    rect(x, y, w, h, PANEL);
    frame_rect(x, y, w, h, z, ink(0.98, 0.70, 0.38, 0.35));
    label("OUTFIT", x + z*12, y + z*10, z*2, WARM);

    in   := x + z*12;
    wide := w - z*24;
    line := z*17;
    by   := y + z*32;
    chosen := int.[l.body, 0, 0, l.head, l.shoulders, l.torso, 0, l.skirt, 0, 0];
    for * row, i: ROWS {
        label(row.name, in, by + z*4, z*0.85, WHITE);
        if row.names {
            step := 0;
            if menu_button("<", in + z*56, by, z*14, z*14, z)  step = -1;
            if menu_button(">", in + z*138, by, z*14, z*14, z)  step = 1;
            n := row.names.count;
            chosen[i] = (chosen[i] + step + n) % n;
            label_middle(row.names[chosen[i]], in + z*104, by + z*3.5, z*0.9, WHITE);
        }
        bare := (row.dye == xx Dye.HEAD && !l.head) || (row.dye == xx Dye.SHOULDERS && !l.shoulders);
        if row.dye >= 0 && !bare
            if swatch(shown_shade(l, row.dye), in + wide - z*18, by, z*18, z*14, z, dress_dye == row.dye)
                dress_dye = row.dye;
        by += line;
    }
    l.body, l.head, l.shoulders, l.torso, l.skirt =
        chosen[0], chosen[3], chosen[4], chosen[5], chosen[7];

    // The palette. The first square gives back the color it was made in.
    by += z*3;
    for ROWS  if it.dye == dress_dye  label(tprint("Color: %", it.name), in, by, z*0.75, DIM);
    by += z*9;
    ACROSS :: 12;
    size := wide/ACROSS;
    shades := shades_for(dress_dye);
    for 0..shades.count {
        sx := in + (it % ACROSS)*size;
        sy := by + (it/ACROSS)*size;
        c  := ifx it then shades[it - 1] else made_shade(l, dress_dye);
        if swatch(c, sx, sy, size - z, size - z, z, l.dyes[dress_dye] == it)  l.dyes[dress_dye] = it;
        if !it  label_middle("X", sx + (size - z)*0.5, sy + (size - z*8)*0.5, z, WHITE);
    }

    by = y + h - z*28;
    half := (wide - z*4)*0.5;
    if menu_button("Surprise me", in, by, half, z*18, z*0.9)  l = any_outfit();
    if menu_button("Back", in + half + z*4, by, half, z*18, z*0.9)  menu_back();
    label("Drag to turn", x + w + z*8, y + h - z*9, z*0.75, WHITE);

    now := pack_outfit(l);
    if now != was { my_look = now; save_choices(); }

    down := is_down(MOUSE_LEFT);
    if down && !dragging && pointer_x > x + w { dragging = true; drag_from = pointer_x; }
    if !down  dragging = false;
    if dragging { dress_turn += (pointer_x - drag_from)*0.008; drag_from = pointer_x; }
}

swatch :: (s: Shade, x: float, y: float, w: float, h: float, z: float, on: bool) -> bool {
    over := pointer_x >= x && pointer_x < x + w && pointer_y >= y && pointer_y < y + h;
    // As it looks when it is worn in the sun, by the sums of person_fragment and film
    seen :: (c: u8, light: float) -> float {
        v := pow(c/255.0, 2.2)*0.80*light*1.02;
        return pow(clamp01(v*(v*2.51 + 0.03)/(v*(v*2.43 + 0.59) + 0.14)), 1/2.2);
    }
    rect(x, y, w, h, ink(seen(s.r, 1.62), seen(s.g, 1.42), seen(s.b, 1.38), 1));
    if over || on  frame_rect(x, y, w, h, z, ifx on then WARM else WHITE);
    return over && pressed_left;
}

shown_shade :: (l: Outfit, dye: int) -> Shade {
    if l.dyes[dye]  return shades_for(dye)[l.dyes[dye] - 1];
    return made_shade(l, dye);
}

// What it looks like undyed
made_shade :: (l: Outfit, dye: int) -> Shade {
    who := l.body;
    if cast(Dye)dye == {
        case .SKIN;       return shade_of(people[who].skin);
        case .HAIR;       return shade_of(people[who].color[Outfit_Part.HAIR]);
        case .HEAD;       return shade_of(ifx l.head == 1 then people[RUNNER].color[Outfit_Part.SCARF]
                                          else people[WEAVER].color[Outfit_Part.WRAP]);
        case .SHOULDERS;  if l.shoulders  who = SHOULDER_FROM[l.shoulders];
                          return shade_of(people[ifx who == WEAVER then WAYFARER else who]
                              .color[Outfit_Part.CLOAK]);
        case .TOP;        return shade_of(people[l.torso].color[Outfit_Part.TOP]);
        case .SASH;       return shade_of(people[l.torso].color[Outfit_Part.SASH]);
        case .SKIRT;      return shade_of(people[l.skirt].color[Outfit_Part.SKIRT]);
        case .LEGS;       return shade_of(people[who].color[Outfit_Part.LEGS]);
        case .BOOTS;      return shade_of(people[who].color[Outfit_Part.BOOTS]);
    }
    return .{};
}

shade_of :: (c: Vector4) -> Shade {
    back :: (x: float) -> u8 { return xx floor_int(pow(clamp01(x), 1/2.2)*255 + 0.5); }
    return .{back(c.x), back(c.y), back(c.z)};
}

// Skin and hair stay as they are: this is about the clothes.
any_outfit :: () -> Outfit {
    l := read_outfit(my_look, client.id);
    pick :: (n: int) -> int { return min(cast(int)(chance()*n), n - 1); }
    l.head      = pick(HEADS.count);
    l.shoulders = pick(SHOULDERS.count);
    l.torso     = pick(TORSOS.count);
    l.skirt     = pick(SKIRTS.count);
    // Half of it keeps its own color, so that the whole does not turn into a carnival.
    for * l.dyes  if it_index >= 2
        it.* = ifx chance() < 0.5 then 0 else 1 + pick(CLOTH_SHADES.count);
    return l;
}
