// One tick of the game. The server, the client's prediction and the tests all run
// this file, so there is no second version of the rules to drift away from it.
TICKS       :: 60;
DT          :: 1.0/TICKS;
GRAVITY     :: 17.0;
MOST_PLAYERS :: 200;    // number+1 has to fit a byte
MAX_SHIPS   :: 200;    // the same
MAX_PARTS   :: 64;

// What a player asks for. Nothing else ever comes from a client.

// HOOK throws or lets go. THROW always throws, letting go of any rope first
Button :: enum_flags u32 {
    JUMP;
    SINK;
    SPRINT;
    HOOK;
    REEL;
    PAY;
    USE;
    PLACE;
    SALVAGE;
    RESPAWN;
    AIM;
    THROW;
    LIMP;
    SHOOT;     // the pistol
    RELOAD;
    SCAN;
    BANDAGE;   // puts one on
    MAKE;      // one more of a recipe: part is which, and turn its material times 16
    UNMAKE;    // stops making
    EAT;       // part: what, or 0 for whatever suits
    FILL;      // pours fuel from the pack into the ship underfoot
    WEAR;      // part: what goes on the back out of the pack, or 0 to take it off. With turn, onto that place
               // of the belt, from 1, or KEEP_NOTHING to take off what hangs there
    TAKE;      // out of the open chest. part: what, or TAKE_ALL
    LEARN;     // part: which blueprint, or below FIRST_PLAN which kind of part is opened
    DROP;      // part: what falls out of the pack, turn: how much of it
    CLIMB;     // holds on to rock, wood and hulls
    EMOTE;     // part: which
    MEND;      // the repair tool
    PUT;       // into the open chest of a ship. part: what, turn: how much of it
    INVITE;    // part: who may build on one's ship from now on, or no longer
}

// turn: DESIGN_HIGH, and the material times 16
DESIGN_HIGH :: 8;    // the last bit of a design, for which part has no room

Input :: struct {
    buttons: Button;
    side, forward: s8;
    yaw, pitch: float;
    turn: u16;
    part: u8;
    tool: u8;
    spin: u16;    // with PLACE: how far round the thing is turned, 65536 to a circle
}

Ship :: struct {
    live: bool;
    dock: bool;
    laid: s16;    // ticks until all of a new one is there. See hull_ticks
    owner: u8;    // who builds on it: whoever laid it down, or brought it to a berth last
    pilot: u8;    // player number+1, or 0. dock: held by its shipyard

    berth: u8;          // the shipyard, number+1, that holds it or draws it in. See berths.jai
    slip: Vector3;      // where the middle of its frame belongs there
    slip_yaw: float;    // and which way its bow points then
    flown: u8;          // player number+1 of the last pilot
    left: u8;           // server only: the shipyard, number+1, that it took off from just now

    version: u16;    // counts every change to the design
    empty: u16;      // ticks since anybody was aboard. server only
    pos, vel, spin: Vector3;
    rot: Quaternion;    // pos is the centre of mass, spin is in world space

    throttle, steer, lift: float;    // throttle stays where the pilot left it
    fuel: float;                     // in its tank
    hull: Hull;
    wood, metal: u8;    // the frame, and what it is made of

    walls, wall_hp: [MAX_CELLS] u8;    // material+1, or 0 for an open cell
    count: s32;
    parts: [MAX_PARTS] Part;

    wire_version: u16;    // client only: the version the last snapshot spoke of

    // From here on derived by ship_measure, never sent.
    mass, inv_mass, reach: float;
    com, inv_inertia: Vector3;

    cores, engines, wings, tanks, sails, helm: s32;    // sails: those that are set
    room: float;        // for fuel
    appetite: float;    // of all its engines
    sail_side: float;   // how far to the right of the middle its sails are, all together
    lift_cap: float;
    grip: float;    // of its wings on the air
    thrust, twist: Vector3;
    front, flank, belly: float;

    rib: [MAX_RIBS] [8] Vector3;    // the frame's points, right side up and left side down
}

Hook :: enum u8 {
    NONE;
    FLYING;
    HELD;
}

BENDS :: 4;

KEEPS :: 4;    // places on the belt

// A stack in the pack that hangs on the belt, and so stays with its owner through death. The things
// themselves are counted in Player.stock like all others, and are used up last.
Kept :: struct { stuff: u8; count: s16; }    // nothing hangs there if count is 0

Death :: enum u8 { STORM; FALL; SHOT; CANNON; BLAST; BEE; MANTA; }

Player :: struct {
    live: bool;
    alive: bool;
    grounded: bool;
    used: bool;

    ship: u8;    // ship number+1 whose frame pos and vel are in, or 0 for the world
    helm: u8;    // ship number+1 being steered
    gun: u8;
    reload: s16;    // part number+1 of the cannon being aimed, in ship
    heat: s16;      // of the cannon. At GUN_HOT it jams till most of that is gone
    jammed: bool;

    order: u8;    // the last order from this player that was dealt with
    pos, vel: Vector3;
    yaw, pitch: float;    // yaw and pitch are the aim

    face: float;    // which way the body stands
    hook: Hook;
    hook_ship: u8;    // ship number+1 the hook sits on, or 0
    hook_yard: u8;    // shipyard number+1 whose bubble it sits on, or 0
    hook_beast: u16;  // creature number+1 it sits in, or 0
    limp: u8;         // ticks before the body gets up again
    loose: bool;      // limp because they asked, until they ask again
    glide: bool;      // the glider is open
    emote: Emote;     // the gesture that is being made
    climb: bool;      // holding on to something with hands and feet
    low: bool;        // crouches
    climb_wait: s8;   // ticks before the hands take hold again
    back: u8;         // what is worn there, out of GOODS. 0 for nothing
    leap: bool;       // in the air from a jump, and not from a fall or a swing
    jump_due: s8;     // ticks for which a press of the key still counts
    sprint: float;    // from a walk, 0, to a run, 1

    hook_pos, hook_vel: Vector3;    // in the frame of hook_ship, or from the middle of hook_beast
    rope: float;    // free length from the last bend to the player
    bends: s8;
    bend: [BENDS] Vector3;    // where the rope lies over rock, oldest first

    air: s16;
    held: Button;    // ticks since the ground, and last tick's buttons

    tool: Tool;       // in the left hand
    rounds: u8;       // in the pistol
    load: u8;         // ticks until it is loaded
    shot_wait: u8;    // ticks until the next shot

    chest: s16;       // number+1 of the chest that is open before them, out of land.props,
                      // or below 0 one on a ship: see store_name
    holds: [STOCK] s16;    // and what is in it
    plans: u64;       // a bit for each blueprint learned
    finds: [FIND_WORDS] u64;    // a bit for each thing scanned: knowledge.jai
    knowledge: s16;   // points not spent yet
    opened: u16;      // a bit for each Part_Kind they were spent on
    scan: u8;         // ticks the scanner has been held on scan_on, one of finds. Server only
    scan_on: s16;

    look: u64;        // what they wear: looks.jai
    hp: float;
    stock: [STOCK] s16;    // of each material, then of each of GOODS
    kept: [KEEPS] Kept;    // and which of it hangs on the belt
    mend, mend_all: u8;    // ticks for which a bandage or food still heals, and at first
    mend_by: float;        // health a tick
    make: u8;              // the recipe being made, + 1
    make_of: u8;           // the material it is made of
    make_count: u8;        // how many times still, with the one in hand
    make_left: s16;        // ticks until that one is done
    work: s16;
    work_on: s32;     // what it was done on: see salvage
    dead_for: s16;

    hurt_by: u8;      // number+1 of whoever did harm last, for hurt_for more ticks
    hurt_for: s16;
    death:  Death;    // what they died of
    killer: u8;       // and by whose hand: number+1, or 0

    ghost: bool;      // flies through everything: admin.jai
    god:   bool;      // cannot be hurt
    asked: u8;        // the last thing asked in the admin menu that was dealt with
}

World :: struct {
    tick: u32;
    players: [MOST_PLAYERS] Player;
    ships: [MAX_SHIPS] Ship;
    gone: [(MAX_PROPS + 31)/32] u32;    // salvaged props
    left: [SHARDS*GROWN] u8;    // and which of their pieces still lie there, a bit each
    gone_version: u16;
    yards: [MOST_PLAYERS] Yard;
    yards_version: u16;
    loose: [LOOSE] Loose;
    loose_version: u16;

    hoards: [SHARDS*CHESTS] Hoard;    // server only
    stores: [MAX_SHIPS*SHIP_CHESTS] Store;    // the same
    growth: [SHARDS] float;                   // and this: how far each island is on its way back, up to 1
    balls: [MAX_BALLS] Ball;
    bags:  [BAGS] Bag;
    creatures: [CREATURES] Creature;
    bags_version: u16;
    stood: [MOST_PLAYERS] Vector3;    // server only: where each last had ground underfoot
    names: [MOST_PLAYERS] Name;       // kept while somebody is away
}

land: Land;

NAME_ROOM :: 16;
Name :: [NAME_ROOM] u8;    // plain letters, and nothing after the first 0

named :: (text: string) -> Name {
    n: Name;
    for 0..min(text.count, NAME_ROOM - 1)-1  n[it] = text[it];
    return clean_name(n);
}

name_text :: (n: *Name) -> string {
    s: string;
    s.data = n.data;
    while s.count < NAME_ROOM && n.*[s.count]  s.count += 1;
    return s;
}

// What one may be called: what can be printed, without blanks around it
clean_name :: (n: Name) -> Name {
    out: Name;
    k := 0;
    for n {
        if !it  break;
        if it < 32 || it > 126 || (it == 32 && !k)  continue;
        out[k] = it;
        k += 1;
    }
    while k && out[k-1] == 32 { k -= 1; out[k] = 0; }
    return out;
}

called :: (w: *World, i: int) -> string {
    s: string;
    s.data = w.names[i].data;
    while s.count < NAME_ROOM && w.names[i][s.count]  s.count += 1;
    return ifx s then s else tprint("Player %", i + 1);
}

prop_gone :: (w: *World, i: int) -> bool { return (w.gone[i >> 5] >> cast(u32)(i & 31)) & 1 != 0; }

// The pieces of something broken, or null for what has none
pieces_left :: (w: *World, i: int) -> *u8 {
    k := i % PROPS_PER_SHARD;
    return ifx k < GROWN then *w.left[shard_of(i)*GROWN + k] else null;
}

// Small math.
vlen :: (v: Vector3) -> float { return sqrt(v.x*v.x + v.y*v.y + v.z*v.z); }

unit :: (v: Vector3) -> Vector3 {
    l := vlen(v);
    return ifx l > 0.00001 then v*(1/l) else Vector3.{0, 1, 0};
}

turn :: (q: Quaternion, v: Vector3) -> Vector3 {
    u := Vector3.{q.x, q.y, q.z};
    t := cross(u, v)*2;
    return v + t*q.w + cross(u, t);
}

flip :: (q: Quaternion) -> Quaternion { return .{-q.x, -q.y, -q.z, q.w}; }
unturn :: (q: Quaternion, v: Vector3) -> Vector3 { return turn(flip(q), v); }

qmul :: (a: Quaternion, b: Quaternion) -> Quaternion {
    return .{a.w*b.x + a.x*b.w + a.y*b.z - a.z*b.y, a.w*b.y - a.x*b.z + a.y*b.w + a.z*b.x,
        a.w*b.z + a.x*b.y - a.y*b.x + a.z*b.w, a.w*b.w - a.x*b.x - a.y*b.y - a.z*b.z};
}

qunit :: (q: Quaternion) -> Quaternion {
    l := sqrt(q.x*q.x + q.y*q.y + q.z*q.z + q.w*q.w);
    if l < 0.00001  return .{0, 0, 0, 1};
    k := 1/l;
    return .{q.x*k, q.y*k, q.z*k, q.w*k};
}

about :: (axis: Vector3, angle: float) -> Quaternion {
    s := sin(angle*0.5);
    return .{axis.x*s, axis.y*s, axis.z*s, cos(angle*0.5)};
}

look :: (yaw: float, pitch: float) -> Vector3 {
    return .{sin(yaw)*cos(pitch), sin(pitch), -cos(yaw)*cos(pitch)};
}

clampf :: (x: float, a: float, b: float) -> float {
    return ifx x < a then a else ifx x > b then b else x;
}

wrap :: (a: float) -> float {
    x := a;
    while x > PI  x -= TAU;
    while x < -PI  x += TAU;
    return x;
}

toward :: (x: float, goal: float, step: float) -> float {
    return x + clampf(goal - x, -step, step);
}

times :: (a: Vector3, b: Vector3) -> Vector3 { return .{a.x*b.x, a.y*b.y, a.z*b.z}; }


// Ships.
ship_point :: (s: *Ship, local: Vector3) -> Vector3 { return s.pos + turn(s.rot, local - s.com); }
ship_local :: (s: *Ship, p: Vector3) -> Vector3 { return unturn(s.rot, p - s.pos) + s.com; }
ship_velocity :: (s: *Ship, p: Vector3) -> Vector3 { return s.vel + cross(s.spin, p - s.pos); }

ship_spin_from :: (s: *Ship, torque: Vector3) -> Vector3 {
    return turn(s.rot, times(unturn(s.rot, torque), s.inv_inertia));
}

ship_push :: (s: *Ship, p: Vector3, impulse: Vector3) {
    if s.dock  return;
    s.vel += impulse*s.inv_mass;
    s.spin += ship_spin_from(s, cross(p - s.pos, impulse));
}

ship_give :: (s: *Ship, p: Vector3, n: Vector3) -> float {
    if s.dock  return 0;
    r := p - s.pos;
    return s.inv_mass + dot(cross(ship_spin_from(s, cross(r, n)), r), n);
}

ship_forces :: (w: *World, i: int, server: bool) {
    s    := *w.ships[i];
    tick := w.tick;
    if s.dock {
        s.vel = .{};
        s.spin = .{};

        if !s.pilot || (s.lift < 0.2 && abs(s.throttle) < 0.1) || s.lift_cap < s.mass*GRAVITY {
            settle(s);
            return;
        }

        cast_off(w, s, server);
    }

    if !s.pilot && s.pos.y*s.lift > ALONE_FAR*abs(s.lift)  s.lift = 0;

    drawn: Vector3;
    round, near := 0.0;
    if s.berth { drawn, round = berth_draws(s); near = slip_near(s); }

    weather := weather_at(s.pos);
    v := unturn(s.rot, s.vel - air_at(weather, s.pos, tick));
    go := -unturn(s.rot, s.vel).z;

    // Lift. The glass carries the weight and holds the height it is given. What is
    // left over is what the ship climbs with. Too heavy, and it sinks however hard you pull.
    cap := s.lift_cap;
    weight := s.mass*GRAVITY;

    spare := clampf(cap/weight - 1, 0, 1);
    climb := s.lift*(ifx s.lift > 0 then 1.5 + 5*spare else 6.0);

    hold := clampf(s.mass*(GRAVITY + 2.2*(climb - s.vel.y)), 0, cap);
    if near && abs(s.lift) < 0.05  hold = min(weight, cap);    // the berth moves it up and down then
    force := Vector3.{0, hold - weight, 0} + drawn*s.mass;

    // Thrust, and a push off centre turns the ship a little: lopsided ships feel lopsided.
    push := ifx engines_run(s) then s.throttle*ENGINE_THRUST else 0.0;
    if push  s.fuel = max(0.0, s.fuel - abs(s.throttle)*s.appetite*BURN*DT
        *(1 + (WALLS[weather.kind].burn - 1)*weather.full));
    force += turn(s.rot, s.thrust*push);

    torque := turn(s.rot, s.twist*push)*0.12;
    torque.x *= 0.3;
    torque.z *= 0.3;

    // Sails push along the bow, as the wind allows.
    if s.sails {
        bow  := turn(s.rot, .{0, 0, -1});
        full := sail_fills(bow, wind_blows(tick))*SAIL_PUSH*(1 - near);
        force  += bow*(full*s.sails);
        torque += turn(s.rot, .{0, -s.sail_side*full*0.12, 0});
    }

    // Air. A keel resists sideways motion, and wings make the ship go where it points.
    keel := 1 + 0.22*s.grip;

    drag := Vector3.{v.x*(60 + 10*abs(v.x))*(0.6 + 0.12*s.flank)*keel,
        v.y*(40 + 6*abs(v.y))*(0.5 + 0.02*s.belly), v.z*(60 + 34*abs(v.z))*(0.9 + 0.10*s.front)};

    // Never more than would stop it within the tick, or a light ship would shake itself apart.
    lim := s.mass*TICKS*0.5;

    drag = .{clampf(drag.x, -lim*abs(v.x), lim*abs(v.x)),
        clampf(drag.y, -lim*abs(v.y), lim*abs(v.y)), clampf(drag.z, -lim*abs(v.z), lim*abs(v.z))};

    force -= turn(s.rot, drag);
    s.vel += force*(s.inv_mass*DT);

    // Attitude. Steering asks for a rate, and size and wings decide how fast it is reached.
    flow := clampf(abs(go)/14, 0, 1);
    grip := 1 - 1/(1 + 0.28*s.grip*(0.35 + 0.65*flow));

    rate := -s.steer*(0.20 + 0.48*grip)*(ifx go < -1 then -1.0 else 1.0) + round;
    lean := -s.steer*0.34*flow*grip;
    nose := s.lift*0.16*flow;

    round_now := unturn(s.rot, s.spin);
    level := unturn(s.rot, .{0, 1, 0});

    want := Vector3.{(level.z + sin(nose))*2.4, rate, (-level.x + sin(lean))*2.4};
    if level.y < 0  want.z = 2.4;    // upside down: roll out of it rather than balance there
    quick := 1.1 + 2.6*grip;
    dw := (want - round_now)*(quick*DT);
    most := (0.9 + 2.5*grip)*DT;

    dw = .{clampf(dw.x, -most*2, most*2), clampf(dw.y, -most, most), clampf(dw.z, -most*2, most*2)};
    s.spin += turn(s.rot, dw + shaken(weather, s, i, tick)*DT) + ship_spin_from(s, torque)*DT;
}

//
// The wind, for sails. It is the same everywhere, and slowly comes round.
//

SAIL_PUSH :: 2300.0;    // of one with the wind behind it: less than half of an iron engine

// In m/s, where it blows to
wind_blows :: (tick: u32) -> Vector3 {
    t := (tick % (100000*TICKS))*DT;
    yaw := 2.2 + 1.1*sin(t*0.0040) + 0.7*sin(t*0.0113 + 2);
    return look(yaw, 0)*(8 + 1.5*sin(t*0.021));
}

// From 1 with the wind behind to 0 with the bow about 40 degrees from it
sail_fills :: (bow: Vector3, wind: Vector3) -> float {
    along := dot(bow, wind)/max(vlen(wind), 0.01);
    return pow(clampf((along + 0.77)/1.77, 0, 1), 0.7);
}

// A ship under sail that nobody is on would be gone for ever, so its sails come down.
EMPTY_TICKS :: 60*30;

sails_step :: (w: *World) {
    for * s, k: w.ships  if s.live {
        if !s.sails { s.empty = 0; continue; }
        aboard := false;
        for w.players  if it.live && it.ship == k + 1  aboard = true;
        if aboard || s.dock { s.empty = 0; continue; }
        s.empty += 1;
        if s.empty < EMPTY_TICKS  continue;
        for * s.parts  if it_index < s.count && it.kind == .SAIL  it.slot = 0;
        ship_changed(s);
    }
}

ALONE_FAR :: 700.0;    // so high or low a ship that nobody steers holds its height

CRASH :: 4.0;    // m/s that a hull takes without harm

Contact :: struct {
    p, n: Vector3;
    deep: float;
    part: s32;
}

// The points a hull is felt by: every corner of its frame, the middle of every wall, and its parts.
TOUCH_MAX :: MAX_RIBS*8 + MAX_CELLS + MAX_PARTS*3;

touch_points :: (s: *Ship, at: *[TOUCH_MAX] Vector4,
    id: *[TOUCH_MAX] s32) -> int {

    n := 0;

    add :: (at: *[TOUCH_MAX] Vector4, id: *[TOUCH_MAX] s32, n: *int, p: Vector3, r: float, i: int) {
        at.*[n.*] = .{p.x, p.y, p.z, r};
        id.*[n.*] = xx i;
        n.* += 1;
    }

    ribs := cast(int)s.hull.count;

    for i: 0..ribs-1
        for k: 0..7  add(at, id, *n, s.rib[i][k], 0.12, WALL_ID + min(i, ribs - 2)*STRIPS + k);

    w: [4] Vector3 = ---;

    for c: 0..MAX_CELLS-1  if cell_solid(s, c) && cell_points(s, c, *w)
        add(at, id, *n, (w[0] + w[1] + w[2] + w[3])*0.25, 0.12, WALL_ID + c);

    for i: 0..s.count-1 {
        k := s.parts[i];
        q := part_turn(k);
        if k.kind == .CANNON {    // the foot, and both ends of the barrel
            _, box := boxes_of(k);
            add(at, id, *n, part_at(k) + turn(q, box[0].mid), 0.38, i);
            r   := box[1].half.x;
            mid := part_at(k) + turn(q, box[1].mid);
            e   := turn(q, .{0, 0, box[1].half.z - r});
            add(at, id, *n, mid + e, r, i);
            add(at, id, *n, mid - e, r, i);
            continue;
        }
        h := PARTS[k.kind].half;
        add(at, id, *n, part_middle(k), min(h.x, min(h.y, h.z)) + 0.05, i);
        if k.kind == {    // both ends of what is long
            case .WING;    add(at, id, *n, part_at(k) + turn(q, .{0, h.y*2 - 0.2, 0}), 0.2, i);
            case .ENGINE;
                e := turn(q, .{0, 0, h.z - h.x});
                add(at, id, *n, part_middle(k) + e, h.x, i);
                add(at, id, *n, part_middle(k) - e, h.x, i);
        }
    }

    return n;
}

MAX_CONTACTS :: 8;

keep_contact :: (list: [] Contact, n: *int, c: Contact) {
    if n.* < MAX_CONTACTS {
        list[n.*] = c;
        n.* += 1;
        return;
    }

    low := 0;
    for 1..MAX_CONTACTS-1  if list[it].deep < list[low].deep  low = it;

    if c.deep > list[low].deep  list[low] = c;
}

prop_probe :: (p: *Prop, at: Vector3) -> distance: float, normal: Vector3 {
    best := 100000.0;
    n := Vector3.{0, 1, 0};

    for p.first..p.first+p.solids-1 {
        s := *land.solids[it];
        far := vlen(at - s.mid) - s.size;
        if far > best || (far > 4 && far > best - 1)  continue;

        if far > 4 {
            best = far;
            n = unit(at - s.mid);
            continue;
        }

        d, m := solid_probe(s, at);

        if d < best {
            best = d;
            n = m;
        }
    }

    return best, n;
}

// The solids a ball might touch, gathered once so that the small steps are cheap.
Near :: struct {
    count: int;
    list: [600] *Solid;
}

gather_solids :: (w: *World, at: Vector3, r: float, out: *Near) {
    take :: (at: Vector3, r: float, out: *Near, first: s32, count: s32) {
        for first..first+count-1 {
            s := *land.solids[it];
            g := at - s.mid;
            m := s.size + r;

            if dot(g, g) < m*m && out.count < out.list.count {
                out.list[out.count] = s;
                out.count += 1;
            }
        }
    }

    for * s, si: land.shards {
        q := at - s.center;
        reach := s.radius*1.9 + r;

        if q.x*q.x + q.z*q.z > reach*reach || q.y > s.radius*0.5 + 60 + r
            || q.y < -s.depth*1.6 - 40 - r
            continue;

        for s.first_rock..s.first_rock+s.rocks-1 {
            p := *land.rocks[it];
            g := at - p.mid;
            m := p.size + r;
            if p.solids && dot(g, g) < m*m  take(at, r, out, p.first, p.solids);
        }

        for i: si*PROPS_PER_SHARD..(si + 1)*PROPS_PER_SHARD-1 {
            p := *land.props[i];
            if p.kind == .NONE  continue;
            g := at - p.mid;
            m := p.size + r;
            if prop_gone(w, i) {
                left := pieces_left(w, i);
                g = at - p.at;
                if left && left.* && dot(g, g) < PIECES_FAR*PIECES_FAR
                    for 0..p.pieces-1  if left.* & cast(u8)(1 << it)
                        take(at, r, out, xx (p.first_piece + it), 1);
                continue;
            }
            if dot(g, g) < m*m  take(at, r, out, p.first, p.solids);
        }
    }
}

// A bare corner of the frame has nothing to lose, so a blow there goes to the wall or part nearest to it.
nearest_solid :: (s: *Ship, id: s32, at: Vector3) -> s32 {
    if id < WALL_ID || s.walls[id - WALL_ID]  return id;

    found := id;
    best  := 1000000.0;
    local := ship_local(s, at);
    q: [4] Vector3 = ---;

    look_at :: (best: *float, found: *s32, local: Vector3, p: Vector3, i: int) {
        d := dot(p - local, p - local);
        if d < best.* { best.* = d; found.* = xx i; }
    }

    for c: 0..MAX_CELLS-1
        if s.walls[c] && cell_points(s, c, *q)  look_at(*best, *found, local, (q[0] + q[1] + q[2] + q[3])*0.25, WALL_ID + c);

    for i: 0..s.count-1  look_at(*best, *found, local, part_at(s.parts[i]), i);
    return found;
}

ship_collide :: (w: *World, si: int, server: bool) {
    s := *w.ships[si];
    if s.dock  return;
    list: [MAX_CONTACTS] Contact;
    n := 0;

    near: Near = ---;
    near.count = 0;
    touching := false;

    for * k, ki: land.shards {
        d := s.pos - k.center;
        reach := k.radius*1.3 + s.reach;

        if d.x*d.x + d.z*d.z > reach*reach || abs(d.y) > k.depth*1.6 + 60 + s.reach
            continue;

        touching = true;
    }

    pts: [TOUCH_MAX] Vector4 = ---;
    ids: [TOUCH_MAX] s32 = ---;

    if touching  gather_solids(w, s.pos, s.reach + 0.5, *near);

    if touching  for i: 0..touch_points(s, *pts, *ids)-1 {
        r := pts[i].w;
        p := ship_point(s, .{pts[i].x, pts[i].y, pts[i].z});

        d, m := land_probe(*land, p);
        if d < r  keep_contact(list, *n, .{p - m*r, m, r - d, ids[i]});

        for k: 0..near.count-1 {
            o := near.list[k];
            g := p - o.mid;
            if dot(g, g) > (o.size + r)*(o.size + r)  continue;
            d2, m2 := solid_probe(o, p);
            if d2 < r  keep_contact(list, *n, .{p - m2*r, m2, r - d2, ids[i]});
        }
    }

    hard := 0.0;
    hit: s32 = -1;
    hit_at: Vector3;

    for round: 0..5  for k: 0..n-1 {
        c := list[k];
        v := ship_velocity(s, c.p);
        into := dot(v, c.n);

        if round == 0 && -into > hard {
            hard = -into;
            hit = c.part;
            hit_at = c.p;
        }

        want := min((c.deep - 0.02)*6, 3.0);
        if want < 0  want = 0;

        j := (want - into)/ship_give(s, c.p, c.n);
        if j <= 0  continue;

        ship_push(s, c.p, c.n*j);
        v = ship_velocity(s, c.p);
        slide := v - c.n*dot(v, c.n);
        sl := vlen(slide);

        if sl > 0.01 {
            t := slide*(1/sl);
            f := min(0.35*j, sl/ship_give(s, c.p, t));
            ship_push(s, c.p, t*-f);
        }
    }

    if server && hard > CRASH && hit >= 0 {
        damage(s, nearest_solid(s, hit, hit_at), (hard - CRASH)*18);
        sweep_dead_parts(s);
    }
}

ships_meet :: (w: *World, ai: int, bi: int, server: bool) {
    a := *w.ships[ai];
    b := *w.ships[bi];
    g := a.pos - b.pos;
    if vlen(g) > a.reach + b.reach || (a.dock && b.dock)  return;

    pts: [TOUCH_MAX] Vector4 = ---;
    ids: [TOUCH_MAX] s32 = ---;

    for swap: 0..1 {
        n := 0;
        list: [MAX_CONTACTS] Contact;

        for i: 0..touch_points(a, *pts, *ids)-1 {
            p := ship_point(a, .{pts[i].x, pts[i].y, pts[i].z});
            r := pts[i].w;
            if vlen(p - b.pos) > b.reach + 0.5  continue;

            q := ship_local(b, p);
            d, m := parts_probe(b, q, r);
            if d < r  keep_contact(list, *n, .{p, turn(b.rot, m), r - d, ids[i]});
        }

        for k: 0..n-1 {
            c := list[k];
            into := dot(ship_velocity(a, c.p) - ship_velocity(b, c.p), c.n);

            if server && into < -CRASH  damage(a, c.part, (-into - CRASH)*16);
            j := (min(c.deep*5, 3.0) - into)/(ship_give(a, c.p, c.n) + ship_give(b, c.p, c.n));
            if j <= 0  continue;

            ship_push(a, c.p, c.n*j);
            ship_push(b, c.p, c.n*-j);
        }

        t := a;
        a = b;
        b = t;
    }

    if server {
        sweep_dead_parts(a);
        if b.live  sweep_dead_parts(b);
    }
}

ship_move :: (s: *Ship) {
    top := vlen(s.vel);
    if top > 90  s.vel *= 90/top;
    w := vlen(s.spin);
    if w > 3  s.spin *= 3/w;

    s.pos += s.vel*DT;
    w = vlen(s.spin);
    if w > 0.00001  s.rot = qunit(qmul(about(s.spin*(1/w), w*DT), s.rot));
}

PIECES_FAR :: 14.0;    // from the foot of what they were

// Rays, for the hook, building and salvage.
Ray_Hit :: struct {
    yes: bool;
    t: float;
    ship: u8;
    part: s32 = -1;
    prop: s32 = -1;
    piece: s32 = -1;    // of it, when it is broken
    yard: u8;    // number+1 of the shipyard whose bubble it is
    beast: u16;  // number+1 of the creature. Only a rope asks for them
    normal: Vector3;
}

ray_box :: (o: Vector3, d: Vector3, h: Vector3) -> bool, float, Vector3 {
    lo := 0.0;
    hi := 1000000.0;
    n: Vector3;
    oo := o;
    dd := d;
    hh := h;

    for 0..2 {
        a := (*oo.x)[it];
        b := (*dd.x)[it];
        e := (*hh.x)[it];

        if abs(b) < 0.000001 {
            if abs(a) > e  return false, 0, n;
            continue;
        }

        t0 := (-e - a)/b;
        t1 := (e - a)/b;
        s := -1.0;

        if t0 > t1 {
            t := t0;
            t0 = t1;
            t1 = t;
            s = 1;
        }

        if t0 > lo {
            lo = t0;
            n = .{};
            (*n.x)[it] = s;
        }

        if t1 < hi  hi = t1;
        if lo > hi  return false, 0, n;
    }

    return lo > 0, lo, n;
}

passes :: (o: Vector3, d: Vector3, far: float, mid: Vector3, size: float) -> bool {
    g := mid - o;
    along := clampf(dot(g, d), 0, far);
    q := g - d*along;
    return dot(q, q) < size*size;
}

trace :: (h: *Ray_Hit, o: Vector3, d: Vector3, first: s32, count: s32, name: s32, leaves: bool) {
    for k: first..first+count-1 {
        s := *land.solids[k];
        if !leaves && is_leaves(s)  continue;
        if !passes(o, d, h.t, s.mid, s.size)  continue;

        along := dot(s.mid - o, d);
        u := max(0.0, along - s.size);
        stop := min(h.t, along + s.size);

        for 0..63 {
            if u >= stop  break;
            e, m := solid_probe(s, o + d*u);

            if e < 0.015 {
                h.yes = true;
                h.t = u;
                h.prop = name;
                h.piece = -1;
                h.normal = m;
                break;
            }

            u += max(e*0.75, 0.02);
        }
    }
}

ray_land :: (w: *World, o: Vector3, d: Vector3, far: float, leaves := true) -> Ray_Hit {
    h: Ray_Hit;
    h.t = far;

    for * s, si: land.shards {
        q := o - s.center;
        r := s.radius*1.8 + s.depth*0.5;
        b := dot(q, d);
        c := dot(q, q) - r*r;
        disc := b*b - c;
        if disc < 0 && c > 0  continue;

        root := ifx disc > 0 then sqrt(disc) else 0.0;
        t := max(0.0, -b - root);
        end := min(h.t, -b + root);
        last := t;
        steps := 0;

        while t < end && steps < 400 {
            steps += 1;
            dist, m := shard_probe(s, o + d*t);

            if dist < 0.02 {
                lo := last;
                hi := t;

                for 0..9 {
                    mid := (lo + hi)*0.5;

                    if shard_probe(s, o + d*mid) < 0  hi = mid;
                    else  lo = mid;
                }

                h.yes = true;
                h.t = hi;
                h.normal = m;
                h.prop = -1;
                h.piece = -1;
                break;
            }

            last = t;
            t += ifx dist > 900 then 2.0 else clampf(dist*0.6, 0.08, 12);
        }

        for i: si*PROPS_PER_SHARD..(si + 1)*PROPS_PER_SHARD-1 {
            p := *land.props[i];
            if p.kind == .NONE  continue;
            if prop_gone(w, i) {
                left := pieces_left(w, i);
                if left && left.* && passes(o, d, h.t, p.at, PIECES_FAR)
                    for 0..p.pieces-1  if left.* & cast(u8)(1 << it) {
                        before := h.t;
                        trace(*h, o, d, xx (p.first_piece + it), 1, xx i, leaves);
                        if h.t < before  h.piece = xx it;
                    }
                continue;
            }

            if passes(o, d, h.t, p.mid, p.size)
                trace(*h, o, d, p.first, p.solids, xx i, leaves);
        }

        for s.first_rock..s.first_rock+s.rocks-1 {
            p := *land.rocks[it];
            if p.solids && passes(o, d, h.t, p.mid, p.size)
                trace(*h, o, d, p.first, p.solids, -2, leaves);
        }
    }

    return h;
}

// part: see WALL_ID
ray_ships :: (w: *World, o: Vector3, d: Vector3, far: float, skip: u8 = 0) -> Ray_Hit {
    h: Ray_Hit;
    h.t = far;

    for * s, si: w.ships  if is_solid(s) && si + 1 != skip {
        g := s.pos - o;
        along := clampf(dot(g, d), 0, h.t);
        if vlen(o + d*along - s.pos) > s.reach  continue;

        lo := ship_local(s, o);
        ld := unturn(s.rot, d);

        found :: (h: *Ray_Hit, si: int, ld: Vector3, t: float, id: int, n: Vector3) {
            h.yes = true;
            h.t = t;
            h.ship = xx (si + 1);
            h.part = xx id;
            h.normal = ifx dot(n, ld) > 0 then n*-1 else n;
        }

        for i: 0..s.count-1 {
            k := s.parts[i];
            r := part_turn(k);

            boxes, box := boxes_of(k);
            for 0..boxes-1 {
                ok, t, n := ray_box(unturn(r, lo - part_at(k)) - box[it].mid, unturn(r, ld), box[it].half);
                if ok && t < h.t  found(*h, si, ld, t, i, turn(r, n));
            }
        }

        for c: 0..MAX_CELLS-1  if cell_solid(s, c) {
            t, n := ray_cell(s, c, lo, ld);
            if t > 0 && t < h.t  found(*h, si, ld, t, WALL_ID + c, n);
        }
    }

    return h;
}

ray_all :: (w: *World, o: Vector3, d: Vector3, far: float) -> Ray_Hit {
    a := ray_land(w, o, d, far);
    b := ray_ships(w, o, d, a.t);
    return ifx b.yes then b else a;
}

// A bubble stands around every berth, as large as the largest hull there can be, whatever lies in it. It
// goes when a ship takes off, and is back when the berth takes hold of one again. Ropes hold on it from
// either side, and everything else goes through. size: 0 when there is none.
BUBBLE :: 25.0;

bubble :: (w: *World, yard: int) -> mid: Vector3, size: float {
    y := *w.yards[yard];
    if !y.live  return .{}, 0;
    k := docked_ship(w, yard);
    if k < 0 && y.away  return .{}, 0;
    return bubble_middle(w, y, k), BUBBLE;
}

// Where it is, or would be. One can build there also while it is not to be seen.
bubble_middle :: (w: *World, y: *Yard, ship: int) -> Vector3 {
    if ship < 0  return y.pos + look(y.yaw, 0)*(BERTH_FAR + 2) + .{0, 1, 0};
    s := *w.ships[ship];
    long := (s.rib[0][2].z + s.rib[s.hull.count-1][2].z)*0.5;
    return s.slip + turn(slip_turn(s), .{0, 0, long});    // about the frame in its place, so that it stays put
}

ROPE_GRACE :: 0.35;    // metres by which a hook may miss a creature

// Everything a rope holds on.
ray_rope :: (w: *World, o: Vector3, d: Vector3, far: float) -> Ray_Hit {
    h := ray_all(w, o, d, far);
    for i: 0..MOST_PLAYERS-1 {
        mid, size := bubble(w, i);
        if !size  continue;
        g := o - mid;
        b := dot(g, d);
        root := b*b - dot(g, g) + size*size;
        if root <= 0  continue;
        root = sqrt(root);
        t := -b - root;
        if t <= 0  t = -b + root;
        if t <= 0 || t >= h.t  continue;
        h = .{yes = true, t = t, yard = xx (i + 1), normal = unit(g + d*t)};
    }
    which, t := creature_on_way(w, o, d, h.t, ROPE_GRACE);
    if which >= 0  h = .{yes = true, t = t, beast = xx (which + 1), normal = d*-1};
    return h;
}


// A client works out what is close to it as the server does. Whatever is farther off, or behind the
// nearest few in a crowd, only goes on as it went until there is word of it.
NEAR_PEOPLE :: 16;
NEAR_SHIPS  :: 10;
NEAR_REACH    :: 350.0;

Close :: struct {
    person: [MOST_PLAYERS] bool;
    ship:   [MAX_SHIPS] bool;
}

find_close :: (w: *World, me: int, out: *Close) {
    p  := *w.players[me];
    at := player_place(w, p);
    far: [MOST_PLAYERS] float = ---;
    for * q, i: w.players  far[i] = ifx q.live && i != me then vlen(player_place(w, q) - at) else 1.0e9;
    keep_nearest(far, NEAR_PEOPLE, *out.person);
    for * s, i: w.ships  far[i] = ifx s.live then max(vlen(s.pos - at) - s.reach, 0.0) else 1.0e9;
    keep_nearest(far, NEAR_SHIPS, *out.ship);
    out.person[me] = true;
    if p.ship       out.ship[p.ship-1] = true;
    if p.hook_ship  out.ship[p.hook_ship-1] = true;
}

keep_nearest :: (far: [] float, most: int, out: *[MOST_PLAYERS] bool) {
    best: [NEAR_PEOPLE] int = ---;
    n := 0;
    for d, i: far {
        if d > NEAR_REACH || (n == most && d >= far[best[n-1]])  continue;
        k := ifx n < most then n else n - 1;
        while k > 0 && far[best[k-1]] > d { best[k] = best[k-1]; k -= 1; }
        best[k] = i;
        if n < most  n += 1;
    }
    for 0..n-1  out.*[best[it]] = true;
}

// me: for a client, whose picture of the world it is
world_step :: (w: *World, inputs: *[MOST_PLAYERS] Input, server: bool, me := -1) {
    w.tick += 1;
    close: Close;
    all := me < 0;
    if !all  find_close(w, me, *close);

    for * p, i: w.players  if p.live {
        if all || close.person[i]  player_controls(w, i, (inputs.*)[i], server);
        else if p.alive  p.pos += p.vel*DT;
    }
    for * s: w.ships  if s.live && (all || close.ship[it_index])  ship_forces(w, it_index, server);
    for * p, i: w.players  if p.live && p.alive && (all || close.person[i])  rope_step(w, p, (inputs.*)[i]);

    for * s, i: w.ships  if s.live && (all || close.ship[i]) {
        ship_collide(w, i, server);
        for j: i+1..MAX_SHIPS-1  if s.live && w.ships[j].live && (all || close.ship[j])
            ships_meet(w, i, j, server);
    }

    for * s: w.ships  if s.live {
        ship_move(s);
        if s.laid > 0  s.laid -= 1;

        if server && (s.pos.y < WORLD_FLOOR - 60 || !solid_count(s)) {    // fallen out of the world, or only a frame
            s.live = false;
            s.version += 1;
        }
    }

    for * p, i: w.players  if p.live && (all || close.person[i])  move_player(w, p, (inputs.*)[i], server);
    balls_step(w, server);
    creatures_step(w, server);
    if server { batter(w); sails_step(w); bags_step(w); chests_step(w); berths_step(w); regrow(w); }
}
