// 6-octave C1..B6 scale target keyboard. Reflects root, scale, edited masks,
// MIDI target mode, and live detected pitch.

fn sdRoundRect(p: vec2f, pos: vec2f, size: vec2f, r: f32) -> f32 {
    let center = pos + size * 0.5;
    let half = size * 0.5;
    let q = abs(p - center) - half + vec2f(r);
    return length(max(q, vec2f(0.))) + min(max(q.x, q.y), 0.) - r;
}

fn scaleMask(oct: u32) -> u32 {
    let scale = u32(round(u.params[3] * 3.));
    let root = u32(round(u.params[2] * 11.));
    let sig = 1u + root + scale * 12u;
    let edited = u32(round(u.params[9] * 48.));
    if (edited == sig) {
        return u32(round(u.params[10u + oct] * 4095.));
    }
    var pat = 4095u;
    if (scale == 1u) { pat = 2741u; }
    else if (scale == 2u) { pat = 1453u; }
    else if (scale == 3u) { pat = 661u; }
    let shifted = pat << root;
    return (shifted & 4095u) | (shifted >> 12u);
}

fn mud(uv: vec2f) -> vec4f {
    let px = uv * vec2f(1038., 95.);
    let w = 1038. / 42.;
    let midiMode = u.params[20] >= 0.5;
    var activeNote: i32 = -1;
    if (u.live != 0u && u.peakHz >= 60. && u.peakHz <= 1200.) {
        activeNote = i32(round(69. + 12. * log2(u.peakHz / 440.)));
    }

    var col = vec3f(.051, .051, .063);

    // White key under cursor
    let wi = min(u32(floor(px.x / w)), 41u);
    let oct = wi / 7u;
    let deg = wi - oct * 7u;
    let semi = select(2u * deg, 2u * deg - 1u, deg > 2u);
    let keyId = i32(24u + 12u * oct + semi);
    let mask = scaleMask(oct);
    let enabled = select(((mask >> semi) & 1u) != 0u, false, midiMode);
    let isLit = keyId == activeNote;

    let kx = f32(wi) * w + 1.;
    let dWhite = sdRoundRect(px, vec2f(kx, 5.), vec2f(w - 2., 87.), 4.);
    if (dWhite <= 0.8) {
        let t = clamp((px.y - 5.) / 87., 0., 1.);
        var wCol = vec3f(0.);
        if (isLit) {
            wCol = mix(vec3f(.30, .31, .90), vec3f(.49, .60, 1.), smoothstep(0., .72, t));
            wCol = mix(wCol, vec3f(.69, .80, 1.), smoothstep(.72, 1., t));
        } else if (!enabled) {
            wCol = mix(vec3f(.135, .15, .20), vec3f(.22, .24, .33), smoothstep(0., .93, t));
            wCol = mix(wCol, vec3f(.16, .17, .25), smoothstep(.93, 1., t));
        } else {
            wCol = mix(vec3f(.47, .51, .65), vec3f(.78, .80, .90), smoothstep(0., .59, t));
            wCol = mix(wCol, vec3f(.88, .90, .98), smoothstep(.59, .93, t));
            wCol = mix(wCol, vec3f(.48, .51, .68), smoothstep(.93, 1., t));
        }
        let a = 1. - smoothstep(-0.5, 0.7, dWhite);
        col = mix(col, wCol, a);
        if (isLit) {
            let dDot = length(px - vec2f(kx + w * 0.5 - 1., 61.)) - 2.8;
            col = mix(col, vec3f(1.), 1. - smoothstep(-0.5, 0.7, dDot));
        }
    }

    // Check up to two adjacent black keys
    let baseJ = i32(floor(px.x / w));
    for (var dj = -1; dj <= 0; dj++) {
        let j = baseJ + dj;
        if (j < 0 || j >= 41) { continue; }
        let bOct = u32(j) / 7u;
        let bDeg = u32(j) - bOct * 7u;
        if (bDeg == 2u || bDeg == 6u) { continue; }
        let bSemi = select(bDeg * 2u + 1u, bDeg * 2u, bDeg > 2u);
        let bKeyId = i32(24u + 12u * bOct + bSemi);
        let bMask = scaleMask(bOct);
        let bOn = select(((bMask >> bSemi) & 1u) != 0u, false, midiMode);
        let bHit = bKeyId == activeNote;
        let left = f32(j + 1) * w - 7.5;

        let dShad = sdRoundRect(px, vec2f(left - 1., 3.), vec2f(17., 58.), 4.);
        if (dShad <= 0.8) {
            col = mix(col, vec3f(.012, .015, .033), (1. - smoothstep(-0.5, 0.7, dShad)) * 0.78);
        }
        let dBlack = sdRoundRect(px, vec2f(left, 3.), vec2f(15., 55.), 3.);
        if (dBlack <= 0.8) {
            let bt = clamp((px.y - 3.) / 55., 0., 1.);
            var bCol = mix(vec3f(.11, .12, .17), vec3f(.18, .20, .27), smoothstep(0., .86, bt));
            bCol = mix(bCol, vec3f(.23, .25, .33), smoothstep(.86, .95, bt));
            bCol = mix(bCol, vec3f(.09, .10, .15), smoothstep(.95, 1., bt));
            if (!bOn) { bCol = vec3f(.055, .058, .084); }
            if (bHit) { bCol = vec3f(.45, .56, 1.); }
            col = mix(col, bCol, 1. - smoothstep(-0.5, 0.7, dBlack));
            if (bOn || bHit) {
                let dBar = sdRoundRect(px, vec2f(left + 4., 43.), vec2f(7., 3.), 1.5);
                let barCol = select(vec3f(.72, .78, 1.), vec3f(1.), bHit);
                col = mix(col, barCol, 1. - smoothstep(-0.5, 0.7, dBar));
            }
        }
    }

    return vec4f(col, 1.);
}
