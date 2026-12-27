#version 440
// The sky seen through a window: falling rain and snow, fog, and drops
// running down the pane that bend the picture behind them.
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float time;
    float rain;      // 0..1
    float snow;      // 0..1
    float fog;       // 0..1
    float wind;      // 0..1
    float glow;      // brightness of the daylight 0..1
    float corner;    // corner radius in pixels
    vec2 res;        // size in pixels
};
layout(binding = 1) uniform sampler2D source;

float hash1(vec2 p) { vec3 q = fract(vec3(p.xyx) * .1031); q += dot(q, q.yzx + 33.33); return fract((q.x + q.y) * q.z); }
vec2 hash2(vec2 p) { return vec2(hash1(p), hash1(p + 41.7)); }
float noise(vec2 p) {
    vec2 i = floor(p), f = fract(p);
    f = f * f * (3. - 2. * f);
    return mix(mix(hash1(i), hash1(i + vec2(1,0)), f.x), mix(hash1(i + vec2(0,1)), hash1(i + vec2(1,1)), f.x), f.y);
}

// Height of the water on the pane at p (in card heights).
float water(vec2 p) {
    float h = 0.;
    // Small resting drops that slowly dry and come back
    vec2 g = p * 34.;
    vec2 id = floor(g);
    vec2 r = hash2(id);
    float life = fract(time * .04 + r.x * 7.);
    float size = (.10 + .22 * r.y) * smoothstep(0., .08, life) * smoothstep(1., .5, life);
    if (r.x < .55 * rain + .08) h += smoothstep(size, 0., length(fract(g) - .5 - (r - .5) * .4));
    // Running drops with a trail
    for (int k = 0; k < 2; k++) {
        float s = k == 0 ? 7. : 11.;
        vec2 q = p * vec2(s, s * .28);
        float col = floor(q.x);
        float c = hash1(vec2(col, 3. + float(k)));
        // Whole turns go into the cell number, so q.y stays small and exact
        float fall = time * (.05 + .10 * c) + c * 17.;
        q.y -= fract(fall);
        vec2 cell = vec2(col, floor(q.y) - floor(fall));
        vec2 rr = hash2(cell + 11. * float(k));
        if (rr.x > .25 + .5 * rain) continue;
        vec2 f = vec2(q.x - col, q.y - floor(q.y));
        float sway = .5 + (rr.y - .5) * .4 + sin(p.y * 38. + rr.x * 6.) * .045;
        float slip = .72 + .18 * sin(time * .7 + rr.y * 6.28);
        vec2 d = vec2(f.x - sway, (f.y - slip) / .28);
        h += 1.5 * smoothstep(.21, .0, length(d * vec2(1., .8)));
        float trail = smoothstep(.055, 0., abs(f.x - sway)) * smoothstep(slip, slip - .02, f.y) * smoothstep(slip - .6, slip, f.y);
        h += trail * .35 * smoothstep(.25, .75, noise(vec2(cell.x * 9., p.y * 42.)));
    }
    return h;
}

void main() {
    vec2 uv = qt_TexCoord0;
    float aspect = res.x / res.y;
    vec2 p = vec2(uv.x * aspect, uv.y);

    vec2 bend = vec2(0.);
    float spec = 0.;
    if (rain > .01) {
        vec2 e = vec2(.003, 0.);
        float w = water(p);
        vec2 n = vec2(water(p + e.xy) - w, water(p + e.yx) - w);
        bend = -n * .16;
        spec = clamp((-n.x - n.y) * .85, -.5, 1.) * smoothstep(.02, .3, w);
    }
    vec3 col = texture(source, clamp(uv + bend, .002, .998)).rgb;

    // Falling rain, near layers longer and brighter
    if (rain > .01) {
        float streaks = 0.;
        for (int i = 0; i < 4; i++) {
            float fi = float(i);
            float scale = 34. + fi * 22.;
            vec2 q = p;
            q.x += q.y * (.05 + .38 * wind);
            q *= vec2(scale, 2.1 + fi * .8);
            float c = floor(q.x);
            float r = hash1(vec2(c, fi * 13.));
            float fall = time * (3.4 + 1.5 * r) + r * 31.;
            q.y -= fract(fall);
            float on = step(hash1(vec2(c, floor(q.y) - floor(fall)) + fi * 5.), .12 + .55 * rain);
            float f = fract(q.y);
            float body = smoothstep(.35, .95, f) * smoothstep(1., .97, f);
            streaks += on * body * smoothstep(.075, 0., abs(fract(q.x) - .5)) * (.55 - fi * .08);
        }
        col += streaks * mix(vec3(.16, .19, .25), vec3(.62, .68, .76), glow);
        col = mix(col, col * .88 + mix(.01, .06, glow), rain * .6);
        col += spec * mix(.10, .32, glow);
    }

    // Snow
    if (snow > .01) {
        float flakes = 0.;
        for (int i = 0; i < 7; i++) {
            float fi = float(i);
            float scale = 6. + fi * 4.2;
            vec2 q = p * scale;
            q.x += time * wind * (1. + .25 * fi) + sin(time * .5 + fi * 1.9 + q.y * .35) * .22;
            q.y -= time * (.55 + .12 * scale * .5);
            vec2 id = floor(q);
            vec2 r = hash2(id + fi * 23.);
            if (r.x > .25 + .6 * snow) continue;
            float size = .035 + .06 * r.y;
            float soft = i < 2 ? .09 : .035;
            float d = length(fract(q) - .5 - (r - .5) * .6);
            flakes += smoothstep(size + soft, size - .03, d) * (i < 2 ? .5 : .85);
        }
        col = mix(col, mix(vec3(.55, .60, .72), vec3(1.), glow), clamp(flakes, 0., 1.) * .9);
        col = mix(col, mix(vec3(.10, .12, .17), vec3(.80, .84, .89), glow), snow * .22 * uv.y);
    }

    // Drifting fog, thicker near the ground
    if (fog > .01) {
        vec2 q = p * vec2(1.6, 3.2) + vec2(time * (.03 + .1 * wind), 0.);
        float n = noise(q) * .55 + noise(q * 2.1 + 5. - time * .02) * .3 + noise(q * 4.3 + 9.) * .15;
        float a = clamp(fog * (.92 + .25 * uv.y) + (n - .5) * .65 * fog, 0., .97);
        col = mix(col, mix(vec3(.10, .12, .15), vec3(.74, .77, .80), glow), a);
    }

    // Rounded card corners
    vec2 b = abs(uv * res - res * .5) - res * .5 + corner;
    float dist = length(max(b, 0.)) + min(max(b.x, b.y), 0.) - corner;
    float a = clamp(.5 - dist, 0., 1.) * qt_Opacity;
    fragColor = vec4(clamp(col, 0., 1.) * a, a);
}
