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

// 5 échantillons bilinéaires décalés en diagonale = filtre en tente 4x4 texels
vec3 tentLod(vec2 uv, float lod) {
    vec2 t = exp2(lod) / vec2(viewWidth, viewHeight);
    vec3 c = textureLod(colortex0, uv, lod).rgb * 0.5;
    c += textureLod(colortex0, uv + t * vec2( 1.0,  1.0), lod).rgb * 0.125;
    c += textureLod(colortex0, uv + t * vec2(-1.0,  1.0), lod).rgb * 0.125;
    c += textureLod(colortex0, uv + t * vec2( 1.0, -1.0), lod).rgb * 0.125;
    c += textureLod(colortex0, uv + t * vec2(-1.0, -1.0), lod).rgb * 0.125;
    return c;
}

void main() {
    vec3 bloom = vec3(0.0);
#ifdef BLOOM
    float wsum = 0.0;
    for (int i = 2; i <= 7; i++) {
        float lod = float(i);
        float w = 1.0 / (1.0 + lod * 0.3);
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
        // clé d'exposition (mesurée en jeu : 0,15 donnait des scènes ~25 % plus
        // sombres que les références) ; plafond relevé pour des nuits lisibles
        // sous l'eau : clé plus basse, ambiance plus sombre et plus dense
        // (sinon l'exposition auto rattrape tout assombrissement du brouillard)
        // le jour un peu plus bas (0,19), la nuit inchangée (0,21)
        float sunY = normalize(mat3(gbufferModelViewInverse) * sunPosition).y;
        float key = isEyeInWater == 1 ? 0.12 : mix(0.21, 0.115, smoothstep(-0.05, 0.06, sunY));
        float target = clamp(key / avg, 0.06, mix(3.6, 6.0, rainStrength * float(eyeBrightnessSmooth.y) / 240.0)); // plafond : nuits sombres mais lisibles ; orage dehors (pas sous terre) : adaptation plus forte
        if (!(prev > 0.0) || isinf(prev) || isnan(prev)) prev = target;
        float speed = target > prev ? 1.1 : 2.2; // les yeux s'adaptent plus vite à la lumière
        exposure = mix(prev, target, 1.0 - exp(-frameTime * speed));
    }
#else
    float eye = float(eyeBrightnessSmooth.y) / 240.0;
    exposure = mix(3.6, 0.35, eye);
#endif
    outExposure = vec4(exposure, 0.0, 0.0, 1.0);
}
#endif
