.pragma library
// The kit's control physics (controls/glass/physics.ts, draw.ts), after Liquid Glass UI
// (github.com/bilalgursen/liquid-glass, MIT). Lengths are design units.

// Damped spring toward target (omega = speed, zeta = damping ratio, 1 = critical). Moves s in
// place and says whether it is still moving.
function step(s, target, omega, zeta, dt) {
    const d = s.x - target
    if (zeta > 0.9995) {
        const b = s.v + omega * d
        const e = Math.exp(-omega * dt)
        s.x = target + (d + b * dt) * e
        s.v = (s.v - omega * b * dt) * e
    } else {
        const wd = omega * Math.sqrt(1 - zeta * zeta)
        const b = (s.v + zeta * omega * d) / wd
        const e = Math.exp(-zeta * omega * dt)
        const c = Math.cos(wd * dt), n = Math.sin(wd * dt)
        const x = (d * c + b * n) * e
        s.x = target + x
        s.v = e * wd * (b * c - d * n) - zeta * omega * x
    }
    const settled = Math.abs(s.x - target) < 5e-4 * Math.max(1, Math.abs(target)) && Math.abs(s.v) < 0.005
    if (settled) { s.x = target; s.v = 0 }
    return !settled
}

function lerp(a, b, t) { return a + (b - a) * t }
function sat(v) { return Math.max(0, Math.min(1, v)) }

var sliderOptics = {
    refraction: 37, restRefraction: 6, bevelWidth: 62, cornerRadius: 126, magnification: 0,
    dispersion: 0.12, blurCenter: 0.35, blurEdge: 2.2, frostBlur: 4, rimIntensity: 0.55,
    topReflection: 0.3, innerShading: 0.1, causticStrength: 0.08,
    shadowOpacity: 0.12, shadowSoftness: 34, shadowOffset: 22
}

// The slider's optics are for a lens 120 units tall; scale the spatial ones to another height.
function scaleOptics(o, k) {
    return Object.assign({}, o, {
        refraction: o.refraction * k, restRefraction: o.restRefraction * k, bevelWidth: o.bevelWidth * k,
        shadowSoftness: o.shadowSoftness * k, shadowOffset: o.shadowOffset * k
    })
}

// Morph from the small frosted resting pill to the big clear lens; press may overshoot 0..1
// with its spring.
function pressedLens(press, rest, lens, frostAtRest, o) {
    const p = Math.max(-0.12, Math.min(1.15, press))
    const pc = sat(press)
    const hx = lerp(rest.w / 2, lens.w / 2, p)
    const hy = lerp(rest.h / 2, lens.h / 2, p)
    const frost = frostAtRest * (1 - pc)
    const clear = 1 - frost
    return {
        hx, hy,
        radius: Math.min(lerp(rest.h / 2, o.cornerRadius, pc), Math.min(hx, hy) - 1),
        bevel: Math.max(lerp(rest.h * 0.42, o.bevelWidth, pc), 2),
        refract: lerp(o.restRefraction, o.refraction, pc) * lerp(0.06, 1, clear),
        mag: o.magnification * pc,
        disp: o.dispersion * clear,
        blurC: lerp(o.blurCenter, o.frostBlur, frost),
        blurE: lerp(o.blurEdge, o.frostBlur, frost),
        frost,
        rim: o.rimIntensity * lerp(0.04, 1, clear),
        caustic: o.causticStrength * clear,
        inner: o.innerShading * clear,
        topRefl: o.topReflection * clear,
        shOp: o.shadowOpacity * lerp(0.55, 1, pc) * clear,
        shSoft: o.shadowSoftness * lerp(0.6, 1, pc),
        shOff: o.shadowOffset * lerp(0.5, 1, pc),
        x: 0, y: 0, stretchX: 1, stretchY: 1, shiftX: 0
    }
}
