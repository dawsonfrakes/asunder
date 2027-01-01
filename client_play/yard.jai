// The design panel. A hull is shaped at full size in its berth, as a frame of light, by
// pulling the points of its ribs about. Nothing here decides anything: the finished shape
// goes to the server as an order, and the server mends it, prices it and builds it.
designing := false;
desk_now  := 0;    // the shipyard whose desk it is
draft: Hull;
draft_wood := CEDAR;
draft_metal := IRON;
draft_pose: Stance;
draft_ship: Ship;

past: [32] Hull;
past_count := 0;


orbit_yaw, orbit_pitch: float;
orbit_far := 14.0;

Pull :: enum u8 {
    NONE;
    X;
    Y;
    Z;
    FREE;
    ORBIT;
}

// What can be taken hold of. Balls move a point. Boxes pull out more hull.
Grip :: struct {
    kind: Grip_Kind;
    rib: int;      // or the one before the bay
    point: int;
}

GRIPS_MAX :: MAX_RIBS*12 + 8;
END_BAY   :: 50;    // how long a bay pulled out of an end may be, in steps, before it splits
END_LEAST :: 12;

pull: Pull;
picked_rib := -1;
picked_point := 0;
near, held: Grip;
pull_hull: Hull;
pull_from, pull_start, pull_flat: V3;
pull_saved := false;


pointer_dir :: (x: float, y: float) -> V3 {
    return unit(view_f + view_r*(x/(screen_w*0.5)*view_kx) - view_u*(y/(screen_h*0.5)*view_ky));
}

on_screen :: (p: V3) -> x: float, y: float, ok: bool {
    q := p - eye_at;
    k := dot(q, view_f);
    if k < 0.1  return 0, 0, false;
    return dot(q, view_r)/(k*view_kx)*screen_w*0.5, -dot(q, view_u)/(k*view_ky)*screen_h*0.5, true;
}

PANEL_W :: 150.0;
over_panel :: () -> bool { return cur_x + screen_w*0.5 < ui_scale()*(PANEL_W + 8); }

draft_moved :: () {
    w := *client.now;
    if !w.yards[desk_now].live  return;
    b := berth(w, w.yards[desk_now], *draft);
    draft_pose = .{b.at, b.rot};
}

remember :: () {
    if past_count == past.count {
        for 1..past.count-1  past[it-1] = past[it];
        past_count -= 1;
    }

    past[past_count] = draft;
    past_count += 1;
}

ask_invite: int;    // see fit_input

design_open :: (yard: int) {
    designing = true;
    desk_now  = yard;
    if !draft.count  draft = hull_make(6, 8.5, 3.2, 1.5);
    picked_rib = -1;
    pull = .NONE;
    cur_x = 0;
    cur_y = 0;
    draft_moved();

    y := client.now.yards[desk_now];
    orbit_yaw = y.yaw + 0.65;
    orbit_pitch = -0.30;
    orbit_far = (draft.ribs[draft.count-1].z - draft.ribs[0].z)*STEP*0.75 + 7;
}

design_middle :: () -> V3 {
    k := docked_ship(*client.now, desk_now);
    if k >= 0  return seen[k].mid;
    return apply(draft_pose, .{0, -0.2, (draft.ribs[0].z + draft.ribs[draft.count-1].z)*STEP*0.5});
}

rib_point :: (h: *Hull, i: int, k: int) -> V3 {
    r := *h.ribs[i];
    j := ifx k < 4 then k else 7 - k;
    return .{r.x[j]*STEP*(ifx k < 4 then 1.0 else -1.0), r.y[j]*STEP,
        (cast(int)r.z + r.lean[j])*STEP};
}

// The other side follows.
move_point :: (h: *Hull, i: int, k: int, to: V3) {
    grid :: (v: float) -> int { return floor_int(v/STEP + 0.5); }
    j := ifx k < 4 then k else 7 - k;
    r := *h.ribs[i];
    n := cast(int)h.count;

    r.x[j] = xx clamp(grid(ifx k < 4 then to.x else -to.x), 2, 140);
    r.y[j] = xx clamp(grid(to.y), -110, 124);

    // Fore and aft it stops short of the ribs on either side.
    z := grid(to.z) - r.z;
    lo := -LEAN_MOST;
    hi :=  LEAN_MOST;
    if i {
        q := cast(int)h.ribs[i-1].z + h.ribs[i-1].lean[j] - r.z;
        lo = max(lo, q + EDGE_LEAST);
        hi = min(hi, q + EDGE_MOST);
    }
    if i < n - 1 {
        q := cast(int)h.ribs[i+1].z + h.ribs[i+1].lean[j] - r.z;
        lo = max(lo, q - EDGE_MOST);
        hi = min(hi, q - EDGE_LEAST);
    }
    r.lean[j] = xx clamp(z, lo, max(lo, hi));
    hull_fix(h);
}

// The whole rib, by so many steps.
move_rib :: (h: *Hull, i: int, up: int, aft: int) {
    n := cast(int)h.count;
    r := *h.ribs[i];
    lo := -400;
    hi := 400;
    if i          { lo = h.ribs[i-1].z + 12;                     hi = h.ribs[i-1].z + 80; }
    if i < n - 1  { lo = max(lo, cast(int)h.ribs[i+1].z - 80);   hi = min(hi, cast(int)h.ribs[i+1].z - 12); }
    if !i  hi = min(hi, 0);
    r.z = xx clamp(r.z + aft, lo, max(lo, hi));
    raise := clamp(up, -110 - cast(int)r.y[0], 124 - cast(int)r.y[3]);
    for * r.y  it.* = xx (it.* + raise);
    hull_fix(h);
}

// A face of the bay after rib i, by so many steps outward.
move_face :: (h: *Hull, i: int, bottom: bool, out: int) {
    for i..i+1 {
        r := *h.ribs[it];
        if bottom  for k: 0..1  r.y[k] = xx clamp(cast(int)r.y[k] - out, -110, 124);
        else       for k: 1..3  r.x[k] = xx clamp(cast(int)r.x[k] + out, 2, 140);
    }
    hull_fix(h);
}

// An end drawn out by so many steps grows new ribs like its last. Pushed in, it swallows them.
move_end :: (h: *Hull, stern: bool, out: int) {
    n := cast(int)h.count;

    if stern {
        goal := cast(int)h.ribs[n-1].z + out;
        while n > 3 && h.ribs[n-2].z > goal - END_LEAST  n -= 1;
        last := h.ribs[n-1];
        far  := goal - last.z;
        if far > END_LEAST && n < MAX_RIBS {
            more := min((far + END_BAY - 1)/END_BAY, MAX_RIBS - n);
            for 1..more {
                h.ribs[n] = last;
                h.ribs[n].z = xx clamp(last.z + far*it/more, -400, 400);
                n += 1;
            }
        } else h.ribs[n-1].z = xx clamp(goal, -400, 400);
        h.count = xx n;
    } else {
        // The same from the other end, by turning the hull about.
        turn_about(h);
        move_end(h, true, out);
        turn_about(h);
    }
    hull_fix(h);
}

turn_about :: (h: *Hull) {
    old := h.*;
    n := cast(int)h.count;
    for 0..n-1 {
        r := old.ribs[n-1-it];
        r.z = -r.z;
        for * r.lean  it.* = -it.*;
        h.ribs[it] = r;
    }
}

// A new rib after rib i, halfway to the next.
split_bay :: (h: *Hull, i: int) {
    n := cast(int)h.count;
    a := h.ribs[i];
    b := h.ribs[i+1];
    r: Rib;
    for 0..3 {
        r.x[it]    = xx ((cast(int)a.x[it] + b.x[it])/2);
        r.y[it]    = xx ((cast(int)a.y[it] + b.y[it])/2);
        r.lean[it] = xx ((cast(int)a.lean[it] + b.lean[it])/2);
    }
    r.z = xx ((cast(int)a.z + b.z)/2);

    j := n;
    while j > i + 1 { h.ribs[j] = h.ribs[j-1]; j -= 1; }
    h.ribs[i+1] = r;
    h.count += 1;

    // A short bay makes room for it.
    push := max(0, 24 - (cast(int)b.z - a.z));
    for i+2..n  h.ribs[it].z += xx push;
    if push  h.ribs[i+1].z = a.z + 12;
    hull_fix(h);
}

// Its middle to the middle of the berth
centre :: (h: *Hull) {
    off := (cast(int)h.ribs[0].z + h.ribs[h.count-1].z)/2;
    for 0..h.count-1  h.ribs[it].z -= xx off;
}

list_grips :: (h: *Hull, list: *[GRIPS_MAX] Grip) -> int {
    n := cast(int)h.count;
    count := 0;
    add :: (list: *[GRIPS_MAX] Grip, count: *int, g: Grip) { list.*[count.*] = g; count.* += 1; }

    for i: 0..n-1 {
        for k: 0..7  add(list, *count, .{.POINT, i, k});
        if i && i < n - 1  add(list, *count, .{.RIB, i, 0});
    }
    for i: 0..n-2 {
        add(list, *count, .{.SIDE, i, 0});
        add(list, *count, .{.SIDE, i, 7});
        add(list, *count, .{.BOTTOM, i, 0});
    }
    add(list, *count, .{.BOW,   0,     0});
    add(list, *count, .{.STERN, n - 1, 0});
    if n < MAX_RIBS  for i: 0..n-2 { add(list, *count, .{.SEED, i, 2}); add(list, *count, .{.SEED, i, 5}); }
    return count;
}

grip_at :: (h: *Hull, g: Grip) -> V3 {
    mid :: (h: *Hull, i: int, a: int, b: int) -> V3 {
        return (rib_point(h, i, a) + rib_point(h, i, b))*0.5;
    }
    if g.kind == {
        case .NONE;    return .{};
        case .POINT;   return rib_point(h, g.rib, g.point);
        case .SEED;    return (rib_point(h, g.rib, g.point) + rib_point(h, g.rib + 1, g.point))*0.5;
        case .RIB;     return mid(h, g.rib, 2, 5);
        case .SIDE;
            a := ifx g.point then 6 else 1;
            b := ifx g.point then 5 else 2;
            return (mid(h, g.rib, a, b) + mid(h, g.rib + 1, a, b))*0.5;
        case .BOTTOM;  return (mid(h, g.rib, 0, 7) + mid(h, g.rib + 1, 0, 7))*0.5;
        case .BOW;     return mid(h, 0, 1, 5) - V3.{0, 0, 0.35};
        case .STERN;   return mid(h, h.count - 1, 1, 5) + V3.{0, 0, 0.35};
    }
    return .{};
}

grip_same :: (a: Grip, b: Grip) -> bool {
    return a.kind == b.kind && a.rib == b.rib && a.point == b.point;
}

// The way a box pulls
grip_axis :: (g: Grip) -> V3 {
    if g.kind == {
        case .SIDE;    return .{ifx g.point then -1.0 else 1.0, 0, 0};
        case .BOTTOM;  return .{0, -1, 0};
        case .BOW;     return .{0, 0, -1};
    }
    return .{0, 0, 1};
}

ARROWS :: V3.[.{1, 0, 0}, .{0, 1, 0}, .{0, 0, 1}];
arrow_size :: (at: V3) -> float { return max(0.45, vlen(at - eye_at)*0.11); }

// out, up and aft
arrow_axis :: (k: int, a: int) -> V3 {
    v := ARROWS[a];
    if a == 0 && k >= 4  v.x = -1;
    return v;
}

// The mouse on the frame itself.
design_mouse :: (dx: float, dy: float) {
    cur_x = clampf(cur_x + dx, screen_w*-0.5, screen_w*0.5 - 2);
    cur_y = clampf(cur_y + dy, screen_h*-0.5, screen_h*0.5 - 2);
    building_it := can_lay() && order_is_free();

    if !held_left && !is_down(MOUSE_RIGHT) {
        if pull != .NONE && pull != .ORBIT && pull_saved {
            centre(*draft);
            draft_moved();
            long :: (h: Hull) -> float { return (h.ribs[h.count-1].z - h.ribs[0].z)*STEP; }
            orbit_far = clampf(orbit_far + (long(draft) - long(pull_hull))*0.75, 5, 45);
        }
        pull = .NONE;
        held = .{};
    }

    near = .{};
    z := ui_scale();
    o := unturn(draft_pose.rot, eye_at - draft_pose.at);
    d := unturn(draft_pose.rot, pointer_dir(cur_x, cur_y));

    along :: (p: V3, a: V3, o: V3, d: V3) -> float {
        w := p - o;
        b := dot(a, d);
        return (b*dot(d, w) - dot(a, w))/max(1 - b*b, 0.02);
    }

    if pull == .NONE && building_it && !over_panel() {
        best := 9*z;

        grips: [GRIPS_MAX] Grip = ---;

        for 0..list_grips(*draft, *grips)-1 {
            x, y, ok := on_screen(apply(draft_pose, grip_at(*draft, grips[it])));
            if !ok  continue;
            l := sqrt((x - cur_x)*(x - cur_x) + (y - cur_y)*(y - cur_y));
            if grips[it].kind != .POINT  l += 2*z;    // of two together, the corner

            if l < best {
                best = l;
                near = grips[it];
            }
        }

        axis := -1;

        if picked_rib >= 0 && picked_point >= 0 {
            p := rib_point(*draft, picked_rib, picked_point);
            s := arrow_size(apply(draft_pose, p));
            close := ifx near.kind != .NONE then min(best, 6*z) else 7*z;

            for a: 0..2  for n: 5..11 {
                x, y, ok := on_screen(apply(draft_pose, p + arrow_axis(picked_point, a)*(s*n*0.1)));
                if !ok  continue;
                l := sqrt((x - cur_x)*(x - cur_x) + (y - cur_y)*(y - cur_y));

                if l < close {
                    close = l;
                    axis = a;
                }
            }
        }

        if axis >= 0  near = .{};

        if pressed_left {
            pull_hull = draft;
            pull_saved = false;

            if axis >= 0 {
                pull = xx (cast(int)Pull.X + axis);
                pull_from = rib_point(*draft, picked_rib, picked_point);
                pull_start.x = along(pull_from, arrow_axis(picked_point, axis), o, d);
            } else if near.kind == .SIDE || near.kind == .BOTTOM || near.kind == .BOW
                || near.kind == .STERN {
                held = near;
                pull = .Z;    // along its own way, whichever that is
                pull_from = grip_at(*draft, held);
                pull_start.x = along(pull_from, grip_axis(held), o, d);
                picked_rib = -1;
            } else if near.kind != .NONE {
                held = near;
                if held.kind == .SEED {
                    split_bay(*pull_hull, held.rib);
                    held = .{.POINT, held.rib + 1, held.point};
                }
                picked_rib = held.rib;
                picked_point = ifx held.kind == .RIB then -1 else held.point;
                pull = .FREE;
                pull_from = grip_at(*pull_hull, held);

                // slides in whichever plane of the ship faces the eye
                f := unturn(draft_pose.rot, view_f);
                a := V3.{abs(f.x), abs(f.y), abs(f.z)};
                pull_flat = ifx a.x >= a.y && a.x >= a.z then V3.{1, 0, 0} else ifx a.y >= a.z
                    then V3.{0, 1, 0} else V3.{0, 0, 1};
                pull_start = o + d*(dot(pull_flat, pull_from - o)/dot(pull_flat, d));
            } else {
                pull = .ORBIT;
                picked_rib = -1;
            }
        }
    } else if pull == .NONE && pressed_left && !over_panel()  pull = .ORBIT;

    if pull == .NONE && is_down(MOUSE_RIGHT)  pull = .ORBIT;

    if pull == {
        case .NONE;
            return;
        case .ORBIT;
            orbit_yaw = wrap(orbit_yaw + dx*0.005);
            orbit_pitch = clampf(orbit_pitch - dy*0.005, -1.5, 1.2);
            return;
        case .FREE;
            k := dot(pull_flat, d);
            if abs(k) < 0.05  return;
            to := pull_from + (o + d*(dot(pull_flat, pull_from - o)/k) - pull_start);
            if vlen(to - pull_from) > 30  return;
            next := pull_hull;
            if held.kind == .RIB {
                by := (to - pull_from)*(1/STEP);
                move_rib(*next, held.rib, floor_int(by.y + 0.5), floor_int(by.z + 0.5));
            } else move_point(*next, picked_rib, picked_point, to);
            if pull_saved || vlen(to - pull_from) > STEP  set_draft(next);
        case;
            if held.kind != .NONE {
                far := clampf(along(pull_from, grip_axis(held), o, d) - pull_start.x, -30, 30);
                by  := floor_int(far/STEP + 0.5);
                next := pull_hull;
                if held.kind == .SIDE || held.kind == .BOTTOM
                    move_face(*next, held.rib, held.kind == .BOTTOM, by);
                else move_end(*next, held.kind == .STERN, by);
                set_draft(next);
                return;
            }
            a := arrow_axis(picked_point, cast(int)pull - cast(int)Pull.X);
            to := pull_from + a*clampf(along(pull_from, a, o, d) - pull_start.x, -15, 15);
            next := pull_hull;
            move_point(*next, picked_rib, picked_point, to);
            set_draft(next);
    }
}

set_draft :: (h: Hull) {
    next := h;
    if !memcmp(*next, *draft, size_of(Hull))  return;

    if !pull_saved {
        remember();
        pull_saved = true;
    }

    draft = h;
}

change_draft :: (h: Hull) {
    pull_saved = false;
    set_draft(h);
    draft_moved();
}

// a rib halfway into the widest bay, or the picked one
add_bay :: () {
    h := draft;
    n := cast(int)h.count;
    if n >= MAX_RIBS  return;
    at := 0;

    if picked_rib >= 0  at = min(picked_rib, n - 2);
    else
        for 0..n-2
            if h.ribs[it+1].z - h.ribs[it].z > h.ribs[at+1].z - h.ribs[at].z  at = it;

    split_bay(*h, at);
    change_draft(h);
}

drop_bay :: () {
    h := draft;
    n := cast(int)h.count;
    if n <= 3  return;
    at := ifx picked_rib >= 0 then picked_rib else n/2;
    for at..n-2  h.ribs[it] = h.ribs[it+1];
    h.count -= 1;
    h.ribs[n-1] = .{};
    hull_fix(*h);
    picked_rib = -1;
    change_draft(h);
}

stretch :: (x: float, y: float, z: float) {
    h := draft;

    for * r: h.ribs {
        r.z = xx clamp(floor_int(r.z*z + 0.5), -400, 400);
        for * r.lean  it.* = xx clamp(floor_int(it.**z + 0.5), -LEAN_MOST, LEAN_MOST);

        for 0..3 {
            r.x[it] = xx clamp(floor_int(r.x[it]*x + 0.5), 2, 140);
            r.y[it] = xx clamp(floor_int(r.y[it]*y + 0.5), -110, 124);
        }
    }

    hull_fix(*h);
    change_draft(h);
}

// Whether a hull can be drawn there: the berth is free, and one may
can_lay :: () -> bool {
    now := *client.now;
    return docked_ship(now, desk_now) < 0 && keeps_yard(now, client.id, desk_now);
}

design_draw :: (m: *Mesh) {
    if !can_lay()  return;
    lay_hull(*draft_ship, draft, draft_wood, draft_metal);
    from := m.count;
    frame_mesh(m, draft_pose, *draft_ship, true);
    holo(m, from, tone(0.30, 0.85, 0.95), 0.45);

    ball :: (m: *Mesh, at: V3, r: float, c: u32) {
        blob(m, at, .{r, r, r}, 0, c, c, 0, 1, 8, 6, .PLAIN);
    }

    grips: [GRIPS_MAX] Grip = ---;

    for 0..list_grips(*draft, *grips)-1 {
        g := grips[it];
        p := apply(draft_pose, grip_at(*draft, g));
        chosen := grip_same(g, held) || (g.rib == picked_rib && pull != .ORBIT
            && ((g.kind == .POINT && (g.point == picked_point || g.point == 7 - picked_point))
            || (g.kind == .RIB && picked_point < 0)));
        under := grip_same(g, near);
        s := (vlen(p - eye_at)*0.0085 + 0.022)*(ifx under || chosen then 1.5 else 1.0);

        if g.kind == .POINT || g.kind == .SEED {
            if g.kind == .SEED && !under  s *= 0.6;
            ball(m, p, s, ifx chosen then tone(1, 0.75, 0.30, 0.8) else ifx under
                then tone(1, 1, 1, 0.9) else tone(0.80, 0.97, 1.0, 0.75));
            continue;
        }

        c := ifx g.kind == .BOW || g.kind == .STERN then tone(1.0, 0.36, 0.14, 0.8)
            else ifx g.kind == .RIB then tone(0.45, 0.90, 0.80, 0.7) else tone(1.0, 0.78, 0.25, 0.7);
        if under || chosen  c = tone(1, 0.95, 0.75, 0.9);
        s *= 1.15;
        block(m, .{p, draft_pose.rot}, .{}, .{s, s, s}, s*0.2, c);
    }

    if picked_rib >= 0 && picked_point >= 0 {
        p := rib_point(*draft, picked_rib, picked_point);
        s := arrow_size(apply(draft_pose, p));

        for a: 0..2 {
            d := arrow_axis(picked_point, a);
            live := cast(int)pull == cast(int)Pull.X + a;

            c := ifx live then tone(1, 1, 0.8, 0.8) else ifx a == 0 then tone(0.95, 0.25, 0.20, 0.6)
                else ifx a == 1 then tone(0.30, 0.85, 0.30, 0.6) else tone(0.25, 0.45, 1.0, 0.6);

            at :: (x: V3) -> V3 { return apply(draft_pose, x); }
            tube(m, at(p + d*(s*0.12)), at(p + d*(s*0.8)), s*0.022, s*0.022, 6, c);
            tube(m, at(p + d*(s*0.78)), at(p + d*(s*1.1)), s*0.075, 0.001, 8, c);
        }
    }
}

// The panel.
button :: (s: string, x: float, y: float, w: float, h: float, z: float, on := false, can :=
    true) -> bool {

    px := cur_x + screen_w*0.5;
    py := cur_y + screen_h*0.5;
    over := can && pull == .NONE && px >= x && px < x + w && py >= y && py < y + h;

    rect(x, y, w, h, ifx on then ink(0.98, 0.70, 0.38, 0.42) else ifx over
        then ink(0.45, 0.95, 0.92, 0.30) else ink(1, 1, 1, ifx can then 0.10 else 0.04));

    label(s, x + (w - wide_of(s, z))*0.5, y + (h - 7*z)*0.5, z,
        ink(0.97, 0.92, 0.85, ifx can then 1.0 else 0.4));

    return (over && pressed_left);
}

one_place :: (v: float) -> float { return floor_int(v*10 + 0.5)/10.0; }
tons :: (kg: float) -> string { return tprint("% kg", floor_int(kg)); }

// The next level of the Heartglass
grow_button :: (s: *Ship, core: int, me: *Player, x: float, y: float, w: float, z: float) -> float {
    level := part_level(s.parts[core]);
    if level == CORE_LEVELS {
        label(tprint("Heartglass level %, the last", level), x, y, z*0.85, ink(0.97, 0.92, 0.85, 0.6));
        return y + z*12;
    }
    metal := metal_to_grow(me, s.parts[core]);
    able  := metal >= 0;
    if !able  metal = s.parts[core].stuff;
    cost := level_cost(.CORE, level + 1);
    note := tprint("Heartglass to level %: % %", level + 1, cost, MATERIALS[metal].name);
    if button(note, x, y, w, z*15, z*0.85, false, able && order_is_free())
        client_order(.GROW, metal = metal);
    return y + z*17;
}

design_panel :: () {
    z := ui_scale();
    x := z*8;
    y := z*8;
    w := z*(PANEL_W - 16);
    white := ink(0.97, 0.92, 0.85);
    warm := ink(0.98, 0.70, 0.38);
    cold := ink(0.45, 0.95, 0.92);
    bad := ink(1, 0.35, 0.30);
    dim := ink(0.97, 0.92, 0.85, 0.6);

    me := client.now.players[client.id];
    k := docked_ship(*client.now, desk_now);
    rect(0, 0, z*PANEL_W, xx screen_h, ink(0.07, 0.05, 0.13, 0.72));
    label("SHIPYARD", x, y, z*2, warm);
    y += z*22;
    row := z*13;

    now := *client.now;
    if desk_now != client.id {
        label(tprint("Of %", called(now, desk_now)), x, y - z*4, z*0.85, dim);
        y += z*10;
    }
    lines :: (text: string, x: float, y: *float, w: float, z: float, c: u32) {
        y.* = label_lines(text, x, y.*, w, z*0.9, z*10, c) + z*4;
    }
    if k < 0 && !can_lay() {
        lines("The berth is free. Bring a ship close and slow down, and it is drawn in. Whoever docks a ship here can build on it.", x, *y, w, z, white);
        if button("Close", x, y + z*6, w, z*15, z)  designing = false;
        return;
    }
    if k >= 0 && !now.ships[k].dock {
        lines("A ship is being drawn into the berth.", x, *y, w, z, white);
        if button("Close", x, y + z*6, w, z*15, z)  designing = false;
        return;
    }
    if k >= 0 && !may_build(now, client.id, *now.ships[k]) {
        lines(tprint("% docked this ship and builds on it. They can let you help, here at the desk.", called(now, now.ships[k].owner - 1)), x, *y, w, z, white);
        if button("Close", x, y + z*6, w, z*15, z)  designing = false;
        return;
    }

    if k >= 0 {
        s := *client.now.ships[k];
        if s.laid > 0 {
            cw, cm := hull_cost(*s.hull);
            all := hull_ticks(cw + cm);
            label("Your hull takes shape", x, y, z, white);
            rect(x, y + z*12, w, z*4, ink(1, 1, 1, 0.12));
            rect(x, y + z*12, w*clamp01(1 - cast(float)s.laid/all), z*4, warm);
            label(tprint("% s", (s.laid + TICKS - 1)/TICKS), x, y + z*20, z*0.85, dim);
            if button("Close", x, y + z*34, w, z*15, z)  designing = false;
            return;
        }
        label(tprint("Mass  %", tons(s.mass)), x, y, z, white);
        y += z*11;

        label(tprint("Lift  %", tons(s.lift_cap/GRAVITY)), x, y, z, ifx s.lift_cap < s.mass*GRAVITY
            then bad else white);

        y += z*11;
        label(tprint("% engines  % sails set  % wings", s.engines, s.sails, s.wings), x, y, z, white);
        y += z*17;

        need :: (s: string, ok: bool, y: *float, x: float, z: float) {
            label(s, x + z*10, y.*, z, ifx ok then ink(0.97, 0.92, 0.85, 0.6)
                else ink(1, 0.55, 0.35));

            rect(x, y.* + z, z*5, z*5, ifx ok then ink(0.45, 0.95, 0.92) else ink(1, 0.35, 0.30));
            y.* += z*11;
        }

        need("A helm", s.helm >= 0, *y, x, z);
        need("Enough heartglass", s.lift_cap >= s.mass*GRAVITY, *y, x, z);
        sail := first_part(s, .SAIL) >= 0;    // with one the ship needs none of the rest
        need("An engine or a sail", s.engines > 0 || sail, *y, x, z);
        if s.engines || !sail {
            need("A fuel tank", s.tanks > 0, *y, x, z);
            need("Fuel in the tank", engines_run(s), *y, x, z);
        }
        core := first_part(s, .CORE);
        if core >= 0  y = grow_button(s, core, *me, x, y + z*2, w, z);
        y += z*4;
        can := order_is_free();

        if button("Scuttle, half back", x, y, w, z*15, z, scrap_asked, can && !s.pilot && s.owner == client.id + 1) {
            if scrap_asked {
                client_order(.SCRAP);
                scrap_asked = false;
            } else scrap_asked = true;
        }

        y += z*18;

        if scrap_asked {
            label("Press again to break it up", x, y - z, z*0.85, bad);
            y += z*10;
        }

        // Whom the owner lets build on this ship. It holds at once, there is nothing to accept.
        {
            y += z*2;
            label("WHO MAY BUILD WITH YOU", x, y, z*0.75, dim);
            y += z*10;
            shown := 0;
            for * o, i: now.players  if o.live && i != client.id && shown < 8 {
                asked := may_help(*now.yards[client.id], i);
                shown += 1;
                name := tprint(ifx asked then "% may build" else "Let % build", called(now, i));
                if button(name, x, y, w, z*15, z, asked) {
                    ask_invite = i;
                    latched |= .INVITE;
                }
                y += z*18;
            }
            if !shown {
                label("Nobody else is in the game", x, y, z*0.85, dim);
                y += z*14;
            }
        }

        if button("Close", x, y, w, z*15, z)  designing = false;
        return;
    }

    scrap_asked = false;
    third := (w - z*4)/3;

    if button("Skiff", x, y, third, row, z)  change_draft(hull_make(5, 6.5, 2.6, 1.2));

    if button("Sloop", x + third + z*2, y, third, row, z)
        change_draft(hull_make(7, 12, 4.4, 1.9));

    if button("Hauler", x + third*2 + z*4, y, third, row, z)
        change_draft(hull_make(10, 20, 7.0, 3.0));

    y += z*18;

    wide := 0.0;
    low := 100.0;

    for i: 0..draft.count-1  for j: 0..3 {
        p := rib_point(*draft, i, j);
        wide = max(wide, p.x*2);
        low = min(low, p.y);
    }

    step :: (s: string, x: float, y: float, w: float, z: float) -> int {
        label(s, x, y + z*2, z, ink(0.97, 0.92, 0.85));
        if button("-", x + w - z*32, y - z, z*15, z*12, z)  return -1;
        if button("+", x + w - z*15, y - z, z*15, z*12, z)  return 1;
        return 0;
    }

    n := step(tprint("% bays", draft.count - 1), x, y, w, z);
    if n > 0  add_bay();
    if n < 0  drop_bay();
    y += row;

    n = step(tprint("% m long", one_digit((draft.ribs[draft.count-1].z - draft.ribs[0].z)*STEP)), x, y, w, z);

    if n  stretch(1, 1, ifx n > 0 then 1.08 else 0.92);
    y += row;
    n = step(tprint("% m wide", one_digit(wide)), x, y, w, z);
    if n  stretch(ifx n > 0 then 1.08 else 0.92, 1, 1);
    y += row;
    n = step(tprint("% m deep", one_digit(-low)), x, y, w, z);
    if n  stretch(1, ifx n > 0 then 1.08 else 0.92, 1);
    y += z*14;
    label("Pull the balls and boxes", x, y, z*0.85, dim);
    y += z*14;

    cw, cm := hull_cost(*draft);

    for metal: 0..1 {
        chosen_one := ifx metal then draft_metal else draft_wood;
        label(tprint("% of %", ifx metal then "Fittings" else "Frame", MATERIALS[chosen_one].name), x, y, z, cold);

        label(tprint("%", ifx metal then cm else cw), x + w - z*18, y, z,
            ifx me.stock[ifx metal then draft_metal else draft_wood] < (ifx metal then cm else cw)
            then bad else white);

        y += z*10;

        // Four to a row
        COLUMNS :: 4;
        first := ifx metal then FIRST_METAL else 0;
        many  := ifx metal then MATERIALS.count - FIRST_METAL else FIRST_METAL;
        size  := (w + z*2)/COLUMNS;
        for i: 0..many-1 {
            j  := first + i;
            bx := x + (i % COLUMNS)*size;
            by := y + (i/COLUMNS)*z*17;
            if button("", bx, by, size - z*2, z*16, z, j == chosen_one) {
                if metal  draft_metal = j;
                else      draft_wood  = j;
            }
            icon := size - z*6;
            draw_icon_in(j, bx + z*2, by + z*5.5 - icon*0.5, icon, ifx me.stock[j] then cast(u32)0xffff_ffff else 0x60ff_ffff);
            n := tprint("%", me.stock[j]);
            label(n, bx + (size - z*2 - wide_of(n, z*0.65))*0.5, by + z*10.5, z*0.65, dim);
        }
        y += ((many + COLUMNS - 1)/COLUMNS)*z*17 + z;

        j := ifx metal then draft_metal else draft_wood;
        label(MATERIALS[j].note, x, y + z, z*0.85, dim);
        y += z*13;
    }

    label(tprint("Frame weighs %", tons(draft_ship.mass)), x, y, z, white);
    y += z*13;
    why := lay_why(now, client.id, desk_now);
    can := order_is_free() && me.stock[draft_wood] >= cw && me.stock[draft_metal] >= cm && !why;
    half := (w - z*3)/2;

    if button("Build hull", x, y, w, z*17, z, can, can) {
        if pull == .NONE  client_order(.BUILD, draft, draft_wood, draft_metal);
    }

    y += z*20;
    if button("Undo  Z", x, y, half, z*14, z, false, past_count > 0)  undo_draft();
    if button("Close", x + half + z*3, y, half, z*14, z)  designing = false;
    y += z*18;

    if why  label(why, x, y, z*0.85, bad);
    else if me.stock[draft_wood] < cw || me.stock[draft_metal] < cm
        label("Hold F on trees and spires", x, y, z*0.85, bad);
}

scrap_asked := false;

undo_draft :: () {
    if !past_count  return;
    past_count -= 1;
    draft = past[past_count];
    picked_rib = min(picked_rib, cast(int)draft.count - 1);
    draft_moved();
}

Grip_Kind :: enum u8 {
        NONE;
        POINT;     // one corner of a rib
        SEED;      // on the rail between two ribs: pulled, it becomes a point of a new one
        RIB;       // a whole rib
        SIDE;      // both sides of a bay
        BOTTOM;    // the keel of a bay
        BOW;       // the ends: out for more bays, in for fewer
        STERN;
    }
