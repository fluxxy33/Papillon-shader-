// Papillon Shaders - lumière locale à l'écran (occlusion des creux, rebond d'une surface à l'autre) et nuages du ciel, en demi-résolution
#include "/lib/common.glsl"
#include "/lib/vclouds.glsl"
#ifdef VSH
void main() { gl_Position = ftransform(); }
#endif
#ifdef FSH
uniform sampler2D colortex0;
uniform sampler2D depthtex0;
/* RENDERTARGETS: 5 */
layout(location = 0) out vec4 outLight;

vec3 viewAt(ivec2 q) {
    return screenToView((vec2(q) + 0.5) / vec2(viewWidth, viewHeight), texelFetch(depthtex0, q, 0).r);
}

void main() {
    outLight = vec4(0.0, 0.0, 0.0, 1.0);
    // demi-résolution, rangée dans le coin bas gauche de la texture : 4 fois moins de pixels
    ivec2 px = ivec2(gl_FragCoord.xy) * 2, hi = ivec2(viewWidth, viewHeight) - 1;
    if (px.x > hi.x || px.y > hi.y) return;
    float depth = texelFetch(depthtex0, px, 0).r;
#if defined VOLUMETRIC_CLOUDS && !defined NETHER && !defined END
    if (depth >= 1.0) {
        vec2 uv = (vec2(px + cloudOffset()) + 0.5) / vec2(viewWidth, viewHeight);
        vec3 dir = normalize(mat3(gbufferModelViewInverse) * screenToView(uv - taaJitter() * 0.5, 1.0));
        outLight = volumetricClouds(dir, sunDirW(), cloudDither(), CLOUD_STEPS, 1e6);
        outLight.rgb *= outLight.a; // prémultiplié : se mélange sans liseré
        return;
    }
#endif
#ifdef END
#ifdef AURORA
    if (depth >= 1.0) {
        vec2 uv = (vec2(px + cloudOffset()) + 0.5) / vec2(viewWidth, viewHeight);
        outLight.rgb = endAurora(normalize(mat3(gbufferModelViewInverse) * screenToView(uv - taaJitter() * 0.5, 1.0)));
        return;
    }
#endif
#endif
    if (depth <= 0.57 || depth >= 1.0) return; // main et ciel
#if defined SSAO || defined SSGI
    vec3 P = viewAt(px);
    float fade = smoothstep(110.0, 60.0, -P.z);
    if (fade <= 0.0) return;
    // normale d'après la profondeur : du côté le plus proche, pour ne pas déborder des arêtes
    vec3 l = P - viewAt(max(px - ivec2(1, 0), ivec2(0))), r = viewAt(min(px + ivec2(1, 0), hi)) - P;
    vec3 d = P - viewAt(max(px - ivec2(0, 1), ivec2(0))), u = viewAt(min(px + ivec2(0, 1), hi)) - P;
    vec3 N = normalize(cross(abs(l.z) < abs(r.z) ? l : r, abs(d.z) < abs(u.z) ? d : u));
    float pxPerBlock = gbufferProjection[1][1] * 0.5 * viewHeight / -P.z;
    // tramage 4x4 (moyenné par la passe suivante), décalé à chaque image
    vec2 b = mod(floor(gl_FragCoord.xy), 4.0);
    float n = temporal(fract(dot(floor(b * 0.5), vec2(0.5, 0.75)) * 0.25 + dot(mod(b, 2.0), vec2(0.5, 0.75)) + 0.03125));
    mat2 rot = turn(n * 6.2832);
#ifdef SSAO
    const float R = 1.3; // rayon en blocs
    float rad = min(R * pxPerBlock, viewHeight * 0.3), s = 0.0;
    for (int i = 0; i < 8; i++) {
        float f = (float(i) + n) / 8.0;
        vec3 v = viewAt(clamp(px + ivec2(rot * golden(i, 0.0) * (f * rad + 1.0)), ivec2(0), hi)) - P;
        float d2 = dot(v, v);
        s += max(dot(v, N) - 0.02 - 0.0015 * -P.z, 0.0) / sqrt(d2 + 1e-4) * saturate(1.0 - d2 / (R * R));
    }
    outLight.a = mix(1.0, saturate(1.0 - s / 8.0 * 2.2), fade);
#endif
#ifdef SSGI
    const float G = 6.0;
    float radG = min(G * pxPerBlock, viewHeight * 0.45);
    vec3 gi = vec3(0.0);
    for (int i = 0; i < 10; i++) {
        float f = (float(i) + n) / 10.0;
        ivec2 q = px + ivec2(rot * golden(i, 1.0) * (f * f * radG + 1.5));
        if (q != clamp(q, ivec2(0), hi)) continue;
        vec3 v = viewAt(q) - P;
        float d2 = dot(v, v), k = saturate(1.0 - d2 / (G * G)) * max(dot(v, N) / sqrt(d2 + 1e-4) - 0.05, 0.0); // ciel et lointain : 0
        if (k > 0.0) gi += min(texelFetch(colortex0, q, 0).rgb, vec3(4.0)) * k; // ne renvoie rien ici : pas de lecture
    }
    outLight.rgb = gi / 10.0 * 4.0 * fade;
#endif
#endif
}
#endif
