//
// Sky
//

puff :: (at: Vector3) -> float {
    p := at;
    a := 0.52;
    sum := 0.0;
    for 0..4 {
        sum += a*noised(p).x;
        p = p*2.07 + vec3(3.1, 1.7, 5.3);
        a *= 0.5;
    }
    return sum;
}

sky_above :: (b: Backdrop) -> Vector4 {
    sun := SUN_WAY;
    d := normalize(b.way);
    c := air(d);
    s := max(dot(d, sun), 0);
    c += vec3(1, 0.90, 0.72)*(smoothstep(0.99965, 0.9998, s)*6);

    if d.y > -0.06 {
        // Heaped clouds: thick near the horizon, torn overhead.
        p := vec3(d.x, d.y*2.1, d.z)*2.6 + vec3(look_now[0].time*0.0016, 0, look_now[0].time*0.0009);
        w := puff(p);
        bank := 0.565 - 0.10*exp(-abs(d.y - 0.10)*9) + 0.09*smoothstep(0.25, 0.9, d.y);
        m := smoothstep(bank - 0.018, bank + 0.070, w)*smoothstep(-0.06, 0.03, d.y);
        if m > 0.002 {
            q := puff(p + normalize(vec3(sun.x, sun.y*1.6, sun.z))*0.13);
            lit  := clamp(0.52 + (w - q)*4.2, 0, 1);
            deep := smoothstep(bank, bank + 0.22, w);
            k := mix(vec3(0.43, 0.37, 0.55), vec3(1.05, 0.88, 0.76), lit);
            k = mix(k, k*vec3(0.93, 0.86, 0.94), deep*0.6);
            k += vec3(1, 0.66, 0.45)*(pow(s, 8)*(1 - deep)*0.35);
            c = mix(c, mix(k, air(d), 0.16 + 0.5*exp(-max(d.y, 0)*13)), m*0.96);
        }
    }

    if d.y < -0.004 {
        // The sea of clouds far below.
        far := (frame.eye.y + 235)/-d.y;
        p := vec3(frame.eye.x + d.x*far, look_now[0].time*2.2, frame.eye.z + d.z*far)*0.0046;
        w := puff(p);
        q := puff(p + vec3(sun.x, 0, sun.z)*0.16);
        lit := clamp(0.5 + (w - q)*3.4, 0, 1);
        sea := mix(vec3(0.36, 0.34, 0.52), vec3(0.98, 0.84, 0.80), lit*smoothstep(0.28, 0.62, w));
        c = mix(sea, c, 1 - exp(-far/1500));
    }
    c = mix(c, look_now[0].murk.xyz*(0.86 + 0.28*clamp(d.y + 0.5, 0, 1)), 1 - exp(-900*look_now[0].murk.w));
    return vec4(film(c), 1);
} @Background

