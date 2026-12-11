#include <CoreImage/CoreImage.h>
using namespace metal;

static inline float hash21_lr(float2 p) {
    float3 p3 = fract(float3(p.xyx) * 0.1031);
    p3 += dot(p3, p3.yzx + 33.33);
    return fract((p3.x + p3.y) * p3.z);
}

static inline float valueNoise_lr(float2 p) {
    float2 i = floor(p);
    float2 f = fract(p);
    float2 u = f * f * (3.0 - 2.0 * f);
    float a = hash21_lr(i);
    float b = hash21_lr(i + float2(1.0, 0.0));
    float c = hash21_lr(i + float2(0.0, 1.0));
    float d = hash21_lr(i + float2(1.0, 1.0));
    return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

static inline float3 rgbToHSL_lr(float3 c) {
    float maxC = max(c.r, max(c.g, c.b));
    float minC = min(c.r, min(c.g, c.b));
    float l = 0.5 * (maxC + minC);
    float d = maxC - minC;
    if (d < 1e-5) {
        return float3(0.0, 0.0, l);
    }
    float s = d / max(1.0 - abs(2.0 * l - 1.0), 1e-4);
    float h = 0.0;
    if (maxC == c.r) {
        h = (c.g - c.b) / d + (c.g < c.b ? 6.0 : 0.0);
    } else if (maxC == c.g) {
        h = (c.b - c.r) / d + 2.0;
    } else {
        h = (c.r - c.g) / d + 4.0;
    }
    h *= 60.0;
    if (h >= 360.0) h -= 360.0;
    if (h < 0.0) h += 360.0;
    return float3(h, clamp(s, 0.0, 1.0), clamp(l, 0.0, 1.0));
}

static inline float hue2rgb_lr(float p, float q, float tIn) {
    float t = tIn;
    if (t < 0.0) t += 1.0;
    if (t > 1.0) t -= 1.0;
    if (t < 1.0 / 6.0) return p + (q - p) * 6.0 * t;
    if (t < 0.5) return q;
    if (t < 2.0 / 3.0) return p + (q - p) * (2.0 / 3.0 - t) * 6.0;
    return p;
}

static inline float3 hslToRGB_lr(float3 hsl) {
    float h = hsl.x / 360.0;
    h = h - floor(h);
    float s = clamp(hsl.y, 0.0, 1.0);
    float l = clamp(hsl.z, 0.0, 1.0);
    if (s < 1e-5) {
        return float3(l);
    }
    float q = l < 0.5 ? (l * (1.0 + s)) : (l + s - l * s);
    float p = 2.0 * l - q;
    return float3(
        hue2rgb_lr(p, q, h + 1.0 / 3.0),
        hue2rgb_lr(p, q, h),
        hue2rgb_lr(p, q, h - 1.0 / 3.0)
    );
}

static inline void computeHSLBandMix_lr(
    float hDeg,
    float4 h1, float4 h2,
    float4 s1, float4 s2,
    float4 l1, float4 l2,
    thread float &dHue,
    thread float &dSat,
    thread float &dLum
) {
    // 8 Lightroom Hue Centers: Red=0, Orange=30, Yellow=60, Green=120, Aqua=180, Blue=240, Purple=275, Magenta=315, RedWrap=360
    float centers[9] = { 0.0, 30.0, 60.0, 120.0, 180.0, 240.0, 275.0, 315.0, 360.0 };
    float hues[9] = { h1.x, h1.y, h1.z, h1.w, h2.x, h2.y, h2.z, h2.w, h1.x };
    float sats[9] = { s1.x, s1.y, s1.z, s1.w, s2.x, s2.y, s2.z, s2.w, s1.x };
    float lums[9] = { l1.x, l1.y, l1.z, l1.w, l2.x, l2.y, l2.z, l2.w, l1.x };

    int seg = 0;
    for (int i = 0; i < 8; i++) {
        if (hDeg >= centers[i] && hDeg < centers[i + 1]) {
            seg = i;
            break;
        }
    }

    float span = max(centers[seg + 1] - centers[seg], 1.0);
    float t = clamp((hDeg - centers[seg]) / span, 0.0, 1.0);
    float w = t * t * (3.0 - 2.0 * t);

    dHue = mix(hues[seg], hues[seg + 1], w);
    dSat = mix(sats[seg], sats[seg + 1], w);
    dLum = mix(lums[seg], lums[seg + 1], w);
}

extern "C" {
    namespace coreimage {

        // 1. Lightroom Parametric Tone Mapping (preserves RAW super-white headroom recovery!)
        float4 lightroomToneMap(
            sample_t s,
            float contrast,
            float highlights,
            float shadows,
            float whites,
            float blacks
        ) {
            float3 c = max(s.rgb, float3(0.0));

            // Recover RAW super-white headroom (> 0.65 up to ~3.0) when highlights < 0
            float peak = max(c.r, max(c.g, c.b));
            if (highlights < -0.001 && peak > 0.62) {
                float amt = clamp(-highlights, 0.0, 1.0);
                float excess = peak - 0.62;
                float compressed = 0.62 + (excess / (1.0 + excess * (1.35 * amt + 0.25))) * (1.0 - 0.22 * amt);
                c *= (compressed / max(peak, 1e-5));
            }

            c = clamp(c, 0.0, 1.0);
            float luma = dot(c, float3(0.2126, 0.7152, 0.0722));
            float newLuma = luma;

            // Highlights (-1..+1): smooth upper tone zone [0.45..1.0]
            if (abs(highlights) > 0.001) {
                float hMask = smoothstep(0.38, 0.92, newLuma) * (1.0 - pow(newLuma, 6.0) * 0.35);
                newLuma += highlights * 0.22 * hMask;
            }

            // Shadows (-1..+1): smooth lower-mid tone zone [0.0..0.58]
            if (abs(shadows) > 0.001) {
                float sMask = (1.0 - smoothstep(0.08, 0.62, newLuma)) * smoothstep(0.0, 0.06, newLuma + 0.03);
                newLuma += shadows * 0.24 * sMask;
            }

            // Whites (-1..+1): upper white point stretch
            if (abs(whites) > 0.001) {
                float wMask = pow(clamp(newLuma, 0.0, 1.0), 1.65);
                newLuma += whites * 0.20 * wMask;
            }

            // Blacks (-1..+1): deep toe lift or crush
            if (abs(blacks) > 0.001) {
                float bMask = pow(1.0 - clamp(newLuma, 0.0, 1.0), 2.1);
                newLuma += blacks * 0.18 * bMask;
            }

            newLuma = clamp(newLuma, 0.0, 1.0);

            // Filmic S-Curve Contrast (-1..+1) around mid-grey 0.5
            if (abs(contrast) > 0.001) {
                float centered = newLuma - 0.5;
                float sCurve = centered + contrast * 0.26 * sin(centered * 3.14159265);
                newLuma = clamp(0.5 + sCurve, 0.0, 1.0);
            }

            // Recombine luminance change while keeping natural color ratios
            float ratio = (luma > 1e-4) ? (newLuma / luma) : 1.0;
            float3 scaled = c * ratio;
            float3 additive = c + (newLuma - luma);
            float3 outRGB = clamp(mix(scaled, additive, 0.35), 0.0, 1.0);
            return float4(outRGB, s.a);
        }

        // 2. 8-Channel HSL Color Mixer & B&W Color Filter Mixer
        float4 hsl8ChannelMixer(
            sample_t s,
            float4 hue1, float4 hue2,
            float4 sat1, float4 sat2,
            float4 lum1, float4 lum2,
            float bwFlag
        ) {
            float3 rgb = clamp(s.rgb, 0.0, 1.0);
            float3 hsl = rgbToHSL_lr(rgb);

            float dHue = 0.0;
            float dSat = 0.0;
            float dLum = 0.0;
            computeHSLBandMix_lr(hsl.x, hue1, hue2, sat1, sat2, lum1, lum2, dHue, dSat, dLum);

            float chromaGate = smoothstep(0.02, 0.16, hsl.y);

            if (bwFlag > 0.5) {
                float baseLuma = dot(rgb, float3(0.2126, 0.7152, 0.0722));
                float filtered = clamp(baseLuma * (1.0 + dLum * 0.55 * chromaGate) + dLum * 0.08 * chromaGate, 0.0, 1.0);
                return float4(float3(filtered), s.a);
            }

            // Hue shift: +/- 32 degrees max
            float newH = hsl.x + dHue * 32.0 * chromaGate;
            if (newH >= 360.0) newH -= 360.0;
            if (newH < 0.0) newH += 360.0;

            // Saturation shift: [-1..+1]
            float newS = hsl.y;
            if (dSat >= 0.0) {
                newS = hsl.y + (1.0 - hsl.y) * dSat * 0.75 * chromaGate;
            } else {
                newS = hsl.y * (1.0 + dSat);
            }
            newS = clamp(newS, 0.0, 1.0);

            // Luminance shift: [-1..+1] gated by chroma so white clouds & greys remain clean
            float lumShift = dLum * 0.32 * chromaGate * (1.0 - abs(2.0 * hsl.z - 1.0) * 0.45);
            float newL = clamp(hsl.z + lumShift, 0.0, 1.0);

            float3 outRGB = hslToRGB_lr(float3(newH, newS, newL));
            return float4(clamp(outRGB, 0.0, 1.0), s.a);
        }

        // 3. Atmospheric Dehaze & Matte Fade
        float4 dehazeAndFade(sample_t s, float dehaze, float fade) {
            float3 c = clamp(s.rgb, 0.0, 1.0);

            if (abs(dehaze) > 0.001) {
                if (dehaze > 0.0) {
                    float minCh = min(c.r, min(c.g, c.b));
                    float veil = minCh * dehaze * 0.42;
                    c = clamp((c - veil) / max(1.0 - veil * 0.88, 0.25), 0.0, 1.0);
                } else {
                    float mist = clamp(-dehaze, 0.0, 1.0) * 0.32;
                    c = mix(c, float3(0.82, 0.85, 0.90), mist * (1.0 - c * 0.35));
                }
            }

            if (fade > 0.001) {
                float lift = clamp(fade, 0.0, 1.0) * 0.16;
                c = lift + c * (1.0 - lift * 0.72);
            }

            return float4(clamp(c, 0.0, 1.0), s.a);
        }

        // 4. Split-Toning / Color Grading (Shadows & Highlights + Balance)
        float4 splitToneGrading(
            sample_t s,
            float4 shadowTone,
            float4 highlightTone,
            float balance
        ) {
            float3 c = clamp(s.rgb, 0.0, 1.0);
            float luma = dot(c, float3(0.2126, 0.7152, 0.0722));
            float pivot = clamp(0.5 - balance * 0.25, 0.18, 0.82);

            float shStrength = clamp(shadowTone.w, 0.0, 1.0);
            if (shStrength > 0.001) {
                float shMask = 1.0 - smoothstep(0.0, pivot + 0.15, luma);
                float3 tinted = mix(c, shadowTone.rgb * (luma * 1.15 + 0.08), 0.65);
                c = mix(c, tinted, shMask * shStrength * 0.55);
            }

            float hiStrength = clamp(highlightTone.w, 0.0, 1.0);
            if (hiStrength > 0.001) {
                float hiMask = smoothstep(max(0.0, pivot - 0.15), 1.0, luma);
                float3 tinted = 1.0 - (1.0 - c) * (1.0 - highlightTone.rgb * 0.65);
                c = mix(c, tinted, hiMask * hiStrength * 0.50);
            }

            return float4(clamp(c, 0.0, 1.0), s.a);
        }

        // 5. Optical Vignette (-1..+1) & Photographic Grain (0..1)
        float4 vignetteAndGrain(
            sample_t s,
            float vignette,
            float midpoint,
            float grain,
            float4 extent,
            destination dest
        ) {
            float3 c = clamp(s.rgb, 0.0, 1.0);
            float2 uv = (dest.coord() - extent.xy) / max(extent.zw, float2(1.0));

            if (abs(vignette) > 0.001) {
                float longEdge = max(extent.z, extent.w);
                float2 aspect = extent.zw / max(longEdge, 1.0);
                float2 d = (uv - 0.5) * aspect * 2.0;
                float dist = length(d);
                float inner = mix(0.18, 0.72, clamp(midpoint, 0.0, 1.0));
                float falloff = smoothstep(inner, inner + 0.82, dist);
                if (vignette < 0.0) {
                    c *= (1.0 + vignette * 0.78 * falloff);
                } else {
                    c = mix(c, float3(1.0), vignette * 0.68 * falloff);
                }
            }

            if (grain > 0.001) {
                float longEdge = max(extent.z, extent.w);
                float2 aspect = extent.zw / max(longEdge, 1.0);
                float2 gCoord = uv * aspect * 1150.0 + float2(17.3, 41.9);
                float n1 = valueNoise_lr(gCoord);
                float n2 = valueNoise_lr(gCoord * 1.85 + float2(63.1, 22.7));
                float noise = (n1 * 0.6 + n2 * 0.4) - 0.5;
                float luma = dot(c, float3(0.2126, 0.7152, 0.0722));
                float midWeight = 0.25 + 0.75 * (4.0 * luma * (1.0 - luma));
                c += float3(noise * clamp(grain, 0.0, 1.0) * 0.16 * midWeight);
            }

            return float4(clamp(c, 0.0, 1.0), s.a);
        }
    }
}
