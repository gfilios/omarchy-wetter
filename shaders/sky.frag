#version 440
// Sky, sun, moon, stars and ray-marched clouds. Rendered at reduced size;
// glass.frag adds rain, snow and fog on top at full resolution.
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float time;
    float aspect;
    float sunElev;   // degrees above the horizon
    float cover;     // cloud cover 0..1
    float storm;     // extra darkness 0..1
    float wind;      // 0..1
    float flash;     // lightning 0..1
    float moonLit;   // illuminated part of the moon 0..1
    float boltSeed;  // changes the path of every bolt
    vec2 sunPos;     // sun or moon in the picture, 0..1, y down
};

float hash1(vec2 p) { vec3 q = fract(vec3(p.xyx) * .1031); q += dot(q, q.yzx + 33.33); return fract((q.x + q.y) * q.z); }
float hash3(vec3 p) { p = fract(p * .1031); p += dot(p, p.zyx + 31.32); return fract((p.x + p.y) * p.z); }

float noise(vec3 p) {
    vec3 i = floor(p), f = fract(p);
    f = f * f * (3. - 2. * f);
    return mix(mix(mix(hash3(i), hash3(i + vec3(1,0,0)), f.x),
                   mix(hash3(i + vec3(0,1,0)), hash3(i + vec3(1,1,0)), f.x), f.y),
               mix(mix(hash3(i + vec3(0,0,1)), hash3(i + vec3(1,0,1)), f.x),
                   mix(hash3(i + vec3(0,1,1)), hash3(i + vec3(1,1,1)), f.x), f.y), f.z);
}

// Cloud space: x and y follow the picture, z goes into the depth (0..1).
// Clouds grow larger towards the top, where they are nearer.
vec2 cloudPlane(vec2 uv) {
    return vec2((uv.x - .5) * aspect * mix(2.0, 4.6, uv.y), -(2.0 * uv.y + 1.3 * uv.y * uv.y));
}

const mat3 TURN = mat3(.00, .80, .60, -.80, .36, -.48, -.60, -.48, .64);

float clear = 0.;
float density(vec3 p, int octaves) {
    vec3 q = TURN * p * 1.3 + vec3(time * (.012 + .09 * wind), 0., time * .012);
    float n = 0., a = .5, s = 0.;
    for (int i = 0; i < octaves; i++) {
        float v = noise(q);
        // Billowy detail on top of the soft large shapes
        n += a * (i == 0 ? v : 1. - abs(2. * v - 1.) * 1.05);
        s += a;
        a *= i == 0 ? .42 : .52;
        // Turned between octaves, so the noise grid never shows
        q = TURN * q * 2.07 + vec3(1.7, 9.2, 3.1 + time * .01);
    }
    n /= s;
    float z = 2. * p.z - 1.;
    float edge = mix(.80, .30, pow(cover, 1.3));
    // Fair weather leaves the headline in the upper left on open sky
    return clamp((n - edge - clear - z * z * .16) * 6., 0., 1.);
}

// Fair weather: single heaps with a flat base and round heads. Space: the
// picture times four, y up. They drift to the right and come back on the left.
const int HEAPS = 10;
const float SPAN = 4.7;
vec3 heap[HEAPS];   // middle of the base, half width
float drift = 0.;

void placeHeaps() {
    drift = time * (.014 + .10 * wind);
    float grow = mix(.42, 1.12, smoothstep(0., .75, cover));
    for (int i = 0; i < HEAPS; i++) {
        float fi = float(i);
        vec3 h = i == 0 ? vec3(3.05, -.98, .92) : i == 1 ? vec3(1.55, -2.55, .80) : i == 2 ? vec3(.35, -1.45, .62)
               : i == 3 ? vec3(4.55, -.62, .70) : i == 4 ? vec3(3.35, -3.25, .95) : i == 5 ? vec3(.10, -3.65, .72)
               : i == 6 ? vec3(4.85, -2.15, .66) : i == 7 ? vec3(2.20, -.50, .58) : i == 8 ? vec3(4.10, -1.38, .60) : vec3(1.20, -1.05, .66);
        // Nearly clear skies keep only a few of them
        float there = smoothstep(0., .12, cover + .10 - fi * .05);
        heap[i] = vec3(mod(h.x + drift, SPAN) - SPAN * .5, h.y, h.z * grow * there);
    }
}

float heapShape(vec2 p, float zz) {
    float f = -2.;
    for (int i = 0; i < HEAPS; i++) {
        if (heap[i].z < .05) continue;
        vec2 d = (p - heap[i].xy) / (heap[i].z * vec2(1., .74));
        if (d.y < 0.) d.y *= 4.;
        f = max(f, 1. - length(vec3(d, zz * .8)));
    }
    return f;
}

float heapDensity(vec3 p, int octaves) {
    float f = heapShape(p.xy, 2. * p.z - 1.) - clear * 9.;
    if (f < -.62) return 0.;
    vec3 q = TURN * vec3(p.x - drift, p.y - time * .006, p.z * 1.2) * 2.3;
    float n = 0., a = .5;
    for (int i = 0; i < octaves; i++) {
        float v = noise(q);
        // Creases between round bumps, like a cauliflower
        n += a * (i == 0 ? v - .5 : (abs(2. * v - 1.) - .42) * .9);
        a *= .56;
        q = TURN * q * 2.13 + vec3(1.7, 9.2, 3.1 + time * .012);
    }
    return clamp((f + n * 1.25 - .10) * 4.5, 0., 1.);
}

float field(vec3 p, int octaves) { return cover < .8 ? heapDensity(p, octaves) : density(p, octaves); }

// Horizontal position of the lightning channel at height y
float boltX(float y) {
    float x = .58 + .28 * hash1(vec2(boltSeed, 2.));
    x += (noise(vec3(y * 7., boltSeed, 1.)) - .5) * .30;
    x += (noise(vec3(y * 24., boltSeed, 4.)) - .5) * .09;
    x += (noise(vec3(y * 75., boltSeed, 7.)) - .5) * .028;
    return x;
}

void main() {
    vec2 uv = qt_TexCoord0;
    float day = smoothstep(-7., 10., sunElev);
    float dusk = exp(-pow((sunElev - 1.) / 6.5, 2.));
    float heavy = smoothstep(.75, 1., cover + storm * .5);
    float gloom = clamp(pow(cover, 5.) * .7 + storm * .5, 0., 1.);

    dusk *= 1. - .85 * gloom;

    // Clear sky
    float v = clamp((1. - uv.y - .15) / .85, 0., 1.);
    vec3 zenith = mix(vec3(.012, .030, .095), vec3(.03, .42, .90), day);
    vec3 horizon = mix(vec3(.055, .105, .24), vec3(.54, .85, 1.), day);
    float toSun = exp(-2.2 * length((uv - sunPos) * vec2(aspect, 1.)));
    horizon = mix(horizon, mix(vec3(.96, .56, .27), vec3(1., .76, .30), toSun), dusk * .95);
    zenith = mix(zenith, vec3(.76, .52, .36), dusk * .8);
    vec3 col = mix(horizon, zenith, pow(v, .75));

    // Stars
    float night = 1. - day;
    if (night > .02) {
        vec2 g = uv * vec2(aspect, 1.) * 85.;
        vec2 id = floor(g);
        float r = hash1(id);
        vec2 o = vec2(hash1(id + 7.1), hash1(id + 3.7)) * .7 + .15;
        float star = smoothstep(.10 + .12 * hash1(id + 9.2), .0, length(fract(g) - o)) * step(.90, r);
        star *= .65 + .35 * sin(time * (1.5 + 3. * hash1(id + 1.3)) + r * 90.);
        col += star * night * (1. - dusk) * mix(vec3(.75, .85, 1.), vec3(1., .9, .75), hash1(id + 5.)) * (.7 + 1.5 * pow(hash1(id + 2.6), 3.));
    }

    // Sun or moon
    vec2 sd = (uv - sunPos) * vec2(aspect, 1.);
    float sl = length(sd);
    vec3 sunCol = mix(vec3(1., .96, .88), vec3(1., .74, .34), dusk);
    float veil = 1. - .85 * gloom;
    if (sunElev > -4.) {
        float up = smoothstep(-4., 1., sunElev);
        col += sunCol * up * veil * (exp(-sl * 5.) * .55 + exp(-sl * 17.) * .8);
        col = mix(col, mix(vec3(1.7, 1.65, 1.5), vec3(1.7, 1.5, 1.05), dusk), smoothstep(.038, .031, sl) * up * veil);
    } else {
        float r = .038;
        float disc = smoothstep(r, r - .004, sl);
        vec2 m = sd / r;
        float lit = smoothstep(-.12, .12, m.x + sqrt(max(0., 1. - m.y * m.y)) * (2. * moonLit - 1.));
        float crater = .82 + .18 * noise(vec3(m * 2.6, 4.));
        col += vec3(.55, .65, .85) * exp(-sl * 9.) * .22 * moonLit;
        col = mix(col, vec3(.93, .93, .88) * crater, disc * mix(.05, 1., lit));
    }

    // Clouds
    bool fair = cover < .8;
    vec2 base = fair ? vec2((uv.x - .5) * aspect, -uv.y) * 4. : cloudPlane(uv);
    clear = .16 * smoothstep(.95, .7, cover) * smoothstep(.55, .15, uv.x) * smoothstep(.36, .2, uv.y);
    vec2 toLight = (sunPos - uv) * vec2(aspect, -1.);
    vec3 light = normalize(vec3(toLight * 1.3 + vec2(0., .55), -.45));
    vec3 lit = mix(mix(vec3(.13, .16, .24), vec3(1.05, 1.03, 1.), day), vec3(1.18, .82, .42), dusk * .9);
    vec3 shade = mix(mix(vec3(.020, .028, .050), mix(vec3(.60, .71, .87), vec3(.42, .49, .60), heavy), day), vec3(.58, .34, .25), dusk * .85);
    lit *= mix(1., .60, gloom);
    shade *= mix(1., .64, gloom);
    // Fair weather clouds are thin and stay white; rain clouds swallow light
    float absorb = mix(1.15, 1.25, heavy);
    float forward = exp(-sl * 3.2) * veil;

    bool empty = false;
    if (fair) { placeHeaps(); empty = heapShape(base, 0.) - clear * 9. < -.62; }
    const int STEPS = 16;
    float dt = 1. / float(STEPS);
    float z = dt * (.3 + .4 * hash1(uv * 913.));
    float trans = 1.;
    vec3 acc = vec3(0.);
    for (int i = 0; i < STEPS && !empty; i++) {
        vec3 p = vec3(base, z);
        float d = fair ? field(p, 5) : density(p, 2);
        if (!fair) d = density(p, 6);
        if (d > .01) {
            float ld = field(p + light * .07, 4) * .8 + field(p + light * .18, 3) + field(p + light * .38, 2) * 1.2;
            float sun = exp(-ld * absorb);
            float powder = 1. - .45 * exp(-d * 3.);
            vec3 c = mix(shade, lit, clamp(sun * powder * 1.15 + .06, 0., 1.));
            c += sunCol * forward * sun * mix(.16, .45, heavy) * smoothstep(-4., 2., sunElev);
            c += vec3(.72, .78, 1.) * flash * (.12 + .38 * d) * exp(-3.4 * length((uv - vec2(boltX(.12), .12)) * vec2(1., 1.4)));
            float a = 1. - exp(-d * dt * 14.);
            acc += trans * a * c;
            trans *= 1. - a;
            if (trans < .02) break;
        }
        z += dt;
    }
    // Low clouds near the horizon melt into the haze
    vec3 withClouds = col * trans + acc;
    col = mix(withClouds, mix(horizon, shade * 1.3, gloom), .35 * smoothstep(.55, 1., uv.y));
    col += flash * vec3(.06, .07, .11);
    if (flash > .01) {
        float bx = abs(uv.x - boltX(uv.y)) * aspect;
        // One side branch leaves the main channel and fades out
        float from = .07 + .10 * hash1(vec2(boltSeed, 5.));
        float side = hash1(vec2(boltSeed, 8.)) < .5 ? -1. : 1.;
        float run = uv.y - from;
        float br = abs(uv.x - boltX(uv.y) - side * run * (.75 + .5 * noise(vec3(uv.y * 40., boltSeed, 2.)))) * aspect;
        float brOn = step(0., run) * smoothstep(.20, .05, run);
        float core = smoothstep(.0055, .0015, bx) + .7 * brOn * smoothstep(.0038, .0008, br);
        float halo = exp(-bx * 38.) * .55 + exp(-bx * 9.) * .22 + brOn * exp(-br * 60.) * .25;
        col += flash * (vec3(1.) * core * 2.4 + vec3(.50, .60, 1.) * halo) * smoothstep(.95, .6, uv.y);
    }

    // Soft shoulder and dithering against banding
    col = col / (1. + max(col - .85, 0.) * .6);
    col += (hash1(uv * 1733.) - .5) / 160.;
    fragColor = vec4(clamp(col, 0., 1.), 1.) * qt_Opacity;
}
