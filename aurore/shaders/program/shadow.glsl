// Papillon Aurore - carte d'ombre (distordue), plantes ondulantes comme à l'écran
#include "/lib/lighting.glsl"
uniform mat4 shadowModelViewInverse;
#ifdef VSH
in vec4 mc_Entity;
in vec2 mc_midTexCoord;
out vec2 uv;
out vec4 tint;
void main() {
    uv = (gl_TextureMatrix[0] * gl_MultiTexCoord0).xy;
    tint = gl_Color;
    vec4 sv = gl_ModelViewMatrix * gl_Vertex;
    vec3 playerPos = (shadowModelViewInverse * sv).xyz;
    playerPos += wave(playerPos + cameraPosition, mc_Entity.x, gl_MultiTexCoord0.t < mc_midTexCoord.t);
    // l'eau ne projette pas d'ombre (la lumière la traverse)
    if (mc_Entity.x == 10010.0) { gl_Position = vec4(10.0); return; }
    vec4 clip = gl_ProjectionMatrix * (shadowModelView * vec4(playerPos, 1.0));
    gl_Position = vec4(distortShadow(clip.xyz), 1.0);
}
#endif
#ifdef FSH
uniform sampler2D gtexture;
in vec2 uv;
in vec4 tint;
layout(location = 0) out vec4 outColor;
void main() {
    vec4 c = texture(gtexture, uv) * tint;
    if (c.a < 0.1) discard;
    outColor = c;
}
#endif
