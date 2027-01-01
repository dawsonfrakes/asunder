//
// All that is heard. client_sound is called beside everything else, also while the gamemode still loads.
//

NOISE_HZ     :: 48000;
MOST_TAKES   :: 3;
NOISES       :: RULES.count;
BANK_SAMPLES :: 4439040;    // all of RULES together, as in data/noises.bin

bank_room:  [BANK_SAMPLES] s16;
bank_from:  [NOISES] [MOST_TAKES] int;
bank_long:  [NOISES] int;
bank_ready: bool;

music_volume  := 0.8;    // these are kept with the keys
sounds_volume := 1.0;

noises_open :: () {
    at := 0;
    for rule, k: RULES {
        bank_long[k] = cast(int)(rule.long*NOISE_HZ);
        for take: 0..rule.takes-1 { bank_from[k][take] = at; at += bank_long[k]; }
    }
    if at == BANK_SAMPLES  bank_ready = read_file(find_file("noises"), *bank_room, BANK_SAMPLES*2);
    else                   print("The table of noises has changed: % samples\n", at);
}

Noises :: struct {
    list: [SOUNDS_AT_ONCE] Playing;
    volume: float = 1;
}
noises: Noises;

//
// What a picture asks for goes through a ring. It is written first and counted then, so the mixer never finds half of it.
//

NEW_PICTURE :: -1;           // id of what comes before all that one picture asks for
ring_of_asks: [1024] Playing;
asks_in, asks_out: int;
noise_asks: [64] Playing;
noise_ask_count: int;
noise_dice: Dice;
mixer_dice := Dice.{99};

noise_ask :: (p: Playing) {
    if noise_ask_count == noise_asks.count  return;
    noise_asks[noise_ask_count] = p;
    noise_ask_count += 1;
}

// Once a picture
noises_send :: () {
    n := noise_ask_count;
    noise_ask_count = 0;
    if !bank_ready || asks_in - asks_out + n + 1 > ring_of_asks.count  return;
    ring_of_asks[asks_in & 1023] = .{id = NEW_PICTURE};
    for 0..n-1  ring_of_asks[(asks_in + 1 + it) & 1023] = noise_asks[it];
    noises.volume = sounds_volume;
    asks_in += n + 1;
}

noises_take :: () {
    until := asks_in;
    while asks_out < until {
        a := *ring_of_asks[asks_out & 1023];
        if a.id == NEW_PICTURE  { for * noises.list  if it.live && it.loop { it.to_l = 0; it.to_r = 0; } }
        else  noise_begin(a);
        asks_out += 1;
    }
}

noise_begin :: (a: *Playing) {
    slot: *Playing;
    if a.loop  for * noises.list  if it.live && it.loop && it.id == a.id  slot = it;
    if slot {
        slot.to_l = a.to_l;
        slot.to_r = a.to_r;
        slot.rate = a.rate;
        slot.dull = a.dull;
        return;
    }
    quietest := max(a.to_l, a.to_r);
    for * noises.list {
        if !it.live { slot = it; break; }
        if it.loop  continue;
        loud := max(it.l, it.r);
        if loud < quietest { quietest = loud; slot = it; }
    }
    if !slot  return;
    slot.* = a.*;
    slot.take = cast(int)(roll(*mixer_dice)*RULES[a.kind].takes);
    if a.loop  slot.at = roll(*mixer_dice)*bank_long[a.kind];
}

// The music comes in steps of its own.
music_left: [MUSIC_STEP*2] float;
music_used := MUSIC_STEP;

client_sound :: (out: [] Vector2) {
    sums: [1024*2] float;
    noises_take();
    noises_mix(sums.data, out.count);
    if music_on && (music.playing >= 0 || music.heard != music.asked)  for 0..out.count-1 {
        if music_used == MUSIC_STEP {
            for * music_left  it.* = 0;
            music_mix(music_left.data, MUSIC_STEP);
            music_used = 0;
        }
        sums[it*2]     += music_left[music_used*2];
        sums[it*2 + 1] += music_left[music_used*2 + 1];
        music_used += 1;
    }
    for * out  it.* = .{soften(sums[it_index*2])/32768, soften(sums[it_index*2 + 1])/32768};
}

music_on: bool;    // there is something to play

// While everything else loads, there is a piece already.
music_begin :: () {
    calm.in_menu = true;
    calm.turn    = xx random_int(0, 1000);
    music.volume = music_volume;
    hall_open();
    music_ask(piece_for(.MENU), 0.5);
    calm.last = music.ask;
    music_on = true;
}
