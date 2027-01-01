//
// Pictures of materials, goods, ship parts and tools for the inventory. They are the files of
// models/icons, painted by Astra. tools/pack_icons.jai lays them out in one atlas and packs it into
// data/icons.bin, which is part of the program.
//

ATLAS_W :: 1024;
ATLAS_H :: 2688;     // the letters take rows 4 to 7: paint.jai
TILE    :: 128;      // one square of the inventory

// The shader tells letters from pictures by where they lie. With another height it takes the digits for
// pictures, and they come out grey and blurred.

// Where a picture lies, in tiles. Materials are two wide.
material_tile :: (stuff: int) -> x: int, y: int, wide: int {
    if stuff >= CLOTH + 4  return stuff - CLOTH - 4, 8, 1;    // beneath the letters
    if stuff >= CLOTH      return 4 + stuff - CLOTH, 3, 1;    // after the tools
    return (stuff % 4)*2, ifx stuff < 8 then stuff/4 else 15 + stuff/4, 2;    // and from row 17
}
part_tile :: (kind: Part_Kind, design := 0) -> x: int, y: int {
    if kind == .ANCHOR  return 6, 8;
    if kind == .TANK    return 4, 16;
    if kind == .SAIL    return 5, 16;
    if kind == .STATION  return 6, 16;
    if !is_designed(kind)  return cast(int)kind - 1, 2;
    n := (cast(int)kind - cast(int)FIRST_DESIGNED)*DESIGNS + design;    // from row 9 to the middle of 16
    return n % 8, 9 + n/8;
}
PLAN_TILE :: 5;    // a blank blueprint, in row 8
tool_tile     :: (tool: int)  -> x: int, y: int { return ifx tool == xx Tool.REPAIR then 3 else tool - 1, 3; }
BELT_TILE :: 7;    // in row 8

Tile :: struct { u0, v0, u1, v1: float; }

tile_place :: (x: int, y: int, wide: int) -> Tile {
    k :: cast(float)TILE;
    in :: 5.0;    // clear of the neighbours, and of the white corner in the first tile
    return .{(x*k + in)/ATLAS_W, (y*k + in)/ATLAS_H, ((x + wide)*k - in)/ATLAS_W,
        ((y + 1)*k - in)/ATLAS_H};
}

// Which paint of a picture gives way to the color of the material: the planks, the iron, or all that is
// warm, brass too. The shader reads it from the third number of a place, which nothing else needs.
Repaint :: enum { NONE; PLANKS; IRON; WARM; }

pack_place :: (u: float, v: float) -> u32 {
    across := cast(u32)(u*65535 + 0.5);
    down   := cast(u32)(v*65535 + 0.5);
    return across | (down << 16);
}

dye_of :: (kind: Part_Kind) -> Repaint {
    if kind == {
        case .NONE;   return .NONE;
        case .YARD;   return .NONE;
        case .STATION; return .NONE;
        case .WALL;   return .PLANKS;
        case .HELM;   return .PLANKS;
        case .CORE;   return .IRON;
        case .ENGINE; return .IRON;
        case .CANNON; return .IRON;
        case .ANCHOR; return .IRON;
        case .TANK;   return .IRON;
        case .CHEST;  return .PLANKS;
        case .WING;   return .PLANKS;
        case .SAIL;   return .PLANKS;
    }
    return .NONE;
}

// turned: a quarter turn, for a stack that stands up
picture :: (p: Tile, x: float, y: float, w: float, h: float, turned := false,
    c := cast(u32)0xffff_ffff, dye := Repaint.NONE) {
    what := cast(float)cast(int)dye;
    a, b := pack_place(p.u0, p.v0), pack_place(p.u1, p.v0);
    c0, d := pack_place(p.u1, p.v1), pack_place(p.u0, p.v1);
    if turned  a, b, c0, d = d, a, b, c0;
    put(*paint, .{x,     y,     what}, c, a);
    put(*paint, .{x + w, y,     what}, c, b);
    put(*paint, .{x + w, y + h, what}, c, c0);
    put(*paint, .{x,     y,     what}, c, a);
    put(*paint, .{x + w, y + h, what}, c, c0);
    put(*paint, .{x,     y + h, what}, c, d);
}

