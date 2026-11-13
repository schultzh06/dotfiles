#version 440
// Mocha aurora wallpaper. Layers, back to front:
//   crust->base gradient, drifting surface0 haze, soft nebula clouds
//   (mauve/blue/teal/peach), twinkling stars (rosewater/lavender/sky/yellow),
//   shooting stars, accent/secondary/teal light ribbons
//   (with an occasional Mocha-rainbow colour cycle), soft bokeh orbs in mixed
//   Mocha colours, vignette + dither.
// Music (bass/mid/treble from cava, 0..1, smoothed in QML) drives ribbon
// glow/width/streaks, star twinkle and orb pulse.
// Compile: /usr/lib/qt6/bin/qsb --glsl "100es,120,150" --hlsl 50 --msl 12 \
//          -o wallpaper.frag.qsb wallpaper.frag   (or ./build.sh)

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float time;
    float bass;
    float mid;
    float treble;
    vec2 resolution;
    vec4 accent;
    vec4 secondary;
    vec4 baseColor;
    vec4 crustColor;
    vec4 surfaceColor;
    vec4 mauveColor;
    vec4 blueColor;
    vec4 tealColor;
    vec4 peachColor;
    vec4 rosewaterColor;
    vec4 lavenderColor;
    vec4 skyColor;
    vec4 yellowColor;
    vec4 pinkColor;
    vec4 greenColor;
};

float hash(vec2 p) {
    p = fract(p * vec2(123.34, 456.21));
    p += dot(p, p + 45.32);
    return fract(p.x * p.y);
}

float noise(vec2 p) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    vec2 u = f * f * (3.0 - 2.0 * f);
    return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x),
               mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x), u.y);
}

float fbm(vec2 p) {
    float v = 0.0;
    float a = 0.5;
    mat2 rot = mat2(0.8, 0.6, -0.6, 0.8);
    for (int i = 0; i < 5; i++) {
        v += a * noise(p);
        p = rot * p * 2.03 + 17.0;
        a *= 0.5;
    }
    return v;
}

// Soft glowing band around the curve y = c.
float ribbon(float y, float c, float width) {
    float d = abs(y - c);
    return exp(-d * d / (width * width));
}

vec3 starColor(float h) {
    if (h < 0.35) return rosewaterColor.rgb;
    if (h < 0.60) return lavenderColor.rgb;
    if (h < 0.85) return skyColor.rgb;
    return yellowColor.rgb;
}

vec3 orbColor(float h) {
    if (h < 0.17) return pinkColor.rgb;
    if (h < 0.34) return mauveColor.rgb;
    if (h < 0.50) return blueColor.rgb;
    if (h < 0.66) return tealColor.rgb;
    if (h < 0.83) return peachColor.rgb;
    return greenColor.rgb;
}

// One layer of stars on a jittered grid; `density` = share of cells lit.
vec3 stars(vec2 p, float scale, float density, float t) {
    vec2 g = p * scale;
    vec2 id = floor(g);
    vec2 f = fract(g) - 0.5;
    float h = hash(id);
    if (h > density) return vec3(0.0);
    vec2 off = (vec2(hash(id + 3.1), hash(id + 7.7)) - 0.5) * 0.7;
    float d = length(f - off);
    float tw = 0.55 + 0.45 * sin(t * (0.8 + h * 9.0) + h * 60.0);
    tw = mix(tw, 1.0, treble * 0.5);
    float core = smoothstep(0.07, 0.0, d);
    float glow = exp(-d * d * 90.0) * 0.35;
    return starColor(hash(id + 1.3)) * (core + glow) * tw;
}

// One layer of out-of-focus bokeh orbs drifting upward: a soft body that
// falls off smoothly to a faint, blurred brighter edge (no hard rim). Each
// orb slowly fades in and out on its own cycle so none pop at cell edges,
// and sizes/offsets keep every orb inside its cell (no clipping).
vec3 orbs(vec2 p, float scale, float speed, float density, float t) {
    vec2 g = p * scale + vec2(0.0, t * speed);
    vec2 id = floor(g);
    vec2 f = fract(g) - 0.5;
    float h = hash(id + 11.0);
    if (h > density) return vec3(0.0);
    vec2 off = (vec2(hash(id + 2.3), hash(id + 5.9)) - 0.5) * 0.16;
    off.x += sin(t * 0.25 + h * 20.0) * 0.04;
    float r = (0.16 + 0.14 * hash(id + 8.4)) * (1.0 + bass * 0.12);
    float d = length(f - off) / r;               // 0 centre .. 1 edge
    // Gaussian glow with only a hint of a wide, blurred edge, faded out
    // well before the radius so there's no visible boundary.
    float body = exp(-d * d * 2.8);
    float edge = exp(-pow((d - 0.7) / 0.28, 2.0)) * 0.12;
    float shape = (body * 0.5 + edge) * (1.0 - smoothstep(0.5, 1.0, d));
    float life = 0.5 + 0.5 * sin(t * 0.12 + h * 50.0);
    life = life * life;
    return orbColor(hash(id + 4.2)) * shape * life;
}

// Distance from p to segment a-b; `along` = 0 at a .. 1 at b.
float segment(vec2 p, vec2 a, vec2 b, out float along) {
    vec2 pa = p - a;
    vec2 ba = b - a;
    along = clamp(dot(pa, ba) / dot(ba, ba), 0.0, 1.0);
    return length(pa - ba * along);
}

// Shooting stars: one chance per `period` of shader time (a different
// "channel" per seed). Some slots stay empty, so they feel occasional.
vec3 meteor(vec2 p, float aspect, float t, float period, float seed) {
    float slot = floor(t / period);
    float hs = hash(vec2(slot, seed));
    if (hs > 0.65) return vec3(0.0);
    float dur = 0.9 + 0.6 * hash(vec2(slot, seed + 1.0));
    float start = hash(vec2(slot, seed + 2.0)) * (period - dur);
    float k = (t - slot * period - start) / dur;
    if (k < 0.0 || k > 1.0) return vec3(0.0);

    vec2 a = vec2((0.15 + 0.7 * hash(vec2(slot, seed + 3.0))) * aspect,
                  0.04 + 0.28 * hash(vec2(slot, seed + 4.0)));
    float ang = radians(18.0 + 22.0 * hash(vec2(slot, seed + 5.0)));
    float dirX = hash(vec2(slot, seed + 6.0)) < 0.5 ? -1.0 : 1.0;
    vec2 dir = vec2(cos(ang) * dirX, sin(ang));
    float travel = 0.35 + 0.25 * hash(vec2(slot, seed + 7.0));
    vec2 head = a + dir * travel * k;
    vec2 tail = head - dir * 0.16 * smoothstep(0.0, 0.25, k);

    float along;
    float d = segment(p, tail, head, along);
    float fade = sin(k * 3.14159);
    float trail = exp(-d * d / (0.0016 * 0.0016)) * along * along;
    float hd = length(p - head);
    float glow = exp(-hd * hd / (0.006 * 0.006)) * 0.5;
    vec3 c = mix(rosewaterColor.rgb, vec3(1.0), 0.4);
    return c * (trail + glow) * fade;
}

// Ribbon colour cycle: walks the Mocha rainbow smoothly (x wraps at 1).
vec3 cyclePalette(float x) {
    float s = fract(x) * 8.0;
    float i = floor(s);
    float f = smoothstep(0.0, 1.0, s - i);
    vec3 c0; vec3 c1;
    if (i < 1.0)      { c0 = pinkColor.rgb;   c1 = mauveColor.rgb; }
    else if (i < 2.0) { c0 = mauveColor.rgb;  c1 = blueColor.rgb; }
    else if (i < 3.0) { c0 = blueColor.rgb;   c1 = skyColor.rgb; }
    else if (i < 4.0) { c0 = skyColor.rgb;    c1 = tealColor.rgb; }
    else if (i < 5.0) { c0 = tealColor.rgb;   c1 = greenColor.rgb; }
    else if (i < 6.0) { c0 = greenColor.rgb;  c1 = yellowColor.rgb; }
    else if (i < 7.0) { c0 = yellowColor.rgb; c1 = peachColor.rgb; }
    else              { c0 = peachColor.rgb;  c1 = pinkColor.rgb; }
    return mix(c0, c1, f);
}

void main() {
    vec2 uv = qt_TexCoord0;
    float aspect = resolution.x / max(resolution.y, 1.0);
    vec2 p = vec2(uv.x * aspect, uv.y);
    float t = time;

    // Background: crust at the top easing into base, with slow drifting haze.
    vec3 col = mix(crustColor.rgb, baseColor.rgb, smoothstep(0.0, 1.0, uv.y));
    vec2 q = vec2(fbm(p * 1.6 + vec2(0.0, t * 0.05)), fbm(p * 1.6 + vec2(5.2, -t * 0.04)));
    float haze = fbm(p * 1.2 + q * 1.8 + vec2(t * 0.03, 0.0));
    col = mix(col, surfaceColor.rgb, smoothstep(0.45, 0.95, haze) * 0.35);

    // Nebula: big soft clouds of colour, each favouring a region.
    float n1 = smoothstep(0.32, 0.72, fbm(p * 0.9 + q * 1.2 + vec2(t * 0.015, 1.0)));
    float n2 = smoothstep(0.32, 0.72, fbm(p * 0.8 - q * 1.1 + vec2(4.0, -t * 0.012)));
    float n3 = smoothstep(0.35, 0.72, fbm(p * 1.1 + q.yx + vec2(-t * 0.01, 8.0)));
    float n4 = smoothstep(0.40, 0.75, fbm(p * 0.7 + q + vec2(12.0, t * 0.01)));
    col += mauveColor.rgb * n1 * (1.0 - uv.x) * 0.26;
    col += blueColor.rgb * n2 * uv.x * 0.24;
    col += tealColor.rgb * n3 * smoothstep(0.4, 1.0, uv.y) * 0.18;
    col += peachColor.rgb * n4 * uv.x * smoothstep(0.5, 1.0, uv.y) * 0.14;

    // Stars, brightest high up, fading out toward the panel; a bit hidden
    // behind the nebula.
    float skyMask = smoothstep(0.85, 0.15, uv.y) * (1.0 - 0.5 * max(n1, n2));
    vec3 st = stars(p, 70.0, 0.10, t) * 0.75 + stars(p + 3.7, 32.0, 0.06, t * 0.8) * 0.9;
    col += st * skyMask;
    // Two shooting-star channels on unrelated periods.
    vec3 met = meteor(p, aspect, t, 9.0, 3.0) + meteor(p, aspect, t, 14.3, 17.0);
    col += met * smoothstep(0.8, 0.3, uv.y);

    // Ribbons: horizontal-ish curves bent by the warped noise field.
    float warp = fbm(vec2(p.x * 0.9 - t * 0.06, t * 0.04) + q);
    float energy = 0.55 + bass * 0.6;
    float w = 0.035 + mid * 0.03;

    float y1 = 0.42 + (warp - 0.5) * 0.55 + 0.05 * sin(p.x * 1.3 + t * 0.20);
    float y2 = 0.58 + (fbm(vec2(p.x * 0.7 + t * 0.05, 3.7) + q.yx) - 0.5) * 0.6
                    + 0.04 * sin(p.x * 2.1 - t * 0.15);
    float y3 = 0.30 + (fbm(vec2(p.x * 1.2 + 9.0, t * 0.03) - q) - 0.5) * 0.45;

    // Fine vertical streaks inside the bands, like curtains of aurora.
    float streak = 0.6 + 0.4 * noise(vec2(p.x * 40.0 + warp * 6.0, t * 0.3));
    streak = mix(1.0, streak, 0.6 + treble * 0.4);

    float r1 = ribbon(uv.y, y1, w) * streak;
    float r2 = ribbon(uv.y, y2, w * 1.4) * streak;
    float r3 = ribbon(uv.y, y3, w * 0.8) * streak;

    // Wide soft halo under each band so they read as light, not lines.
    float halo1 = ribbon(uv.y, y1, w * 6.0) * 0.18;
    float halo2 = ribbon(uv.y, y2, w * 7.0) * 0.14;
    float halo3 = ribbon(uv.y, y3, w * 5.0) * 0.10;

    // Every few minutes the ribbons drift through the Mocha rainbow for a
    // while (a gradient along x, scrolling), then ease back to the accent.
    float cyc = smoothstep(0.62, 0.9, 0.5 + 0.5 * sin(t * 0.028 - 1.2));
    float cx = t * 0.04 + uv.x * 0.35;
    vec3 c1 = mix(accent.rgb, cyclePalette(cx), cyc);
    vec3 c2 = mix(secondary.rgb, cyclePalette(cx + 0.33), cyc);
    vec3 c3 = mix(tealColor.rgb, cyclePalette(cx + 0.66), cyc);

    vec3 glow = c1 * (r1 * 0.55 + halo1)
              + c2 * (r2 * 0.38 + halo2)
              + c3 * (r3 * 0.30 + halo3);
    // Fade the ribbons out toward the left/right edges a little.
    float edge = smoothstep(0.0, 0.25, uv.x) * smoothstep(1.0, 0.75, uv.x) * 0.5 + 0.5;
    col += glow * energy * edge;

    // Bokeh orbs, two depths (the near layer bigger, faster, fainter).
    col += orbs(p, 5.0, 0.020, 0.22, t) * 0.26;
    col += orbs(p + 1.7, 2.6, 0.035, 0.18, t) * 0.18;

    // Vignette.
    vec2 vc = uv - 0.5;
    col *= 1.0 - dot(vc, vc) * 0.9;

    // Dither to kill banding in the dark gradients.
    col += (hash(uv * resolution + fract(t)) - 0.5) / 255.0;

    fragColor = vec4(col, 1.0) * qt_Opacity;
}
