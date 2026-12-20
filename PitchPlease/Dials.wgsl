fn hash21(p: vec2f) -> f32 {
    var q = fract(p.xyx*vec3f(.1031,.1030,.0973));
    q += dot(q, q.yzx+33.33);
    return fract((q.x+q.y)*q.z);
}
fn bayer(p: vec2u) -> f32 {
    let r = p.x ^ p.y;
    return (f32(((r & 1u)<<5u) | ((p.y & 1u)<<4u) | ((r & 2u)<<2u) |
          ((p.y & 2u)<<1u) | ((r & 4u)>>1u) | ((p.y & 4u)>>2u))+.5)/64.;
}
fn rotate(p: vec2f, a: f32) -> vec2f {
    return vec2f(p.x*cos(a)-p.y*sin(a),p.x*sin(a)+p.y*cos(a));
}

// A twisted cushion, a soft three-lobed form, a tilted ring and a pleated ball.
// The animation clocks follow the same input envelopes as the voice display.
fn field(p: vec3f, id: u32, n: f32, t: f32) -> f32 {
    if(id==0u){
        let q = rotate(p.xy, .38+.52*n+.23*sin(t)+p.z*(.3+n));
        let r = vec3f(q,p.z)*vec3f(1.,1.18,.97);
        let b = r*r;
        return sqrt(length(b))-.76+.055*sin(7.*q.x+t*3.+p.z*4.);
    }
    if(id==1u){
        let q = rotate(p.xy,t*.43+p.z*(.52+n));
        let a = vec3f(q,p.z);
        let b = a-vec3f(0.,-.43,.0);
        let c = vec3f(abs(q.x)-.372,q.y-.215,p.z);
        let k = .26+.37*n+.09*u.custom[3];
        let h = max(k-abs(length(b)-length(c)),0.);
        return min(length(b),length(c))-.476-.25*h*h/k;
    }
    if(id==2u){
        let q = rotate(p.xy,-.75+n*2.6+.32*sin(t));
        let r = rotate(vec2f(q.y,p.z),.82+.24*cos(t*.83));
        let d = length(vec2f(q.x,r.x))-.65;
        return length(vec2f(d,r.y+.14*sin(q.x*4.+t)*r.x))-.19-.09*n;
    }
    let q = rotate(p.xy,.33*sin(t*.4));
    return length(p)-.814-.067*sin(14.*q.y+t*2.+sin(q.x*4.+t)*2.+p.z*3.)*(.3+.7*n);
}
fn mud(uv: vec2f) -> vec4f {
    let id = min(u32(uv.x*4.),3u);
    let cell = floor(uv*vec2f(480.,78.));
    let p = ((cell+.5)-vec2f(f32(id)*120.+60.,39.))/31.5;
    let background = vec3f(.051,.051,.063);
    if(dot(p,p)>1.16){return vec4f(background,1.);}
    let amount = vec4f(u.params[1],u.params[7],u.params[17],u.params[0])[id];
    let t = vec4f(u.custom[6],u.custom[5]*.69,u.custom[7],u.custom[5])[id];
    var pos = vec3f(p,1.1);
    var d = 1.;
    var closest = 1.;
    for(var step=0;step<22;step++){
        d = field(pos,id,amount,t);
        closest = min(closest,d);
        if(d<.007 || pos.z < -1.){break;}
        pos.z -= .71*d;
    }
    if(closest>.2){return vec4f(background,1.);}
    let e = vec2f(.018,0.);
    let normal = normalize(vec3f(field(pos+e.xyy,id,amount,t),
        field(pos+e.yxy,id,amount,t),field(pos+e.yyx,id,amount,t))-d);
    let key = max(dot(normal,vec3f(-.43,-.78,.45)),0.);
    let rim = pow(1.-saturate(normal.z),2.);
    let body = .11+.6*key+.38*rim+.12*u.custom[0]+.16*sin(pos.z*8.+t);
    let edge = 1.-smoothstep(.006,.067,closest);
    let light = saturate(mix(.18*exp(-closest*13.),body,edge));
    // Use the display’s ordered threshold with finer cells for small surfaces.
    let threshold = mix(bayer(vec2u(cell)),hash21(cell),.18);
    let value = floor(light*4.+threshold)*.25;
    let hue = vec4f(.47,.04,.92,.25)[id];
    let tint = mix(vec3f(.61,.52,1.),vec3f(.48,.73,1.),hue);
    return vec4f(mix(background,tint,value)+.36*pow(value,5.),1.);
}
