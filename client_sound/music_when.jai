//
// When the music plays. Once a frame the game listens for calm, and lets a long silence go by between
// two pieces. Danger ends a piece.
//

REST_FIRST  :: 25.0;     // seconds of calm before the first piece in a game
REST_LEAST  :: 120.0;    // between two pieces
REST_MOST   :: 300.0;
REST_MENU   :: 14.0;
CALM_AFTER  :: 20.0;     // danger counts for this long
FADE_DANGER :: 7.0;
FADE_LEAVE  :: 3.0;
FAST        :: 7.0;      // a ship that moves so is flying

Calm :: struct {
    rest:   float = 1.5;    // seconds of silence left
    danger: float;          // seconds that it still counts
    hp:     float;
    in_menu: bool = true;
    lifted: bool;           // a ship of ours has been up once
    last:   int = -1;
    turn:   u32;
}
calm: Calm;

music_ask :: (piece: int, fade: float) {
    music.ask  = piece;
    music.fade = fade;
    calm.turn += 1;
    music.variation = calm.turn % 3;
    music.asked += 1;
}

// One of this mood, and not the last one if there is another
piece_for :: (mood: Mood) -> int {
    found := -1;
    d := Dice.{mix32(calm.turn*31 + cast(u32)random_int(0, 1000000))};
    n := 0;
    for PIECES  if it.mood == mood && (it_index != calm.last || found < 0) {
        n += 1;
        if found == calm.last || roll(*d)*n < 1  found = it_index;
    }
    return found;
}

music_frame :: (now: *World, dt: float) {
    music.volume = music_volume;
    on := music.playing >= 0 || music.heard != music.asked;

    if at_menu != calm.in_menu {
        calm = .{in_menu = at_menu, last = calm.last, turn = calm.turn, lifted = calm.lifted};
        calm.rest = ifx at_menu then 1.5 else REST_FIRST;
        if on  music_ask(-1, FADE_LEAVE);
        return;
    }
    if music_volume <= 0 { if on && music.ask >= 0  music_ask(-1, 0.3); return; }

    want := Mood.MENU;
    if !at_menu {
        me := *now.players[client.id];
        if !me.live  return;
        up := me.ship && dot(now.ships[me.ship-1].vel, now.ships[me.ship-1].vel) > FAST*FAST;
        want = ifx up then .FLYING else ifx me.ship && !on_land_near(me, now) then .STILL else .ISLAND;

        // What is not calm: a wall, a wound, a shot, a long fall, being dead
        speed := vlen(player_speed(now, me));
        if weather_at(eye_at).deep > 0 || me.hp < calm.hp - 1 || !me.alive || me.heat > 0
            || (!me.ship && speed > 38)
                calm.danger = CALM_AFTER;
        calm.hp = me.hp;
        calm.danger = max(calm.danger - dt, 0.0);
        if calm.danger > 0 {
            if on && music.ask >= 0 {
                music_ask(-1, FADE_DANGER);
                calm.rest = REST_LEAST*0.5;
            }
            return;
        }

        // The first time that a ship of ours leaves the ground, the theme is played whole.
        if !calm.lifted && me.ship && me.helm && now.ships[me.helm-1].lift > 0.5
            && vlen(now.ships[me.helm-1].vel) > 1.5 {
                calm.lifted = true;
                want = .LIFT;
                calm.rest = 0;
                if on { music_ask(piece_for(.LIFT), 1.5); calm.last = music.ask; return; }
        }
    }

    if on  { calm.rest = ifx at_menu then REST_MENU else REST_LEAST + chance()*(REST_MOST - REST_LEAST); return; }
    calm.rest -= dt;
    if calm.rest > 0  return;
    piece := piece_for(want);
    calm.last = piece;
    music_ask(piece, 0.5);
}

on_land_near :: (me: *Player, now: *World) -> bool {
    p := player_place(now, me);
    for * land.shards  if vlen(it.center - p) < it.radius + 60  return true;
    return false;
}
