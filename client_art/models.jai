//
// Drawing the models of kit.jai. They are packed in data/models.bin.
//
// What stands on the islands stays on the graphics card: each frame it is only told where the ones
// in view stand, sorted so that all of one model are drawn at once. Parts of ships move, so their
// triangles are written out with the rest of the ship.
//


NO_TINT  :: cast(u32)0xffff_ffff;
FINE   :: 0;    // which mesh of a Kit_Model
COARSE :: 1;
MOVING :: 2;

kit_mesh     :: (m: Model, which: int) -> *Kit_Mesh { return *kit_head.models[xx m].mesh[which]; }

// All of one model in one pass
Stand_Run :: struct {
    mesh: *Kit_Mesh;
    first, count: u32;
}

// How something of the land is drawn: near ones throw shadows, those far off do not, and of what is near but not in view only
// the shadow can be seen.
Shown   :: enum { NEAR; FAR; SHADOW; }
SHOWN   :: 3;
BUCKETS :: SHOWN*MODELS*2;

Wanted :: struct {
    stand:  Stand;
    bucket: s32;
}

wanted:     Wanteds;
stand_runs: [SHOWN] Stand_Runs;

wanted_room:    [MAX_STANDS] Wanted;
stand_run_room: [SHOWN] [MODELS*2] Stand_Run;

models_open :: () {
    list_open(*wanted, wanted_room);
    for * stand_runs  list_open(it, stand_run_room[it_index]);
}

show_model :: (p: *Placed, how: Shown, coarse: bool) {
    b := (cast(int)how*MODELS + cast(int)p.model)*2 + ifx coarse then 1 else 0;
    list_add(*wanted, Wanted.{.{p.at, p.scale, p.yaw, p.tint, p.slope, kit_mesh(p.model, ifx coarse then COARSE else FINE).first_vertex}, xx b});
}

// Puts equal models next to each other in the memory the card reads.
sort_models :: (out: *Stand) {
    first: [BUCKETS + 1] s32;
    for list_view(wanted)  first[it.bucket + 1] += 1;
    for 1..BUCKETS  first[it] += first[it-1];

    for * stand_runs  it.count = 0;
    for b: 0..BUCKETS-1 {
        n := first[b+1] - first[b];
        if !n  continue;
        which := b % (MODELS*2);
        list_add(*stand_runs[b/(MODELS*2)],
            Stand_Run.{kit_mesh(xx (which/2), which & 1), xx first[b], xx n});
    }
    for * list_view(wanted) {
        out[first[it.bucket]] = it.stand;
        first[it.bucket] += 1;
    }
}

//
// Parts of ships turn every way. As long as nothing else is done to their triangles, the card does that, too.
//

Fitting_Wanted :: struct { fitting: Fitting; bucket: s32; }
fittings_wanted:      [MAX_FITTINGS] Fitting_Wanted;
fittings_wanted_count: int;
fitting_out:           bool;               // what model_mesh() draws now goes there
fitting_runs:         [MODELS*4] Stand_Run;
fitting_run_count:    int;

fitting_of :: (o: Stance, size: V3) -> Fitting {
    x, y, z := turn(o.rot, .{1, 0, 0})*size.x, turn(o.rot, .{0, 1, 0})*size.y, turn(o.rot, .{0, 0, 1})*size.z;
    return .{x = .{x.x, y.x, z.x, o.at.x}, y = .{x.y, y.y, z.y, o.at.y}, z = .{x.z, y.z, z.z, o.at.z}};
}

// Equal models next to each other. Gives how many there are, and behind them is room for the hulls.
sort_fittings :: () -> int {
    first: [MODELS*4 + 1] s32;
    for 0..fittings_wanted_count-1  first[fittings_wanted[it].bucket + 1] += 1;
    for 1..MODELS*4  first[it] += first[it-1];
    fitting_run_count = 0;
    for b: 0..MODELS*4-1  if first[b+1] > first[b] {
        fitting_runs[fitting_run_count] = .{kit_mesh(xx (b/4), b & 3), xx first[b], xx (first[b+1] - first[b])};
        fitting_run_count += 1;
    }
    for 0..fittings_wanted_count-1 {
        w := *fittings_wanted[it];
        fittings[first[w.bucket]] = w.fitting;
        first[w.bucket] += 1;
    }
    return fittings_wanted_count;
}

// Writes the triangles of a model into a mesh. `own` colors the wood or metal a player chose.
// Flipped is seen in a mirror, left for right.
// stretch: for what is made to measure, like a log
model_mesh :: (m: *Mesh, model: Model, which: int, o: Stance, scale: float, own: u32,
    flipped := false, stretch := V3.{1, 1, 1}) {
    k := kit_mesh(model, which);
    if fitting_out && k.count && fittings_wanted_count < MAX_FITTINGS - MAX_SHIPS {
        size := stretch*scale;
        if flipped  size.x = -size.x;
        w := *fittings_wanted[fittings_wanted_count];
        fittings_wanted_count += 1;
        w.fitting   = fitting_of(o, size);
        w.fitting.tint = own;
        w.fitting.first_vertex = k.first_vertex;
        w.bucket = xx (cast(int)model*4 + which);
        return;
    }
    v := model_vertices.data + k.first_vertex;
    for 0..k.count-1 {
        from := *v[model_index(k.first_index + it)];
        p := from.p*scale;
        n := V3.{unpack(from.n), unpack(from.n >> 8), unpack(from.n >> 16)};
        if flipped { p.x = -p.x; n.x = -n.x; }
        p = .{p.x*stretch.x, p.y*stretch.y, p.z*stretch.z};
        n = unit(V3.{n.x/stretch.x, n.y/stretch.y, n.z/stretch.z});

        c := from.c;
        stuff := cast(int)((from.n >> 24) & 15);
        if stuff == TINT_WOOD || stuff == TINT_METAL {
            c = tinted(c, own);
            stuff = xx ifx stuff == TINT_WOOD then Stuff.PLAIN else .METAL;
        }
        put(m, apply(o, p), c, facing(turn(o.rot, n), xx stuff));
    }
}

model_index :: (i: int) -> u32 {
    pair := model_indices[i >> 1];
    return ifx i & 1 then pair >> 16 else pair & 0xffff;
}

unpack :: (n: u32) -> float { return cast(float)(cast,trunc(s8)(n & 255))/127; }

tinted :: (c: u32, by: u32) -> u32 {
    out := c & 0xff00_0000;
    for 0..2 {
        s := cast(u32)it*8;
        out |= ((((c >> s) & 255)*((by >> s) & 255) + 127)/255) << s;
    }
    return out;
}
