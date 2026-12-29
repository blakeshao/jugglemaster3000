#include <metal_stdlib>
using namespace metal;

struct Vertex { float3 position, normal; };
struct Instance {
    float3 center, radius;
    float4 rotation, color;
};

struct Surface {
    float4 position [[position]];
    float3 normal, local, shadow;
    float3 model;
    float4 color;
};

float3 rotatePoint(float3 v, float4 q) {
    return v + 2. * cross(q.xyz, cross(q.xyz, v) + q.w*v);
}

constant float3 key = float3(-.38, .74, .55498);
float3 projectLight(float3 p, float2 canvas) {
    float3 right = normalize(cross(float3(0,1,0), key));
    float3 up = cross(key, right);
    return float3(float2(dot(p,right), dot(p,up)) * 1.6/max(canvas.x,canvas.y), .5-dot(p,key)/192.);
}

vertex float4 castShadow(uint i [[vertex_id]], uint j [[instance_id]], device const Vertex *mesh [[buffer(0)]],
                         device const Instance *parts [[buffer(1)]], constant float2 &canvas [[buffer(2)]]) {
    Instance s = parts[j];
    float3 p = s.center + rotatePoint(mesh[i].position * s.radius, s.rotation);
    return float4(projectLight(p, canvas), 1);
}

vertex Surface pose(uint i [[vertex_id]], uint j [[instance_id]], device const Vertex *mesh [[buffer(0)]],
                    device const Instance *parts [[buffer(1)]], constant float2 &canvas [[buffer(2)]]) {
    Instance s = parts[j];
    float3 local = mesh[i].position * s.radius;
    float3 p = s.center + rotatePoint(local, s.rotation);
    float3 normal = normalize(rotatePoint(mesh[i].normal / s.radius, s.rotation));
    return {float4(p.xy * 2./canvas, .5-p.z/192., 1), normal, local, projectLight(p+.105*normal,canvas), mesh[i].position, s.color};
}

float noise(float3 p) {
    p = fract(p * float3(.1031,.1137,.0973));
    p += dot(p, p.yzx+33.33);
    return fract((p.x+p.y)*p.z);
}

float3 concrete(float3 p, float3 model, float3 n, float3 tint, float light) {
    // Cast-in-place panels. Use the block's own axes so the seams and
    // rows of form-tie holes move with each piece of the rig.
    float3 face = abs(model);
    float2 uv = face.z >= max(face.x,face.y) ? p.xy : face.x > face.y ? p.zy : p.xz;
    float seam = 1.-smoothstep(.002,.02,abs(fract(uv.x/3.6)-.5));
    float tie = 1.-smoothstep(.075,.135,length(abs(uv-3.6*round(uv/3.6))-.96));
    float grain = noise(floor(p*8.)) - .5;
    float rough = 1. + .15*grain - .33*tie - .095*seam + .07*(noise(floor(p*1.4))-.5);
    float diffuse = .48 + .12*n.y + .68*light*saturate(dot(n,key)) + .13*saturate(n.x);
    return tint * rough * diffuse + .075 * pow(1.-saturate(n.z),4.);
}

// Approximate the rear interface with a sphere tangent to the mesh.
// Tint the transmitted light and leave the polished surface reflection white.
float4 crystal(float3 n, float3 tint, float light, float3 model) {
    n.y *= -1.;
    float z = saturate(n.z);
    float3 view = float3(0,0,-1);
    float3 reflected = reflect(view, n);
    float3 inside = refract(view, n, 1./1.49);
    float3 rear = n - 2. * dot(n, inside) * inside;
    float3 transmitted = refract(inside, -rear, 1.49);
    float edge = 1. - smoothstep(.21, .64, z);
    float pool = smoothstep(-.46, .89, -transmitted.y + transmitted.x * .28);
    float3 ice = mix(tint, float3(1.), .33);
    float3 color = mix(tint * (.68 + .3*n.z), ice, pool);
    // Triangular cuts on the inside of the crystal. Project onto a
    // skewed grid in object space so the pattern turns with each part.
    float2 uv = model.xy + float2(.31,-.2)*model.z + .2*transmitted.xy;
    float2 grid = float2(uv.x + .65*uv.y, uv.y - .25*uv.x) * 2.15;
    float2 cell = fract(grid);
    float diagonal = cell.x + cell.y;
    float3 tile = float3(floor(grid),step(1.,diagonal));
    float orientation = noise(tile + 4.1);
    float cut = .48 + .52 * smoothstep(.3,.88,length(model.xy));
    float line = min(min(cell.x,cell.y),min(1.-cell.x,1.-cell.y));
    line = min(line, abs(diagonal-1.)*.7);
    float glint = 1. - smoothstep(.0,.028,line);
    float3 spectrum = mix(float3(.22,.83,1.), float3(1.,.58,.89), orientation);
    float flash = smoothstep(.74,.96,orientation + .12*reflected.x);
    color = mix(color, tint, .47);
    color *= 1. + cut*.58*(orientation-.5);
    color += cut * spectrum * (.16*glint + .29*flash);
    // Long internal bands at grazing angles, broken by the second surface.
    float band = transmitted.x + transmitted.y * .16;
    color *= 1. - .3 * exp2(-42. * (band + .63) * (band + .63));
    color += .18 * exp2(-46. * (band - .53) * (band - .53)) * ice;
    float caustic = pow(saturate(dot(n, normalize(float3(.26,.77,.57)))), 8.);
    color += caustic * float3(.31,.27,.26);
    // Light reflected off the underside of the molded glass.
    color = mix(color, ice, .49 * smoothstep(.18,.88,-model.y) * saturate(n.z));
    // Deepen the pigment without dimming its strongest channel. Apply this
    // before the reflections to preserve the white highlights.
    float peak = max(color.r, max(color.g, color.b));
    color = saturate(mix(float3(peak), color, 1.28));
    color = mix(color, tint * float3(.055,.23,.39), edge);

    // Reflect the studio lights on the polished outer surface. A narrow
    // inner rim borders the darker, edge-on band of refracted glass.
    float2 a = reflected.xy;
    float window = (1. - smoothstep(.77, 1., length((a + float2(.19,.75)) / float2(.58,.32))))
                   * smoothstep(-.14,.13,reflected.z);
    float strip = (1. - smoothstep(.025,.115,abs(a.x - .87 + .12*a.y)))
                  * smoothstep(-.63,.14,a.y) * smoothstep(-.4,.12,reflected.z);
    float sun = pow(saturate(dot(n, normalize(float3(-.43,-.56,.72)))), 85.);
    float rim = exp2(-200. * (z - .44) * (z - .44));
    float shine = saturate(window * (.05 - .81*a.y) + strip * .82 + 1.35*sun
                           + rim * (.63 + .26*n.y));
    float sparkle = cut * flash * (.36*glint + .23*flash);
    // A tall softbox also catches the nearly flat panels of the suits.
    // Vary its incident direction across the face instead of lighting
    // an entire plane at once.
    float panel = a.x + .53*a.y + .67*model.x - .34*model.y;
    float softbox = (1. - smoothstep(.04,.19,abs(panel+.54))) * saturate(reflected.z);
    // Curved pieces already catch the window. Fade this second light in
    // towards the corners of the planar pieces outside the unit sphere.
    softbox *= smoothstep(1., 1.26, dot(model,model));
    float reflection = saturate(shine + sparkle + .16 * caustic + .61*softbox);
    color *= (.94 + .18*light) * mix(.45, 1., smoothstep(.2,.45, max(tint.r,tint.g)));
    // A little background shows through the body, less at the rim and facets.
    float body = .84 + .1*edge + .05*cut*flash;
    float alpha = mix(body, 1., reflection);
    float3 specular = mix(ice, float3(1.), .6 + .4*shine);
    return float4(mix(saturate(color)*body, specular, reflection), alpha);
}
// Smooth cast glass for the two portraits. Broad reflections follow the
// sculpted surfaces without adding triangular cuts across facial features.
float4 polishedGlass(float3 n, float3 tint, float light) {
    float z = saturate(n.z);
    float3 pigment = saturate(mix(float3(max(tint.r, max(tint.g,tint.b))), tint, 1.12));
    float diffuse = .68 + .29 * saturate(dot(n,key)) + .11 * light;
    float3 color = pigment * diffuse;
    float pool = smoothstep(.16,.86,-n.y) * z;
    color = mix(color, mix(pigment, float3(1.), .64), pool);
    float3 reflection = reflect(float3(0,0,-1),n);
    float spot = saturate(dot(n, normalize(float3(-.32,.52,.81))));
    float sheen = pow(spot, 15.) * .34 + pow(spot, 68.) * .72;
    float strip = smoothstep(.83,.99,dot(reflection, normalize(float3(.85,-.15,.51))));
    float rim = exp2(-72. * (z-.38) * (z-.38));
    float shine = saturate(sheen + .49*strip + .48*rim);
    float body = .84 + .14 * (1.-smoothstep(.2,.58,z));
    return float4(mix(saturate(color)*body, float3(1.), shine), mix(body, 1., shine));
}

fragment float4 material(Surface s [[stage_in]], depth2d<float> shadow [[texture(0)]]) {
    float3 n = normalize(s.normal);
    constexpr sampler cmp(coord::normalized, address::clamp_to_edge, filter::linear, compare_func::less_equal);
    float2 uv = s.shadow.xy * float2(.5,-.5) + .5;
    float lit = 0.;
    for (int i = 0; i < 4; ++i) {
        float2 offset = (float2(i & 1, i >> 1)-.5)*1.6 / float(shadow.get_width());
        lit += .25 * shadow.sample_compare(cmp, uv+offset, s.shadow.z-.0014);
    }
    if (s.color.a > 1.5) return polishedGlass(n,s.color.rgb,lit);
    if (s.color.a > .5) return crystal(n,s.color.rgb,lit,s.model);
    return float4(concrete(s.local,s.model,n,s.color.rgb,lit),1.);
}
