//
// The music of Asunder. docs/MUSIC.md says what it should be like.
//
// A piece has sections, and an order of them for each of its three variations. A line holds what
// one instrument plays in each section, as names and lengths in beats:
//
//     A4/1.5          one note             D3+A3+E4/8    together
//     -/2             rest                 D3,A3,E4/8    one just after the other
//     A4~/2           not always played    a missing length is the last one again
//
// Our theme is D A G# E F#: up a fifth, leaning on the raised fourth, and home to the third. It is
// heard whole when a ship first lifts off. Elsewhere there are only pieces of it.
//

Line :: struct {
    kind: Instrument;
    loud: float;
    pan:  float;
    ring: float;             // beats that a note is held beyond its length
    text: [] string;         // for each section. Empty: silent
    in:   u8;                // the variations that have it, a bit each
}

Mood :: enum u8 { MENU; ISLAND; STILL; FLYING; LIFT; }

Piece :: struct {
    name:  string;
    mood:  Mood;
    speed: float;            // beats a minute
    echo:  float;            // beats
    loud:  float;            // so that all sound about as loud
    key:   [3] s8;           // half notes up, for each variation
    order: [3] [] u8;
    lines: [] Line;
}

PIECES :: Piece.[
    .{"Lantern", .MENU, 54, 1.0, 0.72, .[0, 0, -2], .[u8.[0, 1, 2, 3], u8.[2, 1, 0, 3], u8.[0, 2, 1, 3]], .[
        .{.PAD, 0.075, -0.1, 0.5, string.[
            "D3+A3+E4/8 D3+G#3+B3+E4 B2+A3+D4+F#4 A2+A3+C#4+E4",
            "G2+B3+D4+F#4/8 F#2+A3+C#4+E4 E3+G3+B3+F#4 A2+G3+D4+E4/4 A2+G3+C#4+E4",
            "D3+A3+E4/8 D3+G#3+B3+E4 B2+A3+D4+F#4 G2+B3+D4+A4",
            "D3+A3+E4/16 D3+A3+D4+F#4/16"], 7},
        .{.PIANO, 0.25, -0.25, 1.5, string.[
            "D2,D3/8 D2,E3 B1,B2 A1,A2",
            "G1,G2/8 F#2,C#3 E2,B2 A1,E2/4 A1,A2",
            "D2,D3,A3/8 D2,E3,B3 B1,B2,F#3 G1,G2,D3",
            "D2,D3,A3/16 D2,A2,D3/16"], 7},
        .{.PIANO, 0.38, 0.18, 1.5, string.[
            "-/1 D4/1.5 A4/3.5 -/2 | -/1 G#4 E4 F#4/3 -/2 | -/1 F#4 A4 D5/3 C#5/2 | B4/1.5 A4/2.5 E4/4",
            "-/1 B4 D5 F#5/3 E5/2 | C#5/3 A4 -/2 | -/1 G4 B4 E5/2 D5/1 B4/2 | A4/4 -",
            "-/3 A4/1 D5/2 -/2 | -/3 G#4/1 B4/2 -/2 | -/1 F#4 A4 D5/2 E5/1 F#5/2 | D5/3 B4/1 A4/4",
            "-/4 A5/2 G#5/1 E5/1 F#5/8 | -/4 A4~/4 D5/8"], 7},
        .{.BOW, 0.085, 0.35, 0.2, string.[
            "",
            "-/8 | -/4 A4/4 | G4/4 B4 | A4/8",
            "D4/8 E4 D4/4 F#4 G4/8",
            "A4/16 -"], 5},
    ]},

    .{"Windfall", .ISLAND, 50, 1.0, 0.80, .[0, -2, 3], .[u8.[0, 1, 0, 2], u8.[1, 0, 2], u8.[0, 1, 2]], .[
        .{.PIANO, 0.36, 0.12, 2, string.[
            "-/2 F4/2 E4/1 A4/3 | -/2 D4/2 F4/1 E4/3 | -/2 C5/2 A4/1 G4/3 | -/4 G4/2 E4/2",
            "-/1 F5/3 E5/1 D5/3 | -/1 D5/3 C5/1 A4/3 | -/1 C5/3 A4/1 F4/3 | -/2 E4/2 G4/4",
            "-/4 A4/4 | -/4 D4/4 | -/2 F4/2 E4/4 | D4/8"], 7},
        .{.PIANO, 0.24, -0.25, 2, string.[
            "D2,A2,F3/8 Bb1,F2,D3 A1,F2,C3 C2,G2,D3",
            "D2,A2,F3/8 Bb1,F2,D3 F2,C3,A3 C2,G2,E3",
            "Bb1,F2,D3/8 G1,D3,Bb3 A1,E3,C#4 D2,A2,F3"], 7},
        .{.PAD, 0.060, 0, 0.5, string.[
            "D3+A3+F4/8 Bb2+F3+D4 A2+F3+C4 C3+G3+D4",
            "D3+A3+F4/8 Bb2+F3+D4 F3+A3+C4 C3+G3+E4",
            "Bb2+F3+D4/8 G2+D3+Bb3 A2+E3+C#4 D3+A3+F4"], 7},
        .{.BOW, 0.075, 0.35, 0.3, string.[
            "",
            "-/8 | D4/8 | C4/4 F4 | E4/8",
            "D4/4 F4 | G4/4 D4 | E4/8 | F4/8"], 7},
    ]},

    .{"Stone steps", .ISLAND, 48, 1.0, 0.68, .[0, 2, -4], .[u8.[0, 1, 0, 2], u8.[1, 0, 2, 2], u8.[0, 0, 1, 2]], .[
        .{.PIANO, 0.36, 0.15, 1.5, string.[
            "C5/1 B4 G4/2 -/4 | A4/1 G4 E4/2 -/4 | F4/1 G4 B4 C5/3 -/2",
            "E5/2 D5/1 B4 -/4 | C5/2 A4/1 G4 -/4 | G4/1 A4 B4 E5/3 D5/2",
            "-/2 C5 E5/4 | -/2 B4 G4/4 | A4/8"], 7},
        .{.PIANO, 0.24, -0.25, 1.5, string.[
            "F2,C3,A3/8 E2,B2,G3 D3,A3,C4",
            "A2,E3,C4/8 F2,C3,A3 G2,D3,B3",
            "F2,C3,G3/8 C3,G3,E4 F2,C3,A3,E4"], 7},
        .{.PAD, 0.050, 0, 0.5, string.[
            "F3+C4+E4/8 E3+B3+D4 D3+A3+E4",
            "A3+C4+E4/8 F3+C4+G4 G3+B3+D4",
            "F3+C4+E4/8 C3+G3+B3 F3+C4+E4"], 7},
        .{.BOW, 0.060, 0.4, 0.3, string.[
            "", "E4/8 C4 D4", "-/8 | G4/8 | E4"], 6},
    ]},

    .{"Rope and root", .ISLAND, 63, 1.0, 0.86, .[0, 3, -2], .[u8.[0, 1, 0, 1, 2], u8.[0, 0, 1, 2], u8.[1, 0, 1, 0, 2]], .[
        .{.PIANO, 0.35, 0.15, 2, string.[
            "B4/3 A4/1 G4/2 | D4/6 | C5/3 B4/1 G4/2 | A4/6",
            "-/1 E5/2 D5/1 B4/2 | G4/6 | -/1 E5/2 F#5/1 D5/2 | B4/6",
            "-/2 G4/1 A4/1 B4/2 | E4/6 | -/2 D4/1 E4/1 F#4/2 | G4/6"], 7},
        .{.PIANO, 0.17, -0.25, 2, string.[
            "E2/1 B2 G3 B3~ G3 B2~ | C2 G2 E3 G3~ E3 G2~ | A1 E2 C3 E3~ C3 E2~ | D2 A2 F#3 A3~ F#3 A2~",
            "C2/1 G2 E3 G3~ E3 G2~ | G1 D2 B2 D3~ B2 D2~ | A1 E2 C3 E3~ C3 E2~ | B1 F#2 D3 F#3~ D3 F#2~",
            "E2/1 B2 G3 B3~ G3 B2~ | C2 G2 E3 G3~ E3 G2~ | D2 A2 F#3 A3~ F#3 A2~ | G1,D2,B2/6"], 7},
        .{.PAD, 0.055, 0.1, 0.5, string.[
            "E3+G3+B3/6 C3+E3+G3 A2+E3+C4 D3+F#3+A3",
            "C3+G3+E4/6 G2+D3+B3 A2+E3+C4 B2+F#3+D4",
            "E3+G3+B3/6 C3+E3+G3 D3+F#3+A3 G2+D3+B3"], 7},
        .{.BOW, 0.070, 0.3, 0.3, string.[
            "", "-/6 B3 C4 D4", "G4/6 E4 F#4 D4"], 7},
    ]},

    .{"Below us, cloud", .STILL, 42, 1.0, 1.05, .[0, -2, 3], .[u8.[0, 1, 0], u8.[1, 0, 1], u8.[0, 1, 1]], .[
        .{.PAD, 0.095, 0, 0.5, string.[
            "D2+A2+E3+F3/12 G2+D3+B3",
            "C3+G3+E4/12 A2+E3+C4/6 D2+A2+E3"], 7},
        .{.PIANO, 0.30, 0.15, 3, string.[
            "-/3 A4 -/2 E4~/4 | -/4 F4 D4",
            "-/2 G4 E4/4 - | C4/4 - A4~"], 7},
        .{.BOW, 0.065, -0.35, 0.3, string.[
            "-/12 D3/6 C3", "E3/6 G3 -/12"], 7},
    ]},

    .{"Cold lantern", .STILL, 46, 1.0, 0.95, .[0, 2, -3], .[u8.[0, 1, 0, 1], u8.[0, 1, 1, 0], u8.[1, 0, 1]], .[
        .{.PAD, 0.080, 0, 0.5, string.[
            "E2+B2+F#3+G3/12 A2+E3+C#4",
            "C3+G3+B3/12 B2+F#3+D4"], 7},
        .{.PIANO, 0.32, 0.1, 2, string.[
            "-/2 B4 F#5/4 - | E5/2 C#5 A4/4 -",
            "G5/2 F#5 B4/4 - | -/4 D5/2 C#5 F#4/4"], 7},
        .{.PIANO, 0.22, -0.3, 2, string.[
            "E2,B2,G3/12 A2,E3,C#4", "C2,G2,E3/12 B1,F#2,D3"], 7},
        .{.BOW, 0.055, 0.4, 0.3, string.["-/12 | E4/12", "G4/12 F#4"], 6},
    ]},

    .{"First lift", .LIFT, 68, 0.75, 0.80, .[0, 0, 0], .[u8.[0, 1, 2, 1, 3], u8.[0, 1, 2, 1, 3], u8.[0, 1, 2, 1, 3]], FLYING_LINES},
    .{"The long wind", .FLYING, 63, 0.75, 0.80, .[0, -2, 3], .[u8.[0, 2, 4, 3], u8.[0, 4, 2, 4, 3], u8.[4, 2, 0, 3]], FLYING_LINES},
];

// Section 1 has the theme.
FLYING_LINES :: Line.[
    .{.PAD, 0.095, 0, 0.5, string.[
        "D2+D3+A3+E4/16 D2+D3+G#3+B3+E4",
        "D2+D3+A3+E4/5 D2+E3+G#3+B3/3 D2+D3+A3+F#4/8 | B2+F#3+A3+D4/4 G2+D3+F#3+B3 A2+E3+D4 A2+E3+C#4",
        "G2+D3+B3+F#4/8 A2+E3+C#4+E4 F#2+C#3+A3+E4 B2+F#3+D4/4 E3+G#3+B3",
        "D2+D3+A3+E4/16 D2+D3+A3+F#4",
        "B2+F#3+A3+D4/8 G2+D3+B3+F#4 D3+A3+E4 A2+E3+D4/4 A2+E3+C#4"], 7},
    .{.DRUM, 0.11, 0, 0, string.[
        "-/16 | D2/1.5 D2~/2.5 D2/1.5 D2~/2.5 D2/1.5 D2~/2.5 D2/1.5 D2/2.5",
        "D2/1.5 D2/2.5 D2/1.5 D2/2.5 D2/1.5 D2/2.5 D2/1.5 D2/2.5 | B1/1.5 B1/2.5 G1/1.5 G1/2.5 A1/1.5 A1/2.5 A1/1.5 A1/2.5",
        "G1/1.5 G1/2.5 G1/1.5 G1/2.5 A1/1.5 A1/2.5 A1/1.5 A1/2.5 | F#1/1.5 F#1/2.5 F#1/1.5 F#1/2.5 B1/1.5 B1/2.5 E2/1.5 E2/2.5",
        "D2/1.5 D2/2.5 D2/1.5 D2~/2.5 -/24",
        "B1/1.5 B1~/2.5 B1/1.5 B1~/2.5 G1/1.5 G1~/2.5 G1/1.5 G1~/2.5 | D2/1.5 D2~/2.5 D2/1.5 D2~/2.5 A1/1.5 A1~/2.5 A1/1.5 A1/2.5"], 7},
    .{.PIANO, 0.15, -0.35, 1.5, string.[
        "-/24 | A3/.5 E4~ F#4 A3~ E4 F#4~ A3 E4 | A3 E4~ F#4 A3 E4 F#4~ A3 E4",
        "D3/.5 A3 E4 F#4 A3 E4 F#4 A3 E4 F#4 | D3 G#3 B3 E4 B3 G#3 | D3 A3 E4 F#4 A3 E4 F#4 A3 D3 A3 E4 F#4 A3 E4 F#4 A3 | B2 F#3 A3 D4 F#3 A3 D4 A3 | G2 D3 F#3 B3 D3 F#3 B3 F#3 | A2 E3 A3 D4 E3 A3 D4 A3 | A2 E3 A3 C#4 E3 A3 C#4 A3",
        "G2/.5 D3 B3 F#4 D3 B3 F#4 B3 G2 D3 B3 F#4 D3 B3 F#4 B3 | A2 E3 C#4 E4 E3 C#4 E4 C#4 A2 E3 C#4 E4 E3 C#4 E4 C#4 | F#2 C#3 A3 E4 C#3 A3 E4 A3 F#2 C#3 A3 E4 C#3 A3 E4 A3 | B2 F#3 D4 F#4 F#3 D4 F#4 D4 | E3 G#3 B3 E4 G#3 B3 E4 B3",
        "D3/.5 A3 E4 F#4 A3 E4~ F#4 A3~ | D3 A3~ E4 F#4~ A3 -/1.5 | -/24",
        "B2/.5 F#3 D4 F#4~ F#3 D4 F#4~ D4 B2 F#3 D4 F#4~ F#3 D4 F#4~ D4 | G2 D3 B3 F#4~ D3 B3 F#4~ B3 G2 D3 B3 F#4~ D3 B3 F#4~ B3 | D3 A3 E4 F#4~ A3 E4 F#4~ A3 D3 A3 E4 F#4~ A3 E4 F#4~ A3 | A2 E3 A3 D4 E3 A3 D4 A3 | A2 E3 A3 C#4 E3 A3 C#4 A3"], 7},
    .{.BOW, 0.120, 0.2, 0.3, string.[
        "",
        "D4/1.5 A4/3.5 G#4/1 E4/2 F#4/8 | D4/1.5 A4/2.5 C#5/2 B4 A4/8",
        "B4/3 D5/1 F#5/4 | E5/3 C#5/1 A4/4 | C#5/3 A4/1 E4/4 | D5/4 B4",
        "A4/16 -/16",
        "-/16 | -/4 E4 | D4 C#4"], 7},
    .{.PIANO, 0.32, 0.2, 1.5, string.[
        "-/6 A4/1 E5/9 | -/6 G#4/1 E5/9",
        "D5/1.5 A5/3.5 G#5/1 E5/2 F#5/8 | -/16",
        "-/6 A4/1 B4 | -/6 E5~/2 | -/6 C#5/2 | -/8",
        "-/4 A5/3 G#5/1 E5/2 F#5/14 -/8",
        "-/2 F#5/1 D5 A4/4 | -/2 B4/1 D5 F#5/4 | -/2 E5/1 A4 -/4 | -/8"], 7},
];
