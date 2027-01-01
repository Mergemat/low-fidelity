// Live-reactive vector controls for Pitch Please:
//   - Power switch (top right)
//   - Link octaves switch, Tolerance & Transition sliders (middle bar)
//   - Five Trim mini-knobs and MIDI target switch (bottom right)

fn sdRoundRect(p: vec2f, pos: vec2f, size: vec2f, r: f32) -> f32 {
    let center = pos + size * 0.5;
    let half = size * 0.5;
    let q = abs(p - center) - half + vec2f(r);
    return length(max(q, vec2f(0.))) + min(max(q.x, q.y), 0.) - r;
}

fn rotate(p: vec2f, a: f32) -> vec2f {
    return vec2f(p.x * cos(a) - p.y * sin(a), p.x * sin(a) + p.y * cos(a));
}

fn drawSwitch(col: vec3f, p: vec2f, origin: vec2f, v: f32) -> vec3f {
    let q = p - origin;
    var out = col;
    let trackCol = vec3f(.23 + .39 * v, .25 + .46 * v, .34 + .66 * v);
    let dPill = sdRoundRect(q, vec2f(4., 14.), vec2f(40., 22.), 11.);
    out = mix(out, trackCol, 1. - smoothstep(-0.5, 0.7, dPill));
    let dKnob = length(q - vec2f(15. + 18. * v, 25.)) - 8.;
    out = mix(out, vec3f(.08, .09, .13), 1. - smoothstep(-0.5, 0.7, dKnob));
    return out;
}

fn drawSlider(col: vec3f, p: vec2f, origin: vec2f, w: f32, n: f32) -> vec3f {
    let q = p - origin;
    var out = col;
    let thumbX = 5. + (w - 10.) * n;
    let dTrack = sdRoundRect(q, vec2f(5., 17.), vec2f(w - 10., 3.), 1.5);
    out = mix(out, vec3f(.24, .26, .35), 1. - smoothstep(-0.5, 0.7, dTrack));
    let dFill = sdRoundRect(q, vec2f(5., 17.), vec2f(max(0., thumbX - 5.), 3.), 1.5);
    out = mix(out, vec3f(.63, .71, 1.), 1. - smoothstep(-0.5, 0.7, dFill));
    let dThumb = length(q - vec2f(thumbX, 18.5)) - 4.5;
    out = mix(out, vec3f(.63, .71, 1.), 1. - smoothstep(-0.5, 0.7, dThumb));
    return out;
}

fn drawTrim(col: vec3f, p: vec2f, origin: vec2f, n: f32) -> vec3f {
    let q = p - origin - vec2f(25., 25.);
    let r = length(q);
    if (r > 25.) { return col; }
    var out = col;
    let ang = atan2(q.y, q.x);
    let a = select(ang, ang - 6.2831853, ang > 1.5707963);
    let startA = -3.98;
    let spanA = 4.82;
    let activeA = startA + spanA * n;

    if (a >= startA && a <= startA + spanA) {
        let dBg = abs(r - 20.) - 1.3;
        out = mix(out, vec3f(.22, .23, .29), 1. - smoothstep(-0.5, 0.7, dBg));
    }
    if (a >= startA && a <= activeA) {
        let dAct = abs(r - 20.) - 1.3;
        out = mix(out, vec3f(.66, .74, 1.), 1. - smoothstep(-0.5, 0.7, dAct));
    }
    let dBody = r - 15.5;
    if (dBody <= 0.8) {
        let grad = clamp((q.y + 16.) / 33., 0., 1.);
        let bodyCol = mix(vec3f(.26, .28, .34), vec3f(.12, .13, .17), grad);
        out = mix(out, bodyCol, 1. - smoothstep(-0.5, 0.7, dBody));
    }
    let rot = rotate(q, -activeA);
    let dPtr = sdRoundRect(rot, vec2f(5., -1.2), vec2f(9., 2.4), 1.);
    out = mix(out, vec3f(.94, .97, 1.), 1. - smoothstep(-0.5, 0.7, dPtr));
    return out;
}

fn drawPower(col: vec3f, p: vec2f, origin: vec2f, v: f32) -> vec3f {
    let q = p - origin;
    let r = length(q - vec2f(24., 24.));
    if (r > 24.) { return col; }
    var out = col;
    let glowA = (.05 + .09 * v) * (1. - smoothstep(-0.5, 0.7, r - 22.));
    out = mix(out, vec3f(.68, .75, 1.), glowA);
    let ink = vec3f(.41 + .30 * v, .45 + .35 * v, .53 + .47 * v);
    let aq = q - vec2f(24., 25.);
    let ar = length(aq);
    let ang = atan2(aq.y, aq.x);
    let a = select(ang, ang + 6.2831853, ang < -1.5707963);
    if (a >= -0.97 && a <= 4.11) {
        let dArc = abs(ar - 10.) - 1.2;
        out = mix(out, ink, 1. - smoothstep(-0.5, 0.7, dArc));
    }
    let dStem = sdRoundRect(q, vec2f(22.7, 11.), vec2f(2.6, 14.), 1.3);
    out = mix(out, ink, 1. - smoothstep(-0.5, 0.7, dStem));
    return out;
}

fn mud(uv: vec2f) -> vec4f {
    // Trim deck overlay at x=734, y=450, w=340, h=196
    let px = uv * vec2f(340., 196.);
    var col = vec3f(.051, .051, .063);
    // Reference(7), Tracking(5), Transpose(18), Formant(19), Vibrato(17), Perform(20)
    col = drawTrim(col, px, vec2f(0., 6.), u.params[7]);
    col = drawTrim(col, px, vec2f(172., 6.), u.params[5]);
    col = drawTrim(col, px, vec2f(0., 71.), u.params[18]);
    col = drawTrim(col, px, vec2f(172., 71.), u.params[19]);
    col = drawTrim(col, px, vec2f(0., 136.), u.params[17]);
    col = drawSwitch(col, px, vec2f(172., 136.), u.params[20]);
    return vec4f(col, 1.);
}
