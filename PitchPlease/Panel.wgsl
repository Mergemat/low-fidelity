// Single light source above the graphite faceplate. All controls and wells
// are drawn in the same coordinates as the native hit regions in view.blood.
const ICE = vec3f(.66, .77, 1.);
const LED = vec3f(.46, .61, 1.);
const BLACK = vec3f(.025, .027, .035);

fn grain(p: vec2f) -> f32 {
    var q = fract(floor(p).xyx * vec3f(.1031, .1030, .0973));
    q += dot(q, q.yzx + 33.33);
    return fract((q.x + q.y) * q.z) - .5;
}

// Signed distance in panel units. Keep narrow lines sharp at high DPI.
fn cover(d: f32) -> f32 {
    let w = clamp(600. / u.resolution.x, .22, 1.05);
    return 1. - smoothstep(-w, w, d);
}
fn box(p: vec2f, halfSize: vec2f, radius: f32) -> f32 {
    let q = abs(p) - halfSize + radius;
    return length(max(q, vec2f(0.))) + min(max(q.x, q.y), 0.) - radius;
}
fn metal(luma: f32) -> vec3f {
    return vec3f(.965, .982, 1.04) * luma;
}
fn seam(base: vec3f, d: f32) -> vec3f {
    let glint = cover(abs(d - 1.5) - .5);
    return mix(base + .083 * glint, BLACK, .84 * cover(abs(d - .5) - .5));
}
fn well(base: vec3f, p: vec2f, span: vec2f, r: f32) -> vec3f {
    let d = box(p, span, r);
    let rim = box(p - vec2f(0., 1.2), span, r);
    let col = mix(base, base + .145, cover(rim - 1.6));
    let inner = metal(.089 - .033 * exp(-max(0., span.y + p.y) * .24));
    return mix(mix(col, BLACK, cover(d - 1.6)), inner, cover(d));
}

// Raised, chamfered keycap. Also used for the fader carriages.
fn cap(base: vec3f, p: vec2f, span: vec2f, r: f32) -> vec3f {
    let d = box(p, span, r);
    let lift = box(p - vec2f(0., 2.), span, r);
    var col = base * (1. - .6 * (1. - smoothstep(0., 4., lift)));
    col = mix(col, BLACK, cover(lift - .7));
    let t = saturate(.5 + .5 * p.y / span.y);
    let face = .265 - .084 * t + .016 * grain(p);
    col = mix(col, metal(.39 - .27 * t), cover(d));
    return mix(col, metal(face), cover(d + 1.2));
}
fn slideSwitch(base: vec3f, p: vec2f, on: f32) -> vec3f {
    let c = p - vec2f((on - .5) * 21., -.5);
    var col = well(base, p, vec2f(22., 11.), 4.);
    let slot = box(p, vec2f(21., 10.), 3.);
    col = mix(col, mix(BLACK, LED * .74, on), cover(slot));
    let lamp = box(p + vec2f(10., 0.), vec2f(4.4, 1.1), 1.);
    col = mix(col, vec3f(.9, .95, 1.), cover(lamp) * on);
    col = cap(col, c, vec2f(10., 10.), 2.5);
    let ridges = max(abs(c.x), abs(c.y)) - 5.2;
    return col + (.048 * sin(2.0944 * c.x) - .02) * cover(ridges);
}
fn fader(base: vec3f, p: vec2f, amount: f32) -> vec3f {
    var col = well(base, p, vec2f(77., 3.), 2.5);
    let c = p - vec2f(150. * (amount - .5), 0.);
    let slot = box(p, vec2f(76., 2.), 1.5);
    col = mix(col, select(BLACK, LED, c.x <= 0.), cover(slot));
    let tick = max(abs(p.x - 15. * round(p.x / 15.)) - .55, abs(p.y - 10.) - 1.5);
    col += .206 * cover(tick) * cover(abs(p.x) - 76.);
    col = cap(col, c, vec2f(8., 12.), 2.);
    let line = box(c, vec2f(1.2, 9.), .6);
    return mix(col, vec3f(.94, .96, 1.), cover(line));
}
fn power(base: vec3f, p: vec2f) -> vec3f {
    let on = u.params[21];
    let r = length(p);
    var col = mix(base, base + .095, cover(length(p - vec2f(0., 1.)) - 25.));
    col = mix(col, BLACK, cover(r - 25.));
    col = mix(col, mix(metal(.23), LED, on), cover(r - 22.));
    col = mix(col, BLACK, cover(r - 20.5));
    col = mix(col, metal(.285 - .009 * p.y), cover(r - 19.5));
    col = mix(col, metal(.22 - .003 * p.y + .019 * grain(p)), cover(r - 18.));
    let q = p - vec2f(0., 1.);
    let ring = max(abs(length(q) - 9.) - 1.17, min(-q.y, 4.5 - abs(q.x)));
    let glyph = min(ring, box(p + vec2f(0., 5.5), vec2f(1.25, 6.), 1.24));
    col += LED * on * .31 * exp(-.4 * abs(glyph));
    return mix(col, mix(metal(.64), vec3f(.85, .91, 1.), on), cover(glyph));
}

fn header(base: vec3f, p: vec2f) -> vec3f {
    var col = base;
    if (p.x > 244. && p.x < 742.) {
        col = well(col, p - vec2f(493., 42.), vec2f(243., 26.), 5.);
        if (abs(p.y - 42.) < 17.) {
            col = seam(col, p.x - 356.);
            col = seam(col, p.x - 438.);
            col = seam(col, p.x - 582.);
        }
    } else if (abs(p.x - 869.) < 120.) {
        col = well(col, p - vec2f(869., 42.), vec2f(115., 26.), 5.);
        col = cap(col, vec2f(abs(p.x - 869.) - 96., p.y - 41.), vec2f(18., 24.), 3.5);
    } else if (p.x > 996.) {
        col = power(col, p - vec2f(1030., 42.));
    }
    return col;
}
fn strip(base: vec3f, p: vec2f) -> vec3f {
    var col = base;
    if (p.x < 100.) {
        col = slideSwitch(col, p - vec2f(49., 309.), u.params[8]);
    } else if (p.x > 910.) {
        col = cap(col, p - vec2f(987., 308.), vec2f(68., 17.), 4.);
    } else {
        let second = p.x >= 555.;
        let q = p - vec2f(select(393., 747., second), 309.);
        if (abs(q.x) < 94.) {
            col = fader(col, q, select(u.params[22], u.params[23], second));
        }
        if (abs(p.y - 309.) < 13.) {
            col = seam(col, p.x - 198.);
            col = seam(col, p.x - 552.);
        }
    }
    return col;
}

// A stepped barrel, fluted grip and lathe-cut cap. The surface turns with
// the pointer while the reflected light stays fixed to the faceplate.
fn dial(base: vec3f, p: vec2f, n: f32, large: bool, bipolar: bool) -> vec3f {
    let body = select(18., 48., large);
    let track = select(23., 56., large);
    let lift = select(1.7, 4., large);
    let r = length(p);
    let angle = atan2(p.x, -p.y);
    let sweep = 4.712389;
    let pointer = (n - .5) * sweep;
    let startAngle = select(-.5 * sweep, 0., bipolar);
    let arc = (abs(angle) - .5 * sweep) * track;
    let travelled = max(angle - max(startAngle, pointer), min(startAngle, pointer) - angle);

    var col = base;
    if (large && r > 59.) {
        let index = clamp(round((angle / sweep + .5) * 40.), 0., 40.);
        let major = (i32(index) % 5) == 0;
        let a = (index / 40. - .5) * sweep;
        let tick = max(abs(angle - a) * r - select(.54, .9, major),
                       max(61. - r, r - select(64.5, 69., major)));
        col = mix(col, select(metal(.51), metal(.84), major), cover(tick));
    }
    // Recessed light pipe, centred for bipolar controls.
    let ring = abs(r - track);
    let activeArc = max(travelled * track, ring - 1.35);
    col = mix(col, BLACK, cover(max(arc - .1, ring - 2.2)));
    col = mix(col, metal(.31), cover(max(arc - .1, ring - 1.25)));
    if (abs(pointer - startAngle) > .0001) {
        col += LED * .22 * exp(-.42 * max(0., activeArc));
        col = mix(col, ICE, cover(activeArc));
    }

    let shade = length(p - vec2f(.5, 1.7) * lift) - body;
    col *= .3 + .7 * smoothstep(-2., 3. * lift, shade);
    if (r > body + 3.) { return col; }
    col = mix(col, BLACK, cover(r - body - 1.7));

    let q = p + vec2f(0., lift * .58);
    let radius = length(q);
    let a = atan2(q.x, -q.y);
    let light = cos(a + .52);
    let glint = pow(abs(cos(a + .64)), 10.);
    let grooves = select(32., 80., large);
    let flute = cos(grooves * (angle - pointer));
    let grip = (.147 + .072 * light + .060 * glint) * (1. + .35 * flute);
    col = mix(col, metal(grip), cover(r - body));
    let capRadius = body - select(2.1, 5., large);
    let bevel = radius - capRadius;
    let edge = .33 + .23 * light + .22 * glint;
    col = mix(col, metal(.072 + .039 * light), cover(bevel - 1.2));
    col = mix(col, metal(edge), cover(bevel));

    // Shallow concentric machining lines and two broad reflected lobes.
    let t = radius / capRadius;
    let specular = pow(abs(cos(a + .72)), 4.) + .6 * pow(abs(cos(a - .74)), 8.);
    let brushing = .013 * sin(radius * 3.9) + .032 * grain(q);
    let luma = .188 - .07 * q.y / capRadius + .135 * specular * smoothstep(0., .85, t);
    col = mix(col, metal(luma + brushing), cover(bevel + 1.55));
    if (large) {
        col = mix(col, metal(.12 + .06 * light), .7 * cover(abs(bevel + 4.) - .48));
    }

    let local = vec2f(dot(q, vec2f(cos(pointer), sin(pointer))),
                      dot(q, vec2f(sin(pointer), -cos(pointer))));
    let halfLen = select(5.4, 12., large);
    let slot = box(local - vec2f(0., capRadius - halfLen - .9),
                   vec2f(select(1.15, 2., large), halfLen), .85);
    col = mix(col, BLACK, cover(slot - .9));
    return mix(col, vec3f(.96, .97, 1.), cover(slot));
}

fn deck(base: vec3f, p: vec2f) -> vec3f {
    if (abs(p.x - 704.) < 8. && abs(p.y - 555.) < 87.) {
        return seam(base, p.x - 704.);
    }
    if (p.x < 700.) {
        let i = min(3u, u32(max(0., p.x - 22.) / 170.));
        let q = p - vec2f(107. + 170. * f32(i), 531.);
        if (dot(q, q) > 73. * 73.) { return base; }
        // Retune, Humanize, Freedom and Amount.
        let values = vec4f(u.params[1], u.params[6], u.params[16], u.params[0]);
        return dial(base, q, values[i], true, false);
    }

    let column = u32(p.x > 884.);
    let row = min(2u, u32(max(0., p.y - 456.) / 66.));
    let q = p - vec2f(753. + 168. * f32(column), 489. + 66. * f32(row));
    if (abs(q.x) > 32. || abs(q.y) > 32.) { return base; }
    let i = row * 2u + column;
    if (i == 5u) { return slideSwitch(base, q, u.params[20]); }
    let values = array(u.params[7], u.params[5], u.params[18], u.params[19], u.params[17]);
    return dial(base, q, values[i], false, row == 1u);
}

fn mud(uv: vec2f) -> vec4f {
    let p = uv * vec2f(1080., 660.);
    // Skip material work behind the opaque display and piano layers.
    if (p.x > 32. && p.x < 1048. &&
        ((p.y > 84. && p.y < 276.) || (p.y > 342. && p.y < 432.))) {
        return vec4f(BLACK, 1.);
    }
    let isDeck = p.y >= 448.;
    let falloff = select(p.y / 448., (p.y - 448.) / 212., isDeck);
    let paint = .189 - .043 * falloff + .029 * grain(p) + .009 * grain(p * vec2f(.02, 1.));
    var col = metal(paint - .024 * abs(uv.x - .48));
    col = seam(col, p.y - 447.);
    if (p.y < 76.) {
        col = header(col, p);
    } else if (p.y < 284.) {
        col = well(col, p - vec2f(540., 180.), vec2f(517., 97.), 8.);
    } else if (p.y < 334.) {
        col = strip(col, p);
    } else if (p.y < 441.) {
        col = well(col, p - vec2f(540., 387.), vec2f(517., 46.), 4.);
    } else if (isDeck) {
        col = deck(col, p);
    }
    return vec4f(col, 1.);
}
