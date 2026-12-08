#version 440
// The island bar's glass, after Liquid Glass UI (github.com/bilalgursen/liquid-glass, MIT): the lens
// shader of its engine.ts (bevel height field and normal, top reflection, inner shading bands, rim
// light line, fresnel, warm caustic, COHESION) in the studio profile (no cursor light). Credits that
// shader's own: Glisse and Liquid Glass Studio (the smooth-union fusion, MIT).
// Two canvases share it so an island and the card hanging from it shade as ONE body: the bevel is
// worked out from the distance to the merged shape (island and card melted with a smooth minimum,
// `goo` px of reach), so it runs round the neck without a seam. Where a card edge runs flush with
// the island's (fL/fR near 0) the merge is turned off along that line: a smooth minimum of two
// collinear edges would bulge out at the seam.
//  mode 0, islands/Island.qml: the island's own edge, with the bridges to its neighbours (COHESION:
//    the sides that face each other lean out and melt through a smooth union, each canvas drawing its
//    own side of the line where the two are as near, so there is no seam). Clear glass: the wallpaper
//    (islands/Wall.qml) refracted at the rim (bend inwards, colours split slightly, a mip blur that
//    grows to the rim), a dark tint over it so text reads, and the card's frosted fill pooling where
//    the card hangs from it.
//  mode 1, islands/Card.qml: the merged shape minus the island (the island draws itself): the card's
//    translucent fill (it hangs over windows, which Hyprland blurs behind the layer while it is out),
//    lit like the islands. The light (rim, fresnel, caustic) is added on top of the fill, so it
//    stays at full strength however clear the fill is. It also draws the card's drop shadow, only
//    outside the shape: a translucent card must not be darkened from underneath.
// The island's end can pinch off droplets of its own glass (engine.ts BUD): d0..d2 (x, y, radius,
// bridge softness in px) melt into the island's box, which the card's canvas takes the same way.
// Lengths in the shading are design units of the reference's 120-high lens: `unit` px each.
// Each kick also flexes the glass round the music (`swell`, mode 0): it bulges, magnifying what's
// behind it, steepening its bevel and pushing its outline out a few px, then wobbles back; the rim
// there catches the cover's light (`glint`), mostly as a sheen inside the bevel, with a faint bloom outside. Each kick's wave round the outline is wave.frag's (islands/Wave.qml), drawn over this.
// Rebuild after editing: shaders/build.sh
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec2 res;         // canvas size in px
    vec4 isle;        // the island's body: x, y, w, h in canvas px
    vec4 d0;          // droplets of its glass: x, y, radius, bridge softness in canvas px (radius 0: none)
    vec4 d1;
    vec4 d2;
    vec4 isleR;       // its corner radii: tl, tr, br, bl
    vec4 body;        // the card (zero height: none)
    vec4 bodyR;
    vec4 n0;          // neighbouring islands (a bridge to each while near)
    vec4 n0R;
    vec4 n1;
    vec4 n1R;
    vec4 near;        // x, y: each bridge's softness in px (0 = none); z, w: 1 where that island lies over this one
    vec4 wallMap;     // the canvas origin in the wallpaper's px (screen px), then 1 / its size
    vec4 fill;        // the card's translucent fill: rgb, a
    vec4 tint;        // the clear glass's tint: rgb, how much of it covers the wallpaper
    float mode;
    float dpr;
    float unit;       // px per design unit
    float goo;        // the card's merge reach in px
    float fL;         // 0 = the card's left edge is flush with the island's, 1 = clear of it
    float fR;
    float join;       // 0..1 how much the card hangs from the island
    float shadow;     // 0..1 the card's drop shadow (mode 1)
    float vivid;      // saturation of what shows through
    float special;    // 0..1 a special workspace is out: what shows through is blurred and dimmed like Hyprland's
    vec4 swell;       // the kick's flex: centre x in canvas px, half-width px, bulge (signed: it wobbles), light 0..1
    vec4 glint;       // the light the rim catches on a kick (the cover's colour)
};
layout(binding = 1) uniform sampler2D wall;

// everything below in design units, from the island's centre
vec4 gI, gB, gN0, gN1;     // centre x, y and half size
vec3 gKick;                // the kick's flex: centre x, half-width, how far the outline swells (design units)
vec4 gIR, gBR, gNR0, gNR1, gD0, gD1, gD2;     // droplets: centre, radius, softness
float gGoo, gK0, gK1;

float box(vec2 p, vec4 b, vec4 r) {
    p -= b.xy;
    float rr = p.x > 0.0 ? (p.y > 0.0 ? r.z : r.y) : (p.y > 0.0 ? r.w : r.x);
    rr = min(rr, min(b.z, b.w));
    vec2 q = abs(p) - b.zw + rr;
    return min(max(q.x, q.y), 0.0) + length(max(q, 0.0)) - rr;
}
float smin(float a, float b, float k) {
    float h = max(k - abs(a - b), 0.0) / k;
    return min(a, b) - h * h * k * 0.25;
}
// engine.ts melt: the fusion of the glass shapes
float melt(float a, float b, float k) {
    float h = clamp(0.5 + 0.5 * (a - b) / k, 0.0, 1.0);
    return mix(a, b, h) - k * h * (1.0 - h);
}
// the island: its body melted with its droplets
float isleShape(vec2 p) {
    float s = box(p, gI, gIR);
    if (gKick.z != 0.0) { float k = (p.x - gKick.x) / gKick.y; s -= gKick.z * exp(-k * k); }
    if (gD0.z > 0.0) s = melt(length(p - gD0.xy) - gD0.z, s, gD0.w);
    if (gD1.z > 0.0) s = melt(length(p - gD1.xy) - gD1.z, s, gD1.w);
    if (gD2.z > 0.0) s = melt(length(p - gD2.xy) - gD2.z, s, gD2.w);
    return s;
}
// the island and the card hanging from it
float selfShape(vec2 p) {
    float i = isleShape(p);
    if (gB.w <= 0.005) return i;
    float gl = mix(fL, 1.0, clamp(abs(p.x - gB.x + gB.z) / gGoo, 0.0, 1.0));
    float gr = mix(fR, 1.0, clamp(abs(p.x - gB.x - gB.z) / gGoo, 0.0, 1.0));
    return smin(i, box(p, gB, gBR), max(gGoo * min(gl, gr), 0.001));
}
float neigh(vec2 p, float s) {
    if (gK0 > 0.0) s = melt(box(p, gN0, gNR0), s, gK0);
    if (gK1 > 0.0) s = melt(box(p, gN1, gNR1), s, gK1);
    return s;
}
// the reference darkens linear colour; on sRGB values the same factor is k^(1/2.2)
float dim(float k) { return pow(clamp(k, 0.0, 1.0), 1.0 / 2.2); }
vec3 dim(vec3 k) { return pow(clamp(k, 0.0, 1.0), vec3(1.0 / 2.2)); }
float bump(float d, float bevel) {
    float t = pow(clamp(-d / bevel, 0.0, 1.0), 1.0 / 1.4);
    return sqrt(1.0 - (1.0 - t) * (1.0 - t));
}
// the wallpaper at a canvas px, `lod` mips down
vec3 behind(vec2 at, float lod) {
    vec2 uv = clamp((wallMap.xy + at) * wallMap.zw, vec2(0.0005), vec2(0.9995));
    vec4 c = textureLod(wall, uv, lod + special * 3.0);
    return (c.rgb + (1.0 - c.a) * fill.rgb) * (1.0 - 0.3 * special);   // 0.3: dim_special in hypr/lua/defaults.lua
}
const vec3 luma = vec3(0.2126, 0.7152, 0.0722);

void main() {
    float inv = 1.0 / unit;
    float devPx = unit * dpr;                      // device px per design unit
    vec2 px = qt_TexCoord0 * res;
    vec2 C = isle.xy + isle.zw * 0.5;
    vec2 local = (px - C) * inv;
    gI = vec4(0.0, 0.0, isle.zw * 0.5 * inv);
    gIR = isleR * inv;
    gB = vec4((body.xy + body.zw * 0.5 - C) * inv, body.zw * 0.5 * inv);
    gBR = bodyR * inv;
    gGoo = max(goo * inv, 0.001);
    gK0 = mode < 0.5 ? near.x * inv : 0.0;
    gK1 = mode < 0.5 ? near.y * inv : 0.0;
    gN0 = vec4((n0.xy + n0.zw * 0.5 - C) * inv, n0.zw * 0.5 * inv);
    gN1 = vec4((n1.xy + n1.zw * 0.5 - C) * inv, n1.zw * 0.5 * inv);
    gNR0 = n0R * inv;
    gNR1 = n1R * inv;
    gD0 = d0.z > 0.0 ? vec4((d0.xy - C) * inv, d0.z * inv, max(d0.w * inv, 1e-3)) : vec4(0.0);
    gD1 = d1.z > 0.0 ? vec4((d1.xy - C) * inv, d1.z * inv, max(d1.w * inv, 1e-3)) : vec4(0.0);
    gD2 = d2.z > 0.0 ? vec4((d2.xy - C) * inv, d2.z * inv, max(d2.w * inv, 1e-3)) : vec4(0.0);
    // the outline swells up to 3 px round the music on a kick (and dips as it wobbles back)
    gKick = vec3((swell.x - C.x) * inv, max(swell.y, 1.0) * inv, mode < 0.5 ? 3.0 * swell.z * inv : 0.0);
    float kx = (px.x - swell.x) / max(swell.y, 1.0);
    float bell = mode < 0.5 ? exp(-kx * kx) : 0.0;
    float bulge = swell.z * bell;              // signed: overshoots back
    float flash = swell.w * bell;
    vec3 kc = mix(glint.rgb, vec3(1.0), 0.35 * flash);

    // what this canvas draws: the island's own edge and its bridges (mode 0), the merged card
    // minus the island (mode 1)
    float mine = selfShape(local);
    float cov;
    if (mode < 0.5) {
        cov = clamp(0.5 - neigh(local, isleShape(local)) * devPx, 0.0, 1.0);
        // each canvas draws its own side of the line where the two islands are as near; the one
        // underneath a little past it, the one over it fading in (engine.ts `cover`)
        float fade = 4.0 * inv;
        if (gK0 > 0.0) {
            float s = mine - box(local, gN0, gNR0);
            cov *= near.z > 0.5 ? step(s, fade + 2.0 / devPx) : smoothstep(fade, -fade, s);
        }
        if (gK1 > 0.0) {
            float s = mine - box(local, gN1, gNR1);
            cov *= near.w > 0.5 ? step(s, fade + 2.0 / devPx) : smoothstep(fade, -fade, s);
        }
    } else {
        cov = max(clamp(0.5 - mine * devPx, 0.0, 1.0) - clamp(0.5 - isleShape(local) * devPx, 0.0, 1.0), 0.0);
    }
    // the card's shadow: soft, 14 px below the shape and tucked 8 px in, on what lies outside it
    float shade = 0.0;
    if (mode > 0.5) shade = 0.5 * shadow * (1.0 - smoothstep(-22.0, 8.0, selfShape(local - vec2(0.0, 14.0 * inv)) * unit))
        * (1.0 - clamp(0.5 - mine * devPx, 0.0, 1.0));
    // the kick's bloom, just outside the rim round the music
    if (cov <= 0.0 && flash > 0.002) {
        float out_ = max(neigh(local, isleShape(local)) * unit, 0.0);
        float b = 0.22 * flash * exp(-out_ / 5.0);
        fragColor = vec4(kc * b, b) * qt_Opacity;
        return;
    }
    if (cov <= 0.0 && shade <= 0.0) { fragColor = vec4(0.0); return; }
    if (cov <= 0.0) { fragColor = vec4(0.0, 0.0, 0.0, shade) * qt_Opacity; return; }

    // the bevel's height field and the normal from its finite differences
    float bevel = 50.4;                            // lerp(0.42 * 120, 62, 0) design units
    float dist = neigh(local, mine);
    float e = 1.25;
    float sx = neigh(local + vec2(e, 0.0), selfShape(local + vec2(e, 0.0)));
    float sy = neigh(local + vec2(0.0, e), selfShape(local + vec2(0.0, e)));
    float h = bump(dist, bevel);
    vec2 grad = vec2(bump(sx, bevel) - h, bump(sy, bevel) - h) / e;
    vec3 normal = normalize(vec3(-grad * 42.0, 1.0));
    float depth = clamp(1.0 - h, 0.0, 1.0);
    float edge = 1.0 - smoothstep(0.0, bevel * 0.35, -dist);
    // the kick steepens the bevel round the music
    normal = normalize(vec3(-grad * 42.0 * (1.0 + 0.9 * bulge), 1.0));
    vec2 dir = normalize(vec2(sx - dist, sy - dist) + 1e-6);
    float ny = local.y / gI.w;
    float nx = local.x / gI.z;

    vec3 glass;
    float alpha = 1.0;
    if (mode < 0.5) {
        // refraction: bend inwards at the rim (refract 44), colours split by 0.12 * 0.35, a mip
        // blur from 0.35 in the middle to 2.2 at the rim (levels are in device px: shifted by
        // the reference's 2.27 device px per design unit)
        vec2 bend = -dir * 44.0 * pow(edge, 1.6) * unit * (1.0 + 1.3 * bulge);
        // the bulge magnifies: look up nearer its centre
        bend += (vec2(swell.x, C.y) - px) * 0.12 * bulge;
        float split = 0.12 * 0.35;
        float lod = max(mix(0.35, 2.2, pow(edge, 1.3)) + log2(max(devPx / 2.27, 1e-3)), 0.0);
        glass = vec3(behind(px + bend * (1.0 + split), lod).r, behind(px + bend, lod).g, behind(px + bend * (1.0 - split), lod).b);
        glass = max(mix(vec3(dot(glass, luma)), glass, vivid), 0.0);
    } else {
        glass = fill.rgb;
        alpha = fill.a;
    }

    // top reflection
    float top = (1.0 - smoothstep(-0.05, 0.75, ny)) * (1.0 - nx * 0.12) * 0.3 * 0.6 + 0.02;
    glass *= dim(1.0 - vec3(1.0, 1.0, 0.72) * top);

    // the tint over clear glass, and the card's frost pooling in the island where it hangs
    if (mode < 0.5) {
        glass = mix(glass, tint.rgb, tint.a);
        if (gB.w > 0.005 && join > 0.0) {
            float pool = join * (1.0 - smoothstep(0.0, 120.0, box(local, gB, gBR)));
            glass = mix(glass, fill.rgb, pool);
            alpha = mix(1.0, fill.a, pool);
        }
    }

    // inner shading: just inside the rim, a wide band on the left, a deep ring
    float up = clamp(-dir.y, 0.0, 1.0);
    float right = clamp(dir.x, 0.0, 1.0);
    float left = clamp(-dir.x, 0.0, 1.0);
    float down = clamp(dir.y, 0.0, 1.0);
    float inner = 0.1;
    float innerBand = smoothstep(bevel * -0.19, bevel * -0.024, dist);
    glass *= dim(1.0 - innerBand * (up + left * 0.6 + right * 0.3 + down * 0.15) * inner * 2.2);
    float deepBand = smoothstep(bevel * -0.73, bevel * -0.13, dist);
    glass *= dim(1.0 - deepBand * left * inner * 2.0);
    float hx = (dist + bevel * 0.45) / (bevel * 0.26);
    float ring = exp(-hx * hx);
    glass *= dim(1.0 - ring * (right * 0.9 + up * 0.5 + left * 0.4 + down * 0.3) * inner * 1.5);

    // rim light line + fresnel (studio profile: lit from the right and below, the far side dimmer)
    float fresnel = pow(clamp(1.0 - normal.z, 0.0, 1.0), 6.0);
    float rimW = max(1.1 / devPx, 1.0);
    float rimLine = 1.0 - smoothstep(0.0, rimW * 1.6, abs(dist + rimW * 1.8));
    float fall = exp(-(local.y / 30.0) * (local.y / 30.0));
    float studio = right * right * fall * 0.9 + down * down * 0.2 + left * left * 0.55;
    vec3 rimCol = mix(vec3(1.0), vec3(0.6), left * 0.85);
    vec3 lit = rimCol * (rimLine * studio * 0.55 + fresnel * right * 0.02);
    // the kick's light: the whole rim round the bulge, a sheen off the steepened bevel, white-hot
    // at its peak
    // brightest where the glass is lit already (studio: right and below), mostly as a soft sheen
    // inside the bevel rather than a line round it
    float sheen = smoothstep(bevel * -0.45, bevel * -0.03, dist) * (1.0 - smoothstep(bevel * -0.03, 0.0, dist));
    lit += kc * flash * (rimLine * (0.25 + 0.9 * studio) + sheen * (0.12 + 0.3 * studio) + fresnel * 0.25);

    // caustic: warm light gathering inside the bottom edge
    lit += vec3(1.0, 0.92, 0.86) * smoothstep(0.72, 0.98, depth) * down * 0.08;
    lit += kc * smoothstep(0.6, 0.98, depth) * down * 0.3 * flash;

    // premultiplied: the fill at its alpha, the light on top of it (it makes the pixel more opaque)
    vec3 rgb = clamp(glass, 0.0, 1.0) * alpha + lit;
    float a = alpha + (1.0 - alpha) * clamp(max(lit.r, max(lit.g, lit.b)), 0.0, 1.0);
    vec4 col = vec4(min(rgb, vec3(a)), a) * cov;
    fragColor = (col + (1.0 - col.a) * vec4(0.0, 0.0, 0.0, shade)) * qt_Opacity;
}
