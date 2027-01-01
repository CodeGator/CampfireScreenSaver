struct Uniforms {
    res: vec2f,
    time: f32,
    // Picked when the screen saver starts; the scene is made from it.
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

// World units are screen heights from the screen's centre, y up. Everything is drawn flat, in
// hard edged shapes of one colour, and each pixel is sampled four times to smooth the edges.

// Smooth noise along a line.
fn noise(x: f32) -> f32 {
    let i = floor(x);
    let f = x - i;
    return mix(hash(i), hash(i + 1.0), f * f * (3.0 - 2.0 * f));
}

fn clock() -> f32 {
    return u.time * u.pace;
}

fn flicker() -> f32 {
    let t = clock();
    return 0.86 + 0.18 * noise(t * 5.1) + 0.10 * noise(t * 11.3 + 20.0);
}

// Half the screen's width.
fn half_width() -> f32 {
    return 0.5 * u.res.x / u.res.y;
}

// The distance to a stick with rounded ends.
fn capsule(p: vec2f, a: vec2f, b: vec2f) -> f32 {
    let ab = b - a;
    return length(p - a - ab * clamp(dot(p - a, ab) / dot(ab, ab), 0.0, 1.0));
}

// Whether a point is inside a triangle, whichever way round its corners go.
fn triangle(p: vec2f, a: vec2f, b: vec2f, c: vec2f) -> bool {
    let d1 = (p.x - b.x) * (a.y - b.y) - (a.x - b.x) * (p.y - b.y);
    let d2 = (p.x - c.x) * (b.y - c.y) - (b.x - c.x) * (p.y - c.y);
    let d3 = (p.x - a.x) * (c.y - a.y) - (c.x - a.x) * (p.y - a.y);
    return !((d1 < 0.0 || d2 < 0.0 || d3 < 0.0) && (d1 > 0.0 || d2 > 0.0 || d3 > 0.0));
}

// ----- what differs from one scene to the next -----

// How long each scene stands before another takes its place, and how long the change takes.
const SCENE_SECONDS: f32 = 300.0;
const CHANGE_SECONDS: f32 = 2.0;

var<private> deal: f32;
var<private> fire_place: vec2f;
// -1 for the tent to the left of the fire, 1 for the right.
var<private> tent_side: f32;
var<private> tent_size: f32;
var<private> tent_away: f32;
var<private> tent_cloth: vec3f;
var<private> moon_place: vec2f;
var<private> moon_size: f32;
var<private> moon_new: f32;
// The colours of the hour: the sky from the horizon up, and the moon.
var<private> sky_low: vec3f;
var<private> sky_mid: vec3f;
var<private> sky_top: vec3f;
var<private> moonlight: vec3f;

// One of this scene's random numbers, from 0 to 1.
fn roll(k: f32) -> f32 {
    return hash2(k, deal);
}

fn arrange() {
    let turn = floor(u.time / SCENE_SECONDS);
    deal = u.world + turn * 1009.0;
    let half = half_width();

    tent_side = select(-1.0, 1.0, roll(1.0) > 0.5);
    tent_size = (0.82 + 0.24 * roll(2.0)) * clamp(half / 0.85, 0.80, 1.0);
    tent_away = 0.035 * roll(3.0);
    // The fire keeps to the other side of the middle, and wanders further on a wide screen.
    let room = max(half - 0.90, 0.0);
    fire_place = vec2f(-tent_side * (0.23 * roll(4.0) - 0.01) + (roll(5.0) - 0.5) * 1.4 * room,
                       -0.365 + 0.040 * roll(6.0));

    var cloths = array<vec3f, 5>(
        vec3f(0.815, 0.350, 0.150), vec3f(0.130, 0.520, 0.500), vec3f(0.850, 0.610, 0.130),
        vec3f(0.250, 0.400, 0.660), vec3f(0.680, 0.160, 0.170));
    tent_cloth = cloths[u32(roll(7.0) * 4.999)];

    moon_place = vec2f((roll(8.0) - 0.5) * min(1.1, half * 1.2), 0.075 + 0.150 * roll(9.0));
    moon_size = 0.115 + 0.095 * roll(10.0);
    moon_new = select(0.0, 1.0, roll(11.0) > 0.68);

    // Coral, blue night, violet, green, gold and crimson. They come round in turn from a start
    // picked for this run, so that a change of scene is always a change of colour.
    var lows = array<vec3f, 6>(
        vec3f(0.905, 0.520, 0.360), vec3f(0.290, 0.470, 0.660), vec3f(0.820, 0.480, 0.620),
        vec3f(0.380, 0.660, 0.560), vec3f(0.985, 0.720, 0.340), vec3f(0.800, 0.270, 0.240));
    var mids = array<vec3f, 6>(
        vec3f(0.790, 0.355, 0.285), vec3f(0.150, 0.265, 0.490), vec3f(0.470, 0.260, 0.540),
        vec3f(0.130, 0.390, 0.420), vec3f(0.860, 0.460, 0.235), vec3f(0.480, 0.120, 0.220));
    var tops = array<vec3f, 6>(
        vec3f(0.520, 0.200, 0.220), vec3f(0.050, 0.085, 0.220), vec3f(0.170, 0.100, 0.330),
        vec3f(0.035, 0.135, 0.215), vec3f(0.430, 0.190, 0.220), vec3f(0.165, 0.045, 0.155));
    var moons = array<vec3f, 6>(
        vec3f(1.000, 0.745, 0.500), vec3f(0.870, 0.925, 1.000), vec3f(1.000, 0.850, 0.810),
        vec3f(0.915, 1.000, 0.850), vec3f(1.000, 0.905, 0.610), vec3f(1.000, 0.660, 0.500));
    let hue = u32((floor(hash(u.world + 57.0) * 6.0) + turn) % 6.0);
    sky_low = lows[hue];
    sky_mid = mids[hue];
    sky_top = tops[hue];
    moonlight = moons[hue];
}

// 1 while a scene stands, dipping to black as one gives way to the next.
fn changing() -> f32 {
    let turn = floor(u.time / SCENE_SECONDS);
    let within = u.time - turn * SCENE_SECONDS;
    var shown = 1.0 - smoothstep(SCENE_SECONDS - CHANGE_SECONDS, SCENE_SECONDS, within);
    if (turn > 0.0) {
        shown *= smoothstep(0.0, CHANGE_SECONDS, within);
    }
    return shown;
}

// ----- the sky -----

// A long flat cloud with rounded ends.
fn cloud(w: vec2f, at: vec2f, long: f32, thick: f32) -> bool {
    return capsule(w, at - vec2f(long, 0.0), at + vec2f(long, 0.0)) < thick;
}

fn sky(w: vec2f) -> vec3f {
    var col = mix(sky_low, sky_mid, smoothstep(-0.10, 0.16, w.y));
    col = mix(col, sky_top, smoothstep(0.14, 0.52, w.y));

    // Stars, mostly high up: dots, and a few with points.
    let g = w / 0.062;
    let cell = floor(g);
    let h = hash2(cell.x, cell.y + deal);
    if (h > 0.86 && w.y > 0.03) {
        let p = (fract(g) - 0.25 - 0.5 * vec2f(hash(h * 991.0), hash(h * 577.0))) * 0.062;
        let wink = 0.75 + 0.25 * sin(u.time * (0.8 + 2.0 * hash(h * 71.0)) + h * 900.0);
        var lit = length(p) < 0.0022 * wink;
        if (h > 0.985) {
            let a = abs(p);
            lit = sqrt(a.x) + sqrt(a.y) < sqrt(0.0105 * wink);
        }
        if (lit) {
            col = mix(col, mix(moonlight, vec3f(1.0), 0.4), smoothstep(0.03, 0.20, w.y));
        }
    }

    // The moon in two rings of its own light, full or, now and then, a crescent.
    let from_moon = (w - moon_place) / moon_size;
    let r = length(from_moon);
    if (r < 1.45) {
        col = mix(col, moonlight, 0.12);
    }
    if (r < 1.22) {
        col = mix(col, moonlight, 0.16);
    }
    if (r < 1.0) {
        if (moon_new < 0.5) {
            col = moonlight;
            if (length(from_moon - vec2f(-0.09, 0.11)) < 0.80) {
                col = mix(moonlight, vec3f(1.0), 0.14);
            }
        } else if (length(from_moon - vec2f(0.42, 0.22)) > 0.86) {
            col = mix(moonlight, vec3f(1.0), 0.14);
        }
    }

    // Clouds across its face, drifting very slowly, and some farther off.
    let slide = 0.05 * sin(u.time * u.pace / 97.0);
    let band = mix(sky_mid, moonlight, 0.28);
    let m = (w - moon_place) * (0.2 / moon_size);
    if (cloud(m, vec2f(-0.14 + slide, -0.050), 0.115, 0.013)
        || cloud(m, vec2f(-0.06 + slide, -0.068), 0.075, 0.012)
        || cloud(m, vec2f(0.15 - slide, 0.062), 0.085, 0.011)
        || cloud(m, vec2f(0.20 - slide, 0.044), 0.120, 0.012)
        || cloud(m, vec2f(0.05 + slide, -0.118), 0.140, 0.009)) {
        col = band;
    }
    let drift = clock() * 0.0025;
    for (var i = 0.0; i < 7.0; i += 1.0) {
        let span = 2.0 * half_width() + 0.8;
        let x = (fract(roll(i + 100.0) + drift * (0.6 + 0.5 * roll(i + 110.0)) / span) - 0.5) * span;
        let y = 0.13 + 0.33 * roll(i + 120.0);
        let long = 0.07 + 0.12 * roll(i + 130.0);
        if (cloud(w, vec2f(x, y), long, 0.012 + 0.008 * roll(i + 140.0))
            || cloud(w, vec2f(x + long * 0.55, y - 0.019), long * 0.70, 0.011)) {
            col = mix(col, mix(sky_top, sky_mid, 0.35) * 0.88, 0.55);
        }
    }
    return col;
}

// ----- the land -----

// A ridge of sharp peaks.
fn ridge(x: f32, wide: f32, seed: f32) -> f32 {
    let a = x / wide + seed;
    let b = x / (wide * 0.37) + seed * 3.0;
    return (1.0 - abs(2.0 * fract(a) - 1.0)) * (0.45 + 0.55 * noise(a * 0.9)) * 0.75
         + (1.0 - abs(2.0 * fract(b) - 1.0)) * 0.25;
}

// A fir seen from the side: tiers of boughs, each drooping at its tips.
fn fir(p: vec2f, tall: f32, wide: f32, tiers: f32) -> bool {
    let f = (p.y + abs(p.x) * 0.60) / tall;
    if (f < 0.0 || f >= 1.0) {
        return false;
    }
    let tier = fract(f * tiers);
    return abs(p.x) < wide * (1.0 - f) * (0.42 + 0.78 * (1.0 - tier));
}

// A rank of firs standing along a line.
fn firs(w: vec2f, foot: f32, gap: f32, tall: f32, seed: f32) -> bool {
    if (w.y < foot - 0.03) {
        return true;
    }
    if (w.y > foot + tall * 1.35) {
        return false;
    }
    let sway = 0.0016 * sin(u.time * u.pace * 0.9 + w.x * 11.0) * clamp((w.y - foot) / tall, 0.0, 1.0);
    let x = w.x + sway;
    for (var j = -1.0; j <= 1.0; j += 1.0) {
        let c = floor(x / gap) + j;
        let h = hash2(c, seed);
        let size = tall * (0.55 + 0.75 * hash(h * 431.0));
        let at = vec2f((c + 0.25 + 0.5 * hash(h * 977.0)) * gap, foot + 0.012 * (hash(h * 613.0) - 0.5));
        if (fir(vec2f(x, w.y) - at, size, size * 0.26, 6.0)) {
            return true;
        }
    }
    return false;
}

fn country(w: vec2f, col: vec3f) -> vec3f {
    var c = col;
    let far = mix(sky_low, sky_top, 0.65) * 0.80 + vec3f(0.020, 0.045, 0.085);
    let near = mix(sky_low * 0.35, sky_top, 0.45) * 0.70 + vec3f(0.065, 0.090, 0.140);
    if (w.y < -0.105 + (0.100 + 0.100 * roll(12.0)) * ridge(w.x, 0.36 + 0.24 * roll(13.0), 40.0 * roll(14.0))) {
        c = far;
    }
    if (w.y < -0.150 + (0.080 + 0.080 * roll(15.0)) * ridge(w.x, 0.26 + 0.16 * roll(16.0), 40.0 * roll(17.0))) {
        c = near;
    }
    let dark = sky_top * 0.08 + vec3f(0.040, 0.090, 0.115);
    if (firs(w, -0.165, 0.040 + 0.018 * roll(18.0), 0.070 + 0.035 * roll(19.0), 11.0 + deal)) {
        c = mix(near, dark, 0.60);
    }
    if (firs(w, -0.222, 0.068 + 0.036 * roll(20.0), 0.130 + 0.075 * roll(21.0), 23.0 + deal)) {
        c = dark + sky_top * 0.04;
    }
    return c;
}

// ----- the camp -----

fn ground(w: vec2f, col: vec3f) -> vec3f {
    if (w.y > -0.235 + 0.012 * sin(w.x * 5.0 + 6.0 * roll(22.0)) + 0.006 * sin(w.x * 17.0 + 6.0 * roll(23.0))) {
        return col;
    }
    var c = sky_top * 0.06 + vec3f(0.027, 0.078, 0.085);
    if (w.y < -0.285 + 0.014 * sin(w.x * 3.3 + 2.0)) {
        c = sky_top * 0.05 + vec3f(0.022, 0.062, 0.067);
    }
    // The firelight, lying on the ground in rings that breathe.
    let f = flicker();
    let d = length((w - fire_place) * vec2f(1.0, 3.6));
    if (d < 0.430 * f) {
        c = mix(c, vec3f(0.30, 0.135, 0.085), 0.40);
    }
    if (d < 0.270 * f) {
        c = mix(c, vec3f(0.48, 0.200, 0.080), 0.50);
    }
    if (d < 0.135 * f) {
        c = mix(c, vec3f(0.78, 0.350, 0.090), 0.55);
    }
    return c;
}

fn tent(point: vec2f, col: vec3f) -> vec3f {
    // Measured as it stands to the left of a fire at (0.075, -0.345), and sized about its foot.
    var from_fire = point - fire_place;
    from_fire.x *= -tent_side;
    let foot = vec2f(-0.47, 0.012);
    let w = (from_fire + vec2f(-tent_away, 0.0) - foot) / tent_size + foot + vec2f(0.075, -0.345);
    if (w.x < -0.70 || w.x > -0.08 || w.y < -0.37 || w.y > -0.06) {
        return col;
    }
    var c = col;
    let apex = vec2f(-0.300, -0.088);
    let back = vec2f(-0.515, -0.122);
    let left = vec2f(-0.415, -0.330);
    let right = vec2f(-0.180, -0.322);
    let rear = vec2f(-0.615, -0.292);
    let f = flicker();

    // Guy ropes and pegs.
    if (capsule(w, apex, vec2f(-0.125, -0.335)) < 0.0015 || capsule(w, back, vec2f(-0.665, -0.318)) < 0.0015) {
        c = mix(tent_cloth, vec3f(0.70, 0.55, 0.45), 0.5) * 0.75;
    }
    if (capsule(w, vec2f(-0.128, -0.322), vec2f(-0.118, -0.345)) < 0.004
        || capsule(w, vec2f(-0.660, -0.305), vec2f(-0.672, -0.328)) < 0.004) {
        c = vec3f(0.20, 0.09, 0.07);
    }
    // Its shadow on the ground.
    if (length((w - vec2f(-0.40, -0.322)) / vec2f(0.255, 0.026)) < 1.0) {
        c = vec3f(0.026, 0.035, 0.045);
    }
    // The long side, away from the fire, and a crease in it.
    if (triangle(w, apex, back, rear) || triangle(w, apex, rear, left)) {
        c = tent_cloth * 0.42 + vec3f(0.015, 0.000, 0.035);
        if (triangle(w, apex, rear, left)) {
            c = tent_cloth * 0.34 + vec3f(0.015, 0.000, 0.035);
        }
    }
    // The front, lit by the fire.
    if (triangle(w, apex, left, right)) {
        c = tent_cloth * (0.90 + 0.12 * f);
        if (triangle(w, apex, left, vec2f(-0.385, -0.329))) {
            c = tent_cloth * 0.68;
        }
        // The way in, with a lamp turned low, and one flap tied back.
        let head = vec2f(-0.300, -0.135);
        if (triangle(w, head, vec2f(-0.352, -0.327), vec2f(-0.246, -0.323))) {
            c = vec3f(0.105, 0.040, 0.055);
            if (length((w - vec2f(-0.300, -0.325)) / vec2f(0.040, 0.085)) < 1.0) {
                c = vec3f(0.310, 0.120, 0.070);
            }
            if (length((w - vec2f(-0.300, -0.325)) / vec2f(0.022, 0.048)) < 1.0) {
                c = vec3f(0.620, 0.270, 0.090);
            }
        }
        if (triangle(w, head, vec2f(-0.246, -0.323), vec2f(-0.272, -0.250))) {
            c = min(tent_cloth * 1.18 + vec3f(0.06, 0.04, 0.01), vec3f(1.0));
        }
    }
    // The seams and the ridge.
    if (capsule(w, apex, back) < 0.0045 || capsule(w, apex, left) < 0.0035 || capsule(w, apex, right) < 0.0045) {
        c = mix(tent_cloth, vec3f(1.0, 0.82, 0.55), 0.42);
    }
    return c;
}

// A stone, flat underneath, lit on the side towards the fire.
fn stone(w: vec2f, col: vec3f, at: vec2f, size: f32) -> vec3f {
    let p = (w - at) / size;
    if (abs(p.x) > 1.3 || p.y < -0.28 || p.y > 0.9) {
        return col;
    }
    if (length(p / vec2f(1.15, 0.80)) > 1.0) {
        return col;
    }
    var c = vec3f(0.225, 0.215, 0.265);
    let toward = sign(fire_place.x - at.x);
    if (p.x * toward + p.y * 1.3 > 0.45) {
        c = vec3f(0.640, 0.390, 0.300);
    }
    if (p.y < -0.08) {
        c = vec3f(0.120, 0.105, 0.145);
    }
    return c;
}

// A log, with its sawn end showing.
fn log_(w: vec2f, col: vec3f, a: vec2f, b: vec2f, r: f32) -> vec3f {
    var c = col;
    if (capsule(w, a, b) < r) {
        c = vec3f(0.255, 0.105, 0.065);
        if (capsule(w, a + vec2f(0.0, r * 0.45), b + vec2f(0.0, r * 0.45)) < r * 0.45) {
            c = vec3f(0.480, 0.200, 0.085);
        }
    }
    if (length(w - a) < r) {
        c = vec3f(0.780, 0.470, 0.240);
        if (length(w - a) < r * 0.55) {
            c = vec3f(0.580, 0.300, 0.140);
        }
    }
    return c;
}

// One tongue of flame: round at the foot, drawn up to a point that licks from side to side.
fn tongue(p: vec2f, tall: f32, wide: f32, beat: f32) -> bool {
    let v = p.y / tall;
    if (v < -0.14 || v > 1.0) {
        return false;
    }
    let t = clock();
    let up = clamp(v, 0.0, 1.0);
    let lick = (sin(up * 6.5 - t * 7.5 + beat) * 0.30 + sin(up * 12.0 - t * 11.0 + beat * 2.0) * 0.14) * wide * up;
    var across = wide * pow(1.0 - up, 1.15) * (0.70 + 0.80 * smoothstep(0.0, 0.30, up));
    if (v < 0.0) {
        across = wide * 0.70 * sqrt(max(1.0 - (v / 0.14) * (v / 0.14), 0.0));
    }
    return abs(p.x - lick) < across;
}

fn flames(w: vec2f, col: vec3f) -> vec3f {
    let p = w - fire_place - vec2f(0.0, 0.020);
    if (abs(p.x) > 0.11 || p.y < -0.04 || p.y > 0.24) {
        return col;
    }
    let t = clock();
    let a = 0.78 + 0.44 * noise(t * 3.3);
    let b = 0.72 + 0.56 * noise(t * 4.1 + 7.0);
    let d = 0.72 + 0.56 * noise(t * 3.7 + 19.0);
    var c = col;
    if (tongue(p, 0.165 * a, 0.047, 0.0) || tongue(p - vec2f(-0.033, -0.002), 0.098 * b, 0.026, 2.0)
        || tongue(p - vec2f(0.034, -0.004), 0.108 * d, 0.027, 4.0)) {
        c = vec3f(0.900, 0.260, 0.060);
    }
    if (tongue(p, 0.122 * a, 0.033, 0.7) || tongue(p - vec2f(-0.021, -0.003), 0.068 * b, 0.017, 2.6)
        || tongue(p - vec2f(0.022, -0.004), 0.076 * d, 0.018, 4.8)) {
        c = vec3f(1.000, 0.560, 0.065);
    }
    if (tongue(p - vec2f(0.0, -0.003), 0.078 * b, 0.021, 1.5)) {
        c = vec3f(1.000, 0.830, 0.240);
    }
    if (tongue(p - vec2f(0.0, -0.004), 0.040 * d, 0.011, 3.1)) {
        c = vec3f(1.000, 0.960, 0.700);
    }
    return c;
}

// Soft rounds of smoke going up, swelling and thinning as they go.
fn smoke(w: vec2f, col: vec3f) -> vec3f {
    let p = w - fire_place;
    if (p.y < 0.07 || p.y > 0.55 || p.x < -0.10 || p.x > 0.26) {
        return col;
    }
    var c = col;
    for (var i = 0.0; i < 9.0; i += 1.0) {
        let life = fract(clock() * 0.085 + i / 18.0);
        let at = vec2f(0.11 * life * life + 0.022 * sin(life * 9.0 + i * 2.4), 0.115 + 0.36 * life);
        if (length(p - at) < 0.010 + 0.030 * life) {
            let thin = smoothstep(0.0, 0.12, life) * (1.0 - life) * 0.15 * u.smoke;
            c = mix(c, vec3f(0.80, 0.58, 0.58), clamp(thin, 0.0, 0.6));
        }
    }
    return c;
}

// Sparks, as little diamonds.
fn sparks(w: vec2f, col: vec3f) -> vec3f {
    let p = w - fire_place;
    if (p.y < 0.04 || p.y > 0.40 || abs(p.x) > 0.17) {
        return col;
    }
    var c = col;
    let many = min(14.0 * u.embers, 36.0);
    for (var i = 0.0; i < many; i += 1.0) {
        let beat = clock() * (0.22 + 0.25 * hash(i + 3.0)) + hash(i + 9.0);
        let life = fract(beat);
        let n = floor(beat) + i * 57.0 + u.world;
        let at = vec2f((hash(n * 1.7) - 0.5) * (0.06 + 0.20 * life) + 0.012 * sin(life * 13.0 + hash(n) * 6.0),
                       0.07 + life * (0.10 + 0.22 * hash(n * 2.9)));
        let d = abs(p - at);
        if (d.x * 1.5 + d.y < 0.0065 * (1.0 - life)) {
            c = mix(vec3f(1.0, 0.45, 0.07), vec3f(1.0, 0.85, 0.35), hash(n * 7.0));
        }
    }
    return c;
}

fn campfire(w: vec2f, col: vec3f) -> vec3f {
    var c = col;
    // A glow in the air about it.
    let glow = length((w - fire_place - vec2f(0.0, 0.05)) * vec2f(1.0, 1.15));
    c += vec3f(0.17, 0.062, 0.012) * flicker() * exp(-glow / 0.085);
    c = smoke(w, c);
    // The far side of the ring of stones, then the wood and flames, then the near side.
    for (var i = 0.0; i < 5.0; i += 1.0) {
        let a = (i - 2.0) * 0.55;
        c = stone(w, c, fire_place + vec2f(0.105 * sin(a), 0.004 + 0.020 * cos(a)), 0.019 + 0.006 * hash(i + 31.0));
    }
    c = log_(w, c, fire_place + vec2f(-0.085, -0.004), fire_place + vec2f(0.055, 0.040), 0.015);
    c = log_(w, c, fire_place + vec2f(0.085, -0.004), fire_place + vec2f(-0.055, 0.040), 0.015);
    c = flames(w, c);
    c = log_(w, c, fire_place + vec2f(-0.080, -0.022), fire_place + vec2f(0.028, 0.004), 0.013);
    c = log_(w, c, fire_place + vec2f(0.082, -0.022), fire_place + vec2f(-0.020, 0.000), 0.013);
    for (var i = 0.0; i < 6.0; i += 1.0) {
        let a = (i - 2.5) * 0.46;
        c = stone(w, c, fire_place + vec2f(0.130 * sin(a), -0.012 - 0.026 * cos(a)), 0.020 + 0.008 * hash(i + 41.0));
    }
    return sparks(w, c);
}

// ----- what stands close by -----

// A bough: a drooping blade with a ragged underside, reaching `long` out to one side.
fn bough(p: vec2f, long: f32, droop: f32, thick: f32) -> bool {
    let s = p.x / long;
    if (s < 0.0 || s > 1.0) {
        return false;
    }
    let top = -droop * sin(s * 2.1) + 0.012 * (1.0 - s) + droop * 0.35 * s * s * s;
    let tooth = fract(s * long / 0.044);
    let under = top - thick * (1.0 - s) * (0.78 + 0.45 * (1.0 - tooth)) - 0.002;
    return p.y < top && p.y > under;
}

// A great pine close at hand: bare below, boughs above. `near` is the side the fire is on.
fn pine(point: vec2f, col: vec3f, at: f32, girth: f32, near: f32, seed: f32, size: f32) -> vec3f {
    if (abs(point.x - at) > 0.36 * size) {
        return col;
    }
    let foot = -0.41;
    let w = vec2f(at, foot) + (point - vec2f(at, foot)) / size;
    let up = clamp((w.y - foot) / 0.95, 0.0, 1.0);
    let x = w.x - at;
    var c = col;
    // The trunk, spreading at the root, with the firelight down one side.
    let half = girth * (1.0 - 0.62 * up) + girth * 1.3 * exp(-max(w.y - foot, 0.0) / 0.028);
    if (w.y > foot - 0.012 && abs(x) < half) {
        c = vec3f(0.052, 0.050, 0.070) + sky_top * 0.03;
        let lit = near * x > half - girth * 0.38 && w.y < 0.02;
        if (lit && fract(w.y * 11.0 + 0.6 * noise(w.y * 30.0 + seed)) > 0.16) {
            c = vec3f(0.520, 0.210, 0.100);
        }
    }
    // Each tree has its own height to the lowest bough, and its own spread.
    let lowest = -0.115 + 0.165 * hash(seed + 3.0);
    let spread = 0.66 + 0.55 * hash(seed + 11.0);
    for (var k = 0.0; k < 11.0; k += 1.0) {
        // Only boughs about this height can cover the point.
        if (abs(w.y - lowest - 0.056 * k - 0.011) > 0.16) {
            continue;
        }
        let h = hash2(k, seed);
        let y = lowest + 0.056 * k + 0.022 * hash(h * 31.0);
        let reach = (0.285 - 0.0215 * k) * (0.70 + 0.50 * hash(h * 53.0)) * spread;
        let sway = 0.004 * sin(u.time * u.pace * 0.8 + k * 1.9 + seed) * abs(x) / reach;
        let droop = 0.030 + 0.045 * hash(h * 71.0);
        if (bough(vec2f(x, w.y - y - sway), reach, droop, 0.066)
            || bough(vec2f(-x, w.y - y - 0.027 - sway), reach * 0.88, droop, 0.062)) {
            c = vec3f(0.052, 0.062, 0.088) + sky_top * 0.06;
        }
    }
    return c;
}

// Brush and grass along the bottom, black against the clearing, thick in the corners.
fn brush(w: vec2f, col: vec3f) -> vec3f {
    if (w.y > -0.27) {
        return col;
    }
    var c = col;
    let side = abs(w.x) / half_width();
    let dark = vec3f(0.022, 0.032, 0.044);
    let mound = -0.515 + 0.135 * smoothstep(0.45, 1.0, side) + 0.022 * ridge(w.x, 0.075, 4.2);
    if (w.y < mound) {
        c = dark;
    }
    // Tufts, each a fan of blades.
    let gap = 0.125;
    for (var j = -1.0; j <= 1.0; j += 1.0) {
        let n = floor(w.x / gap) + j;
        let h = hash2(n, 91.0 + deal);
        let root = vec2f((n + 0.2 + 0.6 * hash(h * 13.0)) * gap,
                         -0.525 + 0.125 * smoothstep(0.45, 1.0, abs(n * gap) / half_width()) + 0.03 * hash(h * 29.0));
        let tall = 0.045 + 0.050 * hash(h * 47.0);
        let sway = 0.10 * sin(clock() * 1.4 + n * 1.3) + 0.08 * noise(clock() * 0.6 + n);
        for (var k = 0.0; k < 7.0; k += 1.0) {
            let lean = (k - 3.0) * 0.23 + sway;
            let len = tall * (1.0 - 0.10 * abs(k - 3.0));
            let tip = root + vec2f(lean * len, len);
            let off = vec2f(0.0065, 0.0);
            if (triangle(w, root - off, root + off, tip)) {
                c = dark;
            }
        }
    }
    return c;
}

fn picture(w: vec2f) -> vec3f {
    let half = half_width();
    var col = sky(w);
    col = country(w, col);
    col = ground(w, col);
    col = tent(w, col);
    // A few boulders lying about, away from the fire.
    for (var i = 0.0; i < 3.0; i += 1.0) {
        let side = select(-1.0, 1.0, roll(30.0 + i) > 0.5);
        let at = vec2f(fire_place.x + side * (0.22 + 0.40 * roll(33.0 + i)), -0.372 - 0.045 * roll(36.0 + i));
        col = stone(w, col, at, 0.022 + 0.028 * roll(39.0 + i));
    }
    col = campfire(w, col);
    // One or two great pines to each side.
    if (roll(50.0) > 0.45) {
        col = pine(w, col, -half - 0.01 + 0.10 * roll(51.0), 0.014 + 0.006 * roll(52.0), 1.0, 5.0 + deal, 1.0 + 0.12 * roll(53.0));
    }
    col = pine(w, col, -half + 0.05 + 0.19 * roll(54.0), 0.017 + 0.011 * roll(55.0), 1.0, 9.0 + deal, 1.0 + 0.18 * roll(56.0));
    col = pine(w, col, half - 0.05 - 0.19 * roll(57.0), 0.017 + 0.011 * roll(58.0), -1.0, 2.0 + deal, 1.0 + 0.18 * roll(59.0));
    if (roll(60.0) > 0.45) {
        col = pine(w, col, half + 0.01 - 0.10 * roll(61.0), 0.014 + 0.006 * roll(62.0), -1.0, 8.0 + deal, 1.0 + 0.12 * roll(63.0));
    }
    return brush(w, col);
}

fn scene(p: vec2f) -> vec3f {
    let aspect = u.res.x / u.res.y;
    var w = (p - vec2f(aspect * 0.5, 0.5)) * u.scale + u.offset;
    // The view drifts, so that no edge stays put for long enough to burn in.
    w += vec2f(0.012 * sin(u.time / 53.0), 0.006 * sin(u.time / 37.0));
    let px = u.scale / u.res.y;
    arrange();
    // Two samples do for flat colour; where they differ there is an edge, and two more smooth it.
    let a = picture(w + vec2f(-0.125, -0.375) * px);
    let b = picture(w + vec2f(0.125, 0.375) * px);
    var col = (a + b) * 0.5;
    let apart = abs(a - b);
    let around = fwidth(col);
    if (max(apart.x + apart.y + apart.z, around.x + around.y + around.z) > 0.03) {
        col = (a + b + picture(w + vec2f(0.375, -0.125) * px) + picture(w + vec2f(-0.375, 0.125) * px)) * 0.25;
    }
    return col * changing();
}

// p: y runs 0 (bottom) to 1 (top), x runs 0 to the aspect ratio.
@fragment
fn fs(@builtin(position) pos: vec4f) -> @location(0) vec4f {
    let p = vec2f(pos.x, u.res.y - pos.y) / u.res.y;
    var col = scene(p);
    col += (fract(52.9829189 * fract(dot(pos.xy, vec2f(0.06711056, 0.00583715)))) - 0.5) / 255.0;
    return vec4f(col * u.fade, 1.0);
}
