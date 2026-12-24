#include <metal_stdlib>
#include <SwiftUI/SwiftUI_Metal.h>
using namespace metal;

// The living background of the whole app. Six stacked horizons, the sun or moon, clouds, stars and
// the carved lantern screen, all from one list of numbers (`WorldNumbers` in Swift, same order).
// Screens only change the numbers, so moving between them is one camera move and never a cut.
// Horizons are drawn front to back and stop at the first solid one, so most pixels cost one horizon.

static float h21(float2 p) { p = fract(p * float2(123.34, 456.21)); p += dot(p, p + 45.32); return fract(p.x * p.y); }
static float ns(float2 p) {
    float2 i = floor(p), f = fract(p); f = f * f * (3.0 - 2.0 * f);
    return mix(mix(h21(i), h21(i + float2(1, 0)), f.x), mix(h21(i + float2(0, 1)), h21(i + float2(1, 1)), f.x), f.y);
}
static float fbm(float2 p) { float v = 0.0, a = 0.5; for (int i = 0; i < 4; i++) { v += a * ns(p); p = p * 2.03 + 17.0; a *= 0.5; } return v; }
static float star8(float2 g, float r) {
    float a = max(abs(g.x), abs(g.y)); float2 q = float2(g.x + g.y, g.x - g.y) * 0.70711;
    return min(a, max(abs(q.x), abs(q.y))) - r;
}
static float rbox(float2 p, float2 b, float r) { float2 q = abs(p) - b + r; return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r; }
static float2 wrap(float2 p, float s) { return p - s * floor(p / s); }
static float ease(float a, float b, float x) { float t = clamp((x - a) / (b - a), 0.0, 1.0); return t * t * (3.0 - 2.0 * t); }

constant int kBand = 12;
constant int kSun = 72;

[[ stitchable ]] half4 skyWorld(float2 p, half4 source, float2 R, float T, device const float *n, int count) {
    if (count < 92) { return source; }
    float2 sun = float2(n[kSun], n[kSun + 1]);
    float sunBand = n[kSun + 3];
    float3 sunColor = float3(n[kSun + 4], n[kSun + 5], n[kSun + 6]);
    float moon = n[kSun + 7], pulse = n[kSun + 8], cloud = n[kSun + 9];
    float L = n[kSun + 10], G = n[kSun + 11];
    float2 I = float2(n[kSun + 12], n[kSun + 13]);
    float4 H = float4(n[kSun + 14], n[kSun + 15], n[kSun + 16], n[kSun + 17]);
    float2 P = float2(n[kSun + 18], n[kSun + 19]);

    float3 col = float3(0.0);
    float lampDistance = length(p - I) / R.y;
    float lampMask = L > 0.001 ? ease(0.0, 1.0, (L * 1.7 - lampDistance) * 7.0) : 0.0;

    if (lampMask < 0.999) {
        float u = p.x / R.x - 0.5;
        float2 sd = p - sun; float ds = length(sd), sr = max(n[kSun + 2] * (1.0 + pulse * 0.05), 1.0);
        float through = 1.0;
        for (int i = 5; i >= 0; i--) {
            float fi = float(i);
            device const float *b = n + i * kBand;
            float d = p.y - (b[0] + (i == 0 ? 0.0 : 88.0 * u * u));
            float m = i == 0 ? 1.0 : ease(-0.8, 0.8, d);
            if (m > 0.001) {
                float3 ca = float3(b[3], b[4], b[5]), cb = float3(b[6], b[7], b[8]), cc = float3(b[9], b[10], b[11]);
                float stars = b[2];
                float v = clamp(d / max(b[1], 1.0), 0.0, 1.0);
                float3 k = v < 0.5 ? mix(ca, cb, v * 2.0) : mix(cb, cc, v * 2.0 - 1.0);
                bool near = abs(fi - sunBand) < 0.5;
                if (near) {
                    float ang = atan2(sd.y, sd.x);
                    float g = exp(-max(ds - sr, 0.0) / (sr * 0.62 + 20.0));
                    float ray = 0.82 + 0.18 * ns(float2(ang * 7.0, T * 0.18)) + 0.07 * sin(ang * 22.0 + T * 0.22) * (1.0 - ease(sr, sr * 3.0, ds));
                    k = mix(k, sunColor, clamp(g * 0.62 * ray * (1.0 - moon * 0.55), 0.0, 1.0));
                }
                if (i < 5 && cloud > 0.01 && (stars < 0.6 || stars > 1.0) && d > 0.0) {
                    float c = fbm(float2(p.x * 0.0065 + T * 0.012 + fi * 9.0, d * 0.021 + fi * 3.0));
                    float c2 = fbm(float2(p.x * 0.012 - T * 0.008, d * 0.045 + fi * 5.0 + 4.0));
                    float w = ease(0.48, 0.86, c * 0.72 + c2 * 0.34) * cloud * ease(6.0, 70.0, d) * (stars > 1.0 ? 1.0 - ease(0.2, 0.55, v) : 1.0);
                    k = mix(k, mix(cc, float3(1.0), 0.42), w * 0.42);
                }
                if (stars > 0.01) {
                    float2 q = p + float2(P.x * 0.3, P.y * 0.3 - b[0]); float2 id = floor(q / 26.0); float r = h21(id + fi);
                    if (r > 0.70) {
                        float2 o = float2(h21(id + 3.1), h21(id + 7.7)) * 0.7 + 0.15; float s = length(q - (id + o) * 26.0);
                        float tw = 0.55 + 0.45 * sin(T * (1.0 + r * 2.0) + r * 40.0);
                        float size = 1.5 * (0.5 + r * 0.6);
                        k += float3(1.0, 0.96, 0.88) * (1.0 - ease(0.1, size, s)) * tw * (stars > 1.0 ? (stars - 1.0) * ease(0.4, 0.8, v) : stars);
                    }
                }
                if (near) {
                    float disc = 1.0 - ease(sr - 0.9, sr + 0.9, ds);
                    if (disc > 0.0) {
                        float3 sc = mix(sunColor, float3(1.0, 0.985, 0.92), 0.35 * (1.0 - ease(0.0, sr, ds)));
                        if (moon > 0.01) { float cr = fbm(sd * 0.045 + 3.0) * 0.5 + fbm(sd * 0.11) * 0.25; sc = mix(sc, sc * (0.72 + 0.42 * cr), moon); }
                        k = mix(k, sc, disc);
                    }
                }
                if (i > 0) { k += mix(ca, float3(1.0), 0.35) * exp(-max(d, 0.0) / 7.0) * 0.26; }
                col += through * m * k;
                through *= 1.0 - m;
                if (through < 0.002) { break; }
            }
            if (i > 0) { through *= 1.0 - 0.28 * exp(min(d, 0.0) / 16.0); }
        }
    }

    if (lampMask > 0.001) {
        float2 lamp = float2(R.x * 0.5, H.y - H.w * 0.35);
        float r = length(p - lamp) / (R.y * 0.62);
        float fl = 0.95 + 0.05 * ns(float2(T * 2.3, 1.0));
        float2 q = p + P * 0.12;
        float2 g = wrap(q, 78.0) - 39.0, g2 = wrap(q + 39.0, 78.0) - 39.0;
        float s = min(star8(g, 22.5), abs(g2.x) + abs(g2.y) - 9.0);
        float2 gs = wrap((p - lamp) * 0.93 + lamp + P * 0.05, 78.0) - 39.0;
        float soft = 1.0 - ease(-16.0, 16.0, star8(gs, 22.0));
        float3 warm = mix(float3(1.0, 0.93, 0.74), float3(0.90, 0.45, 0.16), ease(0.0, 0.75, r));
        float amt = exp(-r * 1.25) * (0.25 + G * 1.15) * fl;
        float3 wood = float3(0.105, 0.062, 0.042) + float3(0.55, 0.24, 0.09) * soft * amt * 0.34;
        wood += float3(1.0, 0.62, 0.28) * (1.0 - ease(0.0, 5.0, abs(s))) * amt * 0.22;
        float3 lc = mix(wood, warm * (0.35 + amt * 0.95) + float3(0.05, 0.02, 0.0), 1.0 - ease(-1.1, 1.1, s));
        float hd = rbox(p - H.xy, H.zw, min(H.z, 96.0));
        lc = mix(lc, float3(0.115, 0.066, 0.046) + float3(0.34, 0.16, 0.06) * exp(-r * 2.2) * G * 0.5, 1.0 - ease(-1.0, 1.0, hd));
        lc += float3(1.0, 0.74, 0.38) * exp(-abs(hd) / 1.3) * (0.35 + G * 0.5);
        lc += float3(1.0, 0.6, 0.25) * exp(-max(hd, 0.0) / 20.0) * step(0.0, hd) * G * 0.10;
        float ring = exp(-abs(L * 1.7 - lampDistance - 0.07) * 26.0) * step(L, 0.985);
        col = mix(col, lc, lampMask) + float3(1.0, 0.7, 0.35) * ring * 0.5;
    }
    col += (h21(p * 3.0 + fract(T)) - 0.5) / 110.0;
    return half4(half3(col), 1.0h);
}
