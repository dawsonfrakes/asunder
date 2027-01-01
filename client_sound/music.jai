//
// Whoever plays the score. client_sound calls music_mix for every block of sound.
//

LAST_NOTES        :: 9.0;      // seconds for the last notes and the hall
MUSIC_LOUD  :: 0.80;     // over everything: it stays behind the game

Music :: struct {
    // set by the game
    ask:       int = -1;    // a piece, or none
    variation: int;
    asked:     u32;         // counts, so that the same may be asked for twice
    fade:      float;       // seconds to take for leaving the one before
    volume:    float;

    // set by the thread
    playing: int = -1;
    heard:   u32;           // the last `asked` it saw
}
music: Music;


Cursor :: struct {
    rest: string;
    next: float;         // in beats, of the section
    long: float = 1;     // the last length
}

Late_Note :: struct { wait: float; kind: Instrument; pitch, loud, long, pan: float; }

Hand :: struct {         // whoever holds the score
    piece: int = -1;
    variation, place: int;
    beat, long: float;
    lines: [8] Cursor;
    tail:  float;
    gain:  float;
    leaving: float;      // seconds of a fade, or 0
    late:  [16] Late_Note;
    late_count: int;
}

synth: Synth;
hand:  Hand;

//
// Reading the score
//

pitch_of :: (s: string) -> float {
    if s.count < 2  return 0;
    STEPS :: int.[9, 11, 0, 2, 4, 5, 7];    // from A
    p := STEPS[clamp(cast(int)s[0] - #char "A", 0, 6)];
    at := 1;
    if s[1] == #char "#" { p += 1; at = 2; }
    if s[1] == #char "b" { p -= 1; at = 2; }
    if at >= s.count  return 0;
    return xx (p + 12*(cast(int)s[at] - #char "0" + 1));
}

// The next word of a line, its length, and whether there was one
next_word :: (c: *Cursor) -> word: string, yes: bool {
    while c.rest && (c.rest[0] == #char " " || c.rest[0] == #char "|")  advance(*c.rest);
    if !c.rest  return "", false;
    n := 0;
    while n < c.rest.count && c.rest[n] != #char " "  n += 1;
    word := c.rest;
    word.count = n;
    advance(*c.rest, n);
    for 0..word.count-1  if word[it] == #char "/" {
        long := word;
        advance(*long, it + 1);
        word.count = it;
        c.long = read_length(long);
        break;
    }
    return word, true;
}

read_length :: (s: string) -> float {
    v, part := 0.0, 0.0;
    for 0..s.count-1 {
        if s[it] == #char "." { part = 0.1; continue; }
        digit := cast(float)(cast(int)s[it] - #char "0");
        if part  { v += digit*part; part *= 0.1; }
        else     v = v*10 + digit;
    }
    return v;
}

section_length :: (piece: *Piece, section: int) -> float {
    for piece.lines  if it.text[section] {
        c := Cursor.{rest = it.text[section]};
        sum := 0.0;
        while true {
            word, yes := next_word(*c);
            if !yes  return sum;
            sum += c.long;
        }
    }
    return 0;
}

//
// Playing
//

piece_start :: (h: *Hand, y: *Synth, piece: int, variation: int) {
    h.* = .{piece = piece, variation = variation, gain = 1};
    p := *PIECES[piece];
    y.echo_wait = min(cast(int)(p.echo*60/p.speed*MUSIC_HZ), ECHO_ROOM - 1);
    section_start(h);
}

section_start :: (h: *Hand) {
    p := *PIECES[h.piece];
    order := p.order[h.variation];
    if h.place >= order.count { h.tail = LAST_NOTES; h.long = 0; return; }
    section := cast(int)order[h.place];
    h.long = section_length(p, section);
    for p.lines {
        plays := it.in & cast(u8)(1 << h.variation);
        h.lines[it_index] = .{rest = ifx plays then it.text[section] else ""};
    }
}

hand_step :: (h: *Hand, y: *Synth) {
    if h.piece < 0  return;
    step := MUSIC_STEP/MUSIC_HZ;

    i := 0;
    while i < h.late_count {
        l := *h.late[i];
        l.wait -= step;
        if l.wait > 0 { i += 1; continue; }
        note_start(y, l.kind, l.pitch, l.loud, l.long, l.pan);
        h.late_count -= 1;
        l.* = h.late[h.late_count];
    }

    if h.tail > 0 {
        h.tail -= step;
        if h.tail <= 0  h.piece = -1;
        return;
    }

    p := *PIECES[h.piece];
    seconds := 60/p.speed;                                     // for a beat
    pull := 1 + 0.035*sin(TAU*h.beat/16);                      // nobody plays like a clock
    last := h.place == p.order[h.variation].count - 1;
    if last  pull *= 1 - 0.18*smooth01(h.beat/max(h.long, 1.0));    // slower to the end
    h.beat += step/seconds*pull;

    for * line: p.lines {
        c := *h.lines[it_index];
        while c.next <= h.beat {
            word, yes := next_word(c);
            if !yes  break;
            play_word(h, y, line, word, c.long, seconds, p.key[h.variation]);
            c.next += c.long;
        }
    }
    if h.beat >= h.long {
        h.beat -= h.long;
        h.place += 1;
        section_start(h);
    }
}

play_word :: (h: *Hand, y: *Synth, line: *Line, word: string, long: float, beat: float, key: s8) {
    if word[0] == #char "-"  return;
    d := *y.dice;
    rest := word;
    if word[word.count-1] == #char "~" {
        if roll(d) < 0.45  return;
        rest.count -= 1;
    }
    n := 0;
    rolled := 0.0;
    while rest {
        k := 0;
        while k < rest.count && rest[k] != #char "+" && rest[k] != #char ","  k += 1;
        name := rest;
        name.count = k;
        spread := k < rest.count && rest[k] == #char ",";
        advance(*rest, min(k + 1, rest.count));

        pitch := pitch_of(name) + key;
        loud  := line.loud*PIECES[h.piece].loud*between(d, 0.86, 1.10)
            *(1 - 0.35*clamp01((46 - pitch)/16));    // the deepest strings held back
        pan   := clampf(line.pan + (pitch - 60)*0.006, -1, 1);
        wait  := rolled + between(d, 0, 0.016);
        if line.kind == .PAD  wait = n*0.09;
        if h.late_count < h.late.count {
            h.late[h.late_count] = .{wait, line.kind, pitch, loud, (long + line.ring)*beat, pan};
            h.late_count += 1;
        }
        if spread  rolled += between(d, 0.05, 0.10);
        n += 1;
    }
}

// Adds one block to `sums`.
music_mix :: (sums: *float, frames: int) {
    h := *hand;
    if music.heard != music.asked {
        if h.piece < 0 {
            music.heard = music.asked;
            if music.ask >= 0  piece_start(h, *synth, music.ask, music.variation);
        } else if !h.leaving  h.leaving = max(music.fade, 0.05);
    }

    done := 0;
    while done < frames {
        hand_step(h, *synth);
        block: [MUSIC_STEP*2] float = ---;
        air := ifx h.piece < 0 then 0.0 else ifx h.tail > 0 then h.tail/LAST_NOTES
            else min(1.0, h.place + h.beat*0.2);
        synth_step(*synth, block.data, air);
        if h.leaving {
            h.gain -= MUSIC_STEP/MUSIC_HZ/h.leaving;
            if h.gain <= 0 {
                h.piece = -1;
                for * synth.notes  it.live = false;
                memset(*synth.hall, 0, size_of(type_of(synth.hall)));
                memset(*synth.echo_l, 0, size_of(type_of(synth.echo_l)));
                memset(*synth.echo_r, 0, size_of(type_of(synth.echo_r)));
                memset(*synth.smear, 0, size_of(type_of(synth.smear)));
                for * synth.hall_low  it.* = 0;
                h.gain = 0;
                h.leaving = 0;
            }
        }
        g := h.gain*h.gain*music.volume*MUSIC_LOUD*32767;
        for block  sums[done*2 + it_index] += it*g;
        done += MUSIC_STEP;
    }
    music.playing = h.piece;
}

advance :: (s: *string, by := 1) {
    s.data  += by;
    s.count -= by;
}
