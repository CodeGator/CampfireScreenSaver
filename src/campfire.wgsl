struct Uniforms {
    res: vec2f,
    time: f32,
    // Shared by all the screens, so that they show the same water.
    world: f32,
    fade: f32,
    // How fast the fire moves; 1 is as designed.
    pace: f32,
    // Where this screen's centre is from the main one's, in main screen heights, y up.
    offset: vec2f,
    // This screen's height relative to the main one's.
    scale: f32,
    // How thickly the embers fly.
    embers: f32,
    // Seconds from one pair of eyes to the next; 0 for none.
    eyes_every: f32,
    // How much smoke; 1 is as designed.
    smoke: f32,
}

@group(0) @binding(0) var<uniform> u: Uniforms;

@vertex
fn vs(@builtin(vertex_index) i: u32) -> @builtin(position) vec4f {
    let uv = vec2f(f32((i << 1u) & 2u), f32(i & 2u));
    return vec4f(uv * 2.0 - 1.0, 0.0, 1.0);
}

fn hash(n: f32) -> f32 {
    var x = bitcast<u32>(n + 1.5);
    x = (x ^ (x >> 16u)) * 0x45d9f3bu;
    x = (x ^ (x >> 16u)) * 0x45d9f3bu;
    x = x ^ (x >> 16u);
    return f32(x >> 8u) / 16777216.0;
}

fn hash2(a: f32, b: f32) -> f32 {
    return hash(a + hash(b) * 4099.0);
}

// Smooth 1D value noise.
fn noise(x: f32) -> f32 {
    let i = floor(x);
    let f = x - i;
    return mix(hash(i), hash(i + 1.0), f * f * (3.0 - 2.0 * f));
}

// World units: main screen heights from the main screen's centre. The fire sits
// low on the main screen; sparks and smoke carry on up to a monitor above.

fn noise2(p: vec2f) -> f32 {
    let i = floor(p);
    let f = smoothstep(vec2f(0.0), vec2f(1.0), p - i);
    return mix(mix(hash2(i.x, i.y), hash2(i.x + 1.0, i.y), f.x),
               mix(hash2(i.x, i.y + 1.0), hash2(i.x + 1.0, i.y + 1.0), f.x), f.y);
}

fn fbm(p: vec2f) -> f32 {
    return noise2(p) * 0.5 + noise2(p * 2.1 + 17.0) * 0.27 + noise2(p * 4.3 + 41.0) * 0.15 + noise2(p * 8.9 + 7.0) * 0.08;
}

fn flicker() -> f32 {
    let t = u.time * u.pace;
    return 0.78 + 0.26 * noise(t * 3.1) + 0.14 * noise(t * 8.7 + 20.0);
}

// Black body colours, from a dull red to nearly white.
fn heat(x: f32) -> vec3f {
    var c = vec3f(0.55, 0.04, 0.005) * smoothstep(0.02, 0.30, x);
    c = mix(c, vec3f(0.98, 0.30, 0.02), smoothstep(0.24, 0.52, x));
    c = mix(c, vec3f(1.0, 0.66, 0.10), smoothstep(0.50, 0.76, x));
    return mix(c, vec3f(1.0, 0.93, 0.62), smoothstep(0.76, 1.05, x));
}

// Turbulent flame rising from `q` = 0: a column of noise that is carried upward, torn
// more the higher it goes, and cooled from a white core through yellow and orange to red.
fn flames(q: vec2f) -> vec3f {
    if (abs(q.x) > 0.40 || q.y < -0.06 || q.y > 0.95) {
        return vec3f(0.0);
    }
    let t = u.time * u.pace;
    let y = max(q.y, 0.0);
    // The whole body swells and sags, and leans a little with the draught.
    let surge = 0.80 + 0.30 * noise(t * 1.7) + 0.12 * noise(t * 5.3 + 11.0);
    let top = 0.62 * surge;
    let v = y / top;
    let lean = 0.05 * (noise(t * 0.9 + 3.0) - 0.5) * v * v * 2.0;
    // Eddies that rise faster in the middle than at the edges.
    let rise = t * 1.5;
    let a = fbm(vec2f(q.x * 6.0, q.y * 4.0 - rise));
    let b = fbm(vec2f(q.x * 11.0 + 5.0, q.y * 7.0 - rise * 1.7 + 9.0));
    let c = fbm(vec2f(q.x * 22.0 - 3.0, q.y * 13.0 - rise * 2.4 + 21.0));
    let x = q.x - lean + (a - 0.5) * (0.04 + 0.30 * v) + (b - 0.5) * 0.05 * v;
    // Wide at the coals, a tapering tongue above.
    let width = 0.215 * pow(max(1.0 - v, 0.0), 0.75) + 0.012;
    let core = 1.0 - abs(x) / width;
    // Ragged edges and holes that open up with height: the licks.
    let rag = (b * 0.6 + c * 0.4) - 0.5;
    let heat_here = core * (1.15 - 0.55 * v) + rag * (0.35 + 1.5 * v) - v * v * 0.45;
    let alpha = smoothstep(0.02, 0.38, heat_here) * smoothstep(-0.07, 0.02, q.y);
    var light = heat(clamp(heat_here, 0.0, 0.95) * (1.0 - 0.25 * v)) * alpha;
    // Loose licks that tear away and climb on their own.
    for (var k = 0.0; k < 3.0; k += 1.0) {
        let life = fract(t * (0.45 + 0.1 * k) + k * 0.37);
        let n = floor(t * (0.45 + 0.1 * k) + k * 0.37);
        let lx = (hash2(n, k + u.world) - 0.5) * 0.20 * (1.0 - 0.4 * life);
        let ly = (0.10 + 0.40 * life) * surge;
        let d = (q - vec2f(lx + lean, ly)) / vec2f(0.022 + 0.014 * (1.0 - life), 0.075 * (1.0 - 0.5 * life));
        let wob = fbm(vec2f(q.x * 20.0 + k * 5.0, q.y * 9.0 - rise * 2.0)) - 0.5;
        let lick = smoothstep(1.0, 0.1, length(d) + wob * 0.6) * (1.0 - life) * smoothstep(0.0, 0.15, life);
        light += heat(0.30 + 0.45 * (1.0 - life)) * lick * 0.8;
    }
    return vec3f(1.0) - exp(-light * 1.6);
}

fn capsule(p: vec2f, a: vec2f, b: vec2f) -> vec2f {
    let ab = b - a;
    let h = clamp(dot(p - a, ab) / dot(ab, ab), 0.0, 1.0);
    return vec2f(length(p - a - ab * h), h);
}

// A charred log with embers creeping in its cracks.
fn log_at(q: vec2f, a: vec2f, b: vec2f, r: f32, col: vec3f, k: f32) -> vec3f {
    let d = capsule(q, a, b);
    let px = u.scale / u.res.y;
    if (d.x > r + px) {
        return col;
    }
    let dir = normalize(b - a);
    let l = vec2f(dot(q - a, dir), dot(q - a, vec2f(-dir.y, dir.x)));
    let bark = fbm(vec2f(l.x * 45.0 + k, l.y * 150.0));
    let crack = fbm(vec2f(l.x * 26.0 + k * 3.0, l.y * 60.0));
    let breathe = 0.6 + 0.5 * noise2(vec2f(l.x * 20.0 + u.time * 0.7 + k, u.time * 0.45));
    // Hottest in the middle of the fire and along the undersides.
    let hot = exp(-pow(q.x / 0.17, 2.0)) * (0.55 + 0.45 * smoothstep(0.6, -0.8, l.y / r));
    var wood = vec3f(0.052, 0.028, 0.018) * (0.35 + 1.3 * bark);
    wood += vec3f(0.55, 0.20, 0.04) * pow(clamp(d.x / r, 0.0, 1.0), 4.0) * hot * 0.45 * flicker();
    wood += heat(0.45) * smoothstep(0.55, 0.70, crack) * hot * breathe;
    // The flames light the upper side, and the bark is ridged along the length.
    let along = capsule(q, a, b);
    let up = (q.y - (a.y + (b.y - a.y) * along.y)) / r;
    wood *= 0.7 + 0.6 * noise2(vec2f(l.x * 14.0 + k, l.y * 220.0));
    wood += vec3f(0.50, 0.17, 0.035) * smoothstep(-0.1, 1.0, up) * hot * flicker() * 0.32;
    return mix(col, wood, smoothstep(px, -px, d.x - r * (0.92 + 0.16 * noise2(vec2f(l.x * 40.0, k)))));
}

fn stone(q: vec2f, at: vec2f, size: f32, col: vec3f, k: f32) -> vec3f {
    let e = (q - at) / vec2f(size, size * 0.62);
    let d = (length(e) - 1.0 + 0.22 * (noise2(e * 2.3 + k * 9.0) - 0.5)) * size * 0.62;
    let px = u.scale / u.res.y;
    if (d > px) {
        return col;
    }
    // Lit on the face turned to the fire.
    let toward = normalize(vec2f(-at.x, 0.14));
    let lit = pow(clamp(dot(normalize(e + vec2f(0.0, 0.001)), toward) * 0.5 + 0.5, 0.0, 1.0), 3.0);
    let grain = 0.6 + 0.8 * fbm(q * 90.0 + k);
    let top = smoothstep(0.0, 1.0, e.y);
    let speck = 0.75 + 0.5 * smoothstep(0.55, 0.8, noise2(q * 260.0 + k));
    let rock = vec3f(0.020, 0.016, 0.015) + vec3f(0.34, 0.13, 0.035) * (lit + 0.35 * top) * flicker() * exp(-abs(at.x) * 1.4);
    // Soot where the stone meets the ground.
    let sooted = 1.0 - 0.6 * smoothstep(-0.2, -0.95, e.y);
    return mix(col, rock * grain * speck * sooted, smoothstep(px, -px, d));
}

// Embers in sheets that rise at different speeds, one to a cell, so a pixel
// only ever has to look at a handful however many are in the air.
fn sparks(w: vec2f, base: vec2f) -> vec3f {
    var light = vec3f(0.0);
    let high = w.y - base.y;
    if (high < 0.0 || abs(w.x - base.x) > 0.85) {
        return light;
    }
    let t = u.time * u.pace;
    let cells = vec2f(0.046, 0.074);
    for (var l = 0.0; l < 8.0; l += 1.0) {
        let speed = 0.085 + 0.027 * l;
        // The draught twists more the higher they get.
        let sway = high * (0.050 * sin(high * 8.0 - t * (1.1 + 0.13 * l) + l * 2.3)
                         + 0.022 * sin(high * 19.0 + t * 0.9 + l * 4.1));
        let g = vec2f(w.x - base.x - sway, high - speed * t) / cells + vec2f(0.37, 0.61) * l;
        let cell = floor(g);
        let h = hash2(cell.x + l * 71.0, cell.y + u.world);
        // Thick over the flames, thinning out to the sides.
        let x = (cell.x + 0.5 - 0.37 * l) * cells.x;
        let crowd = u.embers * exp(-pow(x / (0.085 + 0.13 * high), 2.0));
        if (h >= crowd) {
            continue;
        }
        // Each burns out at its own height; a few climb a very long way.
        let die = 0.16 + 1.9 * pow(hash(h * 913.0), 2.2);
        if (high > die) {
            continue;
        }
        let fade = 1.0 - high / die;
        let jig = vec2f(sin(t * (2.0 + 3.0 * hash(h * 31.0)) + h * 80.0), cos(t * 2.3 + h * 50.0)) * 0.10;
        let at = vec2f(0.3 + 0.4 * hash(h * 517.0), 0.3 + 0.4 * hash(h * 239.0)) + jig;
        let rank = hash(h * 667.0);
        // Streaked by their climb; the hot young ones the most.
        let d = length((fract(g) - at) * cells * vec2f(1.0, 0.45 + 0.2 * (1.0 - fade)));
        let size = 0.0009 + 0.0014 * rank * rank;
        let wink = 0.7 + 0.3 * sin(t * 13.0 + h * 700.0);
        light += heat(0.35 + 0.55 * fade) * (smoothstep(size * 1.6, size * 0.2, d) * (0.5 + 0.9 * rank) + (0.05 + 0.25 * rank * rank) * smoothstep(0.012, 0.0, d))
               * sqrt(fade) * wink * smoothstep(0.08, 0.22, high) * smoothstep(crowd, crowd * 0.8, h) * 1.6;
    }
    return light;
}

// One rank of trunks standing round the clearing. `depth` 0 is the farthest.
fn trunks(w: vec2f, base: vec2f, col: vec3f, depth: f32) -> vec3f {
    let spacing = array<f32, 3>(0.105, 0.235, 0.500);
    let gap = spacing[u32(depth)];
    // The wood slides by very slowly, nearer ranks a little faster.
    let x = w.x + 0.05 * sin(u.time / 170.0) * (1.0 + depth * 0.6);
    let foot = base.y + 0.055 - depth * 0.085;
    if (w.y < foot - 0.03) {
        return col;
    }
    let px = u.scale / u.res.y;
    var wood = 0.0;
    var edge = 0.0;
    var across = 0.0;
    var at_id = 0.0;
    for (var j = -1.0; j <= 1.0; j += 1.0) {
        let c = floor(x / gap) + j;
        let h = hash2(c + depth * 37.0, u.world + 3.0);
        let at = (c + 0.2 + 0.6 * hash(h * 431.0)) * gap;
        // The fire has its clearing.
        if (h < 0.10 || (depth > 0.5 && abs(at) < 0.18 + 0.16 * depth)) {
            continue;
        }
        let rise = w.y - foot;
        let lean = (hash(h * 977.0) - 0.5) * 0.12;
        let bend = 0.012 * (noise(w.y * 3.0 + h * 90.0) - 0.5) * (1.0 + depth);
        let thick = gap * (0.15 + 0.10 * hash(h * 613.0));
        let half = thick * (1.0 - 0.22 * clamp(rise, 0.0, 1.8) / 1.8 + 0.7 * exp(-max(rise, 0.0) * 28.0));
        let off = x - at - lean * rise - bend;
        let cover = smoothstep(px, -px, abs(off) - half);
        if (cover > wood) {
            wood = cover;
            across = off / half;
            at_id = h * 50.0;
            // Which side faces the fire.
            edge = clamp(-across * sign(at), 0.0, 1.0);
        }
        // A few boughs reach out, climbing.
        for (var k = 0.0; k < 4.0; k += 1.0) {
            let n = hash(h * 89.0 + k * 17.0);
            let start = vec2f(0.0, 0.17 + k * 0.36 + 0.2 * n);
            let way = select(-1.0, 1.0, hash(n * 53.0) > 0.5);
            let tip = start + vec2f(way * gap * (0.30 + 0.45 * n), 0.06 + 0.12 * hash(n * 71.0));
            let q = vec2f(x - at - lean * rise, rise);
            let ab = tip - start;
            let along = clamp(dot(q - start, ab) / dot(ab, ab), 0.0, 1.0);
            let sag = vec2f(0.0, 0.025 * along * (1.0 - along) * 4.0);
            let d = length(q - start - ab * along + sag) - thick * 0.34 * (1.0 - 0.85 * along);
            wood = max(wood, smoothstep(px, -px, d));
        }
    }
    if (wood <= 0.0) {
        return col;
    }
    let shades = array<vec3f, 3>(vec3f(0.016, 0.022, 0.040), vec3f(0.008, 0.011, 0.021), vec3f(0.0030, 0.0035, 0.0055));
    var bark = shades[u32(depth)];
    // Firelight catches the near sides, most on the nearer trunks.
    let reach = exp(-length((w - base) * vec2f(1.0, 0.8)) * 1.9) * flicker() * 1.4;
    // Long ridges of bark, running up the trunk, with the odd crack across.
    let ridge = noise2(vec2f(across * 7.0 + depth * 9.0 + at_id, w.y * 2.2))
              * (0.6 + 0.4 * noise2(vec2f(across * 19.0 + at_id, w.y * 9.0)));
    let grain = 0.25 + 1.5 * ridge;
    bark *= 0.55 + 0.9 * ridge;
    bark += vec3f(0.23, 0.080, 0.020) * reach * pow(edge, 1.6) * grain * (0.35 + 0.35 * depth);
    // Cold moonlight on the side away from the fire, and mist hanging low in the clearing.
    bark += vec3f(0.006, 0.012, 0.026) * (1.0 - edge) * grain * (1.0 - 0.35 * depth);
    let mist = exp(-max(w.y - foot, 0.0) * 5.0) * (1.0 - 0.4 * depth);
    bark = mix(bark, vec3f(0.020, 0.028, 0.050), mist * 0.35);
    // Roots sink unevenly into the leaf litter.
    let rooted = smoothstep(-0.030, 0.022, w.y - foot + 0.020 * (noise2(vec2f(x * 45.0, depth)) - 0.5));
    return mix(col, bark, wood * rooted);
}

// Ferns and brush along the edge of the clearing.
fn brush_top(x: f32, base: vec2f) -> f32 {
    let clear = smoothstep(0.16, 0.50, abs(x - base.x));
    return base.y + 0.040 + (0.040 + 0.150 * noise(x * 6.0 + 3.0)) * (0.45 + 0.55 * clear)
         + 0.040 * noise(x * 27.0) * clear + 0.015 * noise(x * 70.0);
}

fn underbrush(w: vec2f, base: vec2f, col: vec3f) -> vec3f {
    let top = brush_top(w.x, base);
    let foot = base.y - 0.030 - 0.07 * smoothstep(0.2, 0.7, abs(w.x - base.x));
    if (w.y > top + 0.035 || w.y < foot - 0.03) {
        return col;
    }
    let sway = 0.004 * sin(u.time * 0.6 + w.x * 9.0);
    let leaves = noise2(vec2f((w.x + sway) * 120.0, w.y * 150.0)) * 0.6 + noise2(vec2f((w.x + sway) * 57.0, w.y * 70.0)) * 0.4;
    let cover = smoothstep(0.0, 0.012, top - w.y + (leaves - 0.62) * 0.07)
              * smoothstep(-0.012, 0.012, w.y - foot + (leaves - 0.5) * 0.04);
    let lit = exp(-abs(w.x - base.x) * 3.4) * flicker();
    let leaf = vec3f(0.0022, 0.0042, 0.0040) + vec3f(0.070, 0.038, 0.008) * lit * smoothstep(0.45, 0.85, leaves);
    return mix(col, leaf, cover);
}

// Something out there is watching.
fn eyes(w: vec2f, base: vec2f) -> vec3f {
    let every = u.eyes_every;
    if (every <= 0.0) {
        return vec3f(0.0);
    }
    let slot = floor((u.time + 9.0) / every);
    let n = slot * 7.7 + u.world;
    let since = u.time + 9.0 - slot * every - hash(n * 1.3) * (every - 6.0) - 1.0;
    let stay = 3.0 + 2.0 * hash(n * 2.9);
    if (since < 0.0 || since > stay) {
        return vec3f(0.0);
    }
    let aspect = u.res.x / u.res.y;
    let side = select(-1.0, 1.0, hash(n * 4.7) > 0.5);
    let reach = 0.36 + (aspect * 0.5 - 0.50) * hash(n * 6.1);
    // Which way is clear of every trunk is only worked out near the eyes' height.
    let lift = 0.012 + 0.016 * hash(n * 8.3);
    if (abs(w.y - base.y - 0.10) > 0.16) {
        return vec3f(0.0);
    }
    // Look for a gap between the trunks, sliding outwards from the first try.
    var x = base.x + side * reach;
    var found = false;
    for (var i = 0.0; i < 12.0; i += 1.0) {
        let tx = base.x + side * (reach + 0.03 * i);
        let top = brush_top(tx, base) - lift;
        var seen = 0.0;
        for (var r = 0.0; r < 3.0; r += 1.0) {
            let probe = trunks(vec2f(tx + 0.012, top), base, vec3f(1.0), r).x
                      * trunks(vec2f(tx - 0.012, top), base, vec3f(1.0), r).x
                      * trunks(vec2f(tx, top), base, vec3f(1.0), r).x;
            seen = max(seen, 1.0 - probe);
        }
        if (seen < 0.05) {
            x = tx;
            found = true;
            break;
        }
    }
    if (!found) {
        return vec3f(0.0);
    }
    // Tucked in at the top of the brush.
    let at = vec2f(x, brush_top(x, base) - lift);
    var d = w - at;
    if (abs(d.x) > 0.06 || abs(d.y) > 0.05) {
        return vec3f(0.0);
    }
    // They open, blink once or twice, and are gone.
    var open = smoothstep(0.0, 0.5, since) * smoothstep(stay, stay - 0.15, since);
    open *= 1.0 - exp(-pow((since - stay * 0.6) / 0.07, 2.0));
    let gap = 0.0125 + 0.004 * hash(n * 9.9);
    // Slanted down towards the middle, which is what makes them unfriendly.
    let inward = -sign(d.x);
    var e = vec2f(abs(d.x) - gap, d.y);
    e.y += e.x * 0.45;
    let px = u.scale / u.res.y;
    let lid = 0.0046 * open * max(0.0, 1.0 - pow(e.x / 0.0085, 2.0));
    let shape = smoothstep(px, -px, abs(e.y) - lid) * step(abs(e.x), 0.0085) * step(0.0002, lid);
    let slit = smoothstep(0.0006, 0.0016, abs(e.x - 0.0 * inward));
    let tint = select(vec3f(1.0, 0.70, 0.08), vec3f(0.50, 1.0, 0.25), hash(n * 3.3) > 0.55);
    // Leaves in front break them up.
    let leaves = 0.45 + 0.55 * smoothstep(0.30, 0.65, noise2(vec2f(w.x * 150.0, w.y * 190.0)));
    return tint * leaves * (shape * (0.25 + 0.75 * slit) + 0.10 * open * exp(-length(e * vec2f(1.0, 1.6)) * 160.0));
}

fn scene(p: vec2f) -> vec3f {
    let aspect = u.res.x / u.res.y;
    let w = (p - vec2f(aspect * 0.5, 0.5)) * u.scale + u.offset;
    let t = u.time;
    // The whole hearth creeps from side to side so nothing sits still for long.
    let base = vec2f(0.12 * sin(t / 143.0), -0.23 + 0.008 * sin(t / 59.0));
    // How big the hearth looks: smaller is further off.
    let hearth = base - vec2f(0.0, 0.10);
    let q = (w - hearth) / 0.58;
    let f = flicker();

    var col = mix(vec3f(0.030, 0.043, 0.084), vec3f(0.011, 0.019, 0.050), smoothstep(-0.2, 1.0, w.y));
    let g = (w + vec2f(t * 0.001, 0.0)) * 75.0;
    let cell = floor(g);
    let h = hash2(cell.x, cell.y + u.world);
    if (h > 0.93) {
        let c = 0.25 + 0.5 * vec2f(hash(h * 991.0), hash(h * 577.0));
        col += vec3f(0.55, 0.62, 0.8) * smoothstep(0.08 + 0.14 * pow(hash(h * 313.0), 3.0), 0.02, length(fract(g) - c))
             * (0.7 + 0.3 * sin(t * (1.0 + hash(h * 71.0)) + h * 900.0)) * smoothstep(-0.05, 0.3, w.y);
    }
    // Firelight hanging in the air and pooled on the ground.
    col += vec3f(0.20, 0.060, 0.012) * f * exp(-length(q * vec2f(1.0, 1.25)) * 3.6)
         + vec3f(0.07, 0.022, 0.005) * f * exp(-length(q * vec2f(0.8, 1.0)) * 1.3);
    if (w.y < base.y + 0.03) {
        let ground = smoothstep(0.012, -0.017, w.y - base.y - 0.007 * noise(w.x * 9.0));
        let dirt = vec3f(0.004, 0.003, 0.003) + vec3f(0.19, 0.070, 0.018) * f * exp(-length(q * vec2f(1.0, 3.2)) * 3.8)
                 * (0.45 + 1.1 * fbm(vec2f(w.x * 40.0, w.y * 130.0)));
        let litter = 0.55 + 0.9 * smoothstep(0.5, 0.8, noise2(vec2f(w.x * 85.0, w.y * 320.0)));
        let ash = exp(-pow(length(q * vec2f(1.0, 2.6)) / 0.30, 2.0));
        let scorch = vec3f(0.030, 0.026, 0.024) * ash * (0.5 + fbm(vec2f(w.x * 90.0, w.y * 300.0)));
        let ring = exp(-pow(length(q * vec2f(1.0, 2.6) - vec2f(0.0, -0.10)) - 0.40, 2.0) * 90.0);
        col = mix(col, (dirt * litter + scorch) * (1.0 - 0.5 * ring), ground);
    }

    col = trunks(w, base, col, 0.0);
    col = trunks(w, base, col, 1.0);
    col = underbrush(w, base, col);
    // In the brush, behind the nearest trunks.
    col += eyes(w, base);
    col = trunks(w, base, col, 2.0);

    // Smoke, lit orange near the fire and fading as it climbs.
    if (q.y > 0.2 && abs(q.x) < 0.6 + q.y * 0.3) {
        let drift = q.x + 0.10 * (noise2(vec2f(q.y * 2.4 - t * 0.22, 4.0)) - 0.5) * q.y * 3.0;
        let puff = fbm(vec2f(drift * 9.0, q.y * 5.0 - t * 0.55));
        let column = exp(-pow(drift / (0.07 + 0.16 * q.y), 2.0));
        col += mix(vec3f(0.11, 0.050, 0.028), vec3f(0.024, 0.026, 0.038), smoothstep(0.2, 0.9, q.y))
             * column * smoothstep(0.30, 0.70, puff) * smoothstep(0.12, 0.35, q.y) * exp(-q.y * 0.7) * u.smoke * 2.6;
    }

    if (abs(q.x) < 0.45 && q.y > -0.18 && q.y < 0.72) {
        // Back of the stone ring, then logs, embers, flames and the front stones.
        for (var i = -4.0; i <= 4.0; i += 1.0) {
            col = stone(q, vec2f(i * 0.078, 0.004 - 0.0016 * i * i + 0.01), 0.040 + 0.012 * hash(i + 30.0), col, i + 3.0);
        }
        col = log_at(q, vec2f(-0.21, 0.000), vec2f(0.12, 0.085), 0.027, col, 1.0);
        col = log_at(q, vec2f(0.22, -0.006), vec2f(-0.10, 0.100), 0.025, col, 5.0);
        let bed = length(q * vec2f(1.0, 3.4) + vec2f(0.0, 0.05));
        let coals = fbm(vec2f(q.x * 60.0, q.y * 110.0) + vec2f(0.0, t * 0.12));
        let glowing = 0.55 + 0.6 * noise2(q * 40.0 + vec2f(t * 0.5, -t * 0.3));
        col = mix(col, heat(0.62 * smoothstep(0.40, 0.80, coals) * glowing * (1.0 - bed * 3.0)) + vec3f(0.02, 0.006, 0.002), smoothstep(0.22, 0.12, bed));
        // Thinner low down, so the logs show through the fire.
        let fire = flames(q - vec2f(0.0, 0.028));
        col = col * (1.0 - 0.35 * fire.r) + fire * (0.55 + 0.45 * smoothstep(0.02, 0.17, q.y));
        col = log_at(q, vec2f(-0.19, -0.040), vec2f(0.16, -0.012), 0.028, col, 9.0);
        col = log_at(q, vec2f(0.20, -0.052), vec2f(0.03, 0.006), 0.022, col, 13.0);
        for (var i = -4.0; i <= 4.0; i += 1.0) {
            let x = i * 0.084 + 0.012 * (hash(i + 7.0) - 0.5);
            col = stone(q, vec2f(x, -0.092 + 0.0036 * i * i), 0.047 + 0.014 * hash(i + 50.0), col, i + 20.0);
        }
    }
    return col + sparks(hearth + (w - hearth) / 0.66, hearth);
}

// p: y runs 0 (bottom) to 1 (top), x runs 0 to the aspect ratio.
@fragment
fn fs(@builtin(position) pos: vec4f) -> @location(0) vec4f {
    let p = vec2f(pos.x, u.res.y - pos.y) / u.res.y;
    var col = scene(p);
    col += (fract(52.9829189 * fract(dot(pos.xy, vec2f(0.06711056, 0.00583715)))) - 0.5) / 255.0;
    return vec4f(col * u.fade, 1.0);
}
