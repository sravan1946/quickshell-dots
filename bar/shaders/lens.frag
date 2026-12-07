#version 440
// The workspace lens (islands/Workspaces.qml): the accent highlight as a travelling piece of glass,
// after Liquid Glass UI (github.com/bilalgursen/liquid-glass, MIT) -- its GlassLens, with the
// engine's lens shader (bevel height field, bend with colour split, top reflection, inner shading,
// rim light, caustic, drop shadow) and Glass HQ liquid-glass's light and Glisse's bevel optics
// where that shader credits them. Constants are the kit's; the lighting is the kit's studio light
// (no pointer, no mirror of the surroundings). Everything is worked out in design units, the lens
// being 80 of them tall (`unit` px each), as the kit's tabs are.
//
// `back` is the row over the lens's whole rectangle (the row itself is hidden, so this draws it: as
// it is outside the lens, bent and magnified inside). The lens is the kit's tinted glass (engine.ts,
// the tinted branch: `color` thinning towards the rim) under the row, lit by the studio light; at
// rest the tint is strong and the bend nearly nothing, travelling it is light and the glass clear
// (`tint` and the optics follow the press). Where nothing is drawn the island shows through:
// the output is premultiplied.
// `strength` scales all the lighting.
// Rebuild after editing: shaders/build.sh
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec2 res;        // item size, px
    vec2 center;     // lens centre, px
    vec2 halfSize;   // lens half width and height, px
    float radius;    // corner radius, px
    float unit;      // px per design unit
    float dpr;
    float bevel;     // design units
    float bend;      // refraction, design units
    float mag;
    float disp;
    float blurC;     // mip level in the middle and at the rim
    float blurE;
    float strength;  // scales the rim, shading, reflection, caustic
    float tint;      // how much of `color` the glass takes in the middle (0..1)
    float shadow;    // opacity, softness and offset (design units)
    float shSoft;
    float shOff;
    vec4 color;      // the lens colour
};
layout(binding = 1) uniform sampler2D back;

float sdBox(vec2 p, vec2 b, float r) {
    vec2 q = abs(p) - b + r;
    return min(max(q.x, q.y), 0.0) + length(max(q, 0.0)) - r;
}
// the reference darkens linear colour; on sRGB values the same factor is k^(1/2.2)
vec3 dim(vec3 k) { return pow(clamp(k, 0.0, 1.0), vec3(1.0 / 2.2)); }
float dim(float k) { return pow(clamp(k, 0.0, 1.0), 1.0 / 2.2); }

vec2 hs;
float rad;
float shape(vec2 p) { return sdBox(p, hs, rad); }
float height(vec2 p) {
    float t = pow(clamp(-shape(p) / bevel, 0.0, 1.0), 1.0 / 1.4);
    return sqrt(1.0 - (1.0 - t) * (1.0 - t));
}
// premultiplied: where the row drew nothing it is empty, and the island shows through the glass
vec4 backdrop(vec2 d, float lod) {
    return textureLod(back, clamp(d * unit / res, vec2(0.0005), vec2(0.9995)), lod);
}

void main() {
    vec2 px = qt_TexCoord0 * res;
    vec2 c = center / unit;
    hs = halfSize / unit;
    rad = radius / unit;
    vec2 local = px / unit - c;
    float dist = shape(local);
    float ny = local.y / hs.y;
    float nx = local.x / hs.x;

    // drop shadow: tight and ambient, kept near the glass, faded before the item's edge
    float vFade = smoothstep(-0.1, 0.9, ny) * 0.92 + 0.08;
    float nearSh = 1.0 - smoothstep(-6.0, shSoft, shape(local - vec2(0.0, shOff)));
    float farSh = 1.0 - smoothstep(-10.0, shSoft * 1.5, shape(local - vec2(0.0, shOff * 1.6)));
    float border = min(min(px.x, px.y), min(res.x - px.x, res.y - px.y)) * dpr;
    float sh = clamp((nearSh + farSh) * shadow * vFade * smoothstep(-4.0, 14.0, dist), 0.0, 0.85) * smoothstep(0.0, 14.0, border);
    // outside the glass: the row as it is, under the lens's shadow
    float shA = 1.0 - dim(1.0 - sh);
    vec4 row = textureLod(back, px / res, 0.0);
    vec4 outside = vec4(row.rgb * (1.0 - shA), shA + row.a * (1.0 - shA));
    float aa = max(fwidth(dist), 1e-4);
    float mask = 1.0 - smoothstep(-aa, aa, dist);
    if (mask <= 0.0) { fragColor = outside * qt_Opacity; return; }

    // surface normal from the bevel height field
    float e = 1.25;
    float h = height(local);
    vec2 grad = vec2(height(local + vec2(e, 0.0)) - h, height(local + vec2(0.0, e)) - h) / e;
    vec3 normal = normalize(vec3(-grad * 42.0, 1.0));
    float depth = clamp(1.0 - h, 0.0, 1.0);
    float edge = 1.0 - smoothstep(0.0, bevel * 0.35, -dist);
    vec2 dir = normalize(vec2(shape(local + vec2(e, 0.0)) - dist, shape(local + vec2(0.0, e)) - dist) + 1e-6);

    // refraction: magnify the middle, bend inwards at the rim, split the colours slightly
    vec2 magnified = local / (mag * h + 1.0);
    vec2 at = c + magnified;
    vec2 bendBy = -dir * bend * pow(edge, 1.6);
    float split = disp * 0.35;
    float blurShift = log2(max(unit * dpr / 2.27, 1e-3));
    float lod = max(mix(blurC, blurE, pow(edge, 1.3)) + blurShift, 0.0);
    vec4 mid = backdrop(at + bendBy, lod);
    vec3 glass = vec3(backdrop(at + bendBy * (1.0 + split), lod).r, mid.g, backdrop(at + bendBy * (1.0 - split), lod).b);

    // tinted glass: the colour under what the row drew, thinning towards the rim (edgeClear 0.55)
    float tintA = tint * (1.0 - edge * 0.55);
    glass += color.rgb * tintA * (1.0 - mid.a);
    float cover = mid.a + tintA * (1.0 - mid.a);

    // top reflection
    float top = (1.0 - smoothstep(-0.05, 0.75, ny)) * (1.0 - nx * 0.12) * (0.3 * strength) * 0.6 + 0.02 * strength;
    glass *= dim(1.0 - vec3(1.0, 1.0, 0.72) * top);

    // inner shading: just inside the rim, a wide band on the left, a deep ring
    float up = clamp(-dir.y, 0.0, 1.0);
    float right = clamp(dir.x, 0.0, 1.0);
    float left = clamp(-dir.x, 0.0, 1.0);
    float down = clamp(dir.y, 0.0, 1.0);
    float inner = 0.1 * strength;
    float innerBand = smoothstep(bevel * -0.19, bevel * -0.024, dist);
    glass *= dim(1.0 - innerBand * (up + left * 0.6 + right * 0.3 + down * 0.15) * inner * 2.2);
    float deepBand = smoothstep(bevel * -0.73, bevel * -0.13, dist);
    glass *= dim(1.0 - deepBand * left * inner * 2.0);
    float hx = (dist + bevel * 0.45) / (bevel * 0.26);
    glass *= dim(1.0 - exp(-hx * hx) * (right * 0.9 + up * 0.5 + left * 0.4 + down * 0.3) * inner * 1.5);

    // rim light + fresnel (the kit's fixed studio light)
    float rim = 0.55 * strength;
    float fresnel = pow(clamp(1.0 - normal.z, 0.0, 1.0), 6.0);
    float rimW = max(1.1 / (unit * dpr), 1.0);
    float rimLine = 1.0 - smoothstep(0.0, rimW * 1.6, abs(dist + rimW * 1.8));
    float fall = exp(-(local.y / 30.0) * (local.y / 30.0));
    float studio = right * right * fall * 0.9 + down * down * 0.2 + left * left * 0.55;
    vec3 rimCol = mix(vec3(1.0), vec3(0.6), left * 0.85);
    glass += rimCol * (rimLine * studio * rim + fresnel * right * 0.02 * step(0.001, rim));

    // caustic: warm light gathering inside the bottom edge
    glass += vec3(1.0, 0.92, 0.86) * smoothstep(0.72, 0.98, depth) * down * 0.08 * strength;

    // (light added where the glass is clear adds to the island under it: premultiplied, alpha stays)
    vec4 col = mix(outside, vec4(clamp(glass, 0.0, 1.0), cover), mask);
    fragColor = col * qt_Opacity;
}
