// Passe d'ombre : carte de profondeur distordue + couleur des translucides
#include "/lib/common.glsl"
#include "/lib/shadows.glsl"
#include "/lib/waving.glsl"
#include "/lib/materials.glsl"

uniform mat4 shadowModelViewInverse;

#ifdef VSH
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
    blockId = 0;
    gl_Position = vec4(-10.0, -10.0, -10.0, 1.0);
#else
    texcoord = (gl_TextureMatrix[0] * gl_MultiTexCoord0).xy;
    glcolor = gl_Color;
    blockId = int(mc_Entity.x + 0.5);
    vec2 lm = cleanLightmap((gl_TextureMatrix[1] * gl_MultiTexCoord1).xy);

    vec4 viewPos = gl_ModelViewMatrix * gl_Vertex;
    vec3 playerPos = (shadowModelViewInverse * viewPos).xyz;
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
in vec2 texcoord;
in vec4 glcolor;
in vec3 worldPos;
flat in int blockId;

/* RENDERTARGETS: 0 */
layout(location = 0) out vec4 shadowColorOut;

void main() {
    if (blockId == ID_WATER) {
#ifdef WATER_CAUSTICS
        float c = waterCaustics(worldPos.xz);
        shadowColorOut = vec4(vec3(0.62, 0.86, 1.0) * c, 1.0);
#else
        shadowColorOut = vec4(0.62, 0.86, 1.0, 1.0);
#endif
        return;
    }
    vec4 col = texture(gtexture, texcoord) * vec4(glcolor.rgb, 1.0);
    if (col.a < 0.1) discard;
    // verre teinté : la lumière prend la couleur du verre
    vec3 tint = mix(vec3(1.0), toLinear(col.rgb), sqrt(col.a));
    shadowColorOut = vec4(tint * (1.0 - col.a * 0.25), 1.0);
}
#endif
