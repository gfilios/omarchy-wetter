#version 440
// DWD's radar picture in the colors of the rain chart. Every pixel is matched
// to a step of DWD's scale; what is no rain (area without data, outline of the
// radar range) matches none and disappears. Blends softly between two pictures.
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float blend;     // 0 = first picture, 1 = second
    vec2 size;       // of the pictures, in pixels
};
layout(binding = 1) uniform sampler2D first;
layout(binding = 2) uniform sampler2D second;

const int N = 15;
const vec3 DWD[N] = vec3[](
    vec3(51, 255, 255), vec3(26, 204, 154), vec3(1, 153, 52), vec3(77, 179, 27), vec3(153, 204, 1),
    vec3(204, 230, 1), vec3(255, 255, 1), vec3(255, 196, 1), vec3(255, 137, 1), vec3(255, 69, 1),
    vec3(254, 0, 0), vec3(229, 0, 76), vec3(204, 0, 152), vec3(102, 0, 203), vec3(0, 0, 254));
const vec4 OURS[N] = vec4[](
    vec4(.56, .83, 1., .40), vec4(.56, .83, 1., .62), vec4(.56, .83, 1., .82), vec4(.46, .76, 1., .90), vec4(.31, .66, 1., .92),
    vec4(.28, .60, 1., .94), vec4(.25, .52, 1., .95), vec4(.42, .50, 1., .95), vec4(.75, .55, 1., .96), vec4(.80, .45, 1., .97),
    vec4(.90, .35, .88, 1.), vec4(1., .32, .68, 1.), vec4(1., .36, .46, 1.), vec4(1., .50, .30, 1.), vec4(1., .82, .62, 1.));

vec4 rain(vec4 c) {
    if (c.a < .98) return vec4(0.);
    float best = .012; vec4 result = vec4(0.);
    for (int i = 0; i < N; i++) {
        vec3 d = c.rgb - DWD[i] / 255.;
        float e = dot(d, d);
        if (e < best) { best = e; result = OURS[i]; }
    }
    return vec4(result.rgb * result.a, result.a);
}
// Smooth between pixels, but only after the colors are matched
#define AT(tex, x, y) rain(texture(tex, (clamp(i + vec2(x, y), vec2(0.), size - 1.) + .5) / size))
#define SMOOTH(tex) mix(mix(AT(tex, 0, 0), AT(tex, 1, 0), f.x), mix(AT(tex, 0, 1), AT(tex, 1, 1), f.x), f.y)

void main() {
    vec2 p = qt_TexCoord0 * size - .5, i = floor(p), f = p - i;
    vec4 c = SMOOTH(first);
    if (blend > 0.) c = mix(c, SMOOTH(second), blend);
    fragColor = c * qt_Opacity;
}
