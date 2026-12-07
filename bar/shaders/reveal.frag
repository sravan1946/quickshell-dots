#version 440
// A panel's rows arriving, the kit's list stagger (after Liquid Glass UI, github.com/bilalgursen/liquid-glass,
// MIT): row i starts `gap` s after row i-1 and takes `fade` s to come in, rising `lift` px as it
// fades (and, if `blur` is set, sharpening out of a blur). The rows are the panel's own: Card's
// Pane hands over the cuts between them as fractions of the item's height (cutA, cutB: the
// tops of rows 2..9, 2 = unused), `rows` is how many there are, `time` seconds since the first
// began. A row only shows its own pixels: what its lift would pull in from the row above is cut.
// Rebuild after editing: shaders/build.sh
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float time;
    float gap;
    float fade;
    float rows;
    float blur;       // px of blur on a row that has just begun
    float lift;       // px a row rises through as it comes in
    vec4 cutA;
    vec4 cutB;
    vec2 res;         // item size in px
};
layout(binding = 1) uniform sampler2D source;

void main() {
    vec2 uv = qt_TexCoord0;
    float cut[8] = float[8](cutA.x, cutA.y, cutA.z, cutA.w, cutB.x, cutB.y, cutB.z, cutB.w);
    float row = 0.0, lo = 0.0;
    for (int j = 0; j < 8; j++) if (uv.y >= cut[j]) { row = float(j + 1); lo = cut[j]; }
    row = min(row, max(rows - 1.0, 0.0));
    float q = clamp((time - row * gap) / max(fade, 0.001), 0.0, 1.0);
    float t = 1.0 - (1.0 - q) * (1.0 - q) * (1.0 - q);
    float k = 1.0 - t;
    vec2 at = uv - vec2(0.0, k * lift / res.y);
    vec2 r = k * blur / res;
    vec4 c = texture(source, at) * 0.2
        + (texture(source, at + vec2(r.x, 0.0)) + texture(source, at - vec2(r.x, 0.0))
         + texture(source, at + vec2(0.0, r.y)) + texture(source, at - vec2(0.0, r.y))) * 0.125
        + (texture(source, at + r) + texture(source, at - r)
         + texture(source, at + vec2(r.x, -r.y)) + texture(source, at + vec2(-r.x, r.y))) * 0.075;
    fragColor = c * t * step(lo, at.y) * qt_Opacity;
}
