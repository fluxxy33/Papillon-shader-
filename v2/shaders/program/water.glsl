// Papillon Shaders 2.0 - eau (marqueur pour composite) et verres
#include "/lib/lighting.glsl"

#ifdef VSH
in vec4 mc_Entity;
out vec2 uv;
out vec2 lm;
out vec4 tint;
out vec3 playerPos;
out vec3 worldN;
flat out float isWater;
void main() {
    uv = (gl_TextureMatrix[0] * gl_MultiTexCoord0).xy;
    lm = lmNormalize((gl_TextureMatrix[1] * gl_MultiTexCoord1).xy);
    tint = gl_Color;
    vec4 viewPos = gl_ModelViewMatrix * gl_Vertex;
    playerPos = (gbufferModelViewInverse * viewPos).xyz;
    worldN = normalize(mat3(gbufferModelViewInverse) * (gl_NormalMatrix * gl_Normal));
    isWater = mc_Entity.x == 10010.0 ? 1.0 : 0.0;
    gl_Position = gl_ProjectionMatrix * viewPos; gl_Position.xy += taaJitter() * gl_Position.w;
}
#endif

#ifdef FSH
uniform sampler2D gtexture;
in vec2 uv;
in vec2 lm;
in vec4 tint;
in vec3 playerPos;
in vec3 worldN;
flat in float isWater;
/* RENDERTARGETS: 0,3 */
layout(location = 0) out vec4 outColor;
layout(location = 1) out vec4 outWater; // eau : (N.x, N.z, ciel + signe de N.y) dans [0,1] (10 bits : 511 = 0 exact, une eau plate reste plate) ; alpha 1 = remplace

void main() {
    if (isWater > 0.5) {
        // alpha 0 : l'image dessous reste intacte, composite fait réfraction et reflets
        outColor = vec4(0.0);
        vec3 n = normalize(worldN);
        outWater = vec4(n.xz * (511.0 / 1023.0) + 511.0 / 1023.0, lm.y * 0.49 + (n.y >= 0.0 ? 0.5 : 0.0), 1.0);
        return;
    }
    // verres, glace : teinte + reflet discret du ciel ; efface le marqueur d'eau derrière
    vec4 tex = texture(gtexture, uv) * tint;
    if (tex.a < 0.01) discard;
    vec3 V = normalize(playerPos);
    vec3 N = normalize(worldN);
    vec3 albedo = toLinear(tex.rgb);
    albedo = max(mix(vec3(luma(albedo)), albedo, 1.35), 0.0);
    vec3 lit = albedo * luma(shade(vec3(1.0), playerPos, N, lm, 0.0, 0.0)) * mix(2.2, 4.0, dayF(sunDirW().y)); // de jour le verre s'illumine // lumière neutre : le rouge ne s'éteint plus
    vec3 R = reflect(V, N);
    float fres = 0.04 + 0.96 * pow(1.0 - max(dot(-V, N), 0.0), 5.0);
    vec3 refl = skyGradient(vec3(R.x, abs(R.y), R.z), sunDirW()) * smoothstep(0.3, 0.9, lm.y);
    outColor = vec4(lit + refl * fres * 0.3, mix(tex.a, 1.0, 0.25 + fres * 0.3)); // verre teinté dominant
    outWater = vec4(0.0, 0.0, 0.0, 1.0);
}
#endif
