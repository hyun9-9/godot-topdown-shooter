shader_type spatial;
uniform int mode; // asphalt, paint, paving
varying vec2 p;

float hash(vec2 q) {
    vec3 v = fract(q.xyx * vec3(.1031, .1030, .0973));
    v += dot(v, v.yzx + 33.33);
    return fract((v.x + v.y) * v.z);
}

float noise_at(vec2 q) {
    vec2 i = floor(q);
    vec2 f = smoothstep(vec2(0.), vec2(1.), fract(q));
    return mix(mix(hash(i), hash(i + vec2(1,0)), f.x),
        mix(hash(i+vec2(0,1)), hash(i+vec2(1)), f.x), f.y);
}

void vertex() {
    p = VERTEX.xz;
}

void fragment() {
    float grit = noise_at(p * 46.);
    float grime = noise_at(p * .78);
    float fleck = noise_at(p * 8.5);
    float wear = (grit-.5)*.29 + (grime-.5)*.21 + (fleck-.5)*.17;
    vec3 pigment = COLOR.rgb;
    if (mode == 2) {
        vec2 uv = p / vec2(.425,.245);
        uv.x += .5 * mod(floor(uv.y), 2.);
        vec2 edge = min(fract(uv), 1.-fract(uv)) * vec2(.425,.245);
        float joint = 1.-smoothstep(.003,.009+fwidth(p.y)*.35, min(edge.x,edge.y));
        pigment *= 1. + wear*.6 + (hash(floor(uv))-.5)*.14 - .26*joint;
    } else if (mode == 1) {
        pigment *= .98 + wear*.45;
        pigment = mix(pigment, vec3(.38,.405,.43), .82*smoothstep(.67,.87,grit*.65+fleck*.35));
    } else {
        float trail = abs(abs(p.x)-1.04);
        float lane = 1.-smoothstep(.05,.48,trail);
        float patch = smoothstep(.6,.77, noise_at(p*.38)*.67 + grime*.24 + fleck*.09);
        pigment *= 1. + wear - .155*patch - .078*lane;
    }
    ALBEDO = OUTPUT_IS_SRGB ? pigment : pow(max(pigment,vec3(0.)),vec3(2.2));
    ROUGHNESS = .93;
}
