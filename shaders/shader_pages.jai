//
// The flat picture on top: crosshair, inventory, menus
//

Page_Surface :: struct {
    screen:  Vector4;
    tint:    Vector4;
    uv:      Vector2;    // into the pictures. The corner is white, for plain colors
    repaint: float;
}

page_corner :: (vertex: int, thing: int) -> Page_Surface {
    v := paint_vertices[vertex];
    out: Page_Surface;
    out.tint    = bytes_of(v.c);
    out.uv      = .{cast(float)(v.n & 0xffff)/65535, cast(float)(v.n >> 16)/65535};
    out.repaint = v.p.z;
    out.screen  = .{v.p.x/look_now[0].wide*2 - 1, v.p.y/look_now[0].high*2 - 1, 1, 1};
    return out;
} @Vertices

// A band of the icons holds letters: not a color, but how far the nearest edge is. pictures.jai has
// the sizes.
ICONS_W      :: 1024.0;
ICONS_H      :: 2688.0;
LETTERS_FROM :: 512.0;
LETTERS_TO   :: 1024.0;
LETTER_REACH :: 6.0;     // tools/pack_font.jai: SPREAD
LETTER_BOLD  :: 0.10;    // pixels added all around, for light text on dark is read as thin

// planks, iron: which paint takes the color of the material. The light and dark of the brush stay.
dyed_picture :: (c: Vector4, to: Vector3, planks: float, iron: float) -> Vector4 {
    high  := max(c.x, max(c.y, c.z));
    low   := min(c.x, min(c.y, c.z));
    gray  := (high - low)/max(high, 0.001);
    warm  := smoothstep(0.25, 0.42, gray)*smoothstep(-0.04, 0.0, c.y - c.z)*
        smoothstep(0.30, 0.40, c.y/max(c.x, 0.001));
    brass := smoothstep(0.60, 0.70, c.y/max(c.x, 0.001));
    both  := planks*iron;
    wood  := planks*warm*mix(1 - brass, 1, both);
    cool  := smoothstep(-0.10, 0.02, c.z - c.x)*(1 - smoothstep(0.50, 0.62, gray));
    metal := iron*(1 - planks)*max(1 - smoothstep(0.22, 0.40, gray), cool);
    light := dot(c.xyz, vec3(0.30, 0.59, 0.11));
    // How light that paint is on the whole. Dark iron is lifted, and what shines does not burn out.
    much  := mix(0.25 + 0.75*light/0.30, light/0.44, planks);
    much   = min(much, 1.15) + max(much - 1.15, 0)*0.35;
    dyed  := to*much;
    return vec4(mix(c.xyz, least3(dyed, vec3(1, 1, 1)), max(wood, metal)), c.w);
}

page :: (s: Page_Surface) -> Vector4 {
    if s.uv.x + s.uv.y <= 0  return s.tint;
    // pictures.jai, Repaint: 1 planks, 2 iron, 3 all that is warm
    planks := clamp(s.repaint, 0, 1)*clamp(abs(s.repaint - 2), 0, 1);
    iron   := clamp(s.repaint - 1, 0, 1);
    c := sample_color(s.uv);
    a := slope_x(s.uv);
    b := slope_y(s.uv);
    if planks + iron > 0 {
        all := vec4(0, 0, 0, 0);
        for i: 0..15 {
            x := (cast(float)(i & 3) - 1.5)*0.25;
            y := (cast(float)(i >> 2) - 1.5)*0.25;
            one := sample_color(s.uv + a*x + b*y);
            all += vec4(one.xyz*one.w, one.w);
        }
        one := vec4(all.xyz/max(all.w, 0.0001), all.w/16);
        return dyed_picture(one, s.tint.xyz, planks, iron)*vec4(1, 1, 1, s.tint.w);
    }
    if s.uv.y < LETTERS_FROM/ICONS_H || s.uv.y > LETTERS_TO/ICONS_H {
        // One look is enough at full size. A small picture takes the middle of sixteen.
        if max(length(a)*ICONS_W, length(b)*ICONS_H) < 1.2  return s.tint*c;
        all := vec4(0, 0, 0, 0);
        for i: 0..15 {
            x := (cast(float)(i & 3) - 1.5)*0.25;
            y := (cast(float)(i >> 2) - 1.5)*0.25;
            one := sample_color(s.uv + a*x + b*y);
            all += vec4(one.xyz*one.w, one.w);
        }
        return s.tint*vec4(all.xyz/max(all.w, 0.0001), all.w/16);
    }

    // Four looks into each pixel. More of them keep small letters even.
    texels := max(length(a)*ICONS_W, length(b)*ICONS_H);
    sum := 0.0;
    for i: 0..3 {
        x := (cast(float)(i & 1) - 0.5)*0.5;
        y := (cast(float)(i >> 1) - 0.5)*0.5;
        away := (sample_color(s.uv + a*(x - y*0.4) + b*(y + x*0.4)).w - 0.5)*2*LETTER_REACH/texels;
        sum += clamp((away + LETTER_BOLD)*1.6 + 0.5, 0, 1)*0.25;
    }
    return vec4(s.tint.xyz, s.tint.w*sum);
} @Shader

