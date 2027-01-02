// The pointer is the actual control value. The fluid inside has two
// independently damped layers, integrated by the editor on each frame.
const INK = vec3f(14., 15., 18.) / 255.;
const PANEL = vec3f(23., 24., 28.) / 255.;
const RULE = vec3f(48., 49., 55.) / 255.;
const ICE = vec3f(171., 191., 255.) / 255.;
const WHITE = vec3f(.95, .955, .965);

fn cover(d: f32) -> f32 {
    let aa = clamp(654. / u.resolution.x, .18, 1.);
    return 1. - smoothstep(-aa, aa, d);
}

fn box(p: vec2f, h: vec2f) -> f32 {
    let q = abs(p) - h;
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
    let grid = floor(point + 87.);
    let p = (grid - 86.5) / radius;
    let r2 = saturate(dot(p,p));
    let z = sqrt(1.-r2);
    let current = fluid.z;
    // The outer film follows the case sooner than the suspended core.
    // Differential slip and curl stretch the highlights as the fluid coasts.
    let spin = mix(fluid.y,fluid.x,smoothstep(.04,.97,r2));
    let theta = (spin-.5)*3.65 + current*z*(.9+.38*sin(6.*p.y+5.*spin));
    let flow = vec2f(p.x*cos(theta)+p.y*sin(theta),p.y*cos(theta)-p.x*sin(theta));
    let a = 2.*z*flow;
    let bend = .73*a.y-.37*a.x+.21*sin(a.x*4.+3.*spin+4.8*z)
             + .15*cos(a.y*5.+2.*spin)+.14*current*sin(8.*a.x+4.*a.y);
    let l = .018 + .24*saturate(-p.x*.48-p.y*.82+.1*z)
        + .74/(1.+35.*(bend+.24)*(bend+.24)) + .59*exp(-abs(bend-.12)*22.)
        + .47*pow(1.-z,3.) + .30*exp(-abs(a.x-.72)*14.);
    // Entrained grains and the finer, fixed print screen use different frames.
    let particle = hash(floor(flow*radius+vec2f(81.,93.+6.*current)));
    let t = .62*bayer(vec2u(grid))+.38*particle;
    let flakes = smoothstep(.94,1.,particle)*(.18+.53*abs(current));
    let v = saturate(.13*l+.87*saturate(floor(l*1.12+t)/1.12)+flakes);
    return vec3f(.059,.063,.078) + vec3f(.878,.878,.914)*v;
}

fn dial(p: vec2f, n: f32, large: bool, layer: u32) -> vec3f {
    let r = length(p);
    let angle = atan2(p.x, -p.y);
    let sweep = 4.712389;
    let theta = (n - .5) * sweep;
    let ring = select(41., 75.24, large);
    let radius = select(35.8, 70.11, large);
    var col = PANEL;
    if (r < radius + 1.) {
        let fluid = vec3f(u.custom[layer],u.custom[layer+1u],u.custom[layer+2u]);
        col = mix(col, finish(p, radius, fluid), cover(r-radius)*select(.72, 1., large));
    } else {
        let steps = select(20., 60., large);
        let i = clamp(round((angle/sweep+.5)*steps), 0., steps);
        let major = u32(i) % 5u == 0u;
        let outer = select(select(49., 53., major), select(86.4, 92.34, major), large);
        let inner = select(45., 80.37, large);
        let tick = max(abs(angle - (i/steps-.5)*sweep)*r-select(.58,.91,major), max(inner-r, r-outer));
        let ink = select(vec3f(.32,.33,.37),vec3f(.61,.63,.67),major);
        col = mix(col, select(ink, ICE, i<=n*steps), cover(tick));
        let arc = max(abs(r-ring)-1.42, (abs(angle)-.5*sweep)*ring);
        col = mix(col, select(vec3f(.23,.24,.27),ICE,angle<=theta), cover(arc));
    }
    let ray = vec2f(sin(theta), -cos(theta));
    let local = vec2f(dot(p,vec2f(-ray.y, ray.x)),dot(p,ray));
    let start = select(20., 42., large);
    let pointer = max(start-local.y,local.y-ring);
    col = mix(col, INK, cover(max(abs(local.x)-2.95,pointer)));
    col = mix(col, WHITE, cover(max(abs(local.x)-1.62,pointer)));
    return mix(col, ICE, cover(length(p-ring*ray)-select(3.8,4.5,large)));
}

fn mud(uv: vec2f) -> vec4f {
    let p = uv * vec2f(1184., 694.);
    var col = select(INK,PANEL,p.x < 292.);
    var rule = min(abs(p.y-78.),min(abs(p.y-546.),abs(p.x-292.)));
    if (p.y < 78.) {
        let dividers = min(abs(p.x-581.),min(abs(p.x-841.),abs(p.x-1101.)));
        rule = min(rule,max(dividers,abs(p.y-39.)-21.));
        let q = p-vec2f(1143.,40.);
        let arc = max(abs(length(q)-11.5)-1.3,min(-q.y,6.-abs(q.x)));
        let stem = box(q+vec2f(0.,7.),vec2f(1.3,7.));
        col = mix(col, mix(vec3f(.63),ICE,u.params[21]),cover(min(arc,stem)));
    } else if (p.x < 292.) {
        if (abs(p.y-201.) < 83.) {
            col = dial((p-vec2f(146.,201.))/.88,1.-u.params[1],true,3u);
        } else if (abs(p.y-380.) < 47.) {
            let right = p.x >= 146.;
            col = dial((p-vec2f(select(81.,211.,right),380.))/.85,
                       select(u.params[6],u.params[16],right),false,select(6u,9u,right));
        } else if (p.x>151. && abs(p.y-625.)<40.) {
            col = dial((p-vec2f(211.,625.))/.71,u.params[17],false,12u);
        }
        rule = min(rule,max(abs(p.y-461.),abs(p.x-146.)-120.));
    } else if (p.y > 546.) {
        let sep = min(abs(p.x-461.),min(abs(p.x-681.),abs(p.x-913.)));
        rule = min(rule,max(sep,abs(p.y-583.)-19.));
        let q = p-vec2f(1087.5,584.);
        let on = u.params[20];
        let slot = length(vec2f(max(abs(q.x)-7.5,0.),q.y))-9.;
        col = mix(col,mix(vec3f(.30,.31,.35),ICE,on),cover(slot));
        col = mix(col,mix(WHITE,INK,on),cover(length(q-vec2f(15.*on-7.5,0.))-6.5));
    }
    return vec4f(mix(col,RULE,cover(rule-.5)),1.);
}
