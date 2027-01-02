// An audio-driven string deforms two backlit, folded sheets behind the glass.
// All dither is anchored to the display, independent of the moving surfaces.

@group(1) @binding(0) var<storage, read_write> sim: array<f32, 128>;
// Layout of sim:
//   0..55:  ribbon[56]
//   56..111: speed[56]
//   112: fast envelope
//   113: slow envelope
//   114: smoothed pitch (-1..1)
//   115: pulse envelope
//   116: peak hold (normalised -60..0 dB)
//   117: tide clock
//   118: angular clock
//   119: twist clock
//   120: fixed accumulator
//   121: previous time
//   122: initialized flag

fn envStep(cur: f32, goal: f32, dt: f32, attackMs: f32, releaseMs: f32) -> f32 {
    let ms = select(releaseMs, attackMs, goal > cur);
    let c = 1. - exp(-dt / max(0.001, ms * 0.001));
    return cur + (goal - cur) * c;
}

@compute @workgroup_size(1)
fn stepSim() {
    var dt = 1. / 60.;
    if (sim[122] > 0.5) {
        dt = clamp(u.time - sim[121], 0., 0.066);
    } else {
        sim[122] = 1.;
    }
    sim[121] = u.time;

    let live = select(0., 1., u.live != 0u);
    let power = u.params[21];
    let strength = clamp((u.rms + 60.) / 46., 0., 1.) * live * power;
    let fast = envStep(sim[112], strength, dt, 19., 145.);
    let slow = envStep(sim[113], strength, dt, 190., 460.);
    let attack = max(0., fast - slow);

    let hz = max(65., u.peakHz);
    let midiNote = select(60., 69. + 12. * log2(hz / 440.), u.live != 0u && u.peakHz >= 60. && u.peakHz <= 1200.);
    let pitch = envStep(sim[114], clamp((midiNote - 60.) / 21., -1., 1.), dt, 61., 78.);
    let pulse = envStep(sim[115], min(1., attack * 2.8), dt, 21., 240.);

    let angular = sim[118] + dt * power * (0.52 + 1.8 * fast);
    let twist = sim[119] + dt * power * (0.41 + fast * 0.9 + pulse * 1.4);
    let tide = sim[117] + dt * power * (0.7 + fast * 1.3 + pulse * 2.);
    let center = 27.5 + 14. * pitch + 4. * sin(twist);

    var fixed = sim[120] + dt;
    for (var tick = 0; tick < 8; tick++) {
        if (fixed >= 1. / 120.) {
            fixed -= 1. / 120.;
            for (var node = 0; node < 54; node++) {
                let i = u32(node + 1);
                let fi = f32(i);
                let uPos = (fi - center) * 0.43;
                let wave = sim[i - 1u] + sim[i + 1u] - 2. * sim[i];
                let drive = (0.16 * attack + 0.064 * fast * sin(angular * 3.3)) * uPos * exp(-uPos * uPos);
                let edge = max(0., 1. - min(fi, 55. - fi) / 7.);
                sim[56u + i] = (sim[56u + i] + 0.097 * wave - 0.0009 * sim[i] + drive) * (0.982 - 0.14 * edge);
            }
            for (var j = 0; j < 54; j++) {
                let idx = u32(j + 1);
                sim[idx] += sim[56u + idx];
            }
        }
    }

    sim[112] = fast;
    sim[113] = slow;
    sim[114] = pitch;
    sim[115] = pulse;
    let peak = live * saturate(1. + u.peak / 60.);
    sim[116] = max(peak, sim[116] - .32 * dt);
    sim[117] = tide;
    sim[118] = angular;
    sim[119] = twist;
    sim[120] = fixed;
}

fn hash21(p: vec2f) -> f32 {
    var q = fract(p.xyx * vec3f(.1031, .1030, .0973));
    q += dot(q, q.yzx + 33.33);
    return fract((q.x + q.y) * q.z);
}
fn bayer(p: vec2u) -> f32 {
    let r = p.x ^ p.y;
    return (f32(((r & 1u) << 5u) | ((p.y & 1u) << 4u) | ((r & 2u) << 2u) |
          ((p.y & 2u) << 1u) | ((r & 4u) >> 1u) | ((p.y & 4u) >> 2u)) + .5) / 64.;
}
fn dust(s: f32) -> f32 {
    let ip = floor(s);
    let r = fract(s);
    return mix(hash21(vec2f(ip, 7.)), hash21(vec2f(ip + 1., 7.)), r * r * (3. - 2. * r));
}
fn ripple(x: f32) -> f32 {
    let s = clamp(x * 55., 0., 54.999);
    let i = u32(s);
    return mix(tanh(0.48 * sim[i]), tanh(0.48 * sim[i + 1u]), fract(s));
}

// Project the two edges of a twisting band. Signed width reverses the
// shading as the foil turns over. Narrow folds concentrate the light.
fn sheet(x: f32, y: f32, layer: f32, wave: f32) -> f32 {
    let t = sim[117] * .31;
    let phase = layer * 2.45 + t;
    let warp = x + .035 * sin(11. * x - phase) + .012 * sin(18. * x + t + layer) + .018 * wave;
    let swell = .4 + .6 * sin(3.141593 * x);
    let roll = sin(warp * 12.5 + phase + .8 * sin(6. * x + t));
    let curve = .20 * cos(10.8 * warp - phase) + .047 * sin(25. * warp + phase);
    let middle = .505 + swell * curve + .068 * wave + .033 * (layer - .5);
    let width = (.22 + .034 * sim[112]) * swell * roll;
    let d = y - middle;
    let v = d / (abs(width) + .012);
    let face = select(-v, v, width > 0.);
    let edge = abs(d) - abs(width);
    let mask = 1. - smoothstep(-.006, .006, edge);
    let side = abs(d + width);
    let line = exp(-side * 140.);
    let light = .24 + .45 * pow(.5 - .5 * clamp(face, -1., 1.), 3.);
    let grain = dust(warp * 114. + face * 1.5 + phase);
    let grooves = cos(face * 53. + 3.6 * sin(15. * warp + phase) + grain * .6);
    let stripes = pow(.5 + .5 * grooves, 6.);
    let sheen = .52 + .48 * sin(17. * warp - 1.5 * face + phase);
    let body = (light + .22 * stripes + .12 * grain) * (.52 + .63 * sheen);
    let core = .54 * line + .32 * exp(-abs(edge) * 175.);
    let halo = .21 * exp(-side * 17.) + .084 * exp(-abs(edge) * 15.);
    return mask * body + core + halo;
}

fn phosphor(energy: f32, cell: vec2f, hue: f32) -> vec3f {
    // A fixed 8x8 Bayer screen with a touch of grain breaks up long diagonals.
    let threshold = mix(bayer(vec2u(cell)), hash21(cell), .12);
    let intensity = saturate(energy);
    let level = mix(floor(4. * intensity + threshold) * .25, intensity, .14);
    let shade = mix(vec3f(.32, .26, .9), vec3f(.22, .49, 1.), hue);
    let lit = mix(shade, vec3f(.78, .87, 1.), smoothstep(.18, .94, level));
    return lit * level + .21 * pow(level, 5.);
}

fn glass(p: vec2f) -> vec3f {
    let size = vec2f(820., 192.);
    let cell = floor(p * .5);
    let st = (cell * 2. + 1.) / size;
    let wave = ripple(st.x);
    let front = sheet(st.x, st.y, 0., wave);
    let back = sheet(st.x, st.y, 1., -wave);
    let edge = min(p, size - p);
    let fade = smoothstep(0., 23., edge.x) * smoothstep(0., 19., edge.y);
    let ink = (front + .64 * back) * fade * (.94 + .19 * sim[112] + .15 * sim[115]);
    let hue = saturate(.42 + .21 * sim[114] + .55 * (front - back));
    let beam = phosphor(ink, cell, hue);

    // Registration crosses and the fine graduation on each long edge.
    let grid = abs(p - size * .5 - round((p - size * .5) / vec2f(96., 48.)) * vec2f(96., 48.));
    let cross = step(min(grid.x, grid.y), .6) * step(max(grid.x, grid.y), 3.);
    let dash = abs(p.x - 410. - round((p.x - 410.) / 12.) * 12.);
    let tick = step(dash, .6) * step(abs(p.x - 410.), 384.) *
               step(abs(edge.y - 12.), select(1., 3., grid.x < 1.));
    let scale = vec3f(.28, .36, .56) * (.53 * cross + .64 * tick);
    return scale + beam * mix(.22, 1., u.params[21]);
}

fn meter(p: vec2f) -> vec3f {
    let ink = vec3f(.52, .68, 1.);
    let x = p.x - 845.;
    if (x >= 0. && x < 162. && abs(p.y - 151.) < 6.) {
        let peak = select(0., saturate(1. + u.peak / 60.), u.live != 0u);
        let bin = floor(x / 6.);
        let lit = bin < peak * 27. || bin == ceil(sim[116] * 27.) - 1.;
        let led = select(ink, vec3f(1., .49, .34), bin == 26. && sim[116] >= 1.);
        return select(ink * .20, led, lit) * step(abs(fract(x / 6.) - .5), .36);
    }
    let divider = step(abs(p.x - 820.), .6) * step(abs(p.y - 96.), 72.);
    let rule = step(abs(x - 81.), 81.) * step(abs(p.y - 105.5), .5);
    return ink * .23 * (divider + rule);
}

fn mud(uv: vec2f) -> vec4f {
    let p = uv * vec2f(1032., 192.);
    var col = vec3f(.024, .035, .069);
    if (p.x < 819.) {
        col += glass(p);
    } else {
        col += meter(p);
    }
    col += .022 * pow(1. - uv.y, 3.);
    let corner = max(abs(p - vec2f(516., 96.)) - vec2f(510., 90.), vec2f(0.));
    return vec4f(col, 1. - smoothstep(5.4, 6.6, length(corner)));
}
