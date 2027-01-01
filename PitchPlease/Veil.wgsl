// Light is integrated through folds of two moving sheets. The ordered
// threshold stays on the display plane as the surface travels below it.
// A compute pass advances the 56-node damped string and envelopes in GPU storage.

@group(1) @binding(0) var<storage, read_write> sim: array<f32, 128>;
// Layout of sim:
//   0..55:  ribbon[56]
//   56..111: speed[56]
//   112: fast envelope
//   113: slow envelope
//   114: smoothed pitch (-1..1)
//   115: pulse envelope
//   116: origin (center / 55)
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
        sim[116] = 0.5;
    }
    sim[121] = u.time;

    let live = select(0., 1., u.live != 0u);
    let strength = clamp((u.rms + 60.) / 46., 0., 1.) * live;
    let fast = envStep(sim[112], strength, dt, 19., 145.);
    let slow = envStep(sim[113], strength, dt, 190., 460.);
    let attack = max(0., fast - slow);

    let hz = max(65., u.peakHz);
    let midiNote = select(60., 69. + 12. * log2(hz / 440.), u.live != 0u && u.peakHz >= 60. && u.peakHz <= 1200.);
    let pitch = envStep(sim[114], clamp((midiNote - 60.) / 21., -1., 1.), dt, 61., 78.);
    let pulse = envStep(sim[115], min(1., attack * 2.8), dt, 21., 240.);

    let angular = sim[118] + dt * (0.52 + 1.8 * fast);
    let twist = sim[119] + dt * (0.41 + fast * 0.9 + pulse * 1.4);
    let tide = sim[117] + dt * (0.7 + fast * 1.3 + pulse * 2.);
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
    sim[116] = center / 55.;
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
fn vortex(delta: vec2f) -> vec2f {
    let q = delta * vec2f(4.17, 1.);
    return vec2f(-q.y * .24, q.x) * exp(-dot(q, q) * 8.);
}

fn mud(uv: vec2f) -> vec4f {
    let volume = sim[112];
    let tone = sim[114];
    let pulse = sim[115];
    let origin = sim[116];
    let clock = sim[117];
    let t = u.time * .38;
    if (passInfo.index == 0u) {
        let x = uv.x;
        let y = uv.y;
        let wave = ripple(x);
        let slope = ripple(x + .014) - ripple(x - .014);
        let wind = vec2f(.036 + .07 * sin(8. * x + 3. * y - t), -.14 - .06 * cos(13. * x + t));
        let left = vortex(uv - vec2f(origin - .085, .47 + .13 * sin(clock)));
        let right = vortex(uv - vec2f(origin + .085, .51 + .08 * cos(clock)));
        let flow = wind + (left - right) * (1.4 + 4. * pulse + volume) + vec2f(.053 * wave, .32 * slope);
        let dt = min(.05, passInfo.dt);
        let past = mudPrevious(clamp(uv - flow * dt, vec2f(0.), vec2f(1.))).rg;
        var light = vec2f(0.);
        for (var j = 0; j < 2; j++) {
            let layer = f32(j);
            let a = sin(5.6 * x + 2.4 * layer + 1.8 * sin(3.6 * x - .59 * t) + t * .71);
            let fold = x + .049 * a + .022 * sin(18. * x + t + .6 * layer) + .025 * sin(12. * x - 1.6 * t) + .026 * wave;
            let warp = fold + .008 * wave * sin(fold * 52. + t);
            let fine = dust(warp * 147. - t * 1.5 + 13. * layer);
            let mid = dust(47. * warp + 2.4 * t);
            let grain = .42 + .46 * mid + .27 * fine;
            let arc = .645 - .21 * layer + .104 * a + .056 * sin(14. * fold + t) + .023 * sin(31. * warp - t);
            let split = wave * (.078 - .139 * layer) + slope * .045;
            let d = arc + split + .023 * (fine - .5) - y;
            let side = exp(-abs(d) * mix(37., 7., smoothstep(-.02, .04, d)));
            let core = exp(-abs(d) * 66.);
            let threads = .52 + .48 * sin(261. * warp + 6. * d + mid * 3. + t);
            let brightness = grain * (.55 + .36 * volume + .57 * abs(slope) + .14 * threads);
            light[j] = (side * .54 + core * .52 + .093 * exp(-abs(d) * 4.)) * brightness;
        }
        let wake = past * exp(-dt * vec2f(3.1, 2.4));
        let ink = max(light, wake);
        return vec4f(ink, abs(slope), abs(wave));
    }
    let grid = vec2f(1080., 259.) / 2.15;
    let cell = floor(uv * grid);
    let p = (cell + .5) / grid;
    let ink = mudSource(p);
    let shield = max(1. - smoothstep(.08, .24, p.x), smoothstep(.63, .79, p.x));
    let fade = smoothstep(.02 + .25 * shield, .37 + .12 * shield, p.y) * (1. - smoothstep(.74, .94, p.y));
    let light = clamp((ink.x + .57 * ink.y + .055) * fade, 0., 1.);
    let threshold = mix(bayer(vec2u(cell)), hash21(cell), .18);
    let density = mix(floor(4. * light + threshold) * .25, light, .11);
    let violet = vec3f(.54, .49, 1.);
    let ice = vec3f(.45, .74, 1.);
    let hue = clamp(.42 + .26 * (ink.x - ink.y) + .68 * ink.z + .15 * tone, 0., 1.);
    let tint = mix(violet, ice, hue);
    return vec4f(mix(vec3f(.051, .052, .064), tint, density) + .16 * pow(density, 7.), 1.);
}
