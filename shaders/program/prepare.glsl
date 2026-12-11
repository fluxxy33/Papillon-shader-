// Pré-calcul par image : couleurs de lumière + table du ciel (colortex8)
#define NO_SKY_SAMPLER
#include "/lib/common.glsl"
#include "/lib/atmosphere.glsl"
#include "/lib/skydata.glsl"

#ifdef VSH
flat out vec3 lightCol;
flat out vec3 skyAmb;
flat out vec3 sunCol;
void main() {
    gl_Position = ftransform();
    computeLightColors(lightCol, skyAmb);
#if defined NETHER || defined END
    sunCol = vec3(0.0);
#else
    sunCol = sunDirectColor(sunDirWorld());
#endif
}
#endif

#ifdef FSH
flat in vec3 lightCol;
flat in vec3 skyAmb;
flat in vec3 sunCol;

/* RENDERTARGETS: 8 */
layout(location = 0) out vec4 outData;

void main() {
    ivec2 px = ivec2(gl_FragCoord.xy);
    if (px.y == 0) {
        if (px.x == 0) outData = vec4(lightCol, 1.0);
        else if (px.x == 1) outData = vec4(skyAmb, 1.0);
        else if (px.x == 2) outData = vec4(sunCol, 1.0);
        else outData = vec4(0.0);
        return;
    }
    if (px.y > SKY_LUT_H || px.x >= SKY_LUT_W) { outData = vec4(0.0); return; }
    vec2 uv = (vec2(px.x, px.y - 1) + 0.5) / vec2(SKY_LUT_W, SKY_LUT_H);
    vec3 dir = skyLutDir(uv);
#if defined NETHER
    vec3 col = toLinear(fogColor) * 0.6;
#elif defined END
    vec3 col = vec3(0.04, 0.025, 0.06) * (1.0 + saturate(dir.y));
#else
    // sous l'horizon : prolongement du ciel d'horizon, assombri (pas de "sol" brunâtre)
    vec3 dirS = dir.y < 0.0 ? normalize(vec3(dir.x, 0.0, dir.z) + vec3(0.0, 1e-3, 0.0)) : dir;
    vec3 col = atmosphereScatter(dirS, sunDirWorld(), moonDirWorld(), 16);
    if (dir.y < 0.0) col *= mix(1.0, 0.92, smoothstep(0.0, 0.5, -dir.y));
    // le tonemap AgX désature : on rend au ciel de jour un bleu franc (horizon compris)
    float lc = dot(col, vec3(0.2126, 0.7152, 0.0722));
    // horizon : teinte rapprochée de celle du zénith (bleu, pas cyan-gris), même luminance
    vec3 zen = atmosphereScatter(vec3(0.0, 1.0, 0.0), sunDirWorld(), moonDirWorld(), 8);
    vec3 zenHue = zen / max(dot(zen, vec3(0.2126, 0.7152, 0.0722)), 1e-6);
    col = mix(col, zenHue * lc, 0.4 * (1.0 - smoothstep(0.0, 0.35, dirS.y)) * smoothstep(-0.05, 0.25, sunDirWorld().y));
    col = max(vec3(0.0), lc + (col - lc) * mix(1.0, 1.7, smoothstep(-0.05, 0.25, sunDirWorld().y)));
    // soleil haut : bande d'horizon moins laiteuse (aussi couleur de la brume), couchant intact
    col *= mix(1.0, mix(0.5, 1.0, smoothstep(0.0, 0.3, dirS.y)), smoothstep(0.15, 0.5, sunDirWorld().y) * (1.0 - rainStrength));
    // jour : bleu ardoise plutôt que cyan (moins de vert)
    col *= mix(vec3(1.0), vec3(1.05, 0.68, 1.0), smoothstep(0.0, 0.3, sunDirWorld().y) * (1.0 - rainStrength));
    // nuit : bleu nuit profond et saturé (vision scotopique), plus dense vers le zénith ;
    // l'horizon reste plus clair mais bleuté au lieu de gris
    float nightF = smoothstep(0.02, -0.18, sunDirWorld().y) * (1.0 - 0.7 * rainStrength);
    if (nightF > 0.0) {
        float upF = smoothstep(-0.05, 0.6, dirS.y);
        vec3 tint = mix(vec3(0.55, 1.0, 2.6), vec3(1.1, 1.7, 5.5), upF);
        col = mix(col, col * tint, nightF);
    }
#endif
    outData = vec4(col, 1.0);
}
#endif
