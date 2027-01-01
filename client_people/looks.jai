//
// What people wear. The four of people.bin share one skeleton, so any of their clothes fits any of
// their bodies: a person in borrowed clothes is drawn once for each of the four they take something
// from, showing only those parts. Everything else in one color can be dyed.
//
// An outfit is a few small numbers and travels as one u64. 0 means that nobody has chosen yet.
//

WAYFARER :: 0;    // the order in people.bin
WEAVER   :: 1;
HELMSMAN :: 2;
RUNNER   :: 3;

// What each vertex belongs to, the same as in tools/pack_people.jai.
Outfit_Part :: enum s16 {
    FACE; HAIR; BEARD; BRAID; WRAP; SCARF; SCARF_TAIL; CLOAK; CLASP; ARMS; TOP; UNDER; SASH; BUCKLE;
    SKIRT; LEGS; BOOTS;
}

Dye :: enum { SKIN; HAIR; HEAD; SHOULDERS; TOP; SASH; SKIRT; LEGS; BOOTS; }

Outfit :: struct {
    body, head, shoulders, torso, skirt: int;    // which of HEADS, SHOULDERS, TORSOS and SKIRTS
    dyes: [DYES] int;                            // 0: as it was made
}

DYES :: 9;

BODIES    :: string.["Wayfarer", "Weaver", "Helmsman", "Runner"];
HEADS     :: string.["Bare", "Scarf", "Wrap"];
SHOULDERS :: string.["Bare", "Cloak", "Mantle", "Shawl"];
TORSOS    :: string.["Tunic", "Vest", "Shirt", "Jerkin"];
SKIRTS    :: string.["Kilt", "Robe", "Coat", "Apron"];

// Whose it is, for HEADS and SHOULDERS. The others are in the order of the people.
HEAD_FROM     :: int.[-1, RUNNER, WEAVER];
SHOULDER_FROM :: int.[-1, WAYFARER, HELMSMAN, RUNNER];

// The way each of the four was made
AS_MADE :: Outfit.[
    .{body = WAYFARER, head = 0, shoulders = 1, torso = 0, skirt = 0},
    .{body = WEAVER,   head = 2, shoulders = 0, torso = 1, skirt = 1},
    .{body = HELMSMAN, head = 0, shoulders = 2, torso = 2, skirt = 2},
    .{body = RUNNER,   head = 1, shoulders = 3, torso = 3, skirt = 3},
];

Shade :: struct { r, g, b: u8; }

CLOTH_SHADES :: Shade.[
    .{236, 228, 212}, .{212, 187, 146}, .{190, 160, 112}, .{212, 160, 50},  .{181, 119, 35},
    .{176, 92, 40},   .{144, 46, 35},   .{98, 32, 44},    .{160, 84, 88}, .{79, 55, 86},
    .{86, 68, 116},  .{40, 51, 76},    .{52, 92, 134},   .{118, 158, 186}, .{21, 87, 90},
    .{104, 152, 128}, .{44, 78, 52},    .{104, 106, 50},  .{124, 75, 44},   .{69, 47, 42},
    .{88, 94, 102},   .{142, 142, 140}, .{34, 32, 38},
];

SKIN_SHADES :: Shade.[
    .{226, 174, 132}, .{212, 155, 103}, .{193, 134, 94}, .{180, 116, 76}, .{150, 98, 68},
    .{114, 79, 65},   .{88, 58, 48},    .{66, 44, 38},
];

HAIR_SHADES :: Shade.[
    .{28, 24, 27},    .{64, 41, 37},    .{98, 58, 38},    .{135, 67, 43}, .{176, 92, 44},
    .{196, 156, 92},  .{222, 204, 164}, .{133, 134, 135}, .{214, 212, 206}, .{30, 96, 100},
    .{96, 56, 104},
];

shades_for :: (dye: int) -> [] Shade {
    if dye == xx Dye.SKIN  return SKIN_SHADES;
    if dye == xx Dye.HAIR  return HAIR_SHADES;
    return CLOTH_SHADES;
}

//
// As a number
//

CHOSEN :: 1 << 62;

pack_outfit :: (l: Outfit) -> u64 {
    v, at: u64;
    put :: (v: *u64, at: *u64, n: int, bits: u64) { v.* |= (cast(u64)n) << at.*; at.* += bits; }
    put(*v, *at, l.body, 2);
    put(*v, *at, l.head, 2);
    put(*v, *at, l.shoulders, 2);
    put(*v, *at, l.torso, 2);
    put(*v, *at, l.skirt, 2);
    for l.dyes  put(*v, *at, it, ifx it_index < 2 then cast(u64)4 else 5);
    return v | CHOSEN;
}

// Whatever the number is, the look can be worn: it may come from anybody.
read_outfit :: (v: u64, slot: int) -> Outfit {
    if !(v & CHOSEN)  return AS_MADE[slot % AS_MADE.count];
    l: Outfit;
    at: u64;
    take :: (v: u64, at: *u64, bits: u64, count: int) -> int {
        n := cast(int)((v >> at.*) & ((cast(u64)1 << bits) - 1));
        at.* += bits;
        return ifx n < count then n else 0;
    }
    l.body      = take(v, *at, 2, BODIES.count);
    l.head      = take(v, *at, 2, HEADS.count);
    l.shoulders = take(v, *at, 2, SHOULDERS.count);
    l.torso     = take(v, *at, 2, TORSOS.count);
    l.skirt     = take(v, *at, 2, SKIRTS.count);
    for * l.dyes  it.* = take(v, *at, ifx it_index < 2 then cast(u64)4 else 5, shades_for(it_index).count + 1);
    return l;
}

look_of :: (p: *Player, i: int) -> Outfit {
    return read_outfit(ifx i == client.id then my_look else p.look, i);
}

//
// Drawing it
//

// Does somebody who looks like this show this part of this one of the four?
shows :: (l: *Outfit, who: int, part: Outfit_Part) -> bool {
    wrapped := l.head == 2;
    if part == {
        case .FACE;       return who == l.body;
        case .BEARD;      return who == l.body;
        case .BRAID;      return who == l.body;
        case .LEGS;       return who == l.body;
        case .BOOTS;      return who == l.body;
        case .HAIR;       return who == ifx wrapped then WEAVER else l.body;    // cut to fit it
        case .WRAP;       return who == WEAVER && wrapped;
        case .SCARF;      return who == RUNNER && l.head == 1;
        case .SCARF_TAIL; return who == RUNNER && l.head == 1;
        case .CLOAK;      return who == SHOULDER_FROM[l.shoulders];
        case .CLASP;      return who == SHOULDER_FROM[l.shoulders];
        case .ARMS;       return who == l.torso;
        case .TOP;        return who == l.torso && !lends_shirt(l);
        case .UNDER;      return who == WEAVER && (l.torso == WEAVER || lends_shirt(l));
        case .SASH;       return who == l.torso;
        case .BUCKLE;     return who == l.torso;
        case .SKIRT;      return who == l.skirt;
    }
    return false;
}

// The runner's top ends under her shawl. Without that, the weaver's shirt takes its place.
lends_shirt :: (l: *Outfit) -> bool { return l.torso == RUNNER && SHOULDER_FROM[l.shoulders] != RUNNER; }

shows_any :: (l: *Outfit, who: int) -> bool {
    return (who == WEAVER && lends_shirt(l)) || who == l.body || who == l.torso || who == l.skirt || who == HEAD_FROM[l.head]
        || who == SHOULDER_FROM[l.shoulders];
}

DYE_OF :: int.[-1, 1, 1, 1, 2, 2, 2, 3, -1, -1, 4, -1, 5, -1, 6, 7, 8];    // for each part

// For each part: what its color is multiplied by, or its dye (see dyed), then 0 if it is hidden, or 1 and its spare room.
// The first is for bare skin, wherever that is.
write_tints :: (to: *Vector4, l: *Outfit, who: int) {
    kit := *people[who];
    skin := people[l.body].skin;
    if l.dyes[Dye.SKIN]  skin = light_of(SKIN_SHADES[l.dyes[Dye.SKIN] - 1]);
    to[0] = share(skin, kit.skin);
    for 0..PART_KINDS-1 {
        tint := Vector4.{1, 1, 1, 0};
        dye  := DYE_OF[it];
        if it == xx Outfit_Part.UNDER && lends_shirt(l)  dye = xx Dye.TOP;
        if dye >= 0 {
            if l.dyes[dye]  tint = dyed(light_of(shades_for(dye)[l.dyes[dye] - 1]), kit.color[it]);
            else if dye == xx Dye.HAIR && who != l.body
                tint = dyed(people[l.body].color[Outfit_Part.HAIR], kit.color[it]);
        }
        tint.w = ifx shows(l, who, xx it) then 1 + spare_room(l, xx it) else 0.0;
        to[1 + it] = tint;
    }
}

// Clothes that were not cut for what is under them are worn a little wider, in meters.
spare_room :: (l: *Outfit, part: Outfit_Part) -> float {
    if part == {
        case .CLOAK;  return ifx SHOULDER_FROM[l.shoulders] != l.torso then 0.022 else 0.0;
        case .CLASP;  return ifx SHOULDER_FROM[l.shoulders] != l.torso then 0.022 else 0.0;
        case .SCARF;  return ifx l.body != RUNNER then 0.010 else 0.0;
        case .SASH;   return ifx l.skirt != l.torso || l.skirt != l.body then 0.034 else 0.0;
        case .BUCKLE; return ifx l.skirt != l.torso || l.skirt != l.body then 0.034 else 0.0;
        case .SKIRT;  return ifx l.skirt != l.body then 0.022 else 0.0;
    }
    return 0;
}

light_of :: (s: Shade) -> Vector4 {
    return .{pow(s.r/255.0, 2.2), pow(s.g/255.0, 2.2), pow(s.b/255.0, 2.2), 1};
}

// A dye takes the place of the paint's own hue, and keeps only some of its light and dark, so that one
// dye looks the same on everything. Below zero, which tells person_fragment to do that.
dyed :: (dye: Vector4, paint: Vector4) -> Vector4 {
    k := -1/sqrt(max(paint.x*0.2126 + paint.y*0.7152 + paint.z*0.0722, 0.002));
    return .{dye.x*k, dye.y*k, dye.z*k, 0};
}

share :: (a: Vector4, b: Vector4) -> Vector4 {
    return .{a.x/max(b.x, 0.002), a.y/max(b.y, 0.002), a.z/max(b.z, 0.002), 0};
}

// The size of each head, for what is worn on it
Skull :: struct { mid: V3; wide: float; }
skulls: [8] Skull;

measure_heads :: () {
    for * kit, who: people {
        l := *kit.lods[2];
        low, high := V3.{9, 9, 9}, V3.{-9, -9, -9};
        for l.vertices..l.vertices + l.vertex_count - 1 {
            v := *person_vertices[it];
            if (v.at[1] >> 16) != xx Outfit_Part.FACE || (v.bones & 255) != HEAD  continue;
            half :: (n: u32) -> float { return cast(float)(ifx n > 32767 then cast(int)n - 65536 else cast(int)n)*(1.28/32767); }
            p := V3.{half(v.at[0] & 0xffff), half(v.at[0] >> 16), half(v.at[1] & 0xffff)};
            low  = .{min(low.x, p.x),  min(low.y, p.y),  min(low.z, p.z)};
            high = .{max(high.x, p.x), max(high.y, p.y), max(high.z, p.z)};
        }
        skulls[who] = .{(low + high)*0.5, vlen(high - low)};
    }
}

// The bones of a person, moved to where the clothes of another expect them. Each piece goes with
// its bone, so clothes come out as long as the arms and legs in them.
borrow_bones :: (to: *Vector4, from: *Vector4, body: int, who: int) {
    if body == who { memcpy(to, from, BONES*48); return; }
    mine  := people[body].rest;
    their := people[who].rest;
    for bone: 0..BONES-1 {
        b := bone;    // clothes start from what they are sewn to
        if bone >= COAT && bone < TAIL                                 b = PELVIS;
        else if bone >= TAIL && bone < SCARF                           b = NECK;
        else if (bone >= CAPE && bone < COAT) || bone >= SCARF         b = CHEST;
        a := V3.{mine[b].x,  mine[b].y,  mine[b].z};
        c := V3.{their[b].x, their[b].y, their[b].z};
        size := 1.0;
        if bone == HEAD {
            size = skulls[body].wide/skulls[who].wide;
            a = skulls[body].mid;
            c = skulls[who].mid;
        }
        for 0..2 {
            r := from[b*3 + it];
            move := r.x*(a.x - c.x*size) + r.y*(a.y - c.y*size) + r.z*(a.z - c.z*size);
            to[bone*3 + it] = .{r.x*size, r.y*size, r.z*size, r.w + move};
        }
    }
}
