// Middle control strip (y=298..341) and top-right power icon rendered in WGSL.
// Uses transparent background so the Veil shader stays visible behind the strip.

fn sdRoundRect(p: vec2f, pos: vec2f, size: vec2f, r: f32) -> f32 {
    let center = pos + size * 0.5;
    let half = size * 0.5;
    let q = abs(p - center) - half + vec2f(r);
    return length(max(q, vec2f(0.))) + min(max(q.x, q.y), 0.) - r;
}

fn over(dst: vec4f, rgb: vec3f, a: f32) -> vec4f {
    let alpha = saturate(a);
    let outA = alpha + dst.a * (1. - alpha);
    if (outA <= 1e-5) { return vec4f(0.); }
    let outRgb = (rgb * alpha + dst.rgb * dst.a * (1. - alpha)) / outA;
    return vec4f(outRgb, outA);
}

fn drawSwitch(dst: vec4f, p: vec2f, origin: vec2f, v: f32) -> vec4f {
    let q = p - origin;
    var out = dst;
    let trackCol = vec3f(.23 + .39 * v, .25 + .46 * v, .34 + .66 * v);
    let dPill = sdRoundRect(q, vec2f(4., 14.), vec2f(40., 22.), 11.);
    out = over(out, trackCol, 1. - smoothstep(-0.5, 0.7, dPill));
    let dKnob = length(q - vec2f(15. + 18. * v, 25.)) - 8.;
    out = over(out, vec3f(.08, .09, .13), 1. - smoothstep(-0.5, 0.7, dKnob));
    return out;
}

fn drawSlider(dst: vec4f, p: vec2f, origin: vec2f, w: f32, n: f32) -> vec4f {
    let q = p - origin;
    var out = dst;
    let thumbX = 5. + (w - 10.) * n;
    let dTrack = sdRoundRect(q, vec2f(5., 17.), vec2f(w - 10., 3.), 1.5);
    out = over(out, vec3f(.24, .26, .35), 1. - smoothstep(-0.5, 0.7, dTrack));
    let dFill = sdRoundRect(q, vec2f(5., 17.), vec2f(max(0., thumbX - 5.), 3.), 1.5);
    out = over(out, vec3f(.63, .71, 1.), 1. - smoothstep(-0.5, 0.7, dFill));
    let dThumb = length(q - vec2f(thumbX, 18.5)) - 4.5;
    out = over(out, vec3f(.63, .71, 1.), 1. - smoothstep(-0.5, 0.7, dThumb));
    return out;
}

fn mud(uv: vec2f) -> vec4f {
    // Placed at x=21, y=295, w=940, h=50
    let px = uv * vec2f(940., 50.);
    var out = vec4f(0.);
    // Link octaves switch at x=21, y=295 -> local (0, 0)
    out = drawSwitch(out, px, vec2f(0., 0.), u.params[8]);
    // Tolerance slider at x=334, y=301 -> local (313, 6), w=133
    out = drawSlider(out, px, vec2f(313., 6.), 133., u.params[22]);
    // Transition slider at x=680, y=301 -> local (659, 6), w=133
    out = drawSlider(out, px, vec2f(659., 6.), 133., u.params[23]);
    return out;
}
