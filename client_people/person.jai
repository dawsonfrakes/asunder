//
// People. The bodies, clothes and textures were made in Blender and packed into data/people.bin.
// They stay on the graphics card. All that is worked out here each frame is
// where the bones are, from what the person is doing. The clothes move by themselves: cloth.jai.
//
// A person's own space has x to the right, y up and -z ahead, with the soles at -0.90. Bones
// have no axes of their own at rest: a bone's rotation is how far it has turned from rest.
//

Doing :: struct {
    at: V3;
    yaw, pitch: float;
    look: float;    // look: how far the head is turned from the body

    run: V3;    // speed over the ground, in the person's own space
    stride, time: float;
    who:  int;     // sets them out of step with one another
    wear: Outfit;

    // How far the ground under each foot is above or below the soles, and which way it faces
    floor:   [2] float;
    floor_n: [2] V3 = .[.{0, 1, 0}, .{0, 1, 0}];

    air, hang, helm: float;    // how far into each pose, 0 to 1, so that none of them snaps
    emote: Emote;
    emoting: float;         // how far into the gesture
    emote_time: float;
    climb: float;           // hands and feet on a surface
    climb_n: V3;            // which way that faces, in the world
    climb_deep: float;      // how far the middle of the body is from it
    climb_step: float;      // 0 to 1: which hand is reaching
    glide: float;           // hanging under the wings, laid along the way they fly
    limp: float;            // how far the joints of doll take the place of the pose
    doll: *Doll;
    low: float;             // how far into a crouch
    crouch, bank: float;    // knees giving after a landing, leaning into a turn
    swing: *Swing;    // null in the line-ups of shots.jai
    loose: float;     // how far the limbs follow it
    roped: bool;
    rope: V3;    // which way the rope leads, in the world

    point: float;
    at_what: V3;    // how far the right arm is raised, and the direction it points, in the world

    wind: V3;

    // the air moving past, in the world, and how far the waves in the cloth have run
    flutter: float;

    tool:  bool;     // the left hand holds one
    wield: float;    // how far it is raised toward at_what
    kick:  float;    // of a shot

    wheel: V3;
    steer: float;    // where the wheel is, in the world
}

// The bones, in the order of data/people.bin. Left, then right
ROOT     :: 0;
PELVIS   :: 1;
SPINE    :: 2;
CHEST    :: 3;
NECK     :: 4;
HEAD     :: 5;
LID      :: 6;
EYES     :: 8;
CLAVICLE :: 10;
UPPERARM :: 12;
FOREARM  :: 14;
HAND     :: 16;
FINGERS  :: 18;
THIGH    :: 48;
SHIN     :: 50;
FOOT     :: 52;
TOE      :: 54;
CAPE     :: 56;
COAT     :: 65;
TAIL     :: 73;
SCARF    :: 76;

Lod :: struct { vertices, vertex_count, indices, index_count: u32; }

Person_Head :: struct {
    rest:  [96] Vector4;            // where the bone starts, then 1 if this person has it
    color: [PART_KINDS] Vector4;    // what each part of the outfit is painted, as light
    skin:  Vector4;
    lods:  [3] Lod;
}

people: [4] Person_Head;

// How long a foot stays down, how far it reaches, and the ground one full cycle covers.
// The three agree, so a planted foot stays where it was put.
gait :: (pace: float) -> down: float, reach: float, length: float {
    j := clamp01(pace/6);
    down := 0.60 - 0.29*j;
    reach := 0.15 + 0.27*j;
    return down, reach, 2*reach/down;
}

// Where a foot is in its step: how far along the way, how high, and how the toes point.
footstep :: (stride: float, side: int, pace: float) -> along: float, lift: float, toe: float {
    down, reach := gait(pace);
    fast := clamp01((pace - 2.4)/3.8);
    f := stride + ifx side then 0.5 else 0.0;
    f -= floor_int(f);
    if f < down {
        k := f/down;
        roll := max(0.0, k - 0.62)/0.38;
        return reach*(1 - 2*k), 0.055*roll*roll, -0.75*roll + 0.22*(1 - smooth01(k*7));
    }
    // heel strikes, sole rolls, toe pushes off
    k := (f - down)/(1 - down);
    kick := sin(PI*pow(k, 0.75));
    return reach*(-1 + 2*smooth01(k*0.92 + 0.04)), 0.055*(1 - k) + kick*(0.085 + 0.33*fast),
        -0.75*(1 - smooth01(k*1.5)) - 0.55*fast*kick + 0.22*smooth01(k*3 - 2);
}

bend_at :: (a: V3, to: V3, l1: float, l2: float, pole: V3) -> mid: V3, end: V3 {
    d := to - a;
    l := vlen(d);
    n := ifx l > 0.0001 then d*(1/l) else V3.{0, -1, 0};
    l = clampf(l, abs(l1 - l2) + 0.01, l1 + l2 - 0.002);
    p := pole - n*dot(pole, n);
    if vlen(p) < 0.001  p = .{0, 0.01, 1};
    p = unit(p);

    k := (l1*l1 - l2*l2 + l*l)/(2*l);
    return a + n*k + p*sqrt(max(0.0, l1*l1 - k*k)), a + n*l;
}

// the shortest turn from one direction to another
arc :: (a: V3, b: V3) -> Quaternion {
    k := dot(a, b);

    if k < -0.9999 {
        x := cross(a, ifx abs(a.x) < 0.9 then V3.{1, 0, 0} else .{0, 1, 0});
        x = unit(x);
        return .{x.x, x.y, x.z, 0};
    }

    c := cross(a, b);
    return qunit(.{c.x, c.y, c.z, 1 + k});
}

// turns a to b, and a_side as near to b_side as that allows
aim :: (a: V3, a_side: V3, b: V3, b_side: V3) -> Quaternion {
    q := arc(a, b);
    p := turn(q, a_side);
    p = p - b*dot(p, b);
    w := b_side - b*dot(b_side, b);
    if vlen(p) < 0.0001 || vlen(w) < 0.0001  return q;
    return qmul(about(b, atan2(dot(cross(p, w), b), dot(p, w))), q);
}

blend_of :: (a: Quaternion, b: Quaternion, t: float) -> Quaternion {
    k := ifx a.x*b.x + a.y*b.y + a.z*b.z + a.w*b.w < 0 then -1.0 else 1.0;

    return qunit(.{a.x + (b.x*k - a.x)*t, a.y + (b.y*k - a.y)*t, a.z + (b.z*k - a.z)*t,
        a.w + (b.w*k - a.w)*t});
}

held_back: Stance;    // the chest of the last person posed, which carries the glider
held_tool: Stance;    // of the last person posed: in the left hand, -z along the arm

// Writes the matrices, three rows a bone, and says where the hand that holds the rope is.

// from afar the fingers stay as they are

// The bones of somebody while they are worked out, in the space of the body
Carved :: struct {
    kit: *Person_Head;
    R: [BONES] Quaternion;
    P: [BONES] V3;
}

joint :: (kit: *Person_Head, i: int) -> V3 {
    r := *kit.rest[i];
    return V3.{r.x, r.y - 0.9, r.z};
}

set :: (c: *Carved, i: int, parent: int, rot: Quaternion) {
    c.P[i] = c.P[parent] + turn(c.R[parent], joint(c.kit, i) - joint(c.kit, parent));
    c.R[i] = rot;
}

hang :: (c: *Carved, q: *Doing, fall: Quaternion, flow: V3, drag: V3, first: int, count: int, base: int, loose: float, seed: float) {
    kit := c.kit;
    R := *c.R;
    P := *c.P;
    fl := vlen(flow);

        if kit.rest[first].w > 0  for 0..count-1 {
            b := first + it;
            d0 := ifx it < count - 1 then unit(joint(kit, b + 1) - joint(kit, b)) else unit(joint(kit, b) - joint(kit, b - 1));
            stiff := turn(R.*[base], d0);
            k := (it + 1.0)/count;
            w := between3(stiff, turn(fall, d0), 0.35 + 0.45*k) + flow*(loose*k);

            flap := (0.07 + 0.17*min(fl, 1.2))*(0.35 + 0.65*k)*loose;
            ph := q.flutter - it*0.95 + seed;

            w += V3.{cos(ph*0.7 + seed)*flap*0.5, sin(ph*1.6)*flap*0.12,
                (sin(ph) + 0.35*sin(ph*2.3 + seed))*flap};

            l := unturn(R.*[base], unit(w));
            l.z = max(l.z, d0.z - 0.02);
            w = turn(R.*[base], unit(l));
            on := ifx it then b - 1 else base;
            P.*[b] = P.*[on] + turn(R.*[on], joint(kit, b) - joint(kit, on));
            R.*[b] = qmul(arc(stiff, w), R.*[base]);
        }
        else
            for 0..count-1 {
                P.*[first+it] = P.*[base];
                R.*[first+it] = R.*[base];
            }
}

pose_person :: (kit: *Person_Head, q: *Doing, rows: *Vector4, fine := true) -> V3 {
    c: Carved = ---;    // where the bones are
    c.kit = kit;
    R := *c.R;
    P := *c.P;

    pace := vlen(.{q.run.x, 0, q.run.z});
    go := clamp01(pace/1.6);
    fast := clamp01((pace - 2.4)/3.8);
    o := Stance.{q.at, about(.{0, 1, 0}, -q.yaw)};

    if q.hang > 0.01 {
        up := ifx q.swing then q.swing.way[0]*-1 else unit(V3.{0, 0.55, 0} + q.rope*0.6);
        axis := cross(V3.{0, 1, 0}, up);
        s := vlen(axis);

        if s > 0.001 {
            r := about(axis*(1/s), asin(clampf(s, 0, 1))*q.hang);
            mid := q.at + .{0, 0.4, 0};
            o = .{mid + turn(r, q.at - mid), qmul(r, o.rot)};
        }
        if q.swing {
            o.at += up*(-0.045*q.swing.load*q.hang);    // the arm and the shoulder give
            o.rot = qmul(o.rot, about(.{0, 1, 0}, q.swing.twist*q.hang));
        }
    }

    // How far the thighs and the shins are behind the body, in its own space
    legs, shins: V3;
    load := 0.0;
    if q.swing && q.loose > 0.01 {
        DOWN :: V3.{0, -1, 0};
        FAR  :: 1.1;
        behind :: (v: V3, k: float) -> V3 {
            d := (v - DOWN)*k;
            l := vlen(d);
            return ifx l > FAR then d*(FAR/l) else d;
        }
        legs  = behind(unturn(o.rot, q.swing.way[1]), q.loose);
        shins = behind(unturn(o.rot, q.swing.way[2]), q.loose);
        load  = q.swing.load*q.loose;
    }

    if q.glide > 0.01 {
        climb := atan2(q.run.y, max(pace, 0.5));
        lie   := (climb - 1.35)*q.glide;
        o.rot = qmul(o.rot, qmul(about(.{0, 0, 1}, q.bank*1.6*q.glide), about(.{1, 0, 0}, lie)));
    }

    if q.climb > 0.01 {    // the front of the body toward it, the head up or ahead
        n    := q.climb_n;
        flat := abs(n.y);
        up   := V3.{0, 1 - flat, 0} + turn(o.rot, .{0, 0, -1})*flat;
        up   -= n*dot(up, n);
        if vlen(up) > 0.05  o.rot = blend_of(o.rot, frame_turn(n*-1, unit(up)), q.climb);
        o.at -= n*((q.climb_deep - 0.36)*q.climb);
    }

    ground := (1 - q.air)*(1 - q.helm)*(1 - q.climb);
    down, reach := gait(pace);
    turn_ := q.stride*TAU;
    way := ifx pace > 0.05 then V3.{q.run.x/pace, 0, q.run.z/pace} else V3.{0, 0, -1};
    fw := sign(-way.z)*clamp01(abs(way.z)*1.5);
    still := 1 - go;
    breath := sin(q.time*1.6 + q.who*1.3);
    shiftw := sin(q.time*0.43 + q.who*2.1)*still*ground;

    // Lowest when a foot has just taken the weight, highest between steps.
    bob := ground*(go*(-0.034 - 0.046*fast - (0.016 + 0.020*fast)*cos((q.stride - down*0.42)*2*TAU))
        - 0.010*still) - q.crouch*0.28 - q.low*0.44 - 0.02*q.helm;

    swing := cos(turn_)*go*fw*ground;

    // What a gesture does to the body. The limbs follow further down.
    et    := q.emote_time;
    beats := et*TAU*1.05;    // of the dance
    sit   := ifx q.emote == .SIT   then smooth01(q.emoting) else 0.0;
    dance := ifx q.emote == .DANCE then q.emoting else 0.0;
    cheer := ifx q.emote == .CHEER then q.emoting else 0.0;
    again := et - floor_int(et/2.4)*2.4;    // the shoulders go up, and rest a while
    shrug := ifx q.emote == .SHRUG then q.emoting*smooth01(sin(clampf(again/1.5, 0, 1)*PI)*1.6) else 0.0;
    rally := ifx q.emote == .RALLY then q.emoting else 0.0;    // fists pump by turns, hips swing along
    hop   := cheer*abs(sin(et*7.5))*0.09;
    bob += hop - 0.72*sit - dance*(0.045 + 0.030*cos(beats*2));
    bob  -= rally*(0.030 + 0.012*cos(beats*2));
    sway := dance*sin(beats) + 0.75*rally*sin(beats);

    hips := qmul(about(.{0, 1, 0}, -0.15*swing),
        about(.{0, 0, 1}, (0.045*go*sin(turn_)*ground + 0.030*shiftw) - q.bank*0.6*ground
            + 0.14*sway));
    // The hips go part of the way with the legs, and the back bends.
    hips = qmul(arc(.{0, -1, 0}, unit(V3.{0, -1, 0} + legs*0.40)), hips);

    lean := -(0.04*go + 0.24*fast)*clampf(-way.z, -0.4, 1)*ground - 0.55*q.crouch - 0.62*q.low - 0.16*q.helm
        + q.air*(ifx q.run.y < -14 then -0.45 else -0.16)*(1 - q.hang) + 0.08*q.hang
        + 0.10*sit - 0.06*dance + 0.10*cheer;

    chest := qmul(hips, qmul(qmul(about(.{0, 1, 0}, 0.36*swing + 0.10*q.steer*q.helm
            + 0.30*dance*sin(beats + 0.6)
            + 0.13*rally*sin(beats + 0.4)),
        about(.{0, 0, 1}, -0.055*shiftw - 0.03*go*sin(turn_)*ground - q.bank*0.5
            - 0.18*sway)),
        about(.{1, 0, 0}, lean + 0.012*breath*still)));

    glance := sin(q.time*0.37 + q.who*3)*sin(q.time*0.23 + q.who);
    glance *= abs(glance)*still*ground;
    nod := clampf(q.pitch*0.55 - lean*0.85, -0.65, 0.75);
    nod += (0.95 - nod)*q.glide;    // the eyes stay ahead
    nod += (0.20 + 0.75*max(q.climb_n.y, 0.0) - nod)*q.climb;

    nod += (dance*0.12 + rally*0.06)*cos(beats*2) + 0.18*cheer - 0.10*shrug;

    head := qmul(chest, qmul(about(.{0, 1, 0}, -0.30*swing + glance*0.7 - q.look),
        qmul(about(.{0, 0, 1}, 0.05*shiftw + q.bank*0.7 + 0.22*shrug), about(.{1, 0, 0}, nod))));

    // The neck keeps the head nearer to upright than the body is.
    if q.hang > 0.01 && q.swing {
        level := qmul(flip(o.rot), qmul(about(.{0, 1, 0}, -q.yaw - q.look), about(.{1, 0, 0}, nod)));
        head = blend_of(head, level, 0.45*q.hang);
    }

    P.*[ROOT] = joint(kit, ROOT);
    R.*[ROOT] = .{0, 0, 0, 1};
    // The hips come down far enough for the lower foot to reach.
    stands := (1 - q.air)*(1 - q.climb);    // the helm too
    settle := min(q.floor[0], q.floor[1])*(1 - 0.35*fast)*stands;
    P.*[PELVIS] = joint(kit, PELVIS) + .{shiftw*0.022 + 0.055*sway, bob + settle, 0.16*sit + 0.14*q.low};
    R.*[PELVIS] = hips;
    set(*c, SPINE, PELVIS, blend_of(hips, chest, 0.5));
    set(*c, CHEST, SPINE, chest);
    set(*c, NECK, CHEST, blend_of(chest, head, 0.45));
    set(*c, HEAD, NECK, head);

    beat := q.time*0.31 + q.who*0.37;
    beat -= floor_int(beat);
    shut := ifx beat < 0.035 then sin(beat/0.035*PI) else 0.0;

    for 0..1 {
        set(*c, LID + it, HEAD, qmul(head, about(.{1, 0, 0}, -shut*0.62)));
        set(*c, EYES + it, HEAD, qmul(head, about(.{0, 1, 0}, glance*0.35)));
    }

    drag := V3.{-q.run.x, -q.run.y*0.8, -q.run.z}*0.075;
    dl := vlen(drag);
    if dl > 1.5  drag *= 1.5/dl;

    // Legs.
    for side: 0..1 {
        s := ifx side then 1.0 else -1.0;
        hip0 := joint(kit, THIGH + side);
        knee0 := joint(kit, SHIN + side);
        foot0 := joint(kit, FOOT + side);
        l1 := vlen(knee0 - hip0);
        l2 := vlen(foot0 - knee0);
        long := (l1 + l2)/0.80;
        wide := abs(foot0.x);
        set(*c, THIGH + side, PELVIS, hips);
        hip := P.*[THIGH+side];

        along, lift, toe := footstep(q.stride, side, pace);
        walk := V3.{s*(wide*0.85 - 0.030*fast), foot0.y + lift*go, foot0.z} + way*(along*go);
        stand := V3.{s*wide, foot0.y, foot0.z + ifx side then 0.035 else -0.045};
        ankle := between3(stand, walk, smooth01(go*1.6));
        toe *= go*ground*fw;
        ankle.y += q.floor[side]*ground;    // onto the ground that is there

        t := q.time*1.7 + s;
        tuck := ifx side then 1.0 else 0.0;

        fly := V3.{s*0.105, (-0.66 + 0.15*tuck)*long, 0.05 - 0.20*tuck} + drag*0.17
            + V3.{0.015*sin(t), 0, 0.025*cos(t)};

        if q.run.y < -14  fly = .{s*0.20, -0.60*long, 0.28 + 0.05*sin(t)};

        dangle := V3.{s*0.060, (-0.735 + 0.10*tuck)*long, 0.10 + 0.13*tuck} + drag*0.27
            + V3.{0, 0, 0.025*sin(t)};

        if q.loose > 0.01 {
            late := ifx side then 1.0 else 0.78;    // the legs do not move as one
            sag  := (0.040*load + 0.05*max(-load, 0.0))*long;
            give := V3.{legs.x, 0, legs.z}*(0.40*late) + V3.{shins.x, 0, shins.z}*(0.42*late);
            loose := V3.{0, -sag, 0} + give*long;
            loose.y += (0.30*(legs.x*legs.x + legs.z*legs.z) + 0.12*(shins.x*shins.x + shins.z*shins.z))*long;
            dangle += loose;
            fly    += loose*0.7;
        }
        ankle = between3(ankle, between3(fly, dangle, q.hang), q.air);
        ankle = between3(ankle, .{s*0.08, -0.79*long, 0.07 + 0.02*sin(t)}, q.glide);
        toe += (-0.60 - toe)*q.air;
        if q.climb > 0.01 {
            up := sin((q.climb_step + ifx side then 0.5 else 0.0)*TAU);
            ankle = between3(ankle, .{s*0.20, (-0.58 + 0.13*up)*long, -0.15 + 0.05*cos(q.climb_step*TAU)},
                q.climb);
            toe += (0.25 - toe)*q.climb;
        }
        ankle = between3(ankle, .{s*0.135, foot0.y + q.floor[side]*stands, 0.02 + 0.10*s}, q.helm);
        if sit > 0  ankle = between3(ankle, .{s*0.15, foot0.y + 0.01, -0.40 - 0.05*s}, sit);
        if dance > 0 {
            up := max(0.0, sin(beats + ifx side then PI else 0.0));
            ankle += V3.{s*0.035, 0.09*up, -0.05*up}*dance;
        }
        if rally > 0 {    // the heel of the leg that carries nothing
            up := max(0.0, sin(beats + ifx side then PI else 0.0));
            ankle += V3.{s*0.045, 0.030*up, 0}*rally;
            toe   -= 0.30*up*rally;
        }
        ankle.y += hop*0.75;
        front := V3.{s*(0.10 + 0.25*q.crouch + 0.35*q.low + 1.1*q.climb + 0.25*sit), 0.02 + 0.4*q.climb + 1.2*sit, -1};

        knee, foot := bend_at(hip, ankle, l1, l2, front);
        ahead := V3.{0, 0, -1};
        R.*[THIGH+side] = aim(unit(knee0 - hip0), ahead, unit(knee - hip), front);
        set(*c, SHIN + side, THIGH + side, aim(unit(foot0 - knee0), ahead, unit(foot - knee), front));

        set(*c, FOOT + side, SHIN + side, qmul(about(.{0, 1, 0}, -s*0.10), about(.{1, 0, 0}, toe)));
        flat := (1 - clamp01(lift*go*7))*ground;    // the sole lies on the slope while it is down
        R.*[FOOT+side] = qmul(blend_of(.{0, 0, 0, 1}, arc(.{0, 1, 0}, unturn(o.rot, q.floor_n[side])),
            flat), R.*[FOOT+side]);

        set(*c, TOE + side, FOOT + side, qmul(R.*[FOOT+side],
            about(.{1, 0, 0}, clampf(-toe, 0, 0.5)*0.9*(1 - q.air))));
    }

    // Arms: where the wrist goes, which way the elbow points, how far the hand closes.
    hand: V3;
    tool_ahead, tool_up: V3;    // as the left hand has them
    tool_way: V3;               // what it is held at

    for side: 0..1 {
        s := ifx side then 1.0 else -1.0;
        up0 := joint(kit, UPPERARM + side);
        el0 := joint(kit, FOREARM + side);
        wr0 := joint(kit, HAND + side);
        l1 := vlen(el0 - up0);
        l2 := vlen(wr0 - el0);
        long := (l1 + l2)/0.504;
        set(*c, CLAVICLE + side, CHEST, chest);
        clav := P.*[CLAVICLE+side];
        root := clav + turn(chest, up0 - joint(kit, CLAVICLE + side));
        sw := clampf(s*swing*0.5 + 0.5*go, 0, 1);
        if go < 0.01  sw = 0.5;

        ahead := between3(.{s*0.025, -0.455, -0.175}, .{-s*0.055, -0.150, -0.300}, fast);
        behind := between3(.{s*0.075, -0.470, 0.130}, .{s*0.105, -0.335, 0.130}, fast);
        idle := V3.{s*(0.085 + 0.012*(q.who%2)), -0.485 + 0.004*breath, -0.035};
        to := root + between3(idle, between3(behind, ahead, smooth01(sw)), go)*long;
        pole := V3.{s*(0.45 - 0.1*fast), -0.10 - 0.5*fast, 1};
        curl := 0.30 + 0.45*fast*go;

        t := q.time*2.3 + s*2;

        // Elbows bent and near the body, the arm across from the tucked leg ahead. The arms only
        // open to catch the air when the fall is long.
        rise := smooth01(clamp01(q.run.y/5));
        dive := smooth01(clamp01((-q.run.y - 9)/9));
        out := between3(.{s*0.20, -0.33, 0.04}, .{s*0.15, -0.27, -0.20}, rise);
        out.z += s*0.09*(1 - dive);
        out = between3(out, .{s*0.36, -0.06, -0.10}, dive);
        out += .{0.008*sin(t*0.7), (0.010 + 0.030*dive)*sin(t), 0.012*cos(t)};
        out = root + out*long;

        if q.loose > 0.01 {    // the free arm is thrown out for balance, and trails like the legs
            wide := V3.{s*0.30, -0.24 - 0.05*load, 0.06} + V3.{legs.x, 0, legs.z}*0.50
                + V3.{0.02*sin(t*0.6), 0.03*sin(t*0.9), 0};
            out = between3(out, root + wide*long, q.loose);
        }
        // With a tool in the other hand only the right one holds the rope.
        free := q.air*(1 - ifx side && q.roped then 1.0 else ifx q.tool then 0.0 else q.hang);
        to = between3(to, out, free);
        pole = between3(pole, .{s*0.55, -0.5, 1}, free);
        curl += (0.35 - curl)*free;

        if q.glide > 0.01 {    // back along the sides, under the little wings
            to = between3(to, root + V3.{s*0.30, -0.44, 0.06}*long, q.glide);
            pole = between3(pole, .{s, -0.3, -0.2}, q.glide);
            curl += (1 - curl)*q.glide;
        }

        if q.emoting > 0.01 && q.emote {
            t := et;
            goal := to;
            bent := pole;
            fist := curl;
            if q.emote == {
                case .NONE;
                case .WAVE;
                    if side {
                        goal = root + V3.{0.20 + 0.11*sin(t*10), 0.36, -0.13}*long;
                        bent = .{1, -0.9, 0.2};
                        fist = 0.05;
                    }
                case .POINT;
                    if side {
                        d := unturn(o.rot, q.at_what);
                        if d.z > 0.2 { d.z = 0.2; d = unit(d); }
                        goal = root + d*0.485*long;
                        bent = .{0.35, -0.9, 0.3};
                        fist = 0.55;
                    }
                case .CHEER;
                    goal = root + V3.{s*0.13, 0.43 + 0.05*sin(t*15), -0.05}*long;
                    bent = .{s, 0.1, -0.3};
                    fist = 1;
                case .DANCE;
                    wave := sin(beats + ifx side then 0.0 else PI);
                    goal = root + V3.{s*(0.20 + 0.05*wave), -0.10 + 0.20*wave, -0.24 - 0.05*wave}*long;
                    bent = .{s, -0.7, 0.6};
                    fist = 0.7;
                case .RALLY;
                    pump := sin(beats + ifx side then 0.0 else PI);
                    goal = root + V3.{s*0.06, -0.22 + 0.075*pump, -0.24 - 0.10*pump}*long;
                    bent = .{s*0.55, -0.35, 1};
                    fist = 0.95;
                case .SIT;    // on the knees
                    goal = P.*[PELVIS] + V3.{s*0.17, 0.30, -0.30};
                    bent = .{s, -0.4, 0.8};
                    fist = 0.3;
                case .SALUTE;
                    if side {
                        goal = P.*[HEAD] + turn(head, V3.{0.135, 0.075, -0.075});
                        bent = .{1, -0.35, 0};
                        fist = 0;
                    }
                case .CLAP;
                    apart := 0.028 + 0.11*abs(sin(t*9));
                    goal = P.*[CHEST] + turn(chest, V3.{s*apart, 0.03, -0.33*long});
                    bent = .{s, -0.8, 0.3};
                    fist = 0.1;
                case .SHRUG;
                    k := shrug/max(q.emoting, 0.01);
                    goal = between3(to, root + V3.{s*0.25, -0.17, -0.21}*long, k);
                    bent = between3(pole, .{s*0.4, -1, 0.5}, k);
                    fist = 0.1;
            }
            to   = between3(to, goal, q.emoting);
            pole = between3(pole, bent, q.emoting);
            curl += (fist - curl)*q.emoting;
        }

        if q.climb > 0.01 {    // one hand reaches while the other holds
            up := sin((q.climb_step + ifx side then 0.0 else 0.5)*TAU);
            to = between3(to, root + V3.{s*0.10, 0.20 + 0.17*up, -0.27 + 0.03*abs(up)}*long, q.climb);
            pole = between3(pole, .{s, -0.8, 0.5}, q.climb);
            curl += (0.45 - curl)*q.climb;
        }

        if side && q.point > 0.01 && !q.roped {
            d := unturn(o.rot, q.at_what);

            if d.z > 0.2 {
                d.z = 0.2;
                d = unit(d);
            }

            to = between3(to, root + d*0.485*long, q.point);
            pole = between3(pole, .{0.35, -0.9, 0.3}, q.point);
            curl += (0.75 - curl)*q.point;
        }

        hold := ifx !q.roped then 0.0 else ifx side then 1.0 else ifx q.tool then 0.0 else q.hang;

        if hold > 0 {
            d := unturn(o.rot, q.rope);
            right := P.*[CHEST] + turn(chest, joint(kit, UPPERARM + 1) - joint(kit, CHEST));
            grip := right + d*(clampf(0.45 + 0.030*load, 0.40, 0.485)*long) + .{-0.09, 0, 0};
            if !side  grip = grip - d*0.13 + .{-0.012, 0, 0};
            to = between3(to, grip, hold);
            pole = between3(pole, .{s*0.9, -0.4, 0.15}, hold);
            curl += (1 - curl)*hold;
        }

        if !side && q.tool {
            // Carried with the elbow a little bent, and raised to work.
            carry := root + V3.{-0.09, -0.40, -0.16}*long;
            to = between3(to, carry, 0.55*(1 - q.air));
            d := unturn(o.rot, unit(q.at_what + V3.{0, 0.30*q.kick, 0}));
            if d.z > 0.2 { d.z = 0.2; d = unit(d); }
            to = between3(to, root + d*(0.47 - 0.07*q.kick)*long, q.wield);
            tool_way = d;
            pole = between3(pole, .{-0.40, -0.9, 0.3}, q.wield);
            curl = 0.85;
        }

        if q.helm > 0.01 {
            a := ifx side then 0.30 else PI - 0.30;
            a -= clampf(q.steer*0.55, -0.6, 0.6);
            hub := unturn(o.rot, q.wheel - o.at);
            to = between3(to, hub + V3.{cos(a)*0.232, sin(a)*0.232, 0.060}, q.helm);
            pole = between3(pole, .{s, -0.9, 0.1}, q.helm);
            curl += (0.95 - curl)*q.helm;
        }

        reach_to := unturn(chest, unit(to - root));

        R.*[CLAVICLE+side] = qmul(chest, qmul(
            about(.{0, 0, 1}, s*clampf((reach_to.y + 0.35)*0.38 + 0.38*shrug, 0, 0.45)),
            about(.{0, 1, 0}, s*clampf(-reach_to.z*0.22, -0.10, 0.22))));

        set(*c, UPPERARM + side, CLAVICLE + side, chest);
        root = P.*[UPPERARM+side];

        elbow, wrist := bend_at(root, to, l1, l2, pole);
        d := unit(wrist - elbow);
        back := V3.{0, 0, 1};
        R.*[UPPERARM+side] = aim(unit(el0 - up0), back, unit(elbow - root), pole);

        // Thumbs point ahead with the arms down, and up when the arm reaches out.
        thumb := V3.{-s*0.15, 0.6, -1};
        if !side && q.tool {
            // The wrist bends until the tool lies along the aim and not along the forearm, and it is
            // upright whichever way that is. Hanging down its top is ahead, as before.
            d = unit(between3(d, tool_way, 0.8*q.wield));
            thumb = cross(V3.{1, 0, 0}, d) + .{0, 0.1, 0};
        }
        thumb = unit(thumb - d*dot(thumb, d));
        palm := unit(cross(thumb, d));
        if dot(palm, V3.{-s, -0.2, 0.1}) < 0  palm *= -1;
        hd := unit(d + palm*0.10 - thumb*0.05*(1 - hold));
        thumb = unit(thumb - hd*dot(thumb, hd));

        hd0 := unit(joint(kit, FINGERS + 8 - 2 + side) - wr0);
        across := joint(kit, FINGERS + 6 + side) - joint(kit, FINGERS + 24 + side);
        across = unit(across - hd0*dot(across, hd0));
        palm0 := cross(across, hd0);
        if dot(palm0, V3.{-s, 0, 0}) < 0  palm0 *= -1;
        hd0 = unit(joint(kit, FINGERS + 12 + side) - wr0);
        across = unit(across - hd0*dot(across, hd0));

        hr := aim(hd0, across, hd, thumb);
        bone := unit(wrist - elbow);
        fore := aim(unit(wr0 - el0), back, bone, pole);
        fore = blend_of(fore, aim(unit(wr0 - el0), across, bone, thumb), 0.6);
        set(*c, FOREARM + side, UPPERARM + side, fore);
        set(*c, HAND + side, FOREARM + side, hr);
        curl = clamp01(curl);
        if !side { tool_ahead = unturn(hr, hd); tool_up = unturn(hr, thumb); }
        hinge := unit(cross(hd0, palm0));

        for f: 0..4 {
            last := HAND + side;

            for 0..2 {
                b := FINGERS + f*6 + it*2 + side;

                if !fine {
                    set(*c, b, last, R.*[last]);
                    last = b;
                    continue;
                }

                axis := hinge;
                bend := float.[1.10, 1.35, 0.85][it]*curl*(0.92 + 0.05*f) - 0.10;

                if !f {
                    t0 := unit(joint(kit, FINGERS + 2 + side) - joint(kit, FINGERS + side));
                    x := cross(t0, palm0 - across*0.35);
                    axis = unit(x);
                    bend = float.[0.40, 0.50, 0.55][it]*curl - 0.05;
                }

                set(*c, b, last, qmul(R.*[last], about(axis, bend)));
                last = b;
            }
        }

        if side
            hand = apply(o, P.*[HAND+1] + hd*0.085
                + unit(cross(thumb, hd))*(ifx dot(cross(thumb, hd), palm) > 0 then 0.03
                else -0.03));
    }

    if q.doll && q.limp > 0.01 {
        doll_bones(kit, q.doll, q.limp, *o, R, P);
        chest = R.*[CHEST];
        hips  = R.*[PELVIS];
        hand  = apply(o, P.*[HAND+1]);
        drag  = .{};
    }

    held_back = .{apply(o, P.*[CHEST]), qmul(o.rot, R.*[CHEST])};
    held_tool.rot = qmul(o.rot, qmul(R.*[HAND], frame_turn(tool_ahead, tool_up)));
    held_tool.at  = apply(o, P.*[HAND]) + turn(held_tool.rot, .{0, -0.012, -0.075});

    // Wind from behind would only press the cape to the back, so most of it is let slip round to
    // the front.
    flow := unturn(o.rot, q.wind);
    flow.z = (ifx flow.z < 0 then flow.z*-0.35 else flow.z) + 1.2;
    flow = flow*0.075 + drag;
    fl := vlen(flow);

    if fl > 1.5 {
        flow *= 1.5/fl;
        fl = 1.5;
    }

    // Hair hangs from its first bone, streams behind the motion, and never go through the
    // back.
    fall := arc(.{0, -1, 0}, unturn(o.rot, .{0, -1, 0}));

    if q.wear.body == WEAVER  hang(*c, q, fall, flow, drag, TAIL, 3, HEAD, 1.1, q.who*2.0);

    // What the clothes are sewn to. They start from here, and the graphics card does the rest.
    for CAPE..COAT-1      { P.*[it] = P.*[CHEST] + turn(chest, joint(kit, it) - joint(kit, CHEST));   R.*[it] = chest; }
    for COAT..TAIL-1      { P.*[it] = P.*[PELVIS] + turn(hips, joint(kit, it) - joint(kit, PELVIS));  R.*[it] = hips; }
    if q.wear.body != WEAVER  for TAIL..SCARF-1 {
        P.*[it] = P.*[NECK] + turn(R.*[NECK], joint(kit, it) - joint(kit, NECK));
        R.*[it] = R.*[NECK];
    }
    for SCARF..BONES-1    { P.*[it] = P.*[CHEST] + turn(chest, joint(kit, it) - joint(kit, CHEST));   R.*[it] = chest; }

    for 0..BONES-1 {
        r := qmul(o.rot, R.*[it]);
        t := apply(o, P.*[it]) - turn(r, joint(kit, it));
        x := turn(r, .{1, 0, 0});
        y := turn(r, .{0, 1, 0});
        z := turn(r, .{0, 0, 1});
        rows[it*3] = .{x.x, y.x, z.x, t.x};
        rows[it*3+1] = .{x.y, y.y, z.y, t.y};
        rows[it*3+2] = .{x.z, y.z, z.z, t.z};
    }

    return hand;
}

sign :: (x: float) -> float { return ifx x < 0 then -1.0 else 1.0; }

// Always taut: the glove winds up whatever is not needed.
rope_mesh :: (m: *Mesh, a: V3, b: V3) {
    tube(m, a, b, 0.020, 0.020, 5, tone(0.80, 0.70, 0.52), .PLAIN, false);
}
