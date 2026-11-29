#version 440
// The launcher's liquid (islands/panels/Launch.qml): the search field and the selection as one
// surface. The selection is a drop in two parts, a head that runs to the chosen row and a tail
// that drains after it, shrinking as it lags; a smooth minimum pulls a neck between them, and
// between the drop and the search field whenever they come close (the top match, or a launch
// flowing the drop up into the field). The field and the drop keep their own colours, blended
// across the neck.
// Rebuild after editing: shaders/build.sh
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec4 pill;        // the search field: x, y, w, h in item px
    vec4 head;        // the drop's head
    vec4 tail;        // the drop's tail
    vec4 cPill;       // rgb, a
    vec4 cDrop;
    vec4 cRim;        // the drop's edge
    vec2 res;
    float rPill;
    float rDrop;
    float neck;       // reach between head and tail, px
    float join;       // reach between the drop and the field, px
    float dpr;
    float drop;       // 0 no drop (nothing matches) … 1
};

float box(vec2 p, vec4 b, float r) {
    vec2 h = b.zw * 0.5;
    p -= b.xy + h;
    r = min(r, min(h.x, h.y));
    vec2 q = abs(p) - h + r;
    return min(max(q.x, q.y), 0.0) + length(max(q, 0.0)) - r;
}

float smin(float a, float b, float k) {
    k = max(k, 0.001);
    float h = max(k - abs(a - b), 0.0) / k;
    return min(a, b) - h * h * k * 0.25;
}

void main() {
    vec2 p = qt_TexCoord0 * res;
    float ds = box(p, pill, rPill);
    float dd = smin(box(p, head, rDrop), box(p, tail, rDrop), neck);
    dd = mix(1e4, dd, step(0.001, drop));
    float d = smin(ds, dd, join * drop);

    // whose colour: the field's near it, the drop's near the drop, mixed across the neck
    float w = clamp(0.5 + (ds - dd) / max(join, 1.0), 0.0, 1.0);
    vec4 col = mix(cPill, cDrop, w);
    // a rim on the drop's side of the surface
    float rim = clamp(1.0 - abs(d) * dpr, 0.0, 1.0) * w;
    col = mix(col, cRim, rim * cRim.a);

    float cov = clamp(0.5 - d * dpr, 0.0, 1.0);
    fragColor = vec4(col.rgb, 1.0) * col.a * cov * qt_Opacity;
}
