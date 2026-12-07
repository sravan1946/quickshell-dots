#version 440
// The notification ripple over the islands, after Liquid Glass UI (github.com/bilalgursen/liquid-glass,
// MIT), whose Gather this is (glass-gather.ts, in turn after Glass HQ liquid-glass): the bar
// leans in towards a point (the bell, where the toast comes out), softening round it, and then
// lets go as a ripple runs out of the point along the islands. A crest pushes what is
// there on as it passes and a weaker trough behind it pulls back, with a hairline of colour
// either side of the crest and a wake of blur behind it. Every pixel reads the islands' picture
// (islands/Ripple.qml's ShaderEffectSource, which hides the real ones while this runs) a little
// way along the line from the point, so where nothing moves it is the picture itself.
// QML feeds the clock as gather / front / ring (see Ripple.qml). Rebuild after editing: shaders/build.sh
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec4 wave;        // the haze, the crest, the trough and the wake, px
    vec2 res;         // item size, px
    vec2 o;           // the point, px from the item's top left
    vec2 lean;        // the pull at the point, and the share of the span it fades over
    float dpr;
    float span;       // the length the lean is measured by, px
    float reach;      // where the field ends, px from the point
    float amp;        // 0..1, how hard it moves, by the span
    float gather;     // 0..1, pull towards the point
    float haze;       // 0..1, how much the gather softens
    float front;      // the crest, px from the point
    float crestW;     // crest half-width, px
    float ring;       // 0..1, ripple strength (fades as it travels)
    float split;      // how far apart the colours are read at the crest, px
};
layout(binding = 1) uniform sampler2D source;

vec4 page(vec2 p, float lod) {
    return textureLod(source, clamp(p / res, vec2(0.0), vec2(1.0)), lod);
}

vec4 soft(vec2 p, float r) {
    if (r < 0.4) return page(p, 0.0);
    float lod = max(0.0, log2(r * dpr / 5.0));
    vec4 acc = page(p, lod);
    for (int i = 1; i < 16; i++) {
        float fi = float(i);
        float a = fi * 2.39996;
        acc += page(p + vec2(cos(a), sin(a)) * sqrt(fi / 16.0) * r, lod);
    }
    return acc / 16.0;
}

void main() {
    vec2 px = qt_TexCoord0 * res;
    vec2 d = px - o;
    float dist = length(d);
    vec2 dir = dist > 0.001 ? d / dist : vec2(0.0);
    float within = 1.0 - smoothstep(0.6 * reach, reach, dist);

    // Gather: read further out near the point, so the bar there is drawn in towards it, with the
    // softening ringing the point.
    float near = exp(-dist / (lean.y * span));
    vec2 move = d * gather * lean.x * near;
    float blur = haze * wave.x * amp * near * near * smoothstep(48.0, 48.0 + 0.22 * span, dist);

    // The crest and, behind it, the weaker trough; a wake of blur heaviest just behind the crest.
    float u = (dist - front) / crestW;
    float crest = exp(-u * u);
    float tr = (u + 2.6) / 1.4;
    float trough = exp(-tr * tr);
    move -= dir * (crest * wave.y - trough * wave.z) * ring * amp;
    float wk = (u * 0.5 + 0.2) / 0.9;
    blur += wave.w * amp * ring * exp(-wk * wk);

    move *= within;
    blur *= within;

    vec2 sp = px + move;
    vec4 col = soft(sp, blur);
    float sep = crest * ring * split * amp * within;
    if (sep > 0.3) {
        float lod = max(0.0, log2(blur * dpr / 5.0));
        col.r = page(sp + dir * sep, lod).r;
        col.b = page(sp - dir * sep, lod).b;
    }
    fragColor = col * qt_Opacity;
}
