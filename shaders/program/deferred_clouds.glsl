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
in vec2 texcoord;

/* RENDERTARGETS: 9 */
layout(location = 0) out vec4 outClouds;

vec3 lightDirW() { return normalize(mat3(gbufferModelViewInverse) * shadowLightPosition); }

void main() {
    outClouds = vec4(0.0, 0.0, 0.0, -1.0);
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
    float dither = temporalDither(gl_FragCoord.xy);
    vec4 cl = renderClouds(dirW, lightDirW(), skyLightColor(), skyAmbientColor(), dither, CLOUD_STEPS, maxDist);
    outClouds = vec4(max(cl.rgb, vec3(0.0)), saturate(cl.a));
#endif
}
#endif
