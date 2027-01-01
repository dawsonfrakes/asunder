//
// Makes the files in data/ out of those of Asunder, the game this gamemode comes from. The engine skips this folder.
//
// Take a copy of Asunder/game and put this file there. In the copy of main.jai, call the executable "pack", leave out the lines
// about WINDOW_ONLY, rename  main  to  the_old_main, and write at the end:
//
//     main :: () { pack_all(); }
//     #load "pack_all.jai";
//
//     jai main.jai && .build/pack
//
// What is then in out/ belongs into data/. If models.bin or people.bin have another size, MODEL_VERTICES, MODEL_INDICES,
// PERSON_VERTICES and PERSON_INDICES in shaders/data_card.jai have to follow.
//
// Writes what the gamemode reads: out/*.bin and out/*.dds
Out :: "out";
write :: (name: string, data: *void, count: s64) {
    if !write_entire_file(tprint("%/%", Out, name), .{count, xx data})  print("cannot write %\n", name);
    print("% % bytes\n", name, count);
}
Head_Out :: struct { bones: [96] Vector4; color: [PART_KINDS] Vector4; skin: Vector4; lods: [3] Lod; }
dds :: (name: string, data: *u8, w: u32, h: u32, levels: u32, format: u32, bytes: s64) {
    head: [37] u32;
    head[0] = 0x2053_4444; head[1] = 124; head[2] = 0x0002_1007; head[3] = h; head[4] = w; head[7] = levels;
    head[19] = 32; head[20] = 4; head[21] = 0x3031_5844; head[27] = 0x0040_1008;
    head[32] = format; head[33] = 3; head[35] = 1;
    all := NewArray(148 + bytes, u8);
    memcpy(all.data, head.data, 148); memcpy(all.data + 148, data, bytes);
    write(tprint("%.dds", name), all.data, all.count);
}
pack_all :: () {
    memory_open(700*MEGABYTES);
    library_region = region_cut(*memory, "library",  400*MEGABYTES);
    context.allocator = .{library_allocator, null};
    people_region  = region_cut(*memory, "people",   PEOPLE_BYTES + 2*MEGABYTES);
    make_directory_if_it_does_not_exist(Out);
    if !people_open(*people_region)  { print("no people\n"); exit(1); }
    NAMES :: string.["a", "b", "c", "d", "e", "f", "g", "h"];
    // One list of corners and one of indices, which count from its beginning
    corners: [..] Person_Vertex; order: [..] u32;
    heads: [..] Head_Out;
    for * p, who: people {
        h := array_add(*heads);
        h.bones = p.rest; h.color = p.color; h.skin = p.skin;
        for * l, i: p.lods {
            v := cast(*Person_Vertex)(people_mesh + l.vertices); f := cast(*u32)(people_mesh + l.indices);
            h.lods[i] = .{xx corners.count, l.vertex_count, xx order.count, l.index_count};
            base := cast(u32)corners.count;
            for 0..cast(s64)l.vertex_count-1  array_add(*corners, v[it]);
            for 0..cast(s64)l.index_count-1  array_add(*order, base + f[it]);
        }
        SIDES :: u32.[2048, 2048, 1024]; LEVELS :: u32.[12, 12, 11]; FORMATS :: u32.[99, 83, 98]; KINDS :: string.["color", "bumps", "surface"];
        for kind: 0..2 {
            at := people_mesh + people_file.mesh_bytes + p.paint[kind];
            bytes := 0;
            for level: 0..LEVELS[kind]-1 { side := max(SIDES[kind] >> level, 1); b := cast(s64)max((side + 3)/4, 1); bytes += b*b*16; }
            dds(tprint("person_%_%", NAMES[who], KINDS[kind]), at, SIDES[kind], SIDES[kind], LEVELS[kind], FORMATS[kind], bytes);
        }
        print("person % %: % % %\n", who, to_string(p.name.data), p.lods[0].index_count/3, p.lods[1].index_count/3, p.lods[2].index_count/3);
    }
    all: [..] u8;
    put_bytes :: (all: *[..] u8, data: *void, count: s64) { at := all.count; array_resize(all, at + count, false); memcpy(all.data + at, data, count); }
    counts := s32.[xx heads.count, xx corners.count, xx order.count, xx cloth_rest.count];
    put_bytes(*all, counts.data, 16);
    put_bytes(*all, heads.data, heads.count*size_of(Head_Out));
    put_bytes(*all, cloth_rest.data, cloth_rest.count*16);
    put_bytes(*all, corners.data, corners.count*size_of(Person_Vertex));
    put_bytes(*all, order.data, order.count*4);
    write("people.bin", all.data, all.count);
    print("% corners % indices % head bytes, person vertex %\n", corners.count, order.count, size_of(Head_Out), size_of(Person_Vertex));

    // The models of the land and the ships: head, corners, indices of 16 bits
    write("models.bin", KIT_DATA.data, KIT_DATA.count);
    print("% models, % corners, % indices, head %\n", MODELS, kit_file().vertices, kit_file().indices, size_of(Kit_File));
    write("glider.bin", GLIDER_DATA.data, GLIDER_DATA.count);
    dds("walls", WALLS_DATA.data, 2048, 4608, 8, 99, WALLS_DATA.count);
    picture_region = region_cut(*memory, "pictures", 12*MEGABYTES);
    draw_pictures(*picture_region);
    dds("icons", xx atlas.data, ATLAS_W, ATLAS_H, 1, 28, atlas.count*4);
    write("letters.bin", pen_moves(), LETTERS*4);

    room := NewArray(BANK_SAMPLES, s16);
    bank_room = room;
    bank_desk = NewArray(cast(s64)((LONGEST + LOOP_LAP)*NOISE_HZ) + 1, float);
    make_bank(null);
    write("noises.bin", room.data, room.count*2);
}
