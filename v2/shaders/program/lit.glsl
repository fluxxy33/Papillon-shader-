// Papillon Shaders 2.0 - terrain, entités, blocs-entités, main : éclairage direct à l'écriture
#include "/lib/lighting.glsl"

#ifdef VSH
in vec4 mc_Entity;
in vec2 mc_midTexCoord;
out vec2 uv;
out vec2 lm;
out vec4 tint;
out vec3 playerPos;
out vec3 worldN;
flat out float blockId;
void main() {
    uv = (gl_TextureMatrix[0] * gl_MultiTexCoord0).xy;
    lm = lmNormalize((gl_TextureMatrix[1] * gl_MultiTexCoord1).xy);
    tint = gl_Color;
    vec4 viewPos = gl_ModelViewMatrix * gl_Vertex;
    playerPos = (gbufferModelViewInverse * viewPos).xyz;
    worldN = normalize(mat3(gbufferModelViewInverse) * (gl_NormalMatrix * gl_Normal));
#ifdef TERRAIN
    blockId = mc_Entity.x;
    playerPos += wave(playerPos + cameraPosition, blockId, gl_MultiTexCoord0.t < mc_midTexCoord.t);
    viewPos = gbufferModelView * vec4(playerPos, 1.0);
#else
    blockId = 0.0;
#endif
    gl_Position = gl_ProjectionMatrix * viewPos;
}
#endif

#ifdef FSH
uniform sampler2D gtexture;
uniform vec4 entityColor;
in vec2 uv;
in vec2 lm;
in vec4 tint;
in vec3 playerPos;
in vec3 worldN;
flat in float blockId;
/* RENDERTARGETS: 0 */
layout(location = 0) out vec4 outColor;
void main() {
    vec4 tex = texture(gtexture, uv);
#ifdef TERRAIN
    // AO vanilla séparée (separateAo) : douce, pour garder le relief des coins
    tex.rgb *= tint.rgb * mix(1.0, tint.a, 0.85);
    tex.a *= 1.0;
#else
    tex *= tint;
#endif
    if (tex.a < 0.1) discard;
#ifdef ENTITIES
    tex.rgb = mix(tex.rgb, entityColor.rgb, entityColor.a);
#endif
    vec3 albedo = toLinear(tex.rgb);
    float sss = (blockId == 10001.0 || blockId == 10002.0 || blockId == 10003.0 || blockId == 10004.0 || blockId == 10008.0 || blockId == 10014.0) ? 1.0 : 0.0;
    float emissive = 0.0;
    if (blockId >= 10100.0 && blockId < 10130.0) emissive = smoothstep(0.35, 0.9, luma(tex.rgb)) + 0.15;
    if (blockId == 10007.0) emissive = 1.0;
    vec3 N = normalize(worldN);
    // feuillage : normale vers le haut (éclairage homogène, pas de faces noires)
    if (sss > 0.0) N = normalize(mix(N, vec3(0.0, 1.0, 0.0), 0.5));
    vec3 col = shade(albedo, playerPos, N, lm, sss, emissive);
    outColor = vec4(col, 1.0);
}
#endif
