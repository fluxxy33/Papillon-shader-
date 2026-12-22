// Papillon Shaders 2.0 - particules, pluie, objets simples (RAW : sans éclairage, ex. fissures, reflet d'enchantement)
#include "/lib/common.glsl"
#ifdef VSH
out vec2 uv;
out vec2 lm;
out vec4 tint;
void main() {
    uv = (gl_TextureMatrix[0] * gl_MultiTexCoord0).xy;
    lm = lmNormalize((gl_TextureMatrix[1] * gl_MultiTexCoord1).xy);
    tint = gl_Color;
    gl_Position = ftransform(); gl_Position.xy += taaJitter() * gl_Position.w;
}
#endif
#ifdef FSH
uniform sampler2D gtexture;
in vec2 uv;
in vec2 lm;
in vec4 tint;
/* RENDERTARGETS: 0 */
layout(location = 0) out vec4 outColor;
void main() {
    vec4 tex = texture(gtexture, uv) * tint;
    if (tex.a < 0.02) discard;
#if defined RAW
    outColor = tex;
#elif defined EMISSIVE
    outColor = vec4(toLinear(tex.rgb) * 3.0, tex.a);
#else
    float sunH = sunDirW().y;
    vec3 light = skyAmbient(sunH) * lm.y * 1.4 + vec3(1.0, 0.58, 0.28) * pow(lm.x, 3.0) * 2.2 + 0.02;
#if !defined NETHER && !defined END
    light += directLight(sunH) * 0.5 * lm.y * lm.y;
#else
    light += toLinear(fogColor) * 0.5;
#endif
#ifdef WEATHER
    tex.a *= 0.5;
#endif
    outColor = vec4(toLinear(tex.rgb) * light, tex.a);
#endif
}
#endif
