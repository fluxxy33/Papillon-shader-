// Éclairage différé : ombres, AO, végétation, PBR, pluie, ciel et nuages
#define SHADOW_SAMPLERS
#include "/lib/common.glsl"
#include "/lib/taa.glsl"
#include "/lib/lighting.glsl"
#include "/lib/sky.glsl"
uniform sampler2D colortex5; // exposition (texel 0,0) écrite par composite_bloom

/*
const int colortex0Format = RGBA16F;
const int colortex1Format = RGBA16;
const int colortex2Format = RGBA8;
const int colortex3Format = RGBA8;
const int colortex4Format = R11F_G11F_B10F; // bloom : RVB seul, moitié de la bande passante
const int colortex5Format = RGBA16F;
const int colortex6Format = RGBA16F;
const int colortex7Format = RGBA16F;
const int colortex8Format = RGBA16F;
const int colortex9Format = RGBA16F;
const int colortex10Format = RGBA16F;
const int colortex11Format = R16F; // carte d'ombre des nuages
const int colortex12Format = RGBA16F; // brume volumétrique demi-résolution (rvb diffusion, a transmittance)
const int shadowcolor0Format = R11F_G11F_B10F; // teinte/caustiques : RVB seul (alpha jamais lu)
const bool colortex5Clear = false;
const bool colortex7Clear = false;
const bool colortex10Clear = false;
const bool colortex11Clear = false; // réécrite entièrement à chaque image
const bool colortex12Clear = false; // idem
const bool colortex6Clear = false; // copie de la scène : réécrite entièrement ici avant toute lecture
const bool colortex9Clear = false; // nuages : réécrits entièrement dans deferred (premier writeOut)
const vec4 colortex0ClearColor = vec4(0.0, 0.0, 0.0, 0.0);
const vec4 colortex2ClearColor = vec4(0.0, 0.0, 0.0, 0.0);
const vec4 colortex3ClearColor = vec4(0.0, 0.0, 0.0, 0.0);
const bool colortex0MipmapEnabled = true;
const bool shadowHardwareFiltering = false;
const bool shadowcolor0Nearest = false;
const float wetnessHalflife = 300.0;
const float drynessHalflife = 120.0;
const float eyeBrightnessHalflife = 4.0;
*/

#ifdef VSH
out vec2 texcoord;
void main() {
    gl_Position = ftransform();
    texcoord = gl_MultiTexCoord0.xy;
}
#endif

#ifdef FSH
uniform sampler2D colortex0;
uniform sampler2D colortex1;
uniform sampler2D colortex2;
uniform sampler2D colortex3;
uniform sampler2D depthtex0;
uniform sampler2D colortex9;
uniform float rainBiome;

// Reconstruction des nuages (demi-résolution) : B-spline cubique 4x4 en ignorant les texels
// invalides (alpha < 0 : terrain sous les nuages). Plus doux que le bilinéaire : le grain
// résiduel du pas aléatoire (motif de 2 px) disparaît au lieu de scintiller
vec4 bsplineW(float f) {
    float f2 = f * f, f3 = f2 * f;
    return vec4((1.0 - f) * (1.0 - f) * (1.0 - f), 3.0 * f3 - 6.0 * f2 + 4.0, -3.0 * f3 + 3.0 * f2 + 3.0 * f + 1.0, f3) / 6.0;
}
vec4 sampleClouds(vec2 uv) {
    vec2 res = vec2(viewWidth, viewHeight) * 0.5;
    vec2 p = uv * res - 0.5;
    ivec2 i0 = ivec2(floor(p)) - 1;
    vec2 f = fract(p);
    vec4 wx = bsplineW(f.x), wy = bsplineW(f.y);
    ivec2 mx = ivec2(res) - 1;
    vec4 sum = vec4(0.0);
    float wsum = 0.0;
    for (int y = 0; y < 4; y++) {
        for (int x = 0; x < 4; x++) {
            vec4 c = texelFetch(colortex9, clamp(i0 + ivec2(x, y), ivec2(0), mx), 0);
            float w = wx[x] * wy[y];
            if (c.a >= 0.0) { sum += c * w; wsum += w; }
        }
    }
    return wsum > 1e-4 ? sum / wsum : vec4(0.0, 0.0, 0.0, 1.0);
}

in vec2 texcoord;

/* RENDERTARGETS: 0,6 */
layout(location = 0) out vec4 outColor;
layout(location = 1) out vec4 outCopy;

float viewZFromDepth(float depth) {
    float ndc = depth * 2.0 - 1.0;
    return (gbufferProjectionInverse[2][2] * ndc + gbufferProjectionInverse[3][2])
         / (gbufferProjectionInverse[2][3] * ndc + gbufferProjectionInverse[3][3]);
}

// Occlusion ambiante en espace écran (hémisphère orientée par la normale)
float computeSSAO(vec3 viewPos, vec3 N, float dither) {
#ifdef SSAO
    // au-delà de 160 blocs le rayon projeté fait < 3 px : invisible, on saute
    float aoFade = 1.0 - smoothstep(110.0, 160.0, -viewPos.z);
    if (aoFade <= 0.0) return 1.0;
    vec3 up = abs(N.y) < 0.99 ? vec3(0.0, 1.0, 0.0) : vec3(1.0, 0.0, 0.0);
    vec3 T = normalize(cross(up, N));
    vec3 B = cross(N, T);
    vec2 res = vec2(viewWidth, viewHeight);
    float occ = 0.0;
    float radius = SSAO_RADIUS;
    for (int i = 0; i < SSAO_SAMPLES; i++) {
        vec2 d = vogelDisk(i, SSAO_SAMPLES, dither * TAU);
        float h = sqrt(saturate(1.0 - dot(d, d)));
        float scale = mix(0.25, 1.0, fract(dither * 3.7 + float(i) * 0.618));
        vec3 s = viewPos + (T * d.x + B * d.y + N * (h + 0.1)) * radius * scale;
        vec3 sp = viewToScreen(s);
        if (sp.x < 0.0 || sp.x > 1.0 || sp.y < 0.0 || sp.y > 1.0) continue;
        float sd = texelFetch(depthtex0, ivec2(sp.xy * res), 0).r;
        if (sd < HAND_DEPTH) continue;
        float sz = viewZFromDepth(sd);
        float diff = sz - s.z;
        occ += step(0.03, diff) * saturate(radius * 1.5 / abs(viewPos.z - sz));
    }
    float ao = 1.0 - occ / float(SSAO_SAMPLES);
    return mix(1.0, pow(saturate(ao), SSAO_STRENGTH * 1.4), aoFade);
#else
    return 1.0;
#endif
}

void main() {
    ivec2 px = ivec2(gl_FragCoord.xy);
    float depth = texelFetch(depthtex0, px, 0).r;
    vec4 c0 = texelFetch(colortex0, px, 0);
    vec3 viewPos = screenToView(texcoord, depth);
    float dither = temporalDither(gl_FragCoord.xy);
    vec3 col;

    if (depth >= 1.0) {
        // ---------------- CIEL ----------------
        vec3 dirW = normalize(mat3(gbufferModelViewInverse) * viewPos);
        // la lune n'est ajoutée que si elle a réellement été dessinée (marqueur)
        float skyMark = texelFetch(colortex2, px, 0).b;
        vec3 moon = abs(skyMark - 0.25) < 0.1 ? max(c0.rgb, vec3(0.0)) : vec3(0.0);
        col = renderSkyBase(dirW) + moon;
#if defined VOLUMETRIC_CLOUDS && !defined NETHER && !defined END
        vec4 cl = sampleClouds(texcoord);
        col = col * cl.a + cl.rgb;
#endif
    } else {
        vec4 mat = texelFetch(colortex2, px, 0);
        if (mat.b < 0.5) {
            // déjà éclairé (main, particules...)
            col = c0.rgb;
        } else {
            vec4 c1 = texelFetch(colortex1, px, 0);
            vec4 c3 = texelFetch(colortex3, px, 0);
            SurfaceData s;
            s.albedo = toLinear(c0.rgb);
            s.viewPos = viewPos;
            s.normal = decodeNormal(c1.xy);
            s.lightmap = unpackLightmap(c1.z);
            s.sss = mat.r;
            // compense l'exposition auto (x4.5 la nuit) : sinon la lave et les blocs
            // lumineux saturent en blanc rosé dans le tonemap
            float expo = texelFetch(colortex5, ivec2(0), 0).r;
            float emScale = (expo > 0.0 && !isinf(expo)) ? clamp(pow(0.45 / expo, 0.75), 0.12, 1.2) : 1.0;
            s.emission = mat.g * 3.0 * emScale;
            s.smoothness = c3.r;
            s.f0 = c3.g;
            float vao = mix(1.0, c3.b, 0.85);
            s.ao = vao * (depth < HAND_DEPTH ? 1.0 : computeSSAO(viewPos, s.normal, dither));

#ifdef RAIN_PUDDLES
#if !defined NETHER && !defined END
            float wet = wetness * rainBiome * smoothstep(0.8, 0.95, s.lightmap.y);
            if (wet > 0.001) {
                vec3 worldN = mat3(gbufferModelViewInverse) * s.normal;
                vec3 wp = viewToPlayer(viewPos) + cameraPosition;
                vec2 pw = wrapWorld(wp.xz);
                float puddle = smoothstep(0.42, 0.62, valueNoise(pw * 0.28) * 0.7 + valueNoise(pw * 1.1) * 0.3);
                float up = saturate(worldN.y * 1.5 - 0.3);
                puddle *= up;
                s.albedo *= mix(1.0, 0.62, wet * (1.0 - puddle * 0.5));
                s.smoothness = max(s.smoothness, wet * mix(0.35 * up, 0.94, puddle));
                s.f0 = max(s.f0, 0.02);
                if (puddle * wet > 0.3) s.normal = mix(s.normal, mat3(gbufferModelView) * vec3(0.0, 1.0, 0.0), puddle * wet);
                s.normal = normalize(s.normal);
            }
#endif
#endif
            col = shadeSurface(s, dither);
        }
#if defined VOLUMETRIC_CLOUDS && !defined NETHER && !defined END
        // nuages devant le terrain (vol au-dessus des nuages, sommets dans la couche)
        if (depth >= HAND_DEPTH) {
            vec3 dirW = normalize(mat3(gbufferModelViewInverse) * viewPos);
            float wy = viewToPlayer(viewPos).y + cameraPosition.y;
            if (max(wy, cameraPosition.y) > CLOUD_HEIGHT) {
                vec4 cl = sampleClouds(texcoord);
                col = col * cl.a + cl.rgb;
            }
        }
#endif
    }
    col = max(col, vec3(0.0));
    outColor = vec4(col, 1.0);
    outCopy = vec4(col, 1.0);
}
#endif
