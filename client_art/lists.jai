//
// Lists that are filled anew for every picture. What does not fit is counted and left out.
//

Mesh       :: struct { data: *Vertex;    count, capacity, dropped: int; }
Runs       :: struct { data: *Run;       count, capacity, dropped: int; }
Wanteds    :: struct { data: *Wanted;    count, capacity, dropped: int; }
Stand_Runs :: struct { data: *Stand_Run; count, capacity, dropped: int; }
Drawns     :: struct { data: *Drawn;     count, capacity, dropped: int; }
Rows       :: struct { data: *Vector4;   count, capacity, dropped: int; }
Crowds     :: struct { data: *Crowd;     count, capacity, dropped: int; }

list_open :: (list: *$L, room: [] $T) {
    list.data     = room.data;
    list.count    = 0;
    list.capacity = room.count;
}

list_add :: (list: *$L, item: $T) {
    if list.count >= list.capacity { list.dropped += 1; return; }
    list.data[list.count] = item;
    list.count += 1;
}

list_view :: (l: Runs)       -> [] Run       { v: [] Run;       v.data = l.data; v.count = l.count; return v; }
list_view :: (l: Wanteds)    -> [] Wanted    { v: [] Wanted;    v.data = l.data; v.count = l.count; return v; }
list_view :: (l: Stand_Runs) -> [] Stand_Run { v: [] Stand_Run; v.data = l.data; v.count = l.count; return v; }
list_view :: (l: Drawns)     -> [] Drawn     { v: [] Drawn;     v.data = l.data; v.count = l.count; return v; }
