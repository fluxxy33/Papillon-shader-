// Passe d'ombre : carte de profondeur distordue + couleur des translucides
// + écriture des blocs dans le volume de voxels (lumière colorée)
#ifdef IRIS_FEATURE_CUSTOM_IMAGES
#extension GL_ARB_shader_image_load_store : enable
#endif
#include "/lib/common.glsl"
#include "/lib/voxel.glsl"
#include "/lib/shadows.glsl"
#include "/lib/waving.glsl"
#include "/lib/materials.glsl"

uniform mat4 shadowModelViewInverse;

#ifdef VSH
#ifdef USE_VOXEL_LIGHT
layout(r32ui) uniform uimage3D voxelImg;
in vec4 at_midBlock;
uniform int renderStage;

void writeVoxel(vec3 playerPos, int id) {
    // les 4 sommets d'une face écrivent la même case : un seul suffit (4 consécutifs contiennent toujours un multiple de 4)
    if ((gl_VertexID & 3) != 0) return;
#ifdef MC_RENDER_STAGE_TERRAIN_SOLID
    // terrain seulement (les entités n'écrivent pas) ; NONE accepté au cas où la
    // passe d'ombre ne renseigne pas l'étape de rendu
    if (renderStage != MC_RENDER_STAGE_NONE && renderStage != MC_RENDER_STAGE_TERRAIN_SOLID && renderStage != MC_RENDER_STAGE_TERRAIN_CUTOUT
     && renderStage != MC_RENDER_STAGE_TERRAIN_CUTOUT_MIPPED && renderStage != MC_RENDER_STAGE_TERRAIN_TRANSLUCENT) return;
#endif
    vec3 center = playerPos + cameraPosition + at_midBlock.xyz / 64.0;
    ivec3 v = ivec3(floor(center)) - voxelOrigin(cameraPosition);
    if (any(lessThan(v, ivec3(0))) || any(greaterThanEqual(v, VOXEL_SIZE))) return;
    uint code = voxelCodeFromId(id);
    if (code != 0u) imageAtomicMax(voxelImg, v, code);
}
#endif
in vec4 mc_Entity;
in vec2 mc_midTexCoord;
out vec2 texcoord;
out vec4 glcolor;
out vec3 worldPos;
flat out int blockId;

void main() {
#if defined NETHER || defined END
    // pas d'ombres ici : géométrie rejetée, sorties initialisées (évite les avertissements d'Iris)
    texcoord = vec2(0.0);
    glcolor = vec4(0.0);
    worldPos = vec3(0.0);
    blockId = int(mc_Entity.x + 0.5);
#ifdef USE_VOXEL_LIGHT
    writeVoxel((shadowModelViewInverse * (gl_ModelViewMatrix * gl_Vertex)).xyz, blockId);
#endif
    gl_Position = vec4(-10.0, -10.0, -10.0, 1.0);
#else
    texcoord = (gl_TextureMatrix[0] * gl_MultiTexCoord0).xy;
    glcolor = gl_Color;
    blockId = int(mc_Entity.x + 0.5);
    vec2 lm = cleanLightmap((gl_TextureMatrix[1] * gl_MultiTexCoord1).xy);

    vec4 viewPos = gl_ModelViewMatrix * gl_Vertex;
    vec3 playerPos = (shadowModelViewInverse * viewPos).xyz;
#ifdef USE_VOXEL_LIGHT
    writeVoxel(playerPos, blockId);
#endif
    vec3 waved = applyWaving(playerPos, blockId, texcoord.y < mc_midTexCoord.y, lm.y);
    worldPos = waved + cameraPosition;
    if (waved != playerPos) gl_Position = gl_ProjectionMatrix * shadowModelView * vec4(waved, 1.0);
    else gl_Position = gl_ProjectionMatrix * viewPos;
    gl_Position.xyz = distortShadow(gl_Position.xyz);
#endif
}
#endif

#ifdef FSH
#include "/lib/water.glsl"
uniform sampler2D gtexture;
uniform int renderStage;
in vec2 texcoord;
in vec4 glcolor;
in vec3 worldPos;
flat in int blockId;

/* RENDERTARGETS: 0 */
layout(location = 0) out vec4 shadowColorOut;

void main() {
#ifdef SHADOW_SOLID
    // programme des blocs pleins (shadow_solid) : sans discard, le test de profondeur précoce
    // élimine le recouvrement ; la couleur des opaques n'est jamais lue
    shadowColorOut = vec4(1.0);
#else
    if (blockId == ID_WATER) {
#ifdef WATER_CAUSTICS
        // au-delà de 64 blocs, la valeur moyenne des caustiques (~0,73) : le fond y est noyé par l'absorption,
        // et l'océan entier de la carte d'ombre ne paie plus 40 évaluations de vagues par texel
        // shortcut: moyenne mesurée pour WAVE_HEIGHT 1.0, à recalculer si la valeur par défaut change
        float cd = length(worldPos.xz - cameraPosition.xz);
        float c = cd < 64.0 ? mix(waterCaustics(worldPos.xz), 0.73, smoothstep(48.0, 64.0, cd)) : 0.73;
        // moyenne ~1 : les caustiques redistribuent la lumière sans assombrir le fond
        shadowColorOut = vec4(vec3(0.9, 0.97, 1.0) * c * 1.35, 1.0);
#else
        shadowColorOut = vec4(0.9, 0.97, 1.0, 1.0);
#endif
        return;
    }
#ifdef MC_RENDER_STAGE_TERRAIN_SOLID
    // blocs pleins : ni test alpha ni teinte (la couleur d'ombre des opaques n'est jamais lue)
    if (renderStage == MC_RENDER_STAGE_TERRAIN_SOLID) { shadowColorOut = vec4(1.0); return; }
#endif
    vec4 col = texture(gtexture, texcoord) * vec4(glcolor.rgb, 1.0);
    if (col.a < 0.1) discard;
    // verre teinté : la lumière prend la couleur du verre
    vec3 lin = toLinear(col.rgb);
    vec3 tint = mix(vec3(1.0), lin / max(max(lin.r, max(lin.g, lin.b)), 1e-3), sqrt(col.a)); // teinte saturée
    shadowColorOut = vec4(tint * (1.0 - col.a * 0.25), 1.0);
#endif
}
#endif
