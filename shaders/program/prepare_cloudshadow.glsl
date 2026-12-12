// Carte d'ombre des nuages (colortex11, 256x256 fixe) : calculée une fois par image
// dans le plan des nuages, centrée sur la projection de la caméra le long de la lumière.
// Les ombres au sol, le volumétrique et l'eau la lisent en une seule texture.
#define NO_CLOUD_SHADOW_MAP // ce pass écrit la carte, il ne la lit pas
#include "/lib/common.glsl"
#include "/lib/clouds.glsl"

#ifdef VSH
void main() { gl_Position = ftransform(); }
#endif

#ifdef FSH
/* RENDERTARGETS: 11 */
layout(location = 0) out vec4 outShadow;

uniform sampler2D colortex11; // contenu de l'image précédente (tampon alterné)

void main() {
    float v = 1.0;
#if defined CLOUD_SHADOWS && defined VOLUMETRIC_CLOUDS && !defined NETHER && !defined END
    // une image sur deux : on garde la carte précédente (nuages et soleil bougent très peu
    // en une image ; le décalage dû à la caméra reste bien sous un texel de 8 blocs)
    if ((frameCounter & 1) == 1) { outShadow = texelFetch(colortex11, ivec2(gl_FragCoord.xy), 0); return; }
    vec3 Lw = normalize(mat3(gbufferModelViewInverse) * shadowLightPosition);
    if (Lw.y >= 0.03) {
        vec2 rel = (gl_FragCoord.xy / float(CLOUD_SHADOW_MAP_RES) * 2.0 - 1.0) * CLOUD_SHADOW_MAP_RANGE;
        float tc = (CLOUD_SHADOW_PLANE - cameraPosition.y) / Lw.y;
        vec3 p = vec3(cameraPosition.x + Lw.x * tc + rel.x, CLOUD_SHADOW_PLANE, cameraPosition.z + Lw.z * tc + rel.y);
        v = cloudShadowAtPlane(p, Lw);
    }
#endif
    outShadow = vec4(v, 0.0, 0.0, 1.0);
}
#endif
