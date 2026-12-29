#include <metal_stdlib>
using namespace metal;

struct Vertex {
    packed_float3 position;
    packed_float3 normal;
};

enum Material : uint { Wood, Black, Steel, Concrete, Angelic, Pebble, Jelly, Jade, Remote, MacBook };

struct Frame {
    float4x4 model;
    float4x4 view;
    float4 ball;
    float4 paint;
    float4 projection; // xy scale, xy offset
    float3x3 normal; // inverse transpose of the deformed model
    float3 trailColor;
    uint material;
};

struct Surface {
    float4 position [[position]];
    float3 normal;
    float3 local;
    float3 world;
};

vertex Surface turn(uint index [[vertex_id]], device const Vertex *vertices [[buffer(0)]],
                    constant Frame &f [[buffer(1)]]) {
    Vertex v = vertices[index];
    float4 world = f.model * float4(v.position, 1);
    float4 p = f.view * world;
    float3 n = (f.view * float4(f.normal * float3(v.normal), 0)).xyz;
    return {float4(p.xy * f.projection.xy + f.projection.zw, 0.5 - p.z / 2400, 1),
            n, v.position, world.xyz};
}

// Object-space growth rings and pores stay fixed to each piece of wood.
float hash(float3 p) {
    p = fract(p * float3(0.1631, 0.1571, 0.1737));
    p += dot(p, p.yzx + 19.19);
    return fract((p.x + p.y) * p.z);
}

float noise3(float3 p) {
    float3 i = floor(p), t = smoothstep(0.0, 1.0, fract(p));
    float4 a = float4(hash(i), hash(i+float3(1,0,0)), hash(i+float3(0,1,0)), hash(i+float3(1,1,0)));
    i.z += 1;
    float4 b = float4(hash(i), hash(i+float3(1,0,0)), hash(i+float3(0,1,0)), hash(i+float3(1,1,0)));
    float4 c = mix(a, b, t.z);
    return mix(mix(c.x, c.y, t.x), mix(c.z, c.w, t.x), t.y);
}

float3 beech(float3 p, float period) {
    float r = length(p.xy) + 1.9 * noise3(p * .06) + .23 * noise3(p * 1.5);
    float phase = r / period;
    float ring = pow(saturate(cos(phase * 6.283185)), 9.0);
    ring = mix(ring, .13, smoothstep(.175, .65, fwidth(phase)));
    float streak = noise3(p * float3(1.35, 1.35, .12));
    float pore = smoothstep(.66, .88, noise3(p * float3(3.9, 3.9, .52)));
    pore *= 1.0 - .87 * smoothstep(.09, .48, length(fwidth(p)));
    return mix(float3(1.0, .871, .74), float3(.65, .366, .185),
               .075 + .24 * streak + .32 * ring + .39 * pore);
}

// A cool skylight, a warm floor and two long studio lights reflected in
// the steel. The machining marks rotate with each part, the lights don't.
float3 brushedSteel(float3 p, float3 n, int part) {
    float3 r = reflect(float3(0,0,-1), n);
    float horizon = r.y + .16 * r.x;
    float3 floor = mix(float3(.82,.79,.74), float3(.16,.17,.19),
                       smoothstep(-.92, -.04, horizon));
    float3 sky = mix(float3(.97,.99,1.), float3(.35,.44,.55),
                     smoothstep(.08, .92, horizon));
    float3 metal = mix(floor, sky, smoothstep(-.08, .12, horizon));
    float x = r.x - .12 * r.y;
    metal *= 1. - .61 * smoothstep(.22, .42, x) * (1. - smoothstep(.54, .66, x));
    metal += .55 * (1. - smoothstep(.06, .23, abs(x + .69)));
    metal += .40 * (1. - smoothstep(.03, .14, abs(x - .78)));
    // Brush along the grip, with fine concentric lines in the turned bowls.
    float3 grain = (part == 1 ? p.yxz : p) * float3(.14, 3.8, .14);
    if (part == 0) grain = p * float3(2.8, .065, 2.8);
    float footprint = part == 0 ? length(fwidth(grain)) : fwidth(grain.y);
    float brush = (noise3(grain) - .5) * (1. - smoothstep(1., 5., footprint));
    // The two draw calls meet on the same polished surface.
    if (part < 2) brush *= smoothstep(0., 5., abs(abs(p.x) - 17.));
    // Roll off the brightest reflections without clipping the brush texture.
    metal += .18 * pow(1. - saturate(n.z), 4.);
    metal -= .69 * max(metal - .77, 0.);
    return metal + (part == 2 ? .14 : .075) * brush;
}

float castConcrete(float3 p, int part) {
    float aggregate = noise3(p * .24);
    float grit = noise3(p * 2.1);
    float pits = smoothstep(.72, .93, noise3(p * 1.05));
    float tone = .99 + .19 * (aggregate - .5) + .38 * (grit - .5) - .52 * pits;
    if (part == 0 && p.y < -28. && p.y > -76. && abs(p.x) < 3.1) {
        tone *= .52 + .48 * smoothstep(6.5, 9.5, abs(p.z));
    }
    if (part == 1) {
        // Contact shadows under the stepped ends and inside the cups.
        tone *= 1. - .28 * smoothstep(18., 25., abs(p.x)) * (1. - smoothstep(25., 26., abs(p.x)));
        tone *= 1. - .46 * smoothstep(26., 28., abs(p.x)) * (1. - smoothstep(7., 20., length(p.yz)));
    }
    if (part == 2) {
        // Four recessed form ties on each vertical face.
        float2 uv = float2(min(abs(p.x), abs(p.z)), abs(p.y)) - 15.;
        float d = length(uv);
        float aa = max(.15, .5 * fwidth(d));
        tone += .19 * (1. - smoothstep(1.9 - aa, 1.9 + aa, d));
        tone -= .75 * (1. - smoothstep(1.45 - aa, 1.45 + aa, d));
    }
    return tone;
}

// Project each panel once onto the flat faces of the cross. The ball
// keeps its three repeating medallions, with gradients across the seam.
float3 engravedArmour(float3 p, float3 n, int part, constant Frame &f,
                      texture2d_array<float> relief) {
    constexpr sampler smp(s_address::repeat, t_address::clamp_to_edge, filter::linear,
                          mip_filter::linear, max_anisotropy(4));
    float4 detail;
    float mask;
    bool arms = part == 0 && (abs(p.y) <= 8. || abs(p.x) > 16.);
    if (part == 2) {
        float2 radial = p.xz;
        float scale = 3. / (2. * M_PI_F);
        float u = .5 + (atan2(p.x,p.z) - .56) * scale;
        float v = .5 - atan2(p.y, length(radial)) / M_PI_F;
        float2 da = float2(p.z, -p.x) * (scale / max(1., dot(radial,radial)));
        float2 dx = float2(dot(da, dfdx(radial)), dfdx(v));
        float2 dy = float2(dot(da, dfdy(radial)), dfdy(v));
        detail = relief.sample(smp, float2(u,v), 2, gradient2d(dx,dy));
        mask = smoothstep(29.5,29.95,length(p)) * smoothstep(10.,14.,length(radial));
    } else {
        float span = 14. + 14. * smoothstep(29.,36.,arms ? abs(p.x) : -p.y-70.);
        float2 uv = arms ? float2(.5 - p.y / span, .5 - p.x / 80.)
                         : float2(.5 + p.x / span, (50. - p.y) / 160.);
        detail = relief.sample(smp, uv, uint(arms));
        mask = smoothstep(5.5,6.,abs(p.z));
        if (p.z < 0.) detail.r = 1. - detail.r;
    }
    float3 axis = (f.view * f.model[arms ? 0 : 1]).xyz;
    float3 tangent = cross(normalize(axis), n);
    mask *= smoothstep(.17,.58,length(tangent));
    tangent /= max(.001, length(tangent));
    float2 slope = (detail.rg - .5) * (3.45 * mask);
    float3 normal = normalize(n + slope.x*tangent + slope.y*cross(n,tangent));
    float burnish = mask * smoothstep(.245,.53,detail.b);
    float cavity = mix(1.,detail.a,mask);
    float3 key = normalize(float3(-.48,.74,.78));
    float3 halfDir = normalize(key + float3(0,0,1));
    float shine = pow(saturate(dot(normal,halfDir)), 24.);
    float strip = pow(saturate(dot(normal,normalize(float3(.86,.12,.54)))), 16.);
    float rim = pow(1. - saturate(n.z), 3.);
    float tooth = (noise3(p*3.4) - .5) * (1. - smoothstep(1., 4., length(fwidth(p))));
    if (f.material == Angelic) {
        // A warm pearl surface with cool reflected light in the carved recesses.
        float diffuse = saturate(.22 + .78*dot(normal,key));
        float3 pearl = mix(float3(.51,.55,.62), f.paint.rgb, diffuse);
        float polish = .15*shine + .21*strip + .16*rim + .065*burnish;
        float3 shadow = mix(float3(.23,.27,.34), float3(1.), pow(cavity,1.24));
        // Ease the highlights into white to retain the engraved edges.
        float3 lit = pearl + polish + .022*tooth;
        lit -= .74 * max(lit - .91, 0.);
        return lit * shadow;
    }
    float base = (.074 + .185*burnish + .065*tooth) * (.65 + .82*saturate(dot(normal,key)));
    float edge = saturate(length(slope)) * (.095 + .055*tooth);
    float light = (.42 + .29*burnish)*shine + .38*strip + .30*rim + edge;
    return (base*float3(.94,.96,1.) + light*float3(1.,.985,.95)) * cavity;
}

// Fine light mineral grains set into a darker water-polished stone.
float3 riverStone(float3 p, float3 n) {
    float3 q = p + 1.7 * noise3(p * .14);
    float cloud = noise3(q * .18);
    float sand = noise3(q * 1.8);
    float flecks = smoothstep(.69,.90,noise3(p*1.35));
    float grit = noise3(p*4.2) - .5;
    float fine = 1. - smoothstep(.65,2.3,length(fwidth(p)));
    float3 stone = mix(float3(.18,.20,.22), float3(.38,.39,.38), cloud);
    stone += (.18*(sand-.5) + .22*grit + .28*flecks)*fine;
    float3 key = normalize(float3(-.53,.67,.69));
    float3 halfDir = normalize(key + float3(0,0,1));
    float shine = pow(saturate(dot(n,halfDir)), 16.) * (.22+.10*grit);
    float rim = .14 * pow(1. - saturate(n.z), 2.4);
    return stone * (.55 + .64*saturate(dot(n,key))) + shine + rim;
}

// Air pockets live inside the ball. Project them along the refracted view
// ray so they move behind the surface and stay in place as the ball turns.
float3 airPockets(float3 color, float3 p, float3 n, constant Frame &f) {
    const float4 bubbles[] = {
        float4(-5,-11,15,2.8), float4(-9,-6,16,1.25), float4(-3,-16,12,.83),
        float4(19,7,1,1.9), float4(17,12,3,.86), float4(9,15,-13,2.1),
        float4(-14,9,-11,1.55), float4(-12,-9,-14,1.1)
    };
    float3 ray = refract(float3(0,0,-1), n, .72);
    for (int i=0; i<8; i++) {
        float3 c = (f.view * f.model * float4(bubbles[i].xyz-p,0)).xyz;
        float t = dot(c,ray);
        float2 uv = (ray*t-c).xy / bubbles[i].w;
        float d = length(uv);
        float aa = clamp(fwidth(d)*.6,.06,.55);
        float cover = (1.-smoothstep(1.-aa,1.+aa,d)) * smoothstep(0.,6.,t);
        float sparkle = 1.-smoothstep(.08,.42+aa,length(uv-float2(-.34,.44)));
        float3 inner = color * (1. - .48*smoothstep(.46,1.,d));
        inner += .6*sparkle + .37*saturate(-uv.y);
        color = mix(color, inner, cover * (.9-.009*t));
    }
    return color;
}

// The broad faces carry a birch veneer. The sawn edges expose nine plies
// and thin glue lines that alternate through the 12 mm sheet.
float3 plywood(float3 p, int part) {
    float3 grain = part == 0 ? p.xzy : p.yzx;
    float3 veneer = beech(grain+float3(19.,4.,0.), 3.4);
    float phase = (p.z+6.)*.75;
    float contrast = 1.-smoothstep(.5,1.45,fwidth(phase));
    float seams = 1.-smoothstep(.02,.16,abs(fract(phase+.5)-.5));
    float layer = .78 + contrast*(.13*sin(M_PI_F*phase)-.27*seams);
    float3 edge = float3(1.,.79,.54) * layer;
    float face = smoothstep(5.73,5.96,abs(p.z));
    if (p.y > 16.39) face = smoothstep(2.2,2.47,abs(p.z));
    return mix(edge * (.91+.17*noise3(grain*float3(1.,1.,.13))),
               veneer * float3(.997,.977,.925),face);
}

float3 silverJade(float3 p, float3 n, int part, float3 world, constant Frame &f) {
    float3 r = reflect(float3(0,0,-1),n);
    float face = saturate(n.z);
    if (part == 2) {
        // Coloured light pools opposite the two reflected window panes.
        float pool = pow(saturate(dot(n, normalize(float3(.36,-.73,.58)))),5.);
        float3 jade = mix(float3(.005,.50,.41),float3(.025,.79,.61),.28+.72*face);
        jade += float3(.16,.12,.10)*pool;
        float window = (1.-smoothstep(.28,.33,abs(r.x+.65))) * smoothstep(.0,.05,r.y) *
                       (1.-smoothstep(.69,.74,r.y)) * smoothstep(.36,.47,face);
        float bar = (1.-smoothstep(.016,.041,abs(r.x+.43))) * smoothstep(.04,.11,r.y)
                    * (1.-smoothstep(.42,.48,r.y));
        float shine = pow(saturate(dot(n,normalize(float3(-.35,.42,.84)))),140.);
        float sky = smoothstep(.38,.45,r.y)*smoothstep(.06,.56,r.x);
        float bounce = (1.-smoothstep(-.48,-.40,r.y))*(1.-smoothstep(.28,.6,abs(r.x+.36)));
        jade = mix(jade,float3(.85,1.,.96),saturate(.35*window+.76*bar+.89*shine+
                   .22*sky+.21*bounce+.34*pow(1.-face,2.)));
        if (length(p)<20.9) jade *= .35+.48*smoothstep(8.,20.,abs(p.y));
        return jade * (.7+.3*smoothstep(-22.,-13.,p.y));
    }
    float key = dot(n,normalize(float3(-.53,.43,.8)));
    float highlight = exp(-3.9*(r.x+.62)*(r.x+.62));
    float3 silver = mix(float3(.49,.46,.455),float3(.93,.93,.95),.40*saturate(key)+.60*highlight);
    silver += .13*smoothstep(.45,.94,r.x) + .115*pow(1.-face,3.);
    silver += .08*n.y;
    float2 arc = float2(p.y+.34*p.x, length(p.xz));
    float brush = noise3(p*2.4) - .5;
    float3 tooth = float3(arc.x*3.1,arc.y*.25,p.z*.15);
    silver += .07*brush + .098*(noise3(tooth)-.5);
    if (part == 1) {
        silver *= .63+.37*smoothstep(0.,1.7,abs(p.y-14.6));
        silver *= .83+.17*smoothstep(-23.,-18.,p.y);
        float d = distance(world, f.ball.xyz);
        silver = mix(silver, silver*float3(.32,.94,.75), .86*(1.-smoothstep(21.,37.,d)));
        silver *= .6+.4*smoothstep(20.,25.,d);
    } else {
        silver *= .46+.54*smoothstep(22.,36.,abs(p.y));
    }
    return silver;
}

// Sample the two visible planes of the supplied photo. Their four corners
// are measured in pixels, with a small inset to exclude the white backdrop.
float3 packPaper(float3 p, texture2d<float> photo) {
    constexpr sampler smp(coord::normalized, address::clamp_to_edge, filter::linear, mip_filter::linear);
    float v = .5 - p.y/68.;
    float u = .5 + sign(p.z)*p.x/44.;
    float2 size = float2(396,627);
    float2 left = mix(float2(30,64),float2(30,588),v);
    float2 right = mix(float2(362,77),float2(348,605),v);
    float3 face = photo.sample(smp, mix(left,right,u)/size).rgb;
    // Carry the horizontal gold rules around the narrow sides.
    float2 edge = mix(left,right,.042 + .027*(p.z/9.5));
    float3 side = photo.sample(smp, edge/size).rgb;
    float3 paper = mix(face,side,smoothstep(20.7,21.96,abs(p.x)));
    float t = .5+p.z/19.;
    float2 top = mix(float2(50,24),float2(32,60),t);
    float2 bottom = mix(float2(374,37),float2(362,73),t);
    float3 seal = photo.sample(smp,mix(top,bottom,.5+p.x/44.)/size).rgb;
    paper = mix(paper,seal,smoothstep(32.8,33.88,p.y));
    return paper;
}

float3 remoteFinish(float3 p, float3 n, int part, texture2d<float> remote, texture2d<float> photo) {
    constexpr sampler smp(coord::normalized, address::clamp_to_edge, filter::linear, mip_filter::linear);
    float3 key = normalize(float3(-.48,.74,.78));
    float3 h = normalize(key+float3(0,0,1));
    float light = saturate(dot(n,key));
    float rim = pow(1.-saturate(n.z),3.);
    if (part == 2) {
        float3 color = packPaper(p,photo);
        float glint = pow(saturate(dot(n,h)),38.);
        float fold = abs(abs(p.x)+abs(p.z)-13.);
        if (p.y < -33.9) color *= .82 + .14*smoothstep(0.,.5,fold);
        return color*(.75+.33*light) + .095*glint + .12*rim;
    }
    // Inverse of remote_point in export-objects.py. Project the faceplate
    // and the moulded caps together so the printed legends follow each key.
    float pixels = 1108./120.6;
    float row = 29. + (10.6-p.y)*pixels;
    float width = 1. + .14*(1.-smoothstep(230.,620.,row));
    float2 uv = float2(324.+.009*row+p.x*pixels/width,row) / float2(626,1200);
    float3 printed = remote.sample(smp,uv,bias(-.5)).rgb;
    float3 plastic = float3(.775,.77,.745) + .035*(noise3(p*2.)-.5);
    if (part == 0) {
        // Widen and soften the mould line when it falls below one pixel.
        float aa = max(.2, fwidth(p.z)*.65);
        float seam = 1.-(.12/aa)*(1.-smoothstep(.0,aa,abs(p.z+.32)));
        float2 d = abs(float2(p.x,p.y+65.))-float2(6.,24.);
        float cover = length(max(d,0.)) + min(max(d.x,d.y),0.) - 2.;
        float edge = max(.19,.6*fwidth(cover));
        if (p.z < -5.) {
            seam *= 1.-(.11/edge)*(1.-smoothstep(.0,edge,abs(cover)));
            float tab = length(float2(p.x,p.y+42.)*float2(.43,1.));
            seam *= .74+.26*smoothstep(1.,1.45,tab);
        }
        plastic *= seam;
        float face = smoothstep(3.4,6.8,p.z);
        plastic = mix(plastic, printed, face);
    } else {
        plastic = printed;
    }
    float shine = pow(saturate(dot(n,h)),36.);
    return plastic*(.76+.32*light) + .095*shine + .085*rim;
}

// Closed computer standing on one short edge. The lid and the power
// adapter share the same mark, with a gloss and a deboss respectively.
float3 notebook(float3 p, float3 n, int part, float3 world, constant Frame &f, texture2d<float> mark) {
    constexpr sampler smp(coord::normalized, address::clamp_to_edge, filter::linear);
    float3 key = normalize(float3(-.56,.72,.85));
    float3 h = normalize(key+float3(0,0,1));
    float3 r = reflect(float3(0,0,-1),n);
    float light = saturate(dot(n,key));
    float spec = pow(saturate(dot(n,h)),30.);
    float edge = pow(1.-saturate(n.z),3.);
    if (part == 3) {
        float braid = noise3(p*2.8);
        return float3(.95,.945,.925)*(.61+.40*light+.07*braid)+.16*spec;
    }
    float3 white = float3(.98,.976,.962)*(.77+.23*light)+.16*spec+.055*edge;
    if (part == 2) {
        if (p.y>22.01) {
            float shine = .47 + .27*r.x + .23*light + .28*spec;
            return float3(.99,.96,.88)*shine + .2*edge;
        }
        if (p.x>22.) return white*(.8+.20*smoothstep(22.,24.,p.x));
        // Junction around the removable two-prong plug, and the mould line.
        float2 joint = float2(p.x+5.,10.-p.y);
        float cut = length(max(joint,0.))+min(max(joint.x,joint.y),0.)-3.;
        float seam = min(abs(cut),abs(p.z));
        float aa = max(.31,.83*fwidth(seam));
        white *= 1.-(.115/aa)*(1.-smoothstep(.0,aa,seam));
        float2 uv = .5+float2(sign(p.z)*p.x,-p.y-1.)/13.;
        float relief = mark.sample(smp,uv).r;
        white *= 1.-.075*relief;
        white += .12*(mark.sample(smp,uv+float2(.014,.022)).r-relief);
        white *= .9+.1*smoothstep(-22.,-16.,p.y);
        return white;
    }
    float glow = smoothstep(-.9,.85,r.x+.47*r.y);
    float grain = .027*(noise3(p*2.6)-.5);
    float3 metal = float3(.8,.805,.823)*(.7+.28*light+.13*glow+.12*(p.y+44.)/66.) + grain;
    metal += .15*spec + .12*edge;
    if (part == 1) {
        float2 uv = .5+float2(p.y+43.8,p.x)/23.;
        float logo = mark.sample(smp,uv).r;
        float glint = smoothstep(-.2,.13,r.x+.28*r.y+.038*(p.y+44.)+.022*p.x);
        float3 mirror = float3(.045,.05,.057) + .19*glint+.15*spec;
        metal = mix(metal,mirror,logo*smoothstep(3.,3.7,p.z));
        float shadow = max(abs(world.x-f.ball.x)-21.,abs(world.y-f.ball.y)-21.);
        metal *= .75+.25*smoothstep(.0,6.,shadow);
    } else {
        if (p.y>22.4) {
            float led = 1.-smoothstep(.39,.72,length(p.xy-float2(34.6,24.1)));
            return mix(p.x>38. ? white : metal, float3(1.,.62,.06),led);
        }
        if (p.z < -3.81) return float3(.13,.13,.14)+.09*light;
        if (p.z>1.25) return float3(.12,.12,.13)+.13*light;
        if (abs(p.y+43.8)>66.) {
            float slot = min(abs(p.x-18.),abs(p.x-10.));
            float d = length(float2(max(0.,slot-1.55),p.z+1.1));
            metal *= .10+.90*smoothstep(.47,.79,d);
        }
        if (p.x < -45.85 && abs(p.y+43.8)<12.) metal *= .65+.35*smoothstep(.25,1.,abs(p.z-1.));
    }
    return metal;
}

float4 aeroGel(float3 p, float3 n, int part, float occlusion, constant Frame &f) {
    float face = saturate(n.z);
    float edge = 1. - face;
    // A single tint field runs from the blue cups through the clear joint
    // to the pale violet ends, independent of the mesh split.
    float3 ice = f.paint.xyz, lilac = float3(.63,.65,.83);
    float violet = part == 2 ? smoothstep(.1,.98,n.y)*.72 : smoothstep(14.,66.,abs(p.y));
    float3 dye = mix(ice,lilac,violet);
    // Dark inner lip, white glancing reflection and a pool of transmitted
    // light along the lower edge of the moulded resin.
    float3 gel = mix(dye, float3(.95,.97,1.), .08 + .19*face);
    gel -= mix(float3(.35,.29,.24),float3(.4,.4,.27),violet) * exp(-52.*(face-.46)*(face-.46));
    gel = mix(gel, float3(.22,.27,.44), .86*smoothstep(.75,1.,edge));
    float focus = pow(saturate(dot(n,normalize(float3(.29,-.81,.5)))), 8.);
    gel += focus*float3(.16,.14,.10);
    float3 r = reflect(float3(0,0,-1), n);
    // A second, softer reflection inside the polished outer skin.
    float inner = r.x - .24*r.y;
    gel -= .095 * exp(-48.*(inner+.54)*(inner+.54));
    gel += .08 * exp(-26.*(inner-.43)*(inner-.43));
    float strip = 1. - smoothstep(.045,.15,abs(r.x-.79+.1*r.y));
    float line = 1. - smoothstep(.012,.064,abs(r.x+.71+.14*r.y));
    if (part == 2) {
        line *= smoothstep(-.12,.31,n.y) * smoothstep(.05,.55,r.z);
        strip *= 1. - smoothstep(-.04,.36,n.y);
    } else {
        line *= smoothstep(-.4,.62,r.z);
        strip *= .35 + .65*smoothstep(-.6,.45,r.z);
    }
    float skylight = smoothstep(.41,.48,n.y+.17*n.x*n.x) * smoothstep(.18,.61,face);
    float glint = pow(saturate(dot(n,normalize(float3(-.4,.56,.73)))), 54.);
    float gleam = .6*strip + .43*skylight + .89*glint + .68*line;
    gleam += .84*exp(-245.*(face-.26)*(face-.26));
    if (part == 2) gel = airPockets(gel,p,n,f);
    gel = mix(gel*occlusion, float3(1.), saturate(gleam));
    float alpha = saturate(.62 + .34*edge + .6*gleam + .24*focus);
    return float4(saturate(gel)*alpha, alpha);
}

fragment float4 shade(Surface s [[stage_in]], constant Frame &f [[buffer(1)]],
                      texture2d_array<float> relief [[texture(0)]],
                      texture2d<float> detail [[texture(1)]], texture2d<float> photo [[texture(2)]]) {
    float3 n = normalize(s.normal);
    float3 p = s.local;
    int part = int(f.ball.w);
    if (f.material == MacBook) return float4(notebook(p,n,part,s.world,f,detail),1);
    if (f.material == Remote) return float4(remoteFinish(p,n,part,detail,photo),1);
    if (f.material == Jade && part != 3) return float4(silverJade(p,n,part,s.world,f),1);
    float gloss = .105;
    float occlusion = 1.0;
    float3 color = f.paint.xyz;
    bool timber = f.material == Wood;
    bool engraved = f.material == Black || f.material == Angelic;
    if (part == 0) {
        if (timber) color = beech(float3(p.x + .038*p.y - 3, p.z + 23, p.y), 2.25);
        if (!engraved && f.material != Steel && f.material != Jelly && f.material != Pebble)
            occlusion *= .55 + .45 * smoothstep(12.5, 19., abs(p.y));
    } else if (part == 1) {
        if (timber) color = beech(float3(p.y - 36, p.z + 4, p.x), 2.45);
        if (!engraved && f.material != Pebble) {
            // Bowl bottoms receive less light than the turned rims.
            float rim = p.x < 0 ? 21.0 : 19.1;
            occlusion *= 1.0 - .21 * smoothstep(24., 29., abs(p.x)) * (1.-smoothstep(0., rim, length(p.yz)));
            if (abs(p.x) < 12.) occlusion *= .42 + .58 * smoothstep(10.5, 13., length(p.yz));
        }
    } else if (part == 2) {
        float radius = length(p.xz);
        bool bore = f.material == Concrete ? radius < 11.6 && p.y < 24.9
                                          : (p.y < -21.9 && radius < 11.6) || length(p) < 29.6;
        if (f.material == Pebble) {
            if (radius < 11.6 && p.y < 6.1) occlusion *= .21 + .45*smoothstep(18.,28.,abs(p.y));
        } else if (f.material != Wood) {
            if (bore) occlusion *= .15 + .47 * smoothstep(14., 28., abs(p.y));
        } else if (bore) {
            color = float3(.44, .245, .125) * (.32 + .68 * smoothstep(16., 28., abs(p.y)));
        } else {
            color = beech(float3(p.x + 6, p.y - 6, p.z), 2.65);
        }
        occlusion *= .68 + .32 * smoothstep(13., 26., length(float3(max(0., abs(s.world.x)-33.), s.world.yz)));
    } else {
        if (f.material == Wood)
            color = float3(.98, .038, .085);
        else if (f.material == Angelic)
            color = float3(.90,.89,.87);
        else if (f.material == Pebble)
            color = float3(.84,.76,.61);
        else if (f.material == Jade)
            color = float3(.69,.74,.74);
        else if (f.material == Jelly)
            color = float3(.77,.79,.9);
        else
            color = f.material == Steel ? float3(.35,.38,.41) : float3(.065,.065,.07);
        gloss = .12;
    }
    if (part < 2)
        occlusion *= .5 + .5 * smoothstep(29.5, 43., distance(f.ball.xyz, s.world));

    float3 key = normalize(float3(-.48, .74, .78));
    float3 fill = normalize(float3(.83, .24, -.25));
    float3 halfDir = normalize(key + float3(0,0,1));
    if (part != 3) {
        if (f.material == Pebble) {
            if (part == 2) return float4(riverStone(p,n)*occlusion,1);
            color = plywood(p,part);
            gloss = .02;
        }
        if (f.material == Jelly)
            return aeroGel(p,n,part,occlusion,f);
        if (f.material == Steel)
            return float4(brushedSteel(p, n, part) * occlusion, 1);
        if (f.material == Concrete) {
            float diffuse = .51 + .61 * saturate(dot(n, key)) + .21 * saturate(dot(n, fill));
            return float4(color * castConcrete(p, part) * diffuse * occlusion, 1);
        }
        if (engraved)
            return float4(engravedArmour(p,n,part,f,relief) * occlusion, 1);
    }
    float diffuse = .65 + .38 * max(dot(n, key), 0.) + .23 * max(dot(n, fill), 0.);
    float spec = pow(saturate(dot(n, halfDir)), mix(23., 75., gloss)) * gloss * .86;
    float edge = pow(1.-saturate(n.z), 3.) * .16;
    return float4((color * diffuse + (spec + edge) * float3(1., .96, .89)) * occlusion, 1);
}

// Reproject each mesh along its own arc. Only the solid pose needs the
// expensive wood grain and highlights, which disappear during exposure.
struct Sweep {
    float2 pivot, delta;
    float angle, strength;
    uint samples;
};

struct Exposure {
    float4 position [[position]];
    float4 color;
};

vertex Exposure sweep(uint index [[vertex_id]], uint sampleID [[instance_id]],
                      device const Vertex *vertices [[buffer(0)]],
                      constant Frame &f [[buffer(1)]], constant Sweep &motion [[buffer(2)]]) {
    bool ball = f.ball.w == 2;
    float2 pivot = motion.pivot;
    float t = (float(sampleID) + .5) / float(motion.samples);
    float angle = motion.angle * t;
    float c = cos(angle), s = sin(angle);
    float3 p = vertices[index].position;
    float3 color = float3(.90, .72, .52);
    if (f.material == Pebble && !ball)
        color = float3(.87,.74,.53);
    else if (f.material == Jade && !ball)
        color = float3(.77,.76,.74);
    else if ((f.material == Remote || f.material == MacBook) && !ball)
        color = float3(.78,.77,.73);
    else if (f.material != Wood)
        color = f.paint.xyz;
    p.xy = pivot + float2x2(float2(c,s), float2(-s,c)) * (p.xy - pivot);
    float2 xy = (f.view * f.model * float4(p, 1)).xy + motion.delta * t;
    // One depth per silhouette lets only one triangle contribute at each
    // pixel per instant, no matter how many surfaces overlap in the mesh.
    float z = .99 - (f.ball.w + t) * .02;
    float alpha = motion.strength * 2.6 * (1. - t) / float(motion.samples);
    return {float4(xy * f.projection.xy + f.projection.zw, z, 1), float4(color * alpha, alpha)};
}

fragment float4 trail(Exposure exposure [[stage_in]]) {
    return exposure.color;
}

// One camera-facing quad per short curve segment. Round caps overlap
// at joins. Maximum blending keeps a tight turn as bright as a straight run.
struct RibbonVertex {
    float2 position;
    float radius, opacity;
};

struct Light {
    float4 position [[position]];
    float2 clip;
    float2 local;
    float length;
    float2 radii;
    float2 energy;
};

vertex Light lightRibbon(uint corner [[vertex_id]], uint segment [[instance_id]],
                         device const RibbonVertex *vertices [[buffer(0)]],
                         constant Frame &f [[buffer(1)]]) {
    RibbonVertex a = vertices[2*segment], b = vertices[2*segment+1];
    float2 delta = b.position - a.position;
    float span = length(delta);
    float2 axis = span > .0001 ? delta / span : float2(1,0);
    float pad = max(a.radius, b.radius) * 4.5 + 1.0;
    float2 local = float2((corner & 1) ? span + pad : -pad, (corner & 2) ? pad : -pad);
    float2 p = a.position + local.x * axis + local.y * float2(-axis.y, axis.x);
    float2 clip = p * f.projection.xy + f.projection.zw;
    return {float4(clip, 0, 1), clip, local, span,
            float2(a.radius, b.radius), float2(a.opacity, b.opacity)};
}

fragment float4 lightGlow(Light light [[stage_in]], constant Frame &f [[buffer(1)]]) {
    float x = clamp(light.local.x, 0., light.length);
    float t = x / max(.0001, light.length);
    float radius = mix(light.radii.x, light.radii.y, t);
    float energy = mix(light.energy.x, light.energy.y, t);
    float2 offset = light.local - float2(x, 0.);
    // Filter each Gaussian across a pixel. Thin moving tails would
    // otherwise twinkle as they cross pixel centres, especially at 1×.
    float2 pixel = float2(dfdx(light.local.y), dfdy(light.local.y));
    float3 widths = (radius * radius) / float3(1.5, .72, .26);
    float3 filtered = widths + (.693147 / 6.) * dot(pixel, pixel);
    float3 bands = sqrt(widths / filtered) * exp2(-dot(offset, offset) / filtered);
    float glow = dot(bands, float3(1., .46, .26));
    float alpha = 1. - exp2(-1.85 * glow * energy);
    // Very long sweeps can reach the edge of the transparent overlay.
    alpha *= 1. - smoothstep(.90, 1., max(abs(light.clip.x), abs(light.clip.y)));
    return float4(f.trailColor * alpha, alpha);
}

struct LightParticle {
    float2 position;
    float radius, glow, depth, opacity;
    uint shape;
};

struct Particle {
    float4 position [[position]];
    float2 local;
    float2 clip;
    float energy;
    uint shape [[flat]];
};

vertex Particle lightParticle(uint corner [[vertex_id]], uint instance [[instance_id]],
                              device const LightParticle *lights [[buffer(0)]],
                              constant Frame &f [[buffer(1)]]) {
    LightParticle v = lights[instance];
    float2 local = float2(corner & 1 ? 3. : -3., corner & 2 ? 3. : -3.);
    // Trail and landing symbols share a scale. A blink off collapses the quad.
    float radius = 0.75 * v.radius * v.opacity;
    float2 clip = (v.position + local * radius) * f.projection.xy + f.projection.zw;
    return {float4(clip, v.depth, 1), local, clip, v.glow, v.shape};
}

fragment float4 particleGlow(Particle light [[stage_in]], constant Frame &f [[buffer(1)]]) {
    float2 p = abs(light.local);
    float pixels = max(fwidth(light.local.x), fwidth(light.local.y));
    float stroke = max(.17, .52 * pixels);
    float d;
    if (light.shape == 0) {
        // Fold the plus into one rounded bar.
        float2 bar = float2(max(p.x, p.y), min(p.x, p.y)) - float2(.93, max(.19, .54 * pixels));
        d = length(max(bar, 0.)) + min(max(bar.x, bar.y), 0.) - .05;
    } else if (light.shape == 1) {
        d = abs(length(p) - .84) - stroke;
    } else if (light.shape == 2) {
        float2 box = p - .65;
        float edge = length(max(box, 0.)) + min(max(box.x, box.y), 0.) - .12;
        d = abs(edge) - stroke;
    } else {
        // Mirror around the vertical axis and measure the two nearest edges.
        float2 side = float2(.94, -1.63);
        float2 q = float2(p.x, light.local.y - 1.02);
        float2 slope = q - side * saturate(dot(q, side) / dot(side, side));
        float2 base = float2(max(0., q.x - side.x), q.y - side.y);
        d = min(length(slope), length(base)) - stroke;
    }
    float core = 1. - smoothstep(-.5 * pixels, .5 * pixels, d);
    float glow = .22 * exp2(-3.2 * dot(p,p)) + .16 * exp2(-7. * max(d, 0.) * max(d, 0.))
               + .13 * exp2(-.94 * dot(p,p));
    float alpha = 1. - (1. - core) * exp2(-light.energy * glow);
    alpha *= 1. - smoothstep(.90, 1., max(abs(light.clip.x), abs(light.clip.y)));
    return float4(f.trailColor * alpha, alpha);
}
