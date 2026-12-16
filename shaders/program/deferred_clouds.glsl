// Nuages volumétriques à demi-résolution (colortex9, size.buffer = 0.5)
// Chaque texel couvre 2x2 pixels : on y lance le rayon jusqu'au point le plus lointain
// de ce bloc. Alpha < 0 : texel entièrement couvert par un terrain sous les nuages
// (rien à calculer), ignoré à la reconstruction.
#include "/lib/common.glsl"
#include "/lib/taa.glsl"
#include "/lib/skydata.glsl"
#include "/lib/clouds.glsl"

#ifdef VSH
out vec2 texcoord;
void main() {
    gl_Position = ftransform();
    texcoord = gl_MultiTexCoord0.xy;
}
#endif

#ifdef FSH
uniform sampler2D depthtex0;
uniform sampler2D colortex10; // historique des nuages (image précédente)
uniform mat4 gbufferPreviousModelView;
uniform mat4 gbufferPreviousProjection;
uniform vec3 previousCameraPosition;
in vec2 texcoord;

/* RENDERTARGETS: 9,10 */
layout(location = 0) out vec4 outClouds;
layout(location = 1) out vec4 outHistory;

// historique : alpha = 0,25 + T/2 si valide, -1 = terrain ; 0 ou 1 (contenu initial du tampon) = invalide
void writeOut(vec4 c) {
    outClouds = c;
    outHistory = c.a < 0.0 ? c : vec4(c.rgb, 0.25 + 0.5 * c.a);
}

vec3 lightDirW() { return normalize(mat3(gbufferModelViewInverse) * shadowLightPosition); }

void main() {
    writeOut(vec4(0.0, 0.0, 0.0, -1.0));
#if defined VOLUMETRIC_CLOUDS && !defined NETHER && !defined END
    ivec2 full = ivec2(viewWidth, viewHeight) - 1;
    ivec2 b = ivec2(gl_FragCoord.xy) * 2;
    float d0 = texelFetch(depthtex0, min(b, full), 0).r;
    float d1 = texelFetch(depthtex0, min(b + ivec2(1, 0), full), 0).r;
    float d2 = texelFetch(depthtex0, min(b + ivec2(0, 1), full), 0).r;
    float d3 = texelFetch(depthtex0, min(b + ivec2(1, 1), full), 0).r;
    float depth = max(max(d0, d1), max(d2, d3));

    vec3 viewPos = screenToView(texcoord, depth);
    vec3 dirW = normalize(mat3(gbufferModelViewInverse) * viewPos);
    bool sky = depth >= 1.0;
    float maxDist = sky ? 1e9 : length(viewPos);
    if (sky) {
        if (dirW.y <= 0.0 && cameraPosition.y <= CLOUD_HEIGHT) return;
    } else {
        float wy = viewToPlayer(viewPos).y + cameraPosition.y;
        if (max(wy, cameraPosition.y) <= CLOUD_HEIGHT || depth < HAND_DEPTH) return;
    }
    // historique reprojeté (nuages lointains : rotation seule), dans tous les profils :
    // le bruit du pas aléatoire est moyenné ici, sinon il ressort en grain quand la caméra tourne
    vec4 hist = vec4(-1.0);
    // près de la couche (ou dedans) la translation compte : pas de reprojection
    if (cameraPosition.y < CLOUD_HEIGHT - 120.0) {
        vec4 pc = gbufferPreviousProjection * vec4(mat3(gbufferPreviousModelView) * dirW, 0.0);
        if (pc.w > 1e-4) {
            vec2 puv = pc.xy / pc.w * 0.5 + 0.5;
            if (all(greaterThan(puv, vec2(0.0))) && all(lessThan(puv, vec2(1.0)))) {
                // bilinéaire sur les seuls texels valides : sans ça l'historique dérive en tournant
                vec2 res = vec2(viewWidth, viewHeight) * 0.5;
                vec2 p = puv * res - 0.5;
                ivec2 i0 = ivec2(floor(p));
                vec2 f = fract(p);
                vec4 sum = vec4(0.0); float ws = 0.0;
                for (int k = 0; k < 4; k++) {
                    ivec2 o = ivec2(k & 1, k >> 1);
                    vec4 h = texelFetch(colortex10, clamp(i0 + o, ivec2(0), ivec2(res) - 1), 0);
                    float w = (o.x == 1 ? f.x : 1.0 - f.x) * (o.y == 1 ? f.y : 1.0 - f.y);
                    if (h.a > 0.2 && h.a < 0.8) { sum += vec4(h.rgb, (h.a - 0.25) * 2.0) * w; ws += w; }
                }
                if (ws > 0.5) hist = sum / ws;
            }
        }
    }
#ifdef CLOUD_TEMPORAL
    // un texel sur 4 (motif 2x2 tournant) est recalculé à chaque image, les autres reprennent l'historique
    ivec2 hp = ivec2(gl_FragCoord.xy);
    int slot = (hp.x & 1) + 2 * (hp.y & 1);
    const int order[4] = int[4](0, 3, 1, 2);
    if (slot != order[frameCounter & 3] && hist.a >= 0.0) { writeOut(hist); return; }
#endif
    float dither = temporalDither(gl_FragCoord.xy);
    vec4 cl = renderClouds(dirW, lightDirW(), skyLightColor(), skyAmbientColor(), dither, CLOUD_STEPS, maxDist);
    cl = vec4(max(cl.rgb, vec3(0.0)), saturate(cl.a));
#ifdef CLOUD_TEMPORAL
    if (hist.a >= 0.0) cl = mix(hist, cl, 0.5);
#else
    // historique long (bruit invisible) ; raccourci quand la caméra se déplace vite (élytres) : pas de traînée
    float camMove = length(cameraPosition - previousCameraPosition);
    if (hist.a >= 0.0) cl = mix(hist, cl, mix(0.1, 0.5, saturate(camMove * 0.5)));
#endif
    writeOut(cl);
#endif
}
#endif
