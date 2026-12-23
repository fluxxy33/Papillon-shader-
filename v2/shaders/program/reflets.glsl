// Papillon Shaders 2.0 - nuages reflétés dans l'eau, un pixel sur 4 (rangés dans le coin bas gauche de colortex5)
#include "/lib/water.glsl"
#ifdef VSH
void main() { gl_Position = ftransform(); }
#endif
#ifdef FSH
uniform sampler2D depthtex0;
/* RENDERTARGETS: 5 */
layout(location = 0) out vec4 outClouds;

void main() {
    outClouds = vec4(0.0, 0.0, 0.0, -1.0); // pas calculé
#if defined VOLUMETRIC_CLOUDS && !defined NETHER && !defined END
    ivec2 px = ivec2(gl_FragCoord.xy) * 2 + cloudOffset(), hi = ivec2(viewWidth, viewHeight) - 1;
    if (px.x > hi.x || px.y > hi.y) return;
    vec3 wn;
    float wsky, h0, window;
    float depth = texelFetch(depthtex0, px, 0).r;
    if (!waterAt(px, wn, wsky) || depth >= 1.0) return;
    vec3 viewPos = screenToView((vec2(px) + 0.5) / vec2(viewWidth, viewHeight), depth);
    vec3 playerPos = mat3(gbufferModelViewInverse) * viewPos + gbufferModelViewInverse[3].xyz, V = normalize(playerPos);
    vec3 N = waterNormal(wn, (playerPos + cameraPosition).xz, wsky, h0);
    if (isEyeInWater == 1 && dot(V, N) > 0.0) N = -N;
    vec3 Rw = waterSkyDir(V, N, window);
    if (window <= 0.0 || waterSsr(viewPos, V, N, wn).a > 0.98) return;
    outClouds = volumetricClouds(Rw, sunDirW(), cloudDither(), max(CLOUD_STEPS / 3, 8), 1e6);
    outClouds.rgb *= outClouds.a; // prémultiplié : se mélange sans liseré
#endif
}
#endif
