//
// Between the scene and the graphics card: what is read at the start, the islands that come and go, and what is asked for in
// each picture. The buffers themselves are in shaders/data_card.jai.
//

//
// Files
//

Glider_Head :: struct { pack, wing: u32; }
glider_head: Glider_Head;
glider_vertices: [6000] Vertex;

People_Counts :: struct { people, vertices, indices, rows: s32; }

Card_Pictures :: struct { walls, icons: s32; color, bumps, surface: [4] s32; }
Card_Shaders  :: struct { world, veil, person, page: s32; }
card_pictures: Card_Pictures;
card_shaders:  Card_Shaders;

read_all :: (name: string, to: *void, size: int, from := 0) {
    if !read_file(find_file(name), to, size, from)  print("data/%.bin is damaged\n", name);
}

read_art :: () {
    read_all("models", *kit_head, size_of(Kit_File));
    at := size_of(Kit_File);
    read_all("models", *model_vertices, kit_head.vertices*20, at);
    read_all("models", *model_indices, kit_head.indices*2, at + kit_head.vertices*20);
    upload("model_vertices");
    upload("model_indices");

    counts: People_Counts;
    read_all("people", *counts, 16);
    at = 16;
    read_all("people", *people, size_of(type_of(people)), at);  at += size_of(type_of(people));
    read_all("people", *cloth_rest, counts.rows*16, at);         at += counts.rows*16;
    read_all("people", *person_vertices, counts.vertices*28, at); at += counts.vertices*28;
    read_all("people", *person_indices, counts.indices*4, at);
    upload("cloth_rest");
    upload("person_vertices");
    upload("person_indices");
    measure_heads();

    read_all("glider", *glider_head, 8);
    read_all("glider", *glider_vertices, (glider_head.pack + glider_head.wing)*20, 8);
    read_all("letters", *pen_moves, size_of(type_of(pen_moves)));
}

find_art :: () {
    p := *card_pictures;
    p.walls = find_picture("walls");
    p.icons = find_picture("icons");
    for name, i: string.["a", "b", "c", "d"] {
        p.color[i]   = find_picture(tprint("person_%_color", name));
        p.bumps[i]   = find_picture(tprint("person_%_bumps", name));
        p.surface[i] = find_picture(tprint("person_%_surface", name));
    }
    s := *card_shaders;
    s.world  = find_shader("world_fragment");
    s.veil   = find_shader("veil_fragment");
    s.person = find_shader("person_fragment");
    s.page   = find_shader("page");
}

//
// What of the land is on the graphics card: every island as it looks from afar, which takes little, and
// the nearest ones in full. Those are made while one travels, a little in each picture. Nobody waits for them: until then there
// is the island as it looks from afar.
//

FAR_STEP    :: 2;
FIRST_SLOTS :: 4;             // the home islands, which are there from the first picture on
SLOT_KEEPS  :: 80.0;          // metres that another island has to be nearer to take its place

Land_Slot :: struct {
    shard:  s32 = -1;
    ground: Run;
    props:  [PROPS_PER_SHARD] Run;
}

far_runs:   [SHARDS] Run;
land_slots: [LAND_SLOTS] Land_Slot;
in_slot:    [SHARDS] s32;     // slot + 1, or 0

// As the land is not on the card in full yet, the places of the slots after the first are empty. The islands from afar are made
// there, as many at once as fit, and then moved together, because most take much less than there is room for.
BATCH      :: (LAND_SLOTS - FIRST_SLOTS)*SLOT_ROOM/FAR_ROOM;
BATCH_FROM :: FAR_VERTICES + FIRST_SLOTS*SLOT_ROOM;
batch_first: int;

home_job :: (i: int, worker: int) {
    w := *land_works[i];
    work_begin(w, i, i);
    while !work_goes_on(w) { }
}

far_job :: (i: int, worker: int) {
    m: Mesh;
    m.data     = land_vertices.data + BATCH_FROM + i*FAR_ROOM;
    m.capacity = FAR_ROOM;
    shard_mesh(*m, batch_first + i, FAR_STEP);
    if m.dropped  print("Island % from afar has % vertices too many\n", batch_first + i, m.dropped);
    far_runs[batch_first + i] = .{0, xx m.count};
}

// The first batch and the home islands, which take the longest, are made at the same time.
first_job :: (i: int, worker: int) {
    if i < FIRST_SLOTS  home_job(i, worker);
    else                far_job(i - FIRST_SLOTS, worker);
}

// All that is there at the start
land_mesh :: () {
    for * in_slot     it.* = 0;
    for * land_slots  it.shard = -1;
    at := 0;
    batch_first = 0;
    while batch_first < SHARDS {
        many := min(BATCH, SHARDS - batch_first);
        if !batch_first  parallel_for(FIRST_SLOTS + many, first_job);
        else             parallel_for(many, far_job);
        for i: 0..many-1 {
            r := *far_runs[batch_first + i];
            n := cast(int)r.count;
            if at + n > FAR_VERTICES { print("There is no room for island % from afar\n", batch_first + i); r.* = .{}; continue; }
            memcpy(land_vertices.data + at, land_vertices.data + BATCH_FROM + i*FAR_ROOM, n*size_of(Vertex));
            r.first = xx at;
            at += n;
        }
        batch_first += many;
    }
    upload("land_vertices", 0, at);
    for 0..FIRST_SLOTS-1 {
        land_slots[it] = land_works[it].slot;
        in_slot[it] = xx (it + 1);
        land_works[it].on = false;
        upload("land_vertices", FAR_VERTICES + it*SLOT_ROOM, land_works[it].m.count);
    }
}

// One island while it is made
Land_Work :: struct {
    on:    bool;
    slot:  Land_Slot;
    k:     int;            // for this slot
    m:     Mesh;
    ground: Shard_Work;
    next:  int;            // row of the ground, and then thing that stands there
    sent:  int;            // corners that the card has already
}
land_works: [FIRST_SLOTS] Land_Work;

work_begin :: (w: *Land_Work, k: int, shard: int) {
    w.on         = true;
    w.k          = k;
    w.next       = 0;
    w.sent       = 0;
    w.slot.shard = xx shard;
    w.m = .{data = land_vertices.data + FAR_VERTICES + k*SLOT_ROOM, capacity = SLOT_ROOM};
    shard_begin(*w.ground, shard, 1);
}

// Some more of it. True when all is done
work_goes_on :: (w: *Land_Work) -> bool {
    base := FAR_VERTICES + w.k*SLOT_ROOM;
    if w.next < CELLS { shard_row(*w.m, *w.ground, w.next); w.next += 1; return false; }
    i := w.next - CELLS;
    if !i {
        shard_pebbles(*w.m, *w.ground);
        w.slot.ground = .{xx base, xx w.m.count};
    }
    if i < PROPS_PER_SHARD {
        a := w.m.count;
        p := w.slot.shard*PROPS_PER_SHARD + i;
        if land.props[p].kind != .NONE  prop_mesh(*w.m, p);
        w.slot.props[i] = .{xx (base + a), xx (w.m.count - a)};
        w.next += 1;
        return false;
    }
    if w.m.dropped  print("Island % has % vertices too many\n", w.slot.shard, w.m.dropped);
    return true;
}

LAND_BUDGET :: 1500;    // corners for each picture

// Once a picture
stream_land :: (eye: V3) {
    w := *land_works[0];
    if w.on {
        from := w.m.count;
        steps := 0;
        done := false;
        while !done && w.m.count - from < LAND_BUDGET && steps < 60 { done = work_goes_on(w); steps += 1; }
        if w.m.count > w.sent {
            upload("land_vertices", FAR_VERTICES + w.k*SLOT_ROOM + w.sent, w.m.count - w.sent);
            w.sent = w.m.count;
        }
        if done {
            w.on = false;
            land_slots[w.k] = w.slot;
            in_slot[w.slot.shard] = xx (w.k + 1);
        }
        return;
    }

    // The nearest island that is not there yet, and the slot that is empty or the farthest off
    away :: (i: int, eye: V3) -> float {
        s := *land.shards[i];
        return vlen(s.center - eye) - s.radius;
    }
    next, near := -1, 1.0e9;
    for 0..SHARDS-1  if !in_slot[it] {
        d := away(it, eye);
        if d < near { near = d; next = it; }
    }
    take, worst := -1, -1.0e9;
    for * land_slots {
        d := ifx it.shard < 0 then 1.0e8 else away(it.shard, eye);
        if d > worst { worst = d; take = it_index; }
    }
    if next < 0 || worst < near + SLOT_KEEPS  return;

    if land_slots[take].shard >= 0  in_slot[land_slots[take].shard] = 0;
    land_slots[take].shard = -1;
    work_begin(w, take, next);
}

//
// For each picture
//

draw_run :: (r: Run, how: Shown) {
    draw_vertices("land_corner", .{shader = card_shaders.world, first = xx r.first, count = xx r.count, color = card_pictures.walls,
        layer = ifx how == .SHADOW then Draw_Layer.SHADOW else .WORLD, no_shadow = how == .FAR});
}

draw_all :: (solid: int, wearer_count: int) {
    l := *look_now[0];
    l.wide, l.high = screen_w, screen_h;
    l.time = xx round_and_round(clock_now, 3600);
    upload("look_now");
    if moving.count  upload("moving_vertices", 0, moving.count);
    fitting_count := sort_fittings();
    for 0..hull_draw_count-1  fittings[fitting_count + it] = fitting_of(hull_draws[it].pose, .{1, 1, 1});
    if fitting_count + hull_draw_count  upload("fittings", 0, fitting_count + hull_draw_count);
    if wanted.count  upload("stands", 0, wanted.count);

    if wearer_count {
        upload("person_rows", 0, wearer_count*ROWS_EACH);
        upload("wearers", 0, wearer_count);
        move_cloth(wearer_count);
    }

    world, walls := card_shaders.world, card_pictures.walls;
    if solid  draw_vertices("moving_corner", .{shader = world, count = xx solid, color = walls});
    first := 0;
    for * c, who: array_of(crowds) {
        for lod: 0..2 {
            many := ifx lod == 0 then c.near else ifx lod == 1 then c.mid - c.near else c.count - c.mid;
            skip := ifx lod == 0 then cast(u32)0 else ifx lod == 1 then c.near else c.mid;
            if !many  continue;
            m := people[who].lods[lod];
            draw_vertices("person_corner", .{shader = card_shaders.person, first = xx m.indices, count = xx m.index_count,
                first_thing = xx (c.first + skip), things = xx many, no_shadow = lod == 2,
                color = card_pictures.color[who], normal = card_pictures.bumps[who], surface = card_pictures.surface[who]});
        }
    }
    for list_view(runs)         draw_run(it, .NEAR);
    for list_view(far_runs_now) draw_run(it, .FAR);
    for list_view(shadow_runs)  draw_run(it, .SHADOW);
    for how: 0..SHOWN-1  for list_view(stand_runs[how])
        draw_vertices("model_corner", .{shader = world, first = xx it.mesh.first_index, count = xx it.mesh.count, first_thing = xx it.first,
            things = xx it.count, color = walls, no_shadow = how == xx Shown.FAR,
            layer = ifx how == xx Shown.SHADOW then Draw_Layer.SHADOW else .WORLD});
    for 0..hull_draw_count-1 {
        h := *hull_draws[it];
        draw_vertices("hull_corner", .{shader = world, first = xx h.first, count = xx h.count, first_thing = xx (fitting_count + it), color = walls,
            no_shadow = !h.near, position = h.pose.at, reach = h.reach});
    }
    for 0..fitting_run_count-1 {
        r := *fitting_runs[it];
        draw_vertices("fitting_corner", .{shader = world, first = xx r.mesh.first_index, count = xx r.mesh.count, first_thing = xx r.first,
            things = xx r.count, color = walls});
    }
    for list_view(grass_runs)
        draw_vertices("grass_corner", .{shader = world, first = xx it.first, count = xx it.count, color = walls, no_shadow = true});
    if moving.count > solid
        draw_vertices("moving_corner", .{shader = card_shaders.veil, first = xx solid, count = xx (moving.count - solid), color = walls, layer = .GLASS});
}

array_of :: (c: Crowds) -> [] Crowd { v: [] Crowd; v.data = c.data; v.count = c.count; return v; }

CLOTH_HOLDS :: 5;

// A step for each turn that anybody needs. Who needs fewer has theirs made longer, see dress().
move_cloth :: (count: int) {
    points := count*CLOTH_POINTS;
    compute("cloth_begin", points);
    for 1..cloth_steps {
        compute("cloth_move", points);
        for h: 1..CLOTH_HOLDS  compute(ifx h & 1 then "cloth_hold" else "cloth_hold_back", points);
        compute("cloth_slow", points);
    }
    compute("cloth_end", points);
}

cloth_steps: int;

draw_pages :: () {
    if !paint.count  return;
    upload("paint_vertices", 0, paint.count);
    draw_vertices("page_corner", .{shader = card_shaders.page, count = xx paint.count, layer = .SCREEN, color = card_pictures.icons});
}
