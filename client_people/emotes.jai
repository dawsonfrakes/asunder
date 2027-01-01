//
// The wheel of gestures: hold its key, move the mouse toward one, and let go.
//

emoting: bool;             // the wheel is open
emote_x, emote_y: float;   // where the mouse has gone since it opened, in parts of the wheel
ask_emote: int;

EMOTE_NAMES :: string.["", "Wave", "Point", "Cheer", "Dance", "Sit", "Salute", "Clap", "Shrug", "Rally Rock"];

emote_open :: () {
    emoting = true;
    emote_x = 0;
    emote_y = 0;
}

emote_mouse :: (dx: float, dy: float) {
    k := 1.0/(ui_scale()*WHEEL_R);
    emote_x += dx*k;
    emote_y += dy*k;
    l := sqrt(emote_x*emote_x + emote_y*emote_y);
    if l > 1 { emote_x /= l; emote_y /= l; }
}

// Which one the mouse is on, or 0. The first is at the top, and they go round clockwise.
emote_pointed :: () -> int {
    if emote_x*emote_x + emote_y*emote_y < 0.12  return 0;
    a := atan2(emote_x, -emote_y);
    n := EMOTE_NAMES.count - 1;
    k := floor_int(a/TAU*n + 0.5);
    return 1 + (k + n) % n;
}

// Called every frame.
emote_frame :: (me: *Player) {
    if !emoting  return;
    free := me.alive && !me.helm && !me.gun && !pack_open && !menu_open && !designing && caught;
    if free && is_held(.EMOTE)  return;
    emoting = false;
    ask_emote = emote_pointed();
    if free && ask_emote  latched |= .EMOTE;
}

WHEEL_R    :: 62.0;
WHEEL_HOLE :: 20.0;

draw_emote_wheel :: () {
    if !emoting  return;
    z  := ui_scale();
    x  := screen_w*0.5;
    y  := screen_h*0.5;
    n  := EMOTE_NAMES.count - 1;
    on := emote_pointed();
    r  := z*(WHEEL_R + 20);
    ring(x, y, z*WHEEL_HOLE, r, ink(0.07, 0.05, 0.13, 0.62));
    for 1..n {
        a := (it - 1)*TAU/n;
        half := TAU/n*0.5;
        if it == on  slice(x, y, z*WHEEL_HOLE, r, a - half, a + half, ink(0.98, 0.72, 0.36, 0.55));
        c, s := cos(a + half), sin(a + half);
        flat_line(x + s*z*WHEEL_HOLE, y - c*z*WHEEL_HOLE, x + s*r, y - c*r, z*0.5, ink(1, 0.92, 0.8, 0.25));
        mid := z*(WHEEL_HOLE + WHEEL_R + 20)*0.53;
        label_middle(EMOTE_NAMES[it], x + sin(a)*mid, y - cos(a)*mid - z*4, z, WHITE);
    }
    ring(x, y, r - z*0.8, r, ink(1, 0.92, 0.8, 0.45));
    ring(x + emote_x*z*WHEEL_HOLE*0.7, y + emote_y*z*WHEEL_HOLE*0.7, 0, z*2, WHITE);
}

slice :: (x: float, y: float, from: float, to: float, a0: float, a1: float, c: u32) {
    STEPS :: 10;
    for 0..STEPS-1 {
        a := a0 + (a1 - a0)*it/STEPS;
        b := a0 + (a1 - a0)*(it + 1)/STEPS;
        ca, sa, cb, sb := cos(a), sin(a), cos(b), sin(b);
        flat_triangle(x + sa*from, y - ca*from, x + sa*to, y - ca*to, x + sb*to, y - cb*to, c);
        flat_triangle(x + sa*from, y - ca*from, x + sb*to, y - cb*to, x + sb*from, y - cb*from, c);
    }
}

flat_line :: (x0: float, y0: float, x1: float, y1: float, wide: float, c: u32) {
    dx, dy := x1 - x0, y1 - y0;
    l := max(sqrt(dx*dx + dy*dy), 0.001);
    nx, ny := -dy/l*wide*0.5, dx/l*wide*0.5;
    flat_triangle(x0 + nx, y0 + ny, x0 - nx, y0 - ny, x1 - nx, y1 - ny, c);
    flat_triangle(x0 + nx, y0 + ny, x1 - nx, y1 - ny, x1 + nx, y1 + ny, c);
}
