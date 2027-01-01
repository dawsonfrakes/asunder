//
// Everything drawn flat over the world. In play that is the
// crosshair, health and the belt, and what the scanner found.
//

HULL_NOTE :: 2.0;     // seconds that one is told to design a hull first
lacks_hull: float;

grip_ring, grip_ring_speed: float;    // springs to 1 where the rope would hold

// The name of a region, for a few seconds after one comes into it
REGION_SHOWS :: 5.0;
region_last := -1;
region_time: float;

draw_region :: (me: *Player, dt: float) {
    here := region_at(player_place(*client.now, me));
    if here != region_last { region_last = here; region_time = 0; }
    region_time += dt;
    if region_time > REGION_SHOWS  return;
    k := smooth01(region_time)*smooth01(REGION_SHOWS - region_time);
    z := ui_scale();
    label_middle(REGIONS[here].name, screen_w*0.5, screen_h*0.16, z*2.2, ink(0.98, 0.93, 0.84, k));
}

draw_screen :: (dt: float) {
    me := *client.now.players[client.id];

    if !me.alive   death_screen();
    else if designing {
        design_panel();
    }
    else if pack_open { inventory(); health_bar(*client.now.players[client.id], dt); }
    else if !menu_open {
        draw_names(*client.now);
        draw_region(me, dt);
        x := screen_w*0.5 + cur_x;
        y := screen_h*0.5 + cur_y;
        if !emoting  crosshair(x, y, ui_scale()*0.5);
        done := work_done(me);
        if done > 0 {
            z := ui_scale();
            ring_part(x, y, z*5.2, z*7.0, done, ink(0.05, 0.03, 0.10, 0.45));
            ring_part(x, y, z*5.5, z*6.7, done, WARM);
        }
        draw_card(*client.now, x, y);
        grow_note(me, x, y);
        lacks_hull = ifx building && spot.why == NEEDS_HULL then lacks_hull + dt else 0.0;
        if building && !spot.ok && spot.why && lacks_hull < HULL_NOTE
            label_middle(spot.why, x, y + ui_scale()*14, ui_scale()*0.8, WHITE);
        belt(me, dt);
        emote_frame(me);
        draw_emote_wheel();
    }

    if menu_open  menu();
    draw_hover();
}

// While the use key is held on something that could grow: what it would take
grow_note :: (me: *Player, x: float, y: float) {
    if use_now.kind != .TANK && use_now.kind != .CORE  return;
    if !is_held(.USE) || me.work > 1  return;
    why := grow_why(*client.now, client.id, use_now);
    if why  label_middle(why, x, y + ui_scale()*14, ui_scale()*0.85, WHITE);
}

death_words :: (w: *World, p: *Player) -> string {
    own := p.killer == client.id + 1;
    if p.killer && !own {
        who := called(w, p.killer - 1);
        if p.death == {
            case .SHOT;   return tprint("% shot you", who);
            case .CANNON; return tprint("The cannon of % got you", who);
            case .BLAST;  return tprint("% blew you up", who);
            case .FALL;   return tprint("% sent you falling", who);
            case .STORM;  return tprint("% sent you into the storm", who);
            case .BEE;    #through;    // these come from nobody
            case .MANTA;
        }
    }
    if p.death == {
        case .STORM;  return "The storm took you";
        case .FALL;   return "The fall killed you";
        case .BLAST;  return ifx own then "Your own explosive killed you" else "An explosion killed you";
        case .BEE;    return "The bees killed you";
        case .MANTA;  return "A sky manta killed you";
        case .SHOT;   #through;
        case .CANNON; return "A shot killed you";
    }
    return "";
}

death_screen :: () {
    z := ui_scale();
    x := screen_w*0.5;
    y := screen_h*0.4;
    label_middle(death_words(*client.now, *client.now.players[client.id]), x, y, z*3, BAD);
    label_middle(tprint("% to return", key_name(keys[Action.RESPAWN])), x, y + z*32, z*1.5, WHITE);
}

// The dot turns red at a cannon without cannonballs.
dot_color :: () -> u32 {
    me := *client.now.players[client.id];
    if me.gun && !me.stock[CANNONBALLS]  return BAD;    // nothing to fire
    if use_now.kind != .NONE  return COLD;    // the use key does something here
    return ink(1, 1, 1);
}

// A dot, and a ring that springs out where the rope would hold.
crosshair :: (x: float, y: float, z: float) {
    ring(x, y, 0, z*2.4, ink(0.05, 0.03, 0.10, 0.45));
    ring(x, y, 0, z*1.6, dot_color());
    if grip_ring < 0.03  return;
    r := z*7.5*grip_ring;
    k := clamp01(grip_ring);
    ring(x, y, r - z*1.1,  r + z*1.1,  ink(0.05, 0.03, 0.10, 0.40*k));
    ring(x, y, r - z*0.55, r + z*0.55, ink(1, 1, 1, k));
}

