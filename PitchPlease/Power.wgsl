// Top-right power toggle icon (48x48 at x=1010, y=15).

fn sdRoundRect(p: vec2f, pos: vec2f, size: vec2f, r: f32) -> f32 {
    let center = pos + size * 0.5;
    let half = size * 0.5;
    let q = abs(p - center) - half + vec2f(r);
    return length(max(q, vec2f(0.))) + min(max(q.x, q.y), 0.) - r;
}

fn mud(uv: vec2f) -> vec4f {
    let q = uv * vec2f(48., 48.);
    let v = u.params[21];
    var col = vec3f(.051, .051, .063);
    let r = length(q - vec2f(24., 24.));
    let glowA = (.05 + .09 * v) * (1. - smoothstep(-0.5, 0.7, r - 22.));
    col = mix(col, vec3f(.68, .75, 1.), glowA);
    let ink = vec3f(.41 + .30 * v, .45 + .35 * v, .53 + .47 * v);
    let aq = q - vec2f(24., 25.);
    let ar = length(aq);
    let ang = atan2(aq.y, aq.x);
    let a = select(ang, ang + 6.2831853, ang < -1.5707963);
    if (a >= -0.97 && a <= 4.11) {
        let dArc = abs(ar - 10.) - 1.2;
        col = mix(col, ink, 1. - smoothstep(-0.5, 0.7, dArc));
    }
    let dStem = sdRoundRect(q, vec2f(22.7, 11.), vec2f(2.6, 14.), 1.3);
    col = mix(col, ink, 1. - smoothstep(-0.5, 0.7, dStem));
    return vec4f(col, 1.);
}
