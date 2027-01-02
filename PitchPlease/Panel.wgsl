// The pointer is the actual control value. The fluid inside has two
// independently damped layers, integrated by the editor on each frame.
const INK = vec3f(14., 15., 18.) / 255.;
const PANEL = vec3f(23., 24., 28.) / 255.;
const STRIP = vec3f(20., 21., 25.) / 255.;
const ICE = vec3f(177., 198., 255.) / 255.;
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
    let grid = floor(point + 100.);
    let p = (grid - 99.5) / radius;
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
    let ring = select(40.67, 94.6, large);
    let radius = select(35.67, 87.6, large);
    var col = PANEL;
    if (r < radius + 1.) {
        let fluid = vec3f(u.custom[layer],u.custom[layer+1u],u.custom[layer+2u]);
        col = mix(col, finish(p, radius, fluid), cover(r-radius)*select(.77, 1., large));
    }
    let end = vec2f(sin(theta), -cos(theta))*ring;
    let cap = vec2f(sign(p.x),1.)*ring*.70710678;
    let arc = select(length(p-cap), abs(r-ring), abs(angle)<=sweep*.5);
    let colour = select(vec3f(.23,.24,.27), ICE, angle<=theta);
    col = mix(col, colour, cover(arc-select(1.4,2.,large)));
    return mix(col, ICE, cover(length(p-end)-select(3.8,5.5,large)));
}

fn mud(uv: vec2f) -> vec4f {
    let p = uv * vec2f(1184., 730.);
    var col = INK;
    if (p.y < 74.) {
        let q = p-vec2f(1074.,37.);
        let arc = max(abs(length(q)-9.)-1.1,min(-q.y,5.-abs(q.x)));
        let stem = box(q+vec2f(0.,6.),vec2f(1.,5.));
        col = mix(STRIP, mix(vec3f(.63),ICE,u.params[21]),cover(min(arc,stem)));
    } else if (p.y >= 564.) {
        let link = p.x < 780.;
        let q = p-vec2f(select(1034.,526.,link),594.);
        let on = select(u.params[20],u.params[8],link);
        let slot = length(vec2f(max(abs(q.x)-7.5,0.),q.y))-9.5;
        col = mix(STRIP,mix(vec3f(.30,.31,.35),ICE,on),cover(slot));
        col = mix(col,mix(WHITE,INK,on),cover(length(q-vec2f(15.*on-7.5,0.))-6.5));
    } else if (p.x < 400.) {
        col = select(PANEL, STRIP, p.y>=384. && p.y<446.);
        if (p.x<235. && abs(p.y-232.)<103.) {
            col = dial(p-vec2f(122.5,232.),u.custom[12],true,3u);
        } else if (abs(p.x-314.)<46. && p.y<358.) {
            let lower = p.y>=231.;
            col = dial(p-vec2f(314.,select(155.,302.,lower)),
                       select(u.params[6],u.params[16],lower),false,select(6u,9u,lower));
        }
    }
    return vec4f(col,1.);
}
