//
// The map of the sky. Its regions are of four tiers, and a wall of weather stands on every border:
// wind before the second tier, storm before the third, sand before the fourth. The higher tier of
// the two decides, so a bold crew can go from the second straight into the fourth. Between two of
// the same tier there is only wind.
//
// A wall blows outward from its middle. Whoever lacks the engines for it is thrown back to where
// they came from, and whoever gets past the middle is thrown out on the far side.
//

Region_Of_Sky :: struct {
    x, z: float;    // in units of MAP_UNIT. North is -z
    tier: int;      // from 0. ZONES in loot.jai has their names
    shards: int;
    look: Look_Of_Land;    // of most of its islands
    name: string;
}

MAP_UNIT :: 1320.0;

// Every place in the sky belongs to the nearest of these. The first is home.
REGIONS :: Region_Of_Sky.[
    .{ 0.00,  0.00, 0, 8, .MEADOW, "The Leas"},
    // The first ring
    .{-1.49, -0.13, 0, 6, .GOLD,   "Westering"},
    .{-0.55, -1.51, 1, 8, .HEATH,  "Heatherfold"},
    .{ 0.93, -1.22, 1, 6, .MOSS,   "Greenmantle"},
    .{ 1.59,  0.24, 0, 6, .MEADOW, "The Skylarks"},
    .{ 0.61,  1.31, 1, 8, .AUTUMN, "Russet Reach"},
    .{-0.91,  1.41, 1, 6, .GOLD,   "The Barleys"},
    // The second
    .{-2.86, -1.01, 1, 6, .MOSS,   "Fernhold"},
    .{-1.76, -2.31, 2, 8, .DUSK,   "The Vespers"},
    .{ 0.31, -2.95, 1, 6, .PALE,   "Hoarmark"},
    .{ 1.94, -2.53, 2, 6, .HEATH,  "Mourning Moor"},
    .{ 2.85, -0.76, 2, 8, .AUTUMN, "Emberwold"},
    .{ 2.90,  0.83, 1, 6, .MEADOW, "The Larders"},
    .{ 1.58,  2.41, 2, 6, .DUSK,   "Nightglass"},
    .{-0.41,  3.00, 2, 8, .HEATH,  "The Violet Hold"},
    .{-1.99,  2.43, 1, 6, .AUTUMN, "Foxglow"},
    .{-3.06,  0.90, 2, 6, .PALE,   "Whitewake"},
    // The rim of the world
    .{-1.83, -4.05, 3, 8, .ASH,    "The Clinkers"},
    .{ 0.74, -4.47, 2, 6, .PALE,   "Rimefell"},
    .{ 2.14, -4.15, 3, 6, .DUSK,   "The Long Dark"},
    .{ 3.74, -2.24, 3, 8, .ASH,    "Cinderhaven"},
    .{ 4.31, -0.19, 3, 6, .GOLD,   "The Dry Choir"},
    .{ 4.04,  2.06, 2, 6, .MOSS,   "Drownwood"},
    .{ 2.71,  3.55, 3, 6, .HEATH,  "Widowmere"},
    .{ 0.87,  4.50, 3, 8, .ASH,    "The Kilns"},
    .{-1.57,  3.92, 3, 6, .AUTUMN, "Bloodleaf"},
    .{-3.42,  3.14, 3, 6, .DUSK,   "Lastlight"},
    .{-4.54,  0.89, 2, 6, .GOLD,   "Farhusk"},
    .{-4.37, -1.27, 3, 8, .PALE,   "The Bone Shelf"},
    .{-3.38, -3.13, 3, 6, .ASH,    "Gravewind"},
];

// How far from its middle a region is free of the walls around it
region_room :: (i: int) -> float {
    room := 1.0e9;
    for 0..REGIONS.count-1  if it != i {
        g := region_middle(it) - region_middle(i);
        room = min(room, vlen(g)*0.5 - WALLS[wall_between(i, it)].half);
    }
    return room;
}


region_middle :: (i: int) -> Vector3 { return .{REGIONS[i].x*MAP_UNIT, 0, REGIONS[i].z*MAP_UNIT}; }

region_of_shard :: (shard: int) -> int {
    n := shard;
    for REGIONS { if n < it.shards  return it_index; n -= it.shards; }
    return 0;
}

region_at :: (p: Vector3) -> int {
    best, near := 0, 1.0e20;
    for 0..REGIONS.count-1 {
        g := p - region_middle(it);
        l := g.x*g.x + g.z*g.z;
        if l < near { near = l; best = it; }
    }
    return best;
}

Wall_Kind :: enum u8 { WIND; STORM; SAND; }

Wall_Rules :: struct {
    half:   float;    // metres from the middle to where it begins
    head:   float;    // m/s outward, at its worst. An engine has to beat that
    stream: float;    // m/s along the wall
    shake:  float;    // rad/s^2
    burn:   float;    // how much more fuel is burned
    every:  float;    // seconds between two blows to a ship of 40 walls and parts
    hurt:   float;    // what one costs
    bolt:   float;    // seconds between two strokes of lightning, about. 0: none
}

WALLS :: Wall_Rules.[
    //  half head stream shake burn every hurt bolt
    .{  140,  2.5,  4.0, 0.35,  2,  1.60,  9,  0},
    .{  250,  6.5,  7.5, 0.80,  7,  0.55, 17,  8},
    .{  420, 13.0,  9.0, 1.10, 13,  0.26, 21,  0},
];

BOLT_HURT :: 70.0;

wall_between :: (a: int, b: int) -> Wall_Kind {
    ta, tb := REGIONS[a].tier, REGIONS[b].tier;
    if ta == tb  return .WIND;
    return ifx max(ta, tb) == 1 then Wall_Kind.WIND else ifx max(ta, tb) == 2 then .STORM else .SAND;
}

// The weather at a place
Weather :: struct {
    kind: Wall_Kind;
    deep: float;       // 0 outside, 1 in the middle of the wall
    full: float;       // the same, but soon at 1
    out, along: Vector3;    // away from the middle, and the way it streams
}

weather_at :: (p: Vector3) -> Weather {
    w: Weather;
    here := region_at(p);
    a := region_middle(here);
    ga := p - a;
    worst := 0.0;
    for 0..REGIONS.count-1  if it != here {
        b    := region_middle(it);
        gb   := p - b;
        over := b - a;
        l    := sqrt(over.x*over.x + over.z*over.z);
        away := (gb.x*gb.x + gb.z*gb.z - ga.x*ga.x - ga.z*ga.z)/(2*l);
        kind := wall_between(here, it);
        deep := 1 - away/WALLS[kind].half;
        if deep <= 0 || deep*WALLS[kind].head < worst  continue;
        worst = deep*WALLS[kind].head;
        side := ifx it > here then 1.0 else -1.0;    // it streams one way on both sides
        w = .{kind, deep, smooth01(deep*3), over*(-1/l), .{-over.z/l*side, 0, over.x/l*side}};
    }
    return w;
}

// How loud it is: nothing in its outer part, and all of it near the middle, so that a wall is heard
// by those who fly into it and not by those who live beside it.
loud_there :: (w: Weather) -> float { return smooth01((w.deep - 0.40)/0.45); }

// How the air moves there. Server and clients work it out alike, from the tick.
air_at :: (w: Weather, p: Vector3, tick: u32) -> Vector3 {
    if !w.deep  return .{};
    r := WALLS[w.kind];
    t := cast(float)(tick % 72000)*DT;
    gust := 0.8 + 0.2*sin(t*0.9 + p.x*0.02) + 0.15*sin(t*2.3 + p.z*0.03);
    return w.out*(r.head*4*w.deep*(1 - w.deep)) + w.along*(r.stream*w.full*gust)
        + .{0, r.stream*0.45*w.full*sin(t*1.3 + p.x*0.013 + p.z*0.017), 0};
}

// What it does to the attitude of a ship. Good wings hold it steadier.
shaken :: (w: Weather, s: *Ship, i: int, tick: u32) -> Vector3 {
    if !w.deep  return .{};
    t := cast(float)(tick % 72000)*DT + i*17;
    k := WALLS[w.kind].shake*w.full/(1 + 0.06*s.grip);
    return .{sin(t*1.7) + 0.7*sin(t*3.1 + 1), 0.6*sin(t*1.1 + 2) + 0.4*sin(t*2.6),
        sin(t*1.4 + 4) + 0.7*sin(t*2.9 + 3)}*k;
}

// Lightning. Everybody sees it hit the same thing at the same time, for the tick decides.
struck :: (w: *World, i: int, tick: u32) -> yes: bool, id: s32 {
    s := *w.ships[i];
    air := weather_at(s.pos);
    if air.kind != .STORM || air.full < 0.5  return false, -1;
    d := Dice.{mix32(tick*7 + cast(u32)i*977 + 5)};
    if roll(*d) > DT/WALLS[Wall_Kind.STORM].bolt  return false, -1;
    return true, something_outside(s, *d, 0.7);
}

// Any wall or part but those that stand inside, on the deck
something_outside :: (s: *Ship, d: *Dice, parts: float) -> s32 {
    if roll(d) < parts && s.count {
        first := min(cast(int)(roll(d)*s.count), s.count - 1);
        for 0..s.count-1 {
            k := (first + it) % s.count;
            if s.parts[k].kind != .CORE && s.parts[k].kind != .HELM && s.parts[k].kind != .CHEST
                && s.parts[k].kind != .ANCHOR && s.parts[k].kind != .TANK && s.parts[k].kind != .SAIL  return xx k;
        }
    }
    first := min(cast(int)(roll(d)*MAX_CELLS), MAX_CELLS - 1);
    for 0..MAX_CELLS-1 {
        c := (first + it) % MAX_CELLS;
        if s.walls[c]  return xx (WALL_ID + c);
    }
    return -1;
}

// Server only
batter :: (w: *World) {
    for * s, i: w.ships  if s.live && !s.dock {
        air := weather_at(s.pos);
        if !air.deep  continue;
        r := WALLS[air.kind];
        d := Dice.{mix32(w.tick*13 + cast(u32)i*3301)};
        yes, hit := struck(w, i, w.tick);
        if yes  damage(s, hit, BOLT_HURT);
        size := clampf(solid_count(s)/40.0, 0.5, 3);
        if roll(*d) < DT/r.every*size*air.full {
            hit = something_outside(s, *d, 0.3);
            damage(s, hit, r.hurt*between(*d, 0.6, 1.4));
            yes = true;
        }
        if yes  sweep_dead_parts(s);
    }
}

// Two regions with a wall of this kind between them that one can cross with nothing in the way, from the
// quieter into the wilder one. For tests and pictures.
crossing :: (kind: Wall_Kind) -> from: int, to: int {
    best, from, to := 0.0, 0, 0;
    for i: 0..REGIONS.count-1  for j: 0..REGIONS.count-1 {
        if i == j || REGIONS[i].tier > REGIONS[j].tier || wall_between(i, j) != kind  continue;
        a, b := region_middle(i), region_middle(j);
        mid  := (a + b)*0.5;
        way  := unit(b - a);
        room := 1.0e9;
        for 0..REGIONS.count-1  if it != i && it != j
            room = min(room, vlen(region_middle(it) - mid) - vlen(a - mid));
        for * s: land.shards {
            q     := s.center - mid;
            along := dot(q, way);
            if abs(along) < WALLS[kind].half + 400
                room = min(room, vlen(q - way*along - Vector3.{0, q.y, 0}) - s.radius - 60);
        }
        if room > best { best = room; from = i; to = j; }
    }
    return from, to;
}

// The walls as they are drawn: each border from corner to corner
Border :: struct {
    kind: Wall_Kind;
    a, b: Vector3;
    side: Vector3;    // across it
}

MAP_END :: 5200.0;    // from the middle of a border. Beyond nobody sees it

borders: [REGIONS.count*3] Border;
border_count: int;

find_borders :: () {
    border_count = 0;
    for i: 0..REGIONS.count-1  for j: i+1..REGIONS.count-1 {
        a, b := region_middle(i), region_middle(j);
        mid  := (a + b)*0.5;
        side := unit(b - a);
        way  := Vector3.{-side.z, 0, side.x};
        lo, hi := -MAP_END, MAP_END;
        for k: 0..REGIONS.count-1  if k != i && k != j {    // what is nearer to another is cut off
            c := region_middle(k);
            n := c - a;
            r := (dot(c, c) - dot(a, a))*0.5 - dot(mid, n);
            q := dot(way, n);
            if q > 0.001        hi = min(hi, r/q);
            else if q < -0.001  lo = max(lo, r/q);
        }
        if hi - lo < 20 || border_count == borders.count  continue;
        borders[border_count] = .{wall_between(i, j), mid + way*lo, mid + way*hi, side};
        border_count += 1;
    }
}
