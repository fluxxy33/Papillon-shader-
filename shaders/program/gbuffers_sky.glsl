// Ciel vanilla : le ciel de base est remplacé (calculé en différé),
// seule la lune (et les ciels personnalisés des packs) est conservée.
#include "/lib/common.glsl"
#include "/lib/taa.glsl"

#ifdef VSH
out vec2 texcoord;
out vec4 glcolor;
void main() {
    texcoord = (gl_TextureMatrix[0] * gl_MultiTexCoord0).xy;
    glcolor = gl_Color;
    gl_Position = ftransform();
}
#endif

#ifdef FSH
uniform sampler2D gtexture;
uniform int renderStage;
in vec2 texcoord;
in vec4 glcolor;
/* RENDERTARGETS: 0,2 */
layout(location = 0) out vec4 outColor;
layout(location = 1) out vec4 outMaterial;
void main() {
#ifdef SKYBASIC
    discard;
#else
#ifdef MC_RENDER_STAGE_SUN
    if (renderStage == MC_RENDER_STAGE_SUN) discard;
#endif
    vec4 c = texture(gtexture, texcoord) * glcolor;
    if (c.a < 0.01) discard;
#if defined END
    discard;
#elif defined NETHER
    outColor = vec4(toLinear(c.rgb) * 0.5, c.a);
#else
    float moonBoost = 2.5;
    outColor = vec4(toLinear(c.rgb) * moonBoost * (1.0 - rainStrength * 0.8), c.a);
#endif
    outMaterial = vec4(0.0, 0.0, 0.25, 1.0); // marqueur "astre" lu par deferred
#endif
}
#endif
