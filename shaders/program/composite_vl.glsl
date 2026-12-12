// Brume + rayons volumétriques à demi-résolution (lus par la passe principale)
#include "/lib/fog.glsl"

#ifdef VSH
out vec2 texcoord;
void main() {
    gl_Position = ftransform();
    texcoord = gl_MultiTexCoord0.xy;
}
#endif

#ifdef FSH
/* RENDERTARGETS: 12 */
layout(location = 0) out vec4 outVL;

// Brume + rayons à demi-résolution : un texel = le pixel plein écran (2x, 2y)
void main() {
#if defined NETHER || defined END
    outVL = vec4(0.0, 0.0, 0.0, 1.0);
#else
    ivec2 px = ivec2(gl_FragCoord.xy) * 2;
    float depth = texelFetch(depthtex0, px, 0).r;
    if (isEyeInWater != 0 || depth < HAND_DEPTH) { outVL = vec4(0.0, 0.0, 0.0, 1.0); return; }
    bool sky = depth >= 1.0;
    vec3 viewPos = screenToView((vec2(px) + 0.5) / vec2(viewWidth, viewHeight), depth);
    vec3 dirW = normalize(mat3(gbufferModelViewInverse) * viewPos);
    float dist = sky ? far * 1.5 : length(viewPos);
    float border;
    float volDist = volumeDistance(sky, dist, dirW, viewPos, border);
    outVL = atmosphereVolume(dirW, volDist, temporalDither(gl_FragCoord.xy), sky);
#endif
}
#endif
