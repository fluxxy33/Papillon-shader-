// Bloom (pyramide de mipmaps filtrée) + exposition automatique lissée
#include "/lib/common.glsl"

#ifdef VSH
out vec2 texcoord;
void main() {
    gl_Position = ftransform();
    texcoord = gl_MultiTexCoord0.xy;
}
#endif

#ifdef FSH
uniform sampler2D colortex0;
uniform sampler2D colortex5;

in vec2 texcoord;

/* RENDERTARGETS: 4,5 */
layout(location = 0) out vec4 outBloom;
layout(location = 1) out vec4 outExposure;

vec3 tentLod(vec2 uv, float lod) {
    vec2 t = exp2(lod) / vec2(viewWidth, viewHeight);
    vec3 c = textureLod(colortex0, uv, lod).rgb * 4.0;
    c += textureLod(colortex0, uv + vec2( t.x, 0.0), lod).rgb * 2.0;
    c += textureLod(colortex0, uv + vec2(-t.x, 0.0), lod).rgb * 2.0;
    c += textureLod(colortex0, uv + vec2(0.0,  t.y), lod).rgb * 2.0;
    c += textureLod(colortex0, uv + vec2(0.0, -t.y), lod).rgb * 2.0;
    c += textureLod(colortex0, uv + t, lod).rgb;
    c += textureLod(colortex0, uv - t, lod).rgb;
    c += textureLod(colortex0, uv + vec2(t.x, -t.y), lod).rgb;
    c += textureLod(colortex0, uv + vec2(-t.x, t.y), lod).rgb;
    return c / 16.0;
}

void main() {
    vec3 bloom = vec3(0.0);
#ifdef BLOOM
    float wsum = 0.0;
    for (int i = 1; i <= 7; i++) {
        float lod = float(i);
        float w = 1.0 / (1.0 + lod * 0.35);
        bloom += tentLod(texcoord, lod) * w;
        wsum += w;
    }
    bloom /= wsum;
#endif
    outBloom = vec4(max(bloom, vec3(0.0)), 1.0);

    // ---------- exposition automatique ----------
    float exposure = 1.0;
#ifdef AUTO_EXPOSURE
    ivec2 px = ivec2(gl_FragCoord.xy);
    float prev = texelFetch(colortex5, ivec2(0), 0).r;
    if (px != ivec2(0)) {
        // seul le pixel (0,0) fait la mesure : les autres ne coûtent rien
        exposure = prev;
    } else {
        // moyenne logarithmique pondérée au centre, sur une grille 32x18 (niveau 0)
        float logSum = 0.0, wSum = 0.0;
        vec2 res = vec2(viewWidth, viewHeight);
        for (int y = 0; y < 18; y++) {
            for (int x = 0; x < 32; x++) {
                vec2 p = (vec2(x, y) + 0.5) / vec2(32.0, 18.0);
                float w = exp(-dot(p - 0.5, p - 0.5) * 4.0);
                float l = luma(texelFetch(colortex0, ivec2(p * res), 0).rgb);
                logSum += log(clamp(l, 1e-5, 1e3)) * w;
                wSum += w;
            }
        }
        float avg = exp(logSum / wSum);
        float target = clamp(0.115 / avg, 0.06, 4.5);
        if (!(prev > 0.0) || isinf(prev) || isnan(prev)) prev = target;
        float speed = target > prev ? 1.1 : 2.2; // les yeux s'adaptent plus vite à la lumière
        exposure = mix(prev, target, 1.0 - exp(-frameTime * speed));
    }
#else
    float eye = float(eyeBrightnessSmooth.y) / 240.0;
    exposure = mix(6.0, 0.35, eye);
#endif
    outExposure = vec4(exposure, 0.0, 0.0, 1.0);
}
#endif
