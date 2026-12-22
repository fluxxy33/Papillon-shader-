// Papillon Shaders 2.0 - lignes, contours (couleur seule) ; NONE : rien (ciel vanilla, nuages vanilla)
#include "/lib/common.glsl"
#ifdef VSH
out vec4 tint;
void main() { tint = gl_Color; gl_Position = ftransform(); gl_Position.xy += taaJitter() * gl_Position.w; }
#endif
#ifdef FSH
in vec4 tint;
/* RENDERTARGETS: 0 */
layout(location = 0) out vec4 outColor;
void main() {
#ifdef NONE
    discard;
#else
    outColor = vec4(toLinear(tint.rgb), tint.a);
#endif
}
#endif
