// Géométrie éclairée directement (main, particules, météo, émissifs, lignes)
#define SHADOW_SAMPLERS
#include "/lib/common.glsl"
#include "/lib/taa.glsl"
#include "/lib/materials.glsl"
#if defined HAND || defined PARTICLES || defined WEATHER
#include "/lib/lighting.glsl"
#endif

#ifdef VSH
out vec2 texcoord;
out vec2 lmcoord;
out vec4 glcolor;
out vec3 vNormal;
out vec3 vViewPos;

void main() {
    texcoord = (gl_TextureMatrix[0] * gl_MultiTexCoord0).xy;
    lmcoord = cleanLightmap((gl_TextureMatrix[1] * gl_MultiTexCoord1).xy);
    glcolor = gl_Color;
    vNormal = normalize(gl_NormalMatrix * gl_Normal);
    vec4 viewPos = gl_ModelViewMatrix * gl_Vertex;
    vViewPos = viewPos.xyz;
    gl_Position = gl_ProjectionMatrix * viewPos;
    applyTAAJitter(gl_Position);
}
#endif

#ifdef FSH
uniform sampler2D gtexture;
uniform int currentRenderedItemId;

in vec2 texcoord;
in vec2 lmcoord;
in vec4 glcolor;
in vec3 vNormal;
in vec3 vViewPos;

/* RENDERTARGETS: 0,2 */
layout(location = 0) out vec4 outColor;
layout(location = 1) out vec4 outMaterial;

void main() {
#ifdef BASIC
    vec4 c = glcolor;
    if (c.a < 0.004) discard;
    outColor = vec4(toLinear(c.rgb), c.a);
#else
    vec4 c = texture(gtexture, texcoord) * glcolor;
    if (c.a < 0.004) discard;

#if defined EMISSIVE_GEO
    outColor = vec4(toLinear(c.rgb) * 4.0 * EMISSIVE_STRENGTH, c.a);
#elif defined GLINT
    outColor = vec4(toLinear(c.rgb) * 1.6, c.a);
#elif defined WEATHER
    vec3 amb = skyAmbientColor() * (0.35 + 0.65 * lmcoord.y * lmcoord.y) + skyLightColor() * 0.15;
    amb += blockLightColor() * blockLightFalloff(lmcoord.x) * 0.5;
    outColor = vec4(toLinear(c.rgb) * amb * 1.4, c.a * 0.55);
#else
    if (c.a < 0.1) discard;
    SurfaceData s;
    s.albedo = toLinear(c.rgb);
    s.viewPos = vViewPos;
#ifdef PARTICLES
    // les particules font face à la caméra : éclairage "volumique"
    s.normal = -normalize(vViewPos);
    s.sss = 1.0;
#else
    s.normal = normalize(vNormal);
    s.sss = 0.0;
#endif
    s.lightmap = lmcoord;
    s.emission = 0.0;
    s.ao = 1.0;
    s.smoothness = 0.0;
    s.f0 = 0.0;
#ifdef HAND
    // objets lumineux tenus en main (item.properties)
    float sssDummy, em;
    getMaterial(currentRenderedItemId, c.rgb, sssDummy, em);
    s.emission = em;
#endif
#ifdef PARTICLES
    // particules lumineuses (flammes, lave, braises...) : lightmap au max
    if (lmcoord.x > 0.97 && luma(c.rgb) > 0.6) s.emission = 0.5;
#endif
    vec3 col = shadeSurface(s, temporalDither(gl_FragCoord.xy));
    outColor = vec4(col, c.a);
#endif
#endif
#if defined PARTICLES || defined WEATHER
    // marqueur proportionnel à l'opacité : une particule très transparente dessinée
    // avant l'éclairage différé laisse le terrain en dessous être éclairé normalement
    outMaterial = vec4(0.0, 0.0, 0.0, c.a);
#else
    outMaterial = vec4(0.0, 0.0, 0.0, 1.0);
#endif
}
#endif
