#ifndef TAA_GLSL
#define TAA_GLSL
#include "/lib/common.glsl"

const vec2 TAA_OFFSETS[8] = vec2[8](
    vec2( 0.125, -0.375), vec2(-0.125,  0.375),
    vec2( 0.625,  0.125), vec2( 0.375, -0.625),
    vec2(-0.625,  0.625), vec2(-0.875, -0.125),
    vec2( 0.375,  0.875), vec2( 0.875, -0.875)
);

void applyTAAJitter(inout vec4 pos) {
#ifdef TAA
    pos.xy += TAA_OFFSETS[frameCounter % 8] * pos.w / vec2(viewWidth, viewHeight);
#endif
}

// Bruit qui change à chaque image (convergé par le TAA)
float temporalDither(vec2 fragCoord) {
#ifdef TAA
    return fract(ign(fragCoord) + float(frameCounter % 64) * 0.618034);
#else
    return ign(fragCoord);
#endif
}
#endif
