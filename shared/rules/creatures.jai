//
// What lives in the sky besides people. Bees keep to their island and mind their own business until one of
// them is hurt. Mantas circle over the islands further out, and go for whoever they see close by.
//
// Only the server decides what they do, and only where somebody is near. A client is told where they are a few
// times a second and moves them on in between.
//

Creature_Kind :: enum u8 { BEE; MANTA; }

Creature_Rule :: struct {
    name:   string;
    hp:     float;
    wide:   float;    // from the middle to where a bullet still hits
    tall:   float;
    calm:   float;    // metres a second
    fast:   float;
    turns:  float;    // how quickly it can change where it is going
    hurt:   float;    // what one blow takes
    touch:  float;    // from how near
    far:    float;    // from home, before it gives up
    drops:  int;
    count:  int;
    mass:   float;    // against a person who hangs on it
}

CREATURE_RULES :: Creature_Rule.[
    // name         hp   wide tall calm fast turns hurt touch far  drops  count mass
    .{"Bee",        40,  0.5, 0.5, 1.6,  7, 4.0,   7, 1.3,  70, FUEL,  5,  140},
    .{"Sky manta", 160,  2.2, 0.8, 6.5, 15, 1.9,  22, 2.6, 280, CLOTH, 8,  700},
];

BEES        :: 3;     // on each island
MOST_MANTAS :: 4;     // over one region. How many there are goes by its tier: see made_of_creature
FIRST_MANTA :: SHARDS*BEES;
CREATURES   :: FIRST_MANTA + REGIONS.count*MOST_MANTAS;

BEE_ANGER    :: 60*20;     // ticks
BEE_CALLS    :: 15.0;      // metres from which the others come to help
MANTA_SEES   :: 45.0;
MANTA_ANGER  :: 60*10;     // after it has lost sight of them
MANTA_CLIMB  :: 60*3;      // between two swoops
MANTA_WEAR   :: 30.0;      // of the part of a ship that it rams
CREATURE_NEAR :: 420.0;    // from somebody, for it to move at all
CREATURE_BACK :: 60*60*10; // ticks until another takes the place of a dead one
CREATURE_GONE :: 120;      // for this long everybody is told that it died

Creature :: struct {
    made:   bool;       // server only
    live:   bool;       // client: whether the server spoke of it
    angry:  bool;
    target: u8;         // player number+1. server only, like the rest below
    pos, vel: Vector3;
    hp:     float;
    anger:  s16;        // ticks of it that are left
    away:   s16;        // ticks for which it gathers itself before the next blow
    back:   s32;        // dead: ticks until there is another
}

creature_kind :: (i: int) -> Creature_Kind { return ifx i < FIRST_MANTA then .BEE else .MANTA; }

first_shard :: (region: int) -> int {
    n := 0;
    for 0..region-1  n += REGIONS[it].shards;
    return n;
}

// Whether there is one of this number at all, the middle of where it lives, and how wide its circles are
made_of_creature :: (i: int) -> yes: bool, home: Vector3, round: float {
    if i < FIRST_MANTA {
        s     := *land.shards[i/BEES];
        angle := cast(float)(s.seed%100)*0.1;    // one swarm
        apart := (i % BEES)*TAU/BEES;
        for 0..11 {    // not over the hole of a ring or the gap of a broken island
            inside := shard_heights(s, cos(angle)*s.radius*0.5, sin(angle)*s.radius*0.5);
            if inside  break;
            angle += TAU/12;
        }
        x, z  := cos(angle)*s.radius*0.5 + cos(apart)*3, sin(angle)*s.radius*0.5 + sin(apart)*3;
        inside, top := shard_heights(s, x, z);
        return true, s.center + .{x, (ifx inside then top else 0.0) + 5, z}, 7;
    }
    region := (i - FIRST_MANTA)/MOST_MANTAS;
    k      := (i - FIRST_MANTA)%MOST_MANTAS;
    count  := ifx region then REGIONS[region].tier + 1 else 1;
    if k >= count  return false, .{}, 0;
    // The first island of all is where everybody begins, and stays quiet.
    s := *land.shards[first_shard(region) + ifx region then k%REGIONS[region].shards else REGIONS[0].shards-1];
    return true, s.center + .{0, 26 + k*9.0, 0}, s.radius*1.1 + 18 + k*8;
}

// Where it would be now if nobody had bothered it
creature_round :: (i: int, home: Vector3, round: float, tick: u32) -> Vector3 {
    rule := CREATURE_RULES[creature_kind(i)];
    lap  := cast(u32)(TAU*round/rule.calm*TICKS);
    a    := cast(float)((tick + cast(u32)i*977) % lap)/lap*TAU;
    bob  := sin(a*3)*ifx i < FIRST_MANTA then 1.0 else 5.0;
    return home + .{cos(a)*round, bob, sin(a)*round};
}

// Whether nothing stands between it and a person
creature_sees :: (w: *World, from: Vector3, p: *Player, far: float) -> bool {
    way := player_place(w, p) + .{0, 0.4, 0} - from;
    l   := vlen(way);
    if l > far  return false;
    if l < 0.1  return true;
    d := way*(1/l);
    return !ray_land(w, from, d, l, false).yes && !ray_ships(w, from, d, l).yes;
}

creature_hurt :: (w: *World, i: int, amount: float, by: u8) {
    c := *w.creatures[i];
    if !c.live || c.hp <= 0  return;
    c.hp -= amount;
    rule := CREATURE_RULES[creature_kind(i)];

    if c.hp <= 0 {
        c.hp    = 0;
        c.back  = CREATURE_BACK;
        c.angry = false;
        c.target = 0;
        for * w.bags  if !it.live {    // never in the place of what a person left
            h := ray_all(w, c.pos, .{0, -1, 0}, 80);
            it.* = .{live = true, pos = c.pos, until = w.tick + BAG_TICKS/3};
            if h.yes {
                at := c.pos - Vector3.{0, max(h.t - 0.45, 0.0), 0};
                it.ship = h.ship;
                it.pos  = ifx h.ship then ship_local(*w.ships[h.ship-1], at) else at;
            }
            it.stock[rule.drops] = xx rule.count;
            w.bags_version += 1;
            break;
        }
    }

    if !by || !w.players[by-1].live  return;
    creature_anger(c, i, by);
    if i < FIRST_MANTA  for * o, k: w.creatures
        if k < FIRST_MANTA && vlen(o.pos - c.pos) < BEE_CALLS  creature_anger(o, k, by);
}

creature_anger :: (c: *Creature, i: int, by: u8) {
    if !c.live || c.hp <= 0  return;
    c.angry  = true;
    c.target = by;
    c.anger  = xx ifx i < FIRST_MANTA then BEE_ANGER else MANTA_ANGER;
}

V3s :: (v: Vector3, rule: Creature_Rule) -> Vector3 {
    return Vector3.{v.x/rule.wide, v.y/rule.tall, v.z/rule.wide};
}

// The first one that a shot or a hook meets on its way. grace: how far off still counts
creature_on_way :: (w: *World, o: Vector3, d: Vector3, far: float, grace := 0.0) -> which: int, t: float {
    which, best := -1, far;
    for * c, i: w.creatures  if c.live && c.hp > 0 {
        q := c.pos - o;
        if dot(q, q) > (far + 3)*(far + 3)  continue;
        // An egg around it, as wide and as tall as the rule says, from whichever side one looks
        rule := CREATURE_RULES[creature_kind(i)];
        rule.wide += grace;
        rule.tall += grace;
        a := V3s(d, rule);
        b := V3s(q, rule);
        k := clampf(dot(a, b)/dot(a, a), 0, best);
        e := b - a*k;
        if dot(e, e) > 1  continue;
        which = i;
        best  = k;
    }
    return which, best;
}

creatures_blast :: (w: *World, at: Vector3) {
    near: u8;
    best := 60.0;
    for * p, i: w.players  if p.live && p.alive {
        l := vlen(player_place(w, p) - at);
        if l < best { best = l; near = xx (i + 1); }
    }
    for * c, i: w.creatures  if c.live && c.hp > 0 {
        k := 1 - vlen(c.pos - at)/BLAST_FAR;
        if k > 0  creature_hurt(w, i, 150*k, near);
    }
}

// One blow against a person, who is thrown by it
creature_strikes :: (w: *World, c: *Creature, i: int, p: *Player) {
    rule := CREATURE_RULES[creature_kind(i)];
    if !p.helm && !p.gun {
        throw := unit(c.vel + .{0, 3, 0})*(ifx i < FIRST_MANTA then 3.0 else 9.0);
        s := player_ship(w, p);
        p.vel += ifx s then unturn(s.rot, throw) else throw;
        p.grounded = false;
        p.air  = JUMP_LATE;
        p.leap = false;
        if i >= FIRST_MANTA && !p.loose  p.limp = 45;
    }
    harm(w, p, rule.hurt, ifx i < FIRST_MANTA then .BEE else .MANTA);
}

creature_moves :: (w: *World, c: *Creature, i: int) {
    kind := creature_kind(i);
    rule := CREATURE_RULES[kind];
    yes, home, round := made_of_creature(i);
    round_at := creature_round(i, home, round, w.tick);

    // Who it is after
    if kind == .MANTA && !c.angry && (w.tick + cast(u32)i)%10 == 0 {
        for * p, k: w.players  if p.live && p.alive && creature_sees(w, c.pos, p, MANTA_SEES) {
            creature_anger(c, i, xx (k + 1));
            c.away = 40;    // it turns red a moment before it comes
            break;
        }
    }
    p := ifx c.target then *w.players[c.target-1] else null;
    if c.angry {
        if c.anger > 0  c.anger -= 1;
        if kind == .MANTA && (w.tick + cast(u32)i)%10 == 0 && creature_sees(w, c.pos, p, MANTA_SEES*1.6)
            c.anger = MANTA_ANGER;
        if !c.anger || !p.live || !p.alive || vlen(c.pos - home) > rule.far + round {
            c.angry  = false;
            c.target = 0;
        }
    }

    want: Vector3;
    if !c.angry {
        way := round_at - c.pos;
        l   := vlen(way);
        // Back on its round it keeps the pace of the round, and until then it hurries.
        want = way*(min(l*0.8, ifx l > 12 then rule.fast*0.7 else rule.calm*1.4)/max(l, 0.01));
    } else {
        goal := player_place(w, p) + .{0, 0.3, 0};
        way  := goal - c.pos;
        l    := vlen(way);
        with := player_speed(w, p);
        if p.hook_beast == i + 1 {    // whoever hangs on it cannot be flown at: it races round its circle with them
            if c.away > 0  c.away -= 1;
            else if l < rule.touch && creature_sees(w, c.pos, p, rule.touch + 1) {
                creature_strikes(w, c, i, p);
                c.away = xx ifx kind == .BEE then 80 else MANTA_CLIMB;
            }
            off   := c.pos - home;
            outer := unit(Vector3.{off.x, 0, off.z});
            wide  := vlen(.{off.x, 0, off.z});
            want   = cross(outer, .{0, 1, 0})*(rule.fast*0.8) + outer*clampf(round - wide, -5, 5);
            want.y = clampf(4*sin((w.tick % 600)*TAU/200) - off.y, -5, 5);
        } else if c.away > 0 {    // off and up, for another run
            c.away -= 1;
            flat := unit(Vector3.{-way.x, 0, -way.z} + Vector3.{c.vel.x, 0, c.vel.z}*0.5);
            above := ifx kind == .BEE then flat*3 + .{0, 2.5, 0} else flat*20 + .{0, 15, 0};
            want = unit(goal + above - c.pos)*(rule.fast*0.8) + with;
        } else {
            want = way*(rule.fast/max(l, 0.01)) + with;
            if l < rule.touch && creature_sees(w, c.pos, p, rule.touch + 1) {
                creature_strikes(w, c, i, p);
                c.away = xx ifx kind == .BEE then 80 else MANTA_CLIMB;
            } else if kind == .MANTA {    // a hull in the way gets the blow
                d := unit(c.vel);
                h := ray_ships(w, c.pos, d, 2.2);
                if h.yes {
                    s := *w.ships[h.ship-1];
                    ship_push(s, c.pos + d*h.t, d*900);
                    damage(s, h.part, MANTA_WEAR);
                    sweep_dead_parts(s);
                    c.vel -= d*(dot(c.vel, d)*1.4);
                    c.away = MANTA_CLIMB;
                }
            }
        }
    }

    // Round what is in the way, and never into it
    clear := ifx kind == .BEE then 1.5 else 5.0;
    if c.angry && c.away <= 0  clear = ifx kind == .BEE then 0.5 else 0.9;
    near, n := land_probe(*land, c.pos + c.vel*0.4);
    if near < clear  want += n*((clear - near)*3);
    c.vel += (want - c.vel)*(1 - exp(-rule.turns*DT));
    c.pos += c.vel*DT;
    near, n = land_probe(*land, c.pos);
    if near < rule.tall {
        c.pos += n*min(rule.tall - near, 0.5);
        into := dot(c.vel, n);
        if into < 0  c.vel -= n*into;
    }
}

creatures_step :: (w: *World, server: bool) {
    if !server {
        for * w.creatures  if it.live && it.hp > 0  it.pos += it.vel*DT;
        return;
    }
    for * c, i: w.creatures {
        yes, home, round := made_of_creature(i);
        if !yes  continue;
        at := ifx c.made then c.pos else home;
        near := 1.0e9;
        for * p: w.players  if p.live  near = min(near, vlen(player_place(w, p) - at));

        if c.made && c.hp <= 0 {
            if c.back > 0 { c.back -= 1; continue; }
            if near < 200  continue;    // nobody sees it appear
            c.made = false;
        }
        if !c.made {
            c.* = .{made = true, live = true, hp = CREATURE_RULES[creature_kind(i)].hp,
                pos = creature_round(i, home, round, w.tick)};
            for 1..40 {    // out of a hillside
                if land_probe(*land, c.pos) > 2  break;
                c.pos.y += 1;
            }
        }
        if near > CREATURE_NEAR { c.angry = false; c.target = 0; continue; }
        creature_moves(w, c, i);
    }
}
