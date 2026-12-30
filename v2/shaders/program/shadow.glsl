// Papillon Shaders - carte d'ombre (distordue), plantes ondulantes comme à l'écran
#include "/lib/lighting.glsl"
uniform mat4 shadowModelViewInverse;
#ifdef VSH
in vec4 mc_Entity;
in vec2 mc_midTexCoord;
#ifndef SOLID
out vec2 uv;
out vec4 tint;
flat out float isWater;
#endif
void main() {
    vec4 sv = gl_ModelViewMatrix * gl_Vertex;
#ifndef SOLID
    uv = (gl_TextureMatrix[0] * gl_MultiTexCoord0).xy;
    tint = gl_Color;
    isWater = mc_Entity.x == 10010.0 ? 1.0 : 0.0;
    if (mc_Entity.x >= 10001.0 && mc_Entity.x <= 10007.0) // seules ces plantes et la lave ondulent
        sv.xyz += mat3(shadowModelView) * wave((shadowModelViewInverse * sv).xyz + cameraPosition, mc_Entity.x, gl_MultiTexCoord0.t < mc_midTexCoord.t);
#endif
    gl_Position = vec4(distortShadow((gl_ProjectionMatrix * sv).xyz), 1.0);
}
#endif
#ifdef FSH
uniform sampler2D gtexture;
#ifndef SOLID
in vec2 uv;
in vec4 tint;
flat in float isWater;
#endif
layout(location = 0) out vec4 outColor;
#ifdef MC_RENDER_STAGE_CLOUDS
uniform int renderStage;
#endif
void main() {
#ifdef SOLID
    outColor = vec4(1.0); // bloc plein : seule sa profondeur compte
#else
#ifdef MC_RENDER_STAGE_CLOUDS
    // Iris envoie les nuages vanilla dans la passe d'ombre : taches crénelées au sol sinon
    if (renderStage == MC_RENDER_STAGE_CLOUDS) discard;
#endif
    if (isWater > 0.5) { outColor = vec4(1.0, 1.0, 1.0, 0.0); return; } // marqueur : caustiques
    vec4 c = texture(gtexture, uv) * tint;
    if (c.a < 0.1) discard;
    outColor = vec4(c.rgb, 1.0);
#endif
}
#endif
