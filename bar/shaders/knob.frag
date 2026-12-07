#version 440
// The glass knob of the bar's Switch and Slide (islands/KnobGlass.qml): the track those draw
// (src, a mipmapped layer) with a rounded-box lens over it. At rest the lens is a flat frosted
// pill; pressed or travelling it opens into clear glass that bends and blurs the track under it,
// splits it into colour fringes at the edge, and gets an inner shade, a rim light, a caustic and
// a soft shadow. Lengths are design units (the kit's slider is 32 units of track), the layer is
// read in px / unit. After Liquid Glass UI (github.com/bilalgursen/liquid-glass, MIT), its
// controls/glass/runtime.ts lens, with the cursor light and the foreground layer left out.
// Rebuild after editing: shaders/build.sh
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec4 surface;    // what the glass shows where the layer is empty
    vec4 frostC;     // the resting pill, centre
    vec4 frostE;     // and edge
    vec2 res;        // layer size in px
    vec2 center;     // lens centre, design units
    vec2 stretch;    // velocity squash and stretch
    vec2 hsize;      // lens half size
    float unit;      // px per design unit
    float devPx;     // design units per device px
    float blurShift; // mip bias for the device density
    float shiftX;
    float radius;
    float bevel;
    float refrAmt;
    float mag;
    float disp;
    float blurC;
    float blurE;
    float topRefl;
    float frost;     // 1 = flat frosted pill, 0 = clear glass
    float inner;
    float rim;
    float caustic;
    float shSoft;
    float shOff;
    float shOp;
};
layout(binding = 1) uniform sampler2D src;

float sdf(vec2 l) {
    vec2 q = abs(l) - hsize + vec2(radius);
    return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - radius;
}
// 0 at the rim, 1 across the flat middle
float height(vec2 l) {
    float d = clamp(-sdf(l) / bevel, 0.0, 1.0);
    return sqrt(1.0 - pow(1.0 - pow(d, 0.7142857142857143), 2.0));
}
vec2 unitDir(vec2 g) { return g / max(length(g), 1e-5); }

void main() {
    vec2 px = qt_TexCoord0 * res;
    vec2 p = px / unit;
    vec4 base = texture(src, qt_TexCoord0);

    vec2 local = (p - center) / stretch;
    float dist = sdf(local);
    float h = height(local);
    vec2 ex = vec2(1.25, 0.0);
    vec2 ey = vec2(0.0, 1.25);
    vec3 normal = normalize(vec3(-vec2(height(local + ex) - h, height(local + ey) - h) / 1.25 * 42.0, 1.0));
    float depth = clamp(1.0 - h, 0.0, 1.0);
    float edge = smoothstep(bevel * 0.35, 0.0, -dist);
    vec2 sdfDir = unitDir(vec2(sdf(local + ex) - dist, sdf(local + ey) - dist));

    // refraction with colour fringes; the layer is read through the lens
    vec2 refr = -(sdfDir * refrAmt * pow(edge, 1.6));
    vec2 origin = center + vec2(shiftX, 0.0) + local / (mag * h + 1.0);
    float d = disp * 0.35;
    float lod = max(mix(blurC, blurE, pow(edge, 1.3)) + blurShift, 0.0);
    vec2 uvR = clamp((origin + refr * (1.0 + d)) * unit / res, 0.0005, 0.9995);
    vec2 uvG = clamp((origin + refr) * unit / res, 0.0005, 0.9995);
    vec2 uvB = clamp((origin + refr * (1.0 - d)) * unit / res, 0.0005, 0.9995);
    vec4 tR = textureLod(src, uvR, lod);
    vec4 tG = textureLod(src, uvG, lod);
    vec4 tB = textureLod(src, uvB, lod);
    vec3 glass = vec3((tR.rgb + (1.0 - tR.a) * surface.rgb).r,
                      (tG.rgb + (1.0 - tG.a) * surface.rgb).g,
                      (tB.rgb + (1.0 - tB.a) * surface.rgb).b);

    // top reflection
    float nx = local.x / hsize.x;
    glass *= pow(clamp(vec3(1.0) - vec3(1.0, 1.0, 0.72) * (smoothstep(0.75, -0.05, local.y / hsize.y) * (nx * -0.12 + 1.0) * topRefl * 0.6 + 0.02), 0.0, 1.0), vec3(0.45454545454545453));

    // frosted resting state
    glass = mix(glass, mix(frostC.rgb, frostE.rgb, pow(depth, 1.6)), frost);

    // inner shading
    float up = clamp(-sdfDir.y, 0.0, 1.0);
    float left = clamp(-sdfDir.x, 0.0, 1.0);
    float right = clamp(sdfDir.x, 0.0, 1.0);
    float down = clamp(sdfDir.y, 0.0, 1.0);
    glass *= pow(clamp(1.0 - smoothstep(bevel * -0.19, bevel * -0.024, dist) * (up + left * 0.6 + right * 0.3 + down * 0.15) * inner * 2.2, 0.0, 1.0), 0.45454545454545453);
    glass *= pow(clamp(1.0 - smoothstep(bevel * -0.73, bevel * -0.13, dist) * left * inner * 2.0, 0.0, 1.0), 0.45454545454545453);
    glass *= pow(clamp(1.0 - exp(-pow((dist + bevel * 0.45) / (bevel * 0.26), 2.0)) * (right * 0.9 + up * 0.5 + left * 0.4 + down * 0.3) * inner * 1.5, 0.0, 1.0), 0.45454545454545453);

    // rim light + fresnel (the fixed studio lighting: no cursor to lean towards)
    vec3 rimCol = mix(vec3(1.0), mix(vec3(0.82, 0.9, 1.08), vec3(1.2, 0.95, 0.78), smoothstep(0.1, -0.5, nx)), down * 0.6);
    rimCol = mix(rimCol, vec3(0.12, 0.6, 1.2), left * 0.85);
    float rimW = max(devPx * 1.1, 1.0);
    float rimA = smoothstep(rimW * 1.6, 0.0, abs(dist + rimW * 1.8))
        * (pow(right, 2.0) * exp(-pow(local.y / 30.0, 2.0)) * 0.9 + pow(down, 2.0) * 0.2 + pow(left, 2.0) * 0.55) * rim
        + pow(clamp(1.0 - normal.z, 0.0, 1.0), 6.0) * right * 0.02;
    glass += rimCol * rimA;

    // caustic
    glass += vec3(1.0, 0.92, 0.86) * (smoothstep(0.72, 0.98, depth) * down * caustic);

    float aa = max(fwidth(dist), 0.0001);
    float mask = smoothstep(aa, -aa, dist);

    // drop shadow (tight + ambient), faded towards the layer's border
    vec2 qNear = abs(local - vec2(0.0, shOff)) - hsize + vec2(radius);
    vec2 qFar = abs(local - vec2(0.0, shOff * 1.6)) - hsize + vec2(radius);
    float dNear = length(max(qNear, 0.0)) + min(max(qNear.x, qNear.y), 0.0) - radius;
    float dFar = length(max(qFar, 0.0)) + min(max(qFar.x, qFar.y), 0.0) - radius;
    float border = min(min(px.x, px.y), min(res.x - px.x, res.y - px.y)) / (devPx * unit);
    float sh = ((1.0 - smoothstep(-6.0, shSoft, dNear)) * shOp + (1.0 - smoothstep(-10.0, shSoft * 1.5, dFar)) * shOp)
        * (smoothstep(-0.1, 0.9, local.y / hsize.y) * 0.92 + 0.08) * smoothstep(-4.0, 14.0, dist);
    float keep = pow(clamp(1.0 - clamp(sh, 0.0, 0.85) * smoothstep(0.0, 14.0, border), 0.0, 1.0), 0.45454545454545453);

    vec4 col = mix(vec4(base.rgb * keep, base.a + (1.0 - base.a) * (1.0 - keep)), vec4(clamp(glass, 0.0, 1.0), 1.0), mask);
    fragColor = col * qt_Opacity;
}
