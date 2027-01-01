//
// What whoever runs the server may do to the world and the people in it. The menu is in admin_menu.jai.
// Every order comes with a key that the server made up for its own host, so nobody else can give one.
//

Admin_What :: enum u8 {
    NONE;
    GIVE;          // item, count
    KNOWLEDGE;     // count
    OPEN_PARTS;    // every kind of part
    BLUEPRINTS;    // every design
    TO_ISLAND;     // other: which
    TO_PLAYER;     // other: to whom
    SHIP_HERE;     // their ship comes to them
    GHOST;         // on or off: flies through everything
    GOD;           // on or off: cannot be hurt
    HEAL;
}

Admin_Ask :: struct {
    what:  Admin_What;
    who:   u8;       // the player it is done to
    other: u8;
    item:  u8;
    count: s16;
}

GHOST_SPEED :: 14.0;    // metres a second
GHOST_FAST  :: 90.0;    // with the key to run

do_admin :: (w: *World, ask: Admin_Ask) {
    if ask.who >= MOST_PLAYERS  return;
    p := *w.players[ask.who];
    if !p.live || !p.alive  return;

    if ask.what == {
        case .GIVE;
            if ask.item < FIRST_PLAN && ask.count > 0  give(p, ask.item, ask.count);
        case .KNOWLEDGE;
            p.knowledge = xx clamp(cast(int)p.knowledge + ask.count, 0, 30000);
        case .OPEN_PARTS;
            p.opened = ALL_OPEN;
        case .BLUEPRINTS;
            for 0..PLANS-1  p.plans |= cast(u64)1 << cast(u64)it;
        case .TO_ISLAND;
            if ask.other >= SHARDS  return;
            at := open_ground(ask.other);
            for * land.towers  if it.shard == ask.other  at = tower_stand(it, ask.who);
            put_person(w, p, at);
        case .TO_PLAYER;
            if ask.other >= MOST_PLAYERS || ask.other == ask.who  return;
            q := *w.players[ask.other];
            if !q.live || !q.alive  return;
            put_person(w, p, player_place(w, q));
            p.ship = q.ship;
            p.pos  = q.pos + .{0.8, 0.3, 0};
        case .SHIP_HERE;
            k := owned_ship(w, ask.who);
            if k < 0 || p.ship == k + 1  return;
            s := *w.ships[k];
            s.dock  = false;
            s.berth = 0;
            s.vel  = .{};
            s.spin = .{};
            s.pos  = player_place(w, p) + look(p.yaw, 0)*(s.reach + 5) + .{0, s.reach*0.5 + 4, 0};
            for 1..60 {    // clear of the hillside
                if land_probe(*land, s.pos) > s.reach  break;
                s.pos.y += 2;
            }
        case .GHOST;
            p.ghost = !p.ghost;
            p.vel   = .{};
        case .GOD;
            p.god = !p.god;
        case .HEAL;
            p.hp = 100;
            get_up(p);
    }
}

put_person :: (w: *World, p: *Player, at: Vector3) {
    leave_helm(w, p);
    rope_drop(p);
    get_up(p);
    p.gun   = 0;
    p.chest = 0;
    p.ship  = 0;
    p.pos   = at;
    p.vel   = .{};
    p.glide = false;
    p.climb = false;
}

// Straight through rock and wood, to wherever one looks
ghost_move :: (w: *World, p: *Player, in: Input) {
    if p.helm || p.gun || p.ship  put_person(w, p, player_place(w, p));
    if p.hook != .NONE  rope_drop(p);
    p.limp  = 0;
    p.loose = false;
    p.glide = false;
    p.climb = false;
    p.low   = false;
    p.grounded = false;
    p.air  = 0;
    p.face = p.yaw;
    wish := look(p.yaw, p.pitch)*(in.forward/127.0) + Vector3.{cos(p.yaw), 0, sin(p.yaw)}*(in.side/127.0);
    if in.buttons & .JUMP  wish.y += 1;
    if in.buttons & .SINK  wish.y -= 1;
    l := vlen(wish);
    if l > 1  wish *= 1/l;
    p.vel  = wish*(ifx in.buttons & .SPRINT then GHOST_FAST else GHOST_SPEED);
    p.pos += p.vel*DT;
}
