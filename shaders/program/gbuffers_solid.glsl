// Géométrie opaque (terrain, entités, blocs-entités) -> G-buffer pour l'éclairage différé
#include "/lib/common.glsl"
#include "/lib/waving.glsl"
#include "/lib/taa.glsl"
#include "/lib/materials.glsl"

#ifdef VSH
in vec4 mc_Entity;
in vec2 mc_midTexCoord;
in vec4 at_tangent;
uniform int entityId;
uniform int blockEntityId;

out vec2 texcoord;
out vec2 lmcoord;
out vec4 glcolor;
out vec3 vNormal;
out vec4 vTangent;
out float plantH;
flat out int blockId;

void main() {
    texcoord = (gl_TextureMatrix[0] * gl_MultiTexCoord0).xy;
    lmcoord = cleanLightmap((gl_TextureMatrix[1] * gl_MultiTexCoord1).xy);
    glcolor = gl_Color;
    vNormal = normalize(gl_NormalMatrix * gl_Normal);
    vTangent = vec4(gl_NormalMatrix * at_tangent.xyz, at_tangent.w);
#if defined TERRAIN
    blockId = int(mc_Entity.x + 0.5);
#elif defined BLOCK
    blockId = blockEntityId;
#else
    blockId = entityId;
#endif
    vec4 viewPos = gl_ModelViewMatrix * gl_Vertex;
    plantH = 1.0; // entités / blocs-entités : pas d'occlusion de plante (sinon Iris l'initialise à 0)
#ifdef TERRAIN
    vec3 playerPos = (gbufferModelViewInverse * viewPos).xyz;
    // hauteur dans la plante (0 pied, 1 sommet) : occlusion entre les brins
    float top = texcoord.y < mc_midTexCoord.y ? 1.0 : 0.0;
    plantH = blockId == ID_PLANT ? top : blockId == ID_TALL_LOWER ? top * 0.5 : blockId == ID_TALL_UPPER ? 0.5 + 0.5 * top : 1.0;
    vec3 waved = applyWaving(playerPos, blockId, texcoord.y < mc_midTexCoord.y, lmcoord.y);
    if (waved != playerPos) gl_Position = gl_ProjectionMatrix * (gbufferModelView * vec4(waved, 1.0));
    else gl_Position = gl_ProjectionMatrix * viewPos;
#else
    gl_Position = gl_ProjectionMatrix * viewPos;
#endif
    applyTAAJitter(gl_Position);
}
#endif

#ifdef FSH
uniform sampler2D gtexture;
uniform sampler2D normals;
uniform sampler2D specular;
uniform vec4 entityColor;

in vec2 texcoord;
in vec2 lmcoord;
in vec4 glcolor;
in vec3 vNormal;
in vec4 vTangent;
in float plantH;
flat in int blockId;

/* RENDERTARGETS: 0,1,2,3 */
layout(location = 0) out vec4 outAlbedo;
layout(location = 1) out vec4 outNormal;
layout(location = 2) out vec4 outMaterial;
layout(location = 3) out vec4 outSpecular;

// Portail de l'End : champ d'étoiles en parallaxe
vec3 endPortal() {
    vec3 viewDir = normalize(screenToView(gl_FragCoord.xy / vec2(viewWidth, viewHeight), gl_FragCoord.z));
    vec3 d = mat3(gbufferModelViewInverse) * viewDir;
    vec3 col = vec3(0.01, 0.02, 0.03);
    for (int i = 1; i <= 6; i++) {
        float depth = float(i) * 0.8;
        vec2 p = (cameraPosition.xz + d.xz / max(abs(d.y), 0.15) * depth) * (0.6 + float(i) * 0.25);
        p += frameTimeCounter * 0.03 * float(i);
        vec2 cell = floor(p * 6.0);
        float h = hash12(cell + float(i) * 13.1);
        float star = step(0.94, h) * smoothstep(0.45, 0.0, length(fract(p * 6.0) - 0.5));
        vec3 tint = mix(vec3(0.2, 0.9, 0.8), vec3(0.6, 0.4, 1.0), hash12(cell + 3.0));
        col += star * tint * (1.0 - float(i) * 0.12);
    }
    return col;
}

void main() {
    vec4 albedo = texture(gtexture, texcoord);
#ifdef TERRAIN
    albedo.rgb *= glcolor.rgb;
    float vao = glcolor.a * mix(0.45, 1.0, sqrt(saturate(plantH))); // separateAo = true
#else
    albedo *= glcolor;
    float vao = 1.0;
#endif
    if (albedo.a < 0.1) discard;

#ifdef ENTITIES
    if (blockId == ENT_LIGHTNING) albedo = vec4(glcolor.rgb, 1.0);
    albedo.rgb = mix(albedo.rgb, entityColor.rgb, entityColor.a);
#endif

    float sss, emission;
    getMaterial(blockId, albedo.rgb, sss, emission);

#ifdef BLOCK
    if (blockId == ID_END_PORTAL) {
        albedo.rgb = endPortal();
        emission = 1.0;
    }
#endif

    vec3 N = normalize(vNormal);
#ifdef NORMAL_MAPPING
    vec4 nm = texture(normals, texcoord);
    if (dot(nm, nm) > 0.0001 && dot(vTangent.xyz, vTangent.xyz) > 0.01) {
        vec2 nxy = nm.xy * 2.0 - 1.0;
        if (abs(nxy.x) + abs(nxy.y) > 0.01) {
            vec3 T = normalize(vTangent.xyz);
            T = normalize(T - N * dot(T, N));
            vec3 B = cross(N, T) * (vTangent.w < 0.0 ? -1.0 : 1.0);
            vec3 tn = vec3(nxy, sqrt(saturate(1.0 - dot(nxy, nxy))));
            N = normalize(mat3(T, B, N) * tn);
        }
        if (nm.b > 0.0) vao *= mix(1.0, nm.b, 0.75); // AO LabPBR
    }
#endif
#if defined GENERATED_NORMALS && defined TERRAIN
    // pas de normal map : relief déduit de la luminance de la texture (voisins dans la même tuile)
    // shortcut: tuiles supposées alignées sur 16 px, faux au bord des textures non 16 px (packs HD)
    if (N == normalize(vNormal) && dot(vTangent.xyz, vTangent.xyz) > 0.01) {
        float fade = 1.0 - smoothstep(12.0, 40.0, length(screenToView(gl_FragCoord.xy / vec2(viewWidth, viewHeight), gl_FragCoord.z)));
        if (fade > 0.0) {
            ivec2 tc = ivec2(texcoord * vec2(textureSize(gtexture, 0)));
            ivec2 org = tc & ~15, lc = tc & 15;
            #define HT(dx, dy) luma(texelFetch(gtexture, org + ((lc + ivec2(dx, dy)) & 15), 0).rgb)
            float hr = HT(1, 0), hl = HT(-1, 0), hu = HT(0, 1), hd = HT(0, -1), hc = HT(0, 0);
            #undef HT
            vec2 g = vec2(hr - hl, hu - hd);
            // creux (texel plus sombre que ses voisins) : micro-ombrage visible même face à la lumière
            float cavity = saturate((0.25 * (hr + hl + hu + hd) - hc) * 4.0);
            vao *= 1.0 - 0.45 * cavity * fade * min(GENERATED_NORMALS_STRENGTH, 1.5);
            vec3 T = normalize(vTangent.xyz);
            T = normalize(T - N * dot(T, N));
            vec3 B = cross(N, T) * (vTangent.w < 0.0 ? -1.0 : 1.0);
            vec3 tn = normalize(vec3(-g * GENERATED_NORMALS_STRENGTH * fade, 1.0));
            N = normalize(mat3(T, B, N) * tn);
        }
    }
#endif

    vec4 spec = vec4(0.0);
#ifdef SPECULAR_MAPPING
    spec = texture(specular, texcoord);
    if (spec.a > 0.0 && spec.a < 0.999) emission = max(emission, spec.a * 1.2);
#endif

    outAlbedo = vec4(albedo.rgb, 1.0);
    // tous les tampons de données ont alpha = 1 : un mélange éventuel ne peut pas les corrompre
    outNormal = vec4(encodeNormal(N), packLightmap(lmcoord), 1.0);
    outMaterial = vec4(sss, saturate(emission / 3.0), 1.0, 1.0);
    outSpecular = vec4(spec.rg, vao, 1.0);
}
#endif
