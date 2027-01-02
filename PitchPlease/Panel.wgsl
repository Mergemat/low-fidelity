// The pointer is the actual control value. The fluid inside has two
// independently damped layers, integrated by the editor on each frame.
const CANVAS_SIZE = vec2f(1184., 730.);
const HEADER_H = 74.;
const FOOTER_Y = 564.;
const LEFT_W = 400.;

const INK = vec3f(14., 15., 18.) / 255.;
const PANEL = vec3f(23., 24., 28.) / 255.;
const STRIP = vec3f(20., 21., 25.) / 255.;
const ICE = vec3f(177., 198., 255.) / 255.;
const WHITE = vec3f(.95, .955, .965);
const TRACK = vec3f(.23, .24, .27);
const SWITCH_OFF = vec3f(.30, .31, .35);

// Host parameter and custom uniform slots (must match Ink.hpp).
const PARAM_HUMANIZE = 6u;
const PARAM_LINK = 8u;
const PARAM_FREEDOM = 16u;
const PARAM_MIDI = 20u;
const PARAM_POWER = 21u;

const CUSTOM_FLUID_RETUNE = 3u;
const CUSTOM_FLUID_HUMANIZE = 6u;
const CUSTOM_FLUID_FREEDOM = 9u;
const CUSTOM_RETUNE_TURN = 12u;

const POWER_CENTER = vec2f(1147., 37.);
const LINK_SWITCH_X = 526.;
const MIDI_SWITCH_X = 1034.;
const SWITCH_Y = 594.;

const SWEEP = 4.712389;
const HALF_SWEEP = 2.3561945;
const INV_SQRT2 = 0.70710678;
const INV_QUANT = 1. / 1.12;

fn cover(d: f32, aa: f32) -> f32 {
    return 1. - smoothstep(-aa, aa, d);
}

fn boxSdf(p: vec2f, halfSize: vec2f) -> f32 {
    let q = abs(p) - halfSize;
    return max(q.x, q.y);
}

fn hash(p: vec2f) -> f32 {
    var a = fract(p.xyx * vec3f(.1031, .103, .0973));
    a += dot(a, a.yzx + 33.33);
    return fract((a.x + a.y) * a.z);
}

fn bayer(p: vec2u) -> f32 {
    let r = p.x ^ p.y;
    return (f32(((r & 1u) << 5u) | ((p.y & 1u) << 4u) | ((r & 2u) << 2u) |
          ((p.y & 2u) << 1u) | ((r & 4u) >> 1u) | ((p.y & 4u) >> 2u)) + .5) / 64.;
}

fn finish(point: vec2f, radius: f32, fluid: vec3f) -> vec3f {
    let grid = floor(point + 100.);
    let p = (grid - 99.5) * (1. / radius);
    let r2 = saturate(dot(p, p));
    let z = sqrt(1. - r2);
    let current = fluid.z;

    // The outer film follows the case sooner than the suspended core.
    // Differential slip and curl stretch the highlights as the fluid coasts.
    let spin = mix(fluid.y, fluid.x, smoothstep(.04, .97, r2));
    let theta = (spin - .5) * 3.65 + current * z * (.9 + .38 * sin(6. * p.y + 5. * spin));
    let c = cos(theta);
    let s = sin(theta);
    let flow = vec2f(p.x * c + p.y * s, p.y * c - p.x * s);

    let a = 2. * z * flow;
    let bend = .73 * a.y - .37 * a.x + .21 * sin(a.x * 4. + 3. * spin + 4.8 * z)
             + .15 * cos(a.y * 5. + 2. * spin) + .14 * current * sin(8. * a.x + 4. * a.y);
    let b0 = bend + .24;
    let rim = 1. - z;
    let l = .018 + .24 * saturate(-p.x * .48 - p.y * .82 + .1 * z)
          + .74 / (1. + 35. * b0 * b0)
          + .59 * exp(-abs(bend - .12) * 22.)
          + .47 * rim * rim * rim
          + .30 * exp(-abs(a.x - .72) * 14.);

    // Entrained grains and the finer, fixed print screen use different frames.
    let particle = hash(floor(flow * radius + vec2f(81., 93. + 6. * current)));
    let threshold = .62 * bayer(vec2u(grid)) + .38 * particle;
    let flakes = smoothstep(.94, 1., particle) * (.18 + .53 * abs(current));
    let v = saturate(.13 * l + .87 * saturate(floor(l * 1.12 + threshold) * INV_QUANT) + flakes);
    return vec3f(.059, .063, .078) + vec3f(.878, .878, .914) * v;
}

fn dial(p: vec2f, n: f32, large: bool, layer: u32, aa: f32) -> vec3f {
    let ring = select(40.67, 94.6, large);
    let radius = select(35.67, 87.6, large);
    let dotRadius = select(3.8, 5.5, large);
    let r = length(p);
    if (r > ring + dotRadius + aa + 1.) {
        return PANEL;
    }

    var col = PANEL;
    if (r < radius + aa + 1.) {
        let fluid = vec3f(u.custom[layer], u.custom[layer + 1u], u.custom[layer + 2u]);
        col = mix(col, finish(p, radius, fluid), cover(r - radius, aa) * select(.77, 1., large));
    }

    if (r > ring - dotRadius - aa - 1.) {
        let angle = atan2(p.x, -p.y);
        let theta = (n - .5) * SWEEP;
        let end = vec2f(sin(theta), -cos(theta)) * ring;
        let cap = vec2f(sign(p.x), 1.) * (ring * INV_SQRT2);
        let arc = select(length(p - cap), abs(r - ring), abs(angle) <= HALF_SWEEP);
        let arcColor = select(TRACK, ICE, angle <= theta);
        col = mix(col, arcColor, cover(arc - select(1.4, 2., large), aa));
        col = mix(col, ICE, cover(length(p - end) - dotRadius, aa));
    }
    return col;
}

fn mud(uv: vec2f) -> vec4f {
    let p = uv * CANVAS_SIZE;
    let aa = clamp(654. / u.resolution.x, .18, 1.);
    var col = INK;

    if (p.y < HEADER_H) {
        col = STRIP;
        let q = p - POWER_CENTER;
        if (abs(q.x) < 13. && abs(q.y) < 13.) {
            let arc = max(abs(length(q) - 9.) - 1.1, min(-q.y, 5. - abs(q.x)));
            let stem = boxSdf(q + vec2f(0., 6.), vec2f(1., 5.));
            let glyph = mix(vec3f(.63), ICE, u.params[PARAM_POWER]);
            col = mix(col, glyph, cover(min(arc, stem), aa));
        }
    } else if (p.y >= FOOTER_Y) {
        col = STRIP;
        let isLink = p.x < 780.;
        let q = p - vec2f(select(MIDI_SWITCH_X, LINK_SWITCH_X, isLink), SWITCH_Y);
        if (abs(q.x) < 20. && abs(q.y) < 13.) {
            let on = select(u.params[PARAM_MIDI], u.params[PARAM_LINK], isLink);
            let slot = length(vec2f(max(abs(q.x) - 7.5, 0.), q.y)) - 9.5;
            col = mix(col, mix(SWITCH_OFF, ICE, on), cover(slot, aa));
            col = mix(col, mix(WHITE, INK, on), cover(length(q - vec2f(15. * on - 7.5, 0.)) - 6.5, aa));
        }
    } else if (p.x < LEFT_W) {
        col = select(PANEL, STRIP, p.y >= 384. && p.y < 446.);
        if (p.x < 235. && abs(p.y - 232.) < 103.) {
            col = dial(p - vec2f(122.5, 232.), u.custom[CUSTOM_RETUNE_TURN], true, CUSTOM_FLUID_RETUNE, aa);
        } else if (abs(p.x - 314.) < 47. && p.y < 358.) {
            let lower = p.y >= 231.;
            let centerY = select(155., 302., lower);
            if (abs(p.y - centerY) < 47.) {
                col = dial(
                    p - vec2f(314., centerY),
                    select(u.params[PARAM_HUMANIZE], u.params[PARAM_FREEDOM], lower),
                    false,
                    select(CUSTOM_FLUID_HUMANIZE, CUSTOM_FLUID_FREEDOM, lower),
                    aa,
                );
            }
        }
    }

    return vec4f(col, 1.);
}
