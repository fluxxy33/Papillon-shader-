// Papillon Shaders - terrain, entités, blocs-entités, main : éclairage direct à l'écriture
#include "/lib/lighting.glsl"

#ifdef VSH
in vec4 mc_Entity;
in vec2 mc_midTexCoord;
in vec4 at_tangent;
out vec2 uv;
out vec4 worldT;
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
    worldT = vec4(mat3(gbufferModelViewInverse) * (gl_NormalMatrix * at_tangent.xyz), at_tangent.w);
#ifdef TERRAIN
    blockId = mc_Entity.x;
    playerPos += wave(playerPos + cameraPosition, blockId, gl_MultiTexCoord0.t < mc_midTexCoord.t);
    viewPos = gbufferModelView * vec4(playerPos, 1.0);
#else
    blockId = 0.0;
#endif
    gl_Position = gl_ProjectionMatrix * viewPos; gl_Position.xy += taaJitter() * gl_Position.w;
}
#endif

#ifdef FSH
uniform sampler2D gtexture;
uniform sampler2D normals;
uniform sampler2D specular;
uniform vec4 entityColor;
in vec2 uv;
in vec2 lm;
in vec4 tint;
in vec3 playerPos;
in vec3 worldN;
in vec4 worldT;
flat in float blockId;
/* RENDERTARGETS: 0,1 */
layout(location = 0) out vec4 outColor;
layout(location = 1) out vec4 outAlbedo; // couleur propre ; alpha : 1 sec, 0,5 mouillé, 0 rien d'écrit
void main() {
#ifdef TAA
    vec4 tex = texture(gtexture, uv, -0.5); // le TAA lisse : on peut garder des textures plus nettes
#else
    vec4 tex = texture(gtexture, uv);
#endif
#ifdef TERRAIN
    // AO vanilla séparée (separateAo) : douce, pour garder le relief des coins
    // feuilles : plus légère de jour, sinon elle s'ajoute aux ombres et l'arbre devient noir
    tex.rgb *= tint.rgb * mix(1.0, tint.a, blockId == 10004.0 ? mix(0.85, 0.4, dayF(sunDirW().y)) : 0.85);
#else
    tex *= tint;
#endif
#ifndef SOLID
    if (tex.a < 0.1) discard; // blocs pleins : pas de test, la carte graphique écarte les pixels cachés avant de les calculer
#endif
#ifdef ENTITIES
    tex.rgb = mix(tex.rgb, entityColor.rgb, entityColor.a);
#endif
    vec3 albedo = toLinear(tex.rgb);
    float sss = (blockId == 10001.0 || blockId == 10002.0 || blockId == 10003.0 || blockId == 10004.0 || blockId == 10008.0 || blockId == 10014.0) ? 1.0 : 0.0;
    float emissive = 0.0;
    if (blockId >= 10100.0 && blockId < 10130.0) emissive = (smoothstep(0.35, 0.9, luma(tex.rgb)) + 0.15) * 0.55; // glowstone & co : pas de blanc brûlé
    vec2 lmL = lm;
#ifdef TERRAIN
    if (blockId == 10007.0) {
        // lave : la texture du jeu, telle quelle ; sa propre lumière de bloc la brûlerait en jaune
        lmL.x = 0.0;
#if defined NETHER || defined END
        emissive = 0.55;
#else
        emissive = mix(1.0, 0.62, dayF(sunDirW().y));
#endif
        // relief de la houle : crêtes et pentes d'un côté plus vives, creux et autre pente plus sombres (mêmes vagues que la géométrie)
        if (worldN.y > 0.5) {
            vec2 p = playerPos.xz + cameraPosition.xz;
            float h = lavaSwell(p), slope = (lavaSwell(p + vec2(0.35, 0.21)) - h) / 0.41;
            emissive *= max(1.0 + 0.32 * h + 0.75 * slope, 0.35);
        }
    }
#endif
    vec3 N = normalize(worldN);
    vec3 Ng = N;
#ifdef PBR
    // LabPBR : normal map (xy) et carte spéculaire (r lissé, g réflectance, a émission)
    vec4 nm = texture(normals, uv);
    vec4 sp = texture(specular, uv);
    if (nm.a > 0.0 && dot(worldT.xyz, worldT.xyz) > 0.01) {
        vec2 nxy = nm.xy * 2.0 - 1.0;
        vec3 tn = vec3(nxy, sqrt(saturate(1.0 - dot(nxy, nxy))));
        vec3 T = normalize(worldT.xyz);
        vec3 B = cross(N, T) * sign(worldT.w);
        N = normalize(mat3(T, B, N) * tn);
    }
    if (sp.a > 0.0 && sp.a < 1.0) emissive = max(emissive, sp.a);
#endif
    // feuillage : normale vers le haut (éclairage homogène, pas de faces noires)
    if (sss > 0.0) N = normalize(N + vec3(0.0, 0.95, 0.0)); // 0.95 et pas 1 : le dessous des feuilles donnerait un vecteur nul
    vec3 col = shade(albedo, playerPos, N, lmL, sss, emissive);
#ifdef PBR
    float smoothness = sp.r;
    if (smoothness > 0.05) {
        vec3 V = normalize(playerPos);
        vec3 R = reflect(V, N);
        bool metal = sp.g > 0.9;
        vec3 F0 = metal ? albedo : vec3(max(sp.g, 0.02));
        float fres = pow(1.0 - max(dot(-V, N), 0.0), 5.0);
        vec3 F = F0 + (1.0 - F0) * fres;
        vec3 sunW = sunDirW();
        // reflet du ciel (flou selon la rugosité via un ciel plus terne) + tache du soleil
        vec3 env = skyGradient(vec3(R.x, abs(R.y), R.z), sunW) * smoothstep(0.4, 0.95, lm.y);
        env = mix(vec3(luma(env)), env, smoothness);
        float rough = (1.0 - smoothness) * (1.0 - smoothness);
        float a2 = max(rough * rough, 0.002);
        vec3 H = normalize(lightDirW() - V);
        float NdH = max(dot(N, H), 0.0);
        float D = a2 / (PI * pow(NdH * NdH * (a2 - 1.0) + 1.0, 2.0));
        vec3 sh = shadowAt(playerPos, Ng, max(dot(Ng, lightDirW()), 0.0));
        vec3 spec = directLight(sunW.y) * sh * D * max(dot(N, lightDirW()), 0.0) * 0.25;
        col = (metal ? col * 0.15 : col * (1.0 - F * smoothness)) + (env * smoothness + spec) * F;
    }
#endif
    outColor = vec4(col, 1.0);
    float wet = 0.0;
    // #ifdef seul sur sa ligne, sans commentaire derrière : sinon Iris ne reconnaît pas l'option
#ifdef WET_GROUND
#if defined TERRAIN && !defined NETHER && !defined END
    // flaques : creux d'un bruit large ; seulement à ciel ouvert, sur le dessus des blocs
    if (rainStrength * rainBiome > 0.0 && sss == 0.0 && emissive == 0.0) {
        vec2 wp = playerPos.xz + cameraPosition.xz;
        wet = rainStrength * rainBiome * smoothstep(0.9, 1.0, worldN.y) * smoothstep(0.88, 0.97, lm.y) * (0.25 + 0.75 * smoothstep(0.48, 0.58, vnoise(wp * 0.35) * 0.7 + vnoise(wp * 1.1) * 0.3));
        outColor.rgb *= 1.0 - 0.35 * wet; // la matière mouillée fonce
    }
#endif
#endif
    outAlbedo = vec4(albedo, 1.0 - 0.5 * wet);
}
#endif
