// Four sculpted forms inside rotary bezels for Retune, Humanize, Freedom and Amount.
// Coordinates match the four 164x144 knob tiles at x = 17, 189, 361, 533 (stride 172), y = 450.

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
fn rotate(p: vec2f, a: f32) -> vec2f {
    return vec2f(p.x * cos(a) - p.y * sin(a), p.x * sin(a) + p.y * cos(a));
}

fn field(p: vec3f, id: u32, n: f32, t: f32, energy: f32) -> f32 {
    if (id == 0u) {
        let q = rotate(p.xy, .38 + .52 * n + .23 * sin(t) + p.z * (.3 + n));
        let r = vec3f(q, p.z) * vec3f(1., 1.18, .97);
        let b = r * r;
        return sqrt(length(b)) - .76 + .055 * sin(7. * q.x + t * 3. + p.z * 4.);
    }
    if (id == 1u) {
        let q = rotate(p.xy, t * .43 + p.z * (.52 + n));
        let a = vec3f(q, p.z);
        let b = a - vec3f(0., -.43, .0);
        let c = vec3f(abs(q.x) - .372, q.y - .215, p.z);
        let k = .26 + .37 * n + .09 * energy;
        let h = max(k - abs(length(b) - length(c)), 0.);
        return min(length(b), length(c)) - .476 - .25 * h * h / k;
    }
    if (id == 2u) {
        let q = rotate(p.xy, -.75 + n * 2.6 + .32 * sin(t));
        let r = rotate(vec2f(q.y, p.z), .82 + .24 * cos(t * .83));
        let d = length(vec2f(q.x, r.x)) - .65;
        return length(vec2f(d, r.y + .14 * sin(q.x * 4. + t) * r.x)) - .19 - .09 * n;
    }
    let q = rotate(p.xy, .33 * sin(t * .4));
    return length(p) - .814 - .067 * sin(14. * q.y + t * 2. + sin(q.x * 4. + t) * 2. + p.z * 3.) * (.3 + .7 * n);
}

fn sdRoundedBox(p: vec2f, b: vec2f, r: f32) -> f32 {
    let q = abs(p) - b + vec2f(r);
    return length(max(q, vec2f(0.))) + min(max(q.x, q.y), 0.) - r;
}

fn mud(uv: vec2f) -> vec4f {
    let px = uv * vec2f(680., 144.);
    let id = min(u32(px.x / 172.), 3u);
    let local = px - vec2f(f32(id) * 172., 0.);
    let background = vec3f(.051, .051, .063);
    if (local.x > 164.) { return vec4f(background, 1.); }

    // Parameter indices: glide(1), humanize(6), freedom(16), snap(0)
    let amount = vec4f(u.params[1], u.params[6], u.params[16], u.params[0])[id];
    let live = select(0., 1., u.live != 0u);
    let energy = clamp((u.rms + 60.) / 46., 0., 1.) * live;
    let baseT = u.time * (.58 + .7 * energy);
    let t = vec4f(baseT, baseT * .69, baseT * .55, baseT * .85)[id];

    // Sculpted 3D form in the interior (center 82, 74)
    let cell = floor(local * (480. / 688.));
    let formP = (local - vec2f(82., 74.)) / 45.2;
    var col = background;
    if (dot(formP, formP) <= 1.16) {
        var pos = vec3f(formP, 1.1);
        var d = 1.;
        var closest = 1.;
        for (var step = 0; step < 22; step++) {
            d = field(pos, id, amount, t, energy);
            closest = min(closest, d);
            if (d < .007 || pos.z < -1.) { break; }
            pos.z -= .71 * d;
        }
        if (closest <= .2) {
            let e = vec2f(.018, 0.);
            let normal = normalize(vec3f(
                field(pos + e.xyy, id, amount, t, energy),
                field(pos + e.yxy, id, amount, t, energy),
                field(pos + e.yyx, id, amount, t, energy)
            ) - d);
            let key = max(dot(normal, vec3f(-.43, -.78, .45)), 0.);
            let rim = pow(1. - saturate(normal.z), 2.);
            let body = .11 + .6 * key + .38 * rim + .12 * energy + .16 * sin(pos.z * 8. + t);
            let edge = 1. - smoothstep(.006, .067, closest);
            let light = saturate(mix(.18 * exp(-closest * 13.), body, edge));
            let threshold = mix(bayer(vec2u(cell)), hash21(cell), .18);
            let value = floor(light * 4. + threshold) * .25;
            let hue = vec4f(.47, .04, .92, .25)[id];
            let tint = mix(vec3f(.61, .52, 1.), vec3f(.48, .73, 1.), hue);
            col = mix(background, tint, value) + .36 * pow(value, 5.);
        }
    }

    // Rotary bezel: 45 radial ticks, track arc, active arc, and pointer capsule.
    let q = local - vec2f(82., 74.);
    let r = length(q);
    var ang = atan2(q.y, q.x);
    let startA = -3.96;
    let spanA = 4.78;
    let activeA = startA + spanA * amount;
    // Map atan2 (-pi..pi) onto the continuous arc range [-3.96 .. 0.82]
    let a = select(ang, ang - 6.2831853, ang > 1.5707963);

    // Tick marks (radius 61 .. 64 / 68)
    if (r >= 60. && r <= 69.5 && a >= startA - 0.06 && a <= startA + spanA + 0.06) {
        let idx = clamp(round((a - startA) * 44. / spanA), 0., 44.);
        let tickA = startA + spanA * idx / 44.;
        let major = (i32(idx) % 11) == 0;
        let len = select(3., 7., major);
        let dAng = abs(a - tickA) * r;
        let dRad = max(61. - r, r - (61. + len));
        let dist = max(dAng - 0.65, dRad);
        let alpha = 1. - smoothstep(-0.5, 0.7, dist);
        let tickCol = select(vec3f(.27, .29, .37), vec3f(.70, .79, 1.), tickA <= activeA + 0.001);
        col = mix(col, tickCol, alpha);
    }

    // Track arc (radius 56, width 1)
    if (a >= startA && a <= startA + spanA) {
        let dTrack = abs(r - 56.) - 0.55;
        let trackAlpha = (1. - smoothstep(-0.5, 0.7, dTrack)) * 0.4;
        col = mix(col, vec3f(.37, .45, .65), trackAlpha);
    }

    // Active arc (radius 56, width 2.4)
    if (a >= startA && a <= activeA) {
        let dAct = abs(r - 56.) - 1.2;
        let actAlpha = 1. - smoothstep(-0.5, 0.7, dAct);
        col = mix(col, vec3f(.71, .81, 1.), actAlpha);
    }

    // Pointer capsule rotated to activeA: roundRect(50, -2, 15, 4, 2)
    let rot = rotate(q, -activeA);
    let dPtr = sdRoundedBox(rot - vec2f(57.5, 0.), vec2f(7.5, 2.), 2.);
    let ptrAlpha = 1. - smoothstep(-0.5, 0.7, dPtr);
    col = mix(col, vec3f(.94, .96, 1.), ptrAlpha);

    return vec4f(col, 1.);
}
