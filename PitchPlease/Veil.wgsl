// Two coupled wave fields on a closed rim. Pitch excites radial waves,
// correction twists the surface, and a slow current circulates at rest.
// The simulation never samples the waveform, spectrum or signal level.
const RIM_COUNT = 128u;
const RIM_MASK = 127u;
const TAU = 6.2831853;
const INV_TAU = 1. / 6.2831853;
const RIM_STEP = 0.049087385; // TAU / 128

const CUSTOM_PITCH = 0u;
const CUSTOM_CENTS = 1u;
const CUSTOM_TARGET = 2u;
const PARAM_POWER = 21u;

const VIEW_SIZE = vec2f(784., 490.);
const RING_CENTER = vec2f(392., 207.);
const ASPECT = vec2f(1.043, .8625);
const RING_SCALE = vec2f(1.043 * 1.21, .8625);
const SLOPE_SCALE = ASPECT / VIEW_SIZE;
const INV_QUANT = 1. / 1.13;

const BASE = vec3f(14., 15., 18.) / 255.;
const ICE = vec3f(171., 191., 255.) / 255.;

struct Rim {
    offset: array<f32, 128>,
    speed: array<f32, 128>,
    roll: array<f32, 128>,
    spin: array<f32, 128>,
    pitch: f32,
    phase: f32,
    turn: f32,
    tilt: f32,
    lean: f32,
    time: f32,
    flow: f32,
}
@group(1) @binding(0) var<storage, read_write> sim: Rim;

@compute @workgroup_size(1)
fn stepSim() {
    let livePitch = u.custom[CUSTOM_PITCH];
    let voiced = livePitch > 0.;
    if (sim.pitch == 0.) {
        sim.pitch = select(53., livePitch, voiced);
        sim.phase = 1.46 + .383 * (sim.pitch - 53.);
        sim.time = u.time - 1. / 60.;
    }

    let pitch = select(sim.pitch, livePitch, voiced);
    let step = clamp(pitch - sim.pitch, -3., 3.);
    sim.pitch = pitch;

    let elapsed = clamp(u.time - sim.time, 0., .066);
    sim.time = u.time;
    let ticks = max(1u, u32(ceil(elapsed * 120.)));
    let dt = elapsed / f32(ticks);

    if (abs(step) > .0001) {
        let node = i32(round((sim.phase - .3) * 128. * INV_TAU));
        for (var k = -11; k <= 11; k++) {
            let j = u32((node + k) & 127);
            let kick = step * exp(-f32(k * k) * .052);
            sim.speed[j] += 102. * kick;
            sim.speed[(j + 64u) & RIM_MASK] -= 81. * kick;
        }
    }

    let phase = 1.46 + (pitch - 53.) * .383;
    let tilt = tanh(u.custom[CUSTOM_CENTS] / 30.);
    let pressure = 105. * (tilt - sim.tilt);
    sim.flow += elapsed * (.51 + .22 * abs(tilt) + .14 * min(4., abs(sim.turn)));

    // Local differences in pressure launch waves in opposite directions.
    let flow = sim.flow;
    for (var i = 0u; i < RIM_COUNT; i++) {
        let a = f32(i) * RIM_STEP;
        let stream = sin(3. * a + flow) + .55 * cos(5. * a - 1.67 * flow);
        let eddy = sin(7. * a - 2.3 * flow + .8 * stream) + .36 * sin(11. * a + flow);
        sim.speed[i] += elapsed * (204. * stream + 84. * eddy);
        sim.spin[i] += elapsed * (23. * stream + 18. * eddy + pressure * cos(2. * a + phase));
    }

    let dampSpeed = exp(-dt * 6.8);
    let dampSpin = exp(-dt * 4.);
    for (var t = 0u; t < ticks; t++) {
        sim.turn += dt * (78. * (phase - sim.phase) - 15. * sim.turn);
        sim.phase += dt * clamp(sim.turn, -7., 7.);
        sim.lean += dt * (128. * (tilt - sim.tilt) - 18. * sim.lean);
        sim.tilt += dt * sim.lean;

        for (var i = 0u; i < RIM_COUNT; i++) {
            let left = (i + RIM_MASK) & RIM_MASK;
            let right = (i + 1u) & RIM_MASK;
            let lapOffset = sim.offset[left] + sim.offset[right] - 2. * sim.offset[i];
            let lapRoll = sim.roll[left] + sim.roll[right] - 2. * sim.roll[i];
            let slope = sim.offset[right] - sim.offset[left];
            sim.speed[i] = (sim.speed[i] + dt * (1760. * lapOffset - 96. * sim.offset[i])) * dampSpeed;
            sim.spin[i] = (sim.spin[i] + dt * (540. * lapRoll - 38. * sim.roll[i] + 4. * slope)) * dampSpin;
        }
        for (var j = 0u; j < RIM_COUNT; j++) {
            sim.offset[j] += dt * sim.speed[j];
            sim.roll[j] += dt * sim.spin[j];
        }
    }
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

// Each grain has a stable position within its moving parcel. Only the
// parcel coordinates evolve, so suspended dots travel instead of flickering.
fn grain(p: vec2f, density: f32) -> f32 {
    let cell = floor(p);
    let seed = hash(cell);
    let prob = smoothstep(seed - .06, seed + .06, density);
    if (prob <= 0.) {
        return 0.;
    }
    let center = .2 + .6 * vec2f(hash(cell + 13.7), hash(cell + 37.1));
    let size = .12 + .18 * hash(cell + 19.5);
    let glow = 1. - smoothstep(size - .1, size + .12, length(fract(p) - center));
    return glow * prob * (.34 + .63 * hash(cell + 81.));
}

fn mud(uv: vec2f) -> vec4f {
    let screen = uv * VIEW_SIZE;
    let p = (screen - RING_CENTER) / RING_SCALE;
    let r = length(p);

    var depth = 0.;
    var inRing = false;
    var dir = vec2f(0.);
    var a = 0.;
    var q = 0.;
    var inner = 0.;
    var edge = 0.;
    var ripple = 0.;
    var roll = 0.;
    var swirl = 0.;
    var drift = 0.;
    var small = 0.;
    var ridged = 0.;
    var slip = 0.;
    var circulation = 0.;
    var speedAbs = 0.;
    var motion = 0.;

    let inHalo = r > 108. && r < 321.;
    if (inHalo) {
        dir = p / r;
        a = atan2(p.y, p.x);
        let lane = fract(a * INV_TAU) * 128.;
        let i = u32(lane) & RIM_MASK;
        let next = (i + 1u) & RIM_MASK;
        let fLane = fract(lane);
        ripple = mix(sim.offset[i], sim.offset[next], fLane);
        roll = mix(sim.roll[i], sim.roll[next], fLane);
        swirl = mix(sim.spin[i], sim.spin[next], fLane);
        speedAbs = abs(sim.speed[i]);

        motion = saturate(.33 * abs(sim.turn) + .067 * abs(sim.lean));
        let shear = clamp(sim.turn * .28, -1., 1.);
        let stress = saturate(.88 * abs(sim.tilt) + .29 * motion);
        let phase = sim.phase;
        let pitch = clamp((phase - 1.46) * .28, -1.8, 1.8);
        let bend = 3. * a - phase * .95 + 1.13 * sin(2. * a + phase * .69);
        let sinBend = sin(bend);
        let wave = sinBend + .55 * sin(5. * a + phase * 1.43 + .68 * cos(4. * a - phase))
                 + .28 * sin(8. * a - phase * 1.71);
        drift = sin(a - pitch * 1.8 + 1.2 * phase);
        let light = cos(4. * a - 1.18 * phase + 1.5 * sinBend);

        let center = 175. + (10. + 4. * stress) * wave + 24. * sim.tilt * dir.x
                   - 5. * pitch * dir.y + ripple * .96;
        let width = 36. + 9. * light + 6. * drift + 8. * sim.tilt * dir.x
                  + 4. * shear * dir.y + .19 * ripple;
        inner = max(118. + abs(dir.y) * 4., center - width);
        let outer = center + width;
        let clampedOuter = mix(outer, 211. + 15. * tanh((outer - 211.) / 15.), saturate((outer - 191.) / 20.));
        edge = max(inner + 20., clampedOuter + saturate(abs(dir.x) * 2. - 1.) * max(0., outer - 210.) * .62);

        let thick = (edge - inner) * .5;
        q = (r - (inner + edge) * .5) / thick;
        inRing = abs(q) < 1.;

        if (inRing) {
            let shape = .92 + .08 * stress;
            let twist = (.18 + .82 * shape) * (2.24 * sinBend + 1.24 * cos(5. * a + phase)
                      + .61 * sin(9. * a + phase * 1.8)) + .02 * ripple + .76 * roll;
            small = (.27 + .73 * shape) * (.78 * sin(3. * a + phase * 1.3)
                  + .21 * sin(11. * a + phase)) + .22 * sim.tilt;
            ridged = .42 + .4 * cos(a * 6. + wave * 2.3 + phase) + .35 * shear;
            circulation = sim.flow + .32 * roll + .46 * phase;
            slip = sin(13. * a - 2. * circulation + 4. * q + .7 * sin(5. * a + circulation));
            let crease = q + .52 * small + .09 * roll + .038 * slip;
            let f = twist + 4. * q + .31 * sin(8. * a + circulation + q * 4.) + .13 * slip;
            let ridge = sin(f) + .42 * cos(f * 1.57 + small * 4.);
            let fold = cos(3.32 * f + .62 * roll + circulation);
            depth = thick * sqrt(1. - q * q)
                  * (1. + .28 * ridge - .22 / (1. + crease * crease * 145.) + .06 * ridged * fold);
        }
    }

    // Screen derivatives stay in uniform control flow and keep the relief
    // independent of the host's UI scale.
    let slope = vec2f(dpdx(depth), dpdy(depth)) * u.resolution * SLOPE_SCALE;

    var col = BASE;
    if (inRing) {
        let n = normalize(vec3f(-slope, 1.));
        let grid = floor(screen / ASPECT);
        let tangent = vec2f(-dir.y, dir.x);
        let transport = tangent * (6. * roll + 4. * sin(circulation + a) + 2. * swirl)
                      + dir * (ripple + 1.4 * slip);

        let reflection = 2. * n.xy * n.z;
        let diffuse = saturate(-.56 * n.x - .75 * n.y + .48 * n.z);
        let spec = reflection.y + .45 * reflection.x + .29 * small + .25 * n.z;
        let sBand = spec + .42;
        let sStripe = spec - .12;
        let band = 1. / (1. + 35. * sBand * sBand);
        let stripe = 1. / (1. + 260. * sStripe * sStripe);
        let rim = 1. - n.z;
        let rx = reflection.x - .82;
        let tone = (.027 + .43 * diffuse * diffuse + .58 * band + .18 * stripe
                  + .34 * rim * rim + .37 / (1. + 110. * rx * rx))
                 * (1.02 + .055 * ridged + .08 * sim.tilt * dir.x);
        let threshold = .67 * bayer(vec2u(grid)) + .33 * hash(floor(grid - transport * .65));
        let quantized = saturate(floor(tone * 1.13 + threshold) * INV_QUANT);
        let l = saturate(.042 + quantized * .73 + tone * .25);
        col = mix(BASE, vec3f(.992, 1., 1.), l) + vec3f(0., 0., .112 * l * (1. - l));
    } else if (inHalo) {
        let yFade = 1. - smoothstep(184., 206., abs(screen.y - RING_CENTER.y));
        if (yFade > 0.) {
            let dust = saturate((.008 * speedAbs + .56 * motion + .029 * abs(ripple)) * (.7 + .4 * drift));
            let gap = max(inner - r, r - edge) * select(1., 2.6, r < inner);
            let density = exp(-gap / (12. + 20. * dust));
            if (density > .001) {
                circulation = sim.flow + .32 * roll + .46 * sim.phase;
                slip = sin(13. * a - 2. * circulation + 4. * q + .7 * sin(5. * a + circulation));
                let tangent = vec2f(-dir.y, dir.x);
                let transport = tangent * (6. * roll + 4. * sin(circulation + a) + 2. * swirl)
                              + dir * (ripple + 1.4 * slip);
                let grains = grain((p - transport) * .54, density)
                           + .84 * grain((p + .58 * transport) * .39, .7 * density);
                let lum = saturate(grains) * smoothstep(108., 123., r) * smoothstep(0., .12, density);
                col = mix(BASE, vec3f(.87, .89, .94), lum * yFade);
            }
        }
    }
    col = mix(BASE, col, .25 + .75 * u.params[PARAM_POWER]);

    // Fixed +/-100-cent ruler. One minor tick is two cents.
    let y = screen.y - 450.;
    if (y >= -34. && y <= 3.) {
        let x = screen.x - 392.;
        let tick = round(x / 6.86);
        let tickInt = i32(tick);
        let major = tickInt % 10 == 0;
        let h = select(select(6., 11., tickInt % 5 == 0), 17., major);
        if (abs(tick) <= 50. && y <= 0. && y >= -h) {
            let coverage = 1. - smoothstep(.15, 1.15, abs(x - 6.86 * tick));
            col = mix(col, select(vec3f(.33, .34, .37), vec3f(.67, .68, .73), major), coverage);
        }
        if (u.custom[CUSTOM_PITCH] > 0. && u.params[PARAM_POWER] > .5 && u.custom[CUSTOM_TARGET] > 0.) {
            let cursor = abs(x - 343. * clamp(u.custom[CUSTOM_CENTS] * .01, -1., 1.));
            col = mix(col, ICE, 1. - smoothstep(-.5, .5, cursor - max(1.6, 6. - (y + 34.) * .67)));
        }
    }

    return vec4f(col, 1.);
}
