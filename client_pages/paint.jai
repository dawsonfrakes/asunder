//
// The flat picture on top: plain shapes, lettering, and pieces of the atlas in pictures.jai.
//

//
// The letters are Open Sans, packed as how far every spot is from an edge. data/letters.bin has how far the pen moves for each.
//

FIRST_LETTER :: 32;
LETTERS      :: 95;
EM           :: 44;
CELL         :: 64;
CELLS_ACROSS :: 16;
PEN_LEFT     :: 8;
PEN_BASE     :: 46;
CAPITAL      :: 0.714;    // how tall a capital is, in ems. A size of 1 makes it 7 pixels
LETTERS_TOP  :: 512;      // in the atlas

pen_moves: [LETTERS] float;    // in ems

letter_of :: (c: u8) -> int {
    return ifx c >= FIRST_LETTER && c < FIRST_LETTER + LETTERS then cast(int)c - FIRST_LETTER else 0;
}

paint: Mesh;    // x and y in pixels from the top left. n holds the place in the atlas

ink :: (r: float, g: float, b: float, a := 1.0) -> u32 { return tone(r, g, b, 1 - a); }

WHITE :: cast(u32)0xffd9_ebf7;    // ink(0.97, 0.92, 0.85)
DIM   :: cast(u32)0x99d9_ebf7;    // ink(0.97, 0.92, 0.85, 0.6)
WARM  :: cast(u32)0xff61_b3fa;    // ink(0.98, 0.70, 0.38)
COLD  :: cast(u32)0xffeb_f273;    // ink(0.45, 0.95, 0.92)
BAD   :: cast(u32)0xff4d_59ff;    // ink(1.00, 0.35, 0.30)
PANEL :: cast(u32)0xcc21_0d12;    // ink(0.07, 0.05, 0.13, 0.80)

// The corner of the atlas is white, so a place of 0 leaves the color alone.
flat_triangle :: (ax: float, ay: float, bx: float, by: float, cx: float, cy: float, c: u32) {
    put(*paint, .{ax, ay, 0}, c, 0);
    put(*paint, .{bx, by, 0}, c, 0);
    put(*paint, .{cx, cy, 0}, c, 0);
}

rect :: (x: float, y: float, w: float, h: float, c: u32) {
    flat_triangle(x, y, x + w, y,     x + w, y + h, c);
    flat_triangle(x, y, x + w, y + h, x,     y + h, c);
}

frame_rect :: (x: float, y: float, w: float, h: float, thick: float, c: u32) {
    rect(x, y, w, thick, c);
    rect(x, y + h - thick, w, thick, c);
    rect(x, y + thick, thick, h - thick*2, c);
    rect(x + w - thick, y + thick, thick, h - thick*2, c);
}

// A ring, or a disc if it starts at 0.
ring :: (x: float, y: float, from: float, to: float, c: u32) {
    SIDES :: 32;
    for 0..SIDES-1 {
        a := it*TAU/SIDES;
        b := (it + 1)*TAU/SIDES;
        ca, sa := cos(a), sin(a);
        cb, sb := cos(b), sin(b);
        flat_triangle(x + ca*from, y + sa*from, x + ca*to, y + sa*to, x + cb*to, y + sb*to, c);
        if from > 0 {
            flat_triangle(x + ca*from, y + sa*from, x + cb*to, y + sb*to, x + cb*from, y + sb*from,
                c);
        }
    }
}

em_of :: (size: float) -> float { return size*7/CAPITAL; }

wide_of :: (s: string, size: float) -> float {
    wide := 0.0;
    for s  wide += pen_moves[letter_of(it)];
    return wide*em_of(size);
}

// Letters are cut off above and below these, for text that scrolls.
text_from := -1.0e30;
text_to   :=  1.0e30;

// y is the top of the capitals. They stand on a whole row of pixels, which keeps them sharp.
text :: (s: string, x: float, y: float, size: float, c: u32) {
    em   := em_of(size);
    k    := em/EM;
    base := floor(y + 7*size + 0.5);
    pen  := x;
    high := CELL*k;
    from := base - PEN_BASE*k;
    cut_top := max(text_from - from, 0);
    cut_end := max(from + high - text_to, 0);
    if cut_top + cut_end >= high  return;
    for s {
        i := letter_of(it);
        if i {
            left := cast(float)((i % CELLS_ACROSS)*CELL);
            top  := cast(float)(LETTERS_TOP + (i/CELLS_ACROSS)*CELL);
            cell := Tile.{left/ATLAS_W, top/ATLAS_H, (left + CELL)/ATLAS_W, (top + CELL)/ATLAS_H};
            cell.v0 += cut_top/k/ATLAS_H;
            cell.v1 -= cut_end/k/ATLAS_H;
            picture(cell, pen - PEN_LEFT*k, from + cut_top, CELL*k, high - cut_top - cut_end,
                false, c);
        }
        pen += pen_moves[i]*em;
    }
}

label :: (s: string, x: float, y: float, size: float, c: u32) {
    text(s, x + size*0.6, y + size*0.6, size, ink(0.05, 0.03, 0.10, 0.6));
    text(s, x, y, size, c);
}

label_middle :: (s: string, x: float, y: float, size: float, c: u32) {
    label(s, x - wide_of(s, size)*0.5, y, size, c);
}

// Breaks a text at its spaces, to stay within a width.
label_lines :: (s: string, x: float, top: float, w: float, size: float, line: float, c: u32) -> float {
    rest := s;
    y := top;
    while rest {
        n := rest.count;
        wide  := 0.0;
        space := 0;
        for rest {
            if it == #char " "  space = it_index;
            wide += pen_moves[letter_of(it)]*em_of(size);
            if wide > w && space { n = space; break; }
        }
        label(part_of(rest, 0, n), x, y, size, c);
        while n < rest.count && rest[n] == #char " "  n += 1;
        rest = part_of(rest, n, rest.count - n);
        y += line;
    }
    return y;
}

part_of :: (s: string, from: int, count: int) -> string {
    r: string;
    r.data  = s.data + from;
    r.count = count;
    return r;
}

two_digits :: (n: int) -> string { return tprint(ifx n < 10 then "0%" else "%", n); }

one_digit :: (x: float) -> string {
    tenths := floor_int(abs(x)*10 + 0.5);
    return tprint(ifx x < 0 && tenths then "-%.%" else "%.%", tenths/10, tenths % 10);
}
