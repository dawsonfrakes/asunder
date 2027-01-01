//
// The menu of whoever runs the server, under F7. A name on the left says who it is about, and everything else is done to them.
//

admin_who:   int;           // a player number
admin_send:  bool;          // the next name clicked is where they go
admin_count: int = 10;      // of a thing, for each click
admin_crowd: int;           // which page of the people
admin_isles: int;           // and of the islands

ADMIN_ROWS :: 24;           // on a page

ADMIN_W :: 440;
ADMIN_H :: 262;

// Only whoever runs the server has the key to it.
is_host :: () -> bool { return !at_menu && players[me].runs; }

admin_open :: () {
    if !is_host()  return;
    admin_who  = client.id;
    admin_send = false;
    building   = false;
    open_menu(true);
    menu_page = .ADMIN;
}

admin_page :: () {
    z := ui_scale();
    w := z*ADMIN_W;
    h := z*ADMIN_H;
    x := floor((screen_w - w)*0.5);
    y := floor((screen_h - h)*0.5);
    rect(0, 0, xx screen_w, xx screen_h, ink(0.04, 0.03, 0.09, 0.35));
    rect(x, y, w, h, PANEL);
    frame_rect(x, y, w, h, z, ink(0.98, 0.70, 0.38, 0.35));
    label("ADMIN", x + z*10, y + z*8, z*1.5, WARM);
    top := y + z*26;

    now := *client.now;
    if !now.players[admin_who].live  admin_who = client.id;
    admin_people(now, x + z*10, top, z*96, z);
    admin_things(x + z*118, top, z*168, z);
    admin_powers(now, x + z*118, top + z*112, z*168, z);
    admin_islands(x + z*298, top, z*132, z);
}

admin_ask :: (what: Admin_What, other := 0, item := 0, count := 0) {
    client_admin(.{what, xx admin_who, xx other, xx item, xx count});
}

admin_people :: (now: *World, x: float, y: float, w: float, z: float) {
    label(ifx admin_send then "Send them to..." else "Who", x, y, z*0.85, COLD);
    here := 0;
    for now.players  if it.live  here += 1;
    turn_admin_page(*admin_crowd, here, x, y, w, z);
    row := y + z*11;
    n := 0;
    for * p, i: now.players  if p.live {
        n += 1;
        if (n - 1)/ADMIN_ROWS != admin_crowd  continue;
        if menu_button(called(now, i), x, row, w, z*8, z*0.75, i == admin_who) {
            if admin_send && i != admin_who  admin_ask(.TO_PLAYER, other = i);
            else                             admin_who = i;
            admin_send = false;
        }
        row += z*9;
    }
}

// To the page before or after, where there is more than one
turn_admin_page :: (page: *int, count: int, x: float, y: float, w: float, z: float) {
    pages := max((count + ADMIN_ROWS - 1)/ADMIN_ROWS, 1);
    page.* = clamp(page.*, 0, pages - 1);
    if pages == 1  return;
    if menu_button("<", x + w - z*27, y - z*2, z*13, z*9, z*0.75)  page.* = (page.* + pages - 1) % pages;
    if menu_button(">", x + w - z*13, y - z*2, z*13, z*9, z*0.75)  page.* = (page.* + 1) % pages;
}

admin_things :: (x: float, y: float, w: float, z: float) {
    CELL :: 17;
    ROW  :: 9;
    label("Give", x, y, z*0.85, COLD);
    for many, i: int.[1, 10, 100]
        if menu_button(tprint("%", many), x + w - z*(29*(3 - i) - 3), y - z*2, z*26, z*11, z*0.75, admin_count == many)
            admin_count = many;
    over := -1;
    for 0..FIRST_PLAN-1 {
        cx := x + (it % ROW)*z*(CELL + 1);
        cy := y + z*12 + (it/ROW)*z*(CELL + 1);
        inside := pointer_x >= cx && pointer_x < cx + z*CELL && pointer_y >= cy && pointer_y < cy + z*CELL;
        rect(cx, cy, z*CELL, z*CELL, ifx inside then ink(0.45, 0.95, 0.92, 0.30) else ink(1, 1, 1, 0.10));
        draw_icon_in(it, cx + z*2, cy + z*2, z*(CELL - 4));
        if !inside  continue;
        over = it;
        if pressed_left { admin_ask(.GIVE, item = it, count = admin_count); noise_here(.CLICK); }
    }
    rows := (FIRST_PLAN + ROW - 1)/ROW;
    if over >= 0  label(stock_name(over), x, y + z*(14 + rows*(CELL + 1)), z*0.75, WHITE);
}

admin_powers :: (now: *World, x: float, y: float, w: float, z: float) {
    half := (w - z*4)*0.5;
    tall := z*13;
    line := z*16;
    p    := *now.players[admin_who];
    own  := admin_who == client.id;
    l, r := x, x + half + z*4;
    s := z*0.75;

    if menu_button("+50 knowledge",  l, y,          half, tall, s)           admin_ask(.KNOWLEDGE, count = 50);
    if menu_button("Open all parts", r, y,          half, tall, s)           admin_ask(.OPEN_PARTS);
    if menu_button("All blueprints", l, y + line,   half, tall, s)           admin_ask(.BLUEPRINTS);
    if menu_button("Heal",           r, y + line,   half, tall, s)           admin_ask(.HEAL);
    if menu_button("Noclip",         l, y + line*2, half, tall, s, p.ghost)  admin_ask(.GHOST);
    if menu_button("God mode",       r, y + line*2, half, tall, s, p.god)    admin_ask(.GOD);
    if menu_button("Ship to them",   l, y + line*3, half, tall, s)           admin_ask(.SHIP_HERE);
    if menu_button("Send to...",     r, y + line*3, half, tall, s, admin_send)  admin_send = !admin_send;
    if own  return;
    if menu_button("Go to them",     l, y + line*4, half, tall, s)
        client_admin(.{what = .TO_PLAYER, who = xx client.id, other = xx admin_who});
    if menu_button("Bring here",     r, y + line*4, half, tall, s)
        admin_ask(.TO_PLAYER, other = client.id);
}

admin_islands :: (x: float, y: float, w: float, z: float) {
    label("Send to an island", x, y, z*0.85, COLD);
    turn_admin_page(*admin_isles, ISLAND_NAMES.count, x, y, w, z);
    first := admin_isles*ADMIN_ROWS;
    for i: first..min(first + ADMIN_ROWS, ISLAND_NAMES.count) - 1
        if menu_button(ISLAND_NAMES[i], x, y + z*11 + (i - first)*z*9, w, z*8, z*0.7)  admin_ask(.TO_ISLAND, other = i);
}
