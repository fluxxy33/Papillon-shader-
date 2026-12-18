// Composition finale : bloom, exposition, tonemapping, étalonnage, netteté
#include "/lib/common.glsl"

#ifdef VSH
out vec2 texcoord;
void main() {
    gl_Position = ftransform();
    texcoord = gl_MultiTexCoord0.xy;
}
#endif

#ifdef FSH
uniform sampler2D colortex0;
uniform sampler2D colortex1;
uniform sampler2D colortex4;
uniform sampler2D colortex5;
uniform sampler2D depthtex0;

in vec2 texcoord;
layout(location = 0) out vec4 fragColor;

// ---- AgX (approximation polynomiale) ----
vec3 agxContrast(vec3 x) {
    vec3 x2 = x * x;
    vec3 x4 = x2 * x2;
    return 15.5 * x4 * x2 - 40.14 * x4 * x + 31.96 * x4 - 6.868 * x2 * x + 0.4298 * x2 + 0.1191 * x - 0.00232;
}
vec3 tonemapAgX(vec3 c) {
    const mat3 agxIn = mat3(0.842479062253094, 0.0423282422610123, 0.0423756549057051,
                            0.0784335999999992, 0.878468636469772, 0.0784336,
                            0.0792237451477643, 0.0791661274605434, 0.879142973793104);
    const mat3 agxOut = mat3(1.19687900512017, -0.0528968517574562, -0.0529716355144438,
                             -0.0980208811401368, 1.15190312990417, -0.0980434501171241,
                             -0.0990297440797205, -0.0989611768448433, 1.15107367264116);
    const float minEv = -12.47393;
    const float maxEv = 3.3; // épaule plus haute : surfaces claires (sable, neige) moins compressées
    c = agxIn * max(c, vec3(1e-10));
    c = clamp(log2(c), minEv, maxEv);
    c = (c - minEv) / (maxEv - minEv);
    c = agxContrast(c);
    // look "punchy" léger
    float l = luma(c);
    c = pow(max(c, vec3(0.0)), vec3(1.08));
    c = l + (c - l) * 1.18;
    c = agxOut * c;
    return saturate(c); // déjà encodé pour l'affichage
}
vec3 tonemapACES(vec3 x) {
    x *= 0.8;
    vec3 c = saturate((x * (2.51 * x + 0.03)) / (x * (2.43 * x + 0.59) + 0.14));
    return pow(c, vec3(1.0 / 2.2));
}
vec3 tonemapReinhard(vec3 x) {
    float l = luma(x);
    vec3 tv = x / (1.0 + x);
    vec3 c = mix(x / (1.0 + l), tv, tv);
    return pow(saturate(c), vec3(1.0 / 2.2));
}

void main() {
    ivec2 px = ivec2(gl_FragCoord.xy);
    ivec2 maxPx = ivec2(viewWidth, viewHeight) - 1;
    vec3 col = texelFetch(colortex0, px, 0).rgb;

    // netteté adaptative (compense le léger flou du TAA)
    if (SHARPEN > 0.0) {
    vec3 n = texelFetch(colortex0, clamp(px + ivec2(0, 1), ivec2(0), maxPx), 0).rgb;
    vec3 s = texelFetch(colortex0, clamp(px - ivec2(0, 1), ivec2(0), maxPx), 0).rgb;
    vec3 e = texelFetch(colortex0, clamp(px + ivec2(1, 0), ivec2(0), maxPx), 0).rgb;
    vec3 w = texelFetch(colortex0, clamp(px - ivec2(1, 0), ivec2(0), maxPx), 0).rgb;
    vec3 mn = min(col, min(min(n, s), min(e, w)));
    vec3 mx = max(col, max(max(n, s), max(e, w)));
    vec3 amp = sqrt(saturate(min(mn, 2.0 - mx) / max(mx, 1e-4)));
    // au loin, le TAA adoucit davantage (détails sous le pixel) : netteté renforcée avec la distance
    float d0 = texelFetch(depthtex0, px, 0).r;
    float farF = d0 >= 1.0 ? 0.0 : smoothstep(24.0, 140.0, length(screenToView(texcoord, d0)));
    float shp = float(SHARPEN) * (1.0 + 0.5 * farF);
    vec3 wgt = -amp * (0.125 + 0.075 * min(shp, 1.0));
    vec3 sharp = (col + (n + s + e + w) * wgt) / (1.0 + 4.0 * wgt);
    // jamais au-delà des voisins : pas de points scintillants sur les feuillages
    col = mix(col, clamp(sharp, mn, mx), saturate(shp * 1.5));
    }

#ifdef BLOOM
    vec3 bloom = texture(colortex4, texcoord).rgb;
    col = mix(col, bloom, 0.045 * BLOOM_STRENGTH * (1.0 + rainStrength * 0.6));
#endif

    float exposure = texelFetch(colortex5, ivec2(0), 0).r;
    if (!(exposure > 0.0) || isinf(exposure)) exposure = 1.0;

    // vision nocturne (effet Purkinje) : les zones très sombres virent au bleu et se désaturent
    float sceneL = luma(col);
    float scotopic = (1.0 - smoothstep(0.0005, 0.05, sceneL)) * 0.85 * (1.0 - nightVision);
    // lumière chaude (torches, lave) : pas de bleuissement, seules les zones au clair de lune virent au bleu
    // seulement la vraie nuit : au crépuscule, le bleu se mêlait à la lumière orangée (sol violet)
    scotopic *= smoothstep(-0.02, -0.14, normalize(mat3(gbufferModelViewInverse) * sunPosition).y);
    scotopic *= 1.0 - smoothstep(0.15, 0.5, unpackLightmap(texelFetch(colortex1, ivec2(gl_FragCoord.xy), 0).z).x);
    col = mix(col, sceneL * vec3(0.4, 0.62, 1.5), scotopic);
    col *= exposure * EXPOSURE;

#if TONEMAP == 0
    col = tonemapAgX(col);
#elif TONEMAP == 1
    col = tonemapACES(col);
#else
    col = tonemapReinhard(col);
#endif

    // étalonnage
    float l = luma(col);
    col = mix(vec3(l), col, SATURATION);
    col = saturate((col - 0.5) * CONTRAST + 0.5);
    // thème de jour « cinéma » doré : lumières chaudes, couleurs un peu
    // retenues, moins de remontée des médiums ; la nuit garde l'étalonnage d'origine
    float dayG = smoothstep(-0.02, 0.12, normalize(mat3(gbufferModelViewInverse) * sunPosition).y);
    float lg = luma(col);
    // + lumière dorée façon fin d'après-midi : lumières jaune-orangé, ombres à peine froides
    vec3 tone = mix(vec3(0.97, 1.0, 1.03), vec3(1.10, 1.02, 0.84), smoothstep(0.1, 0.7, lg));
    col = mix(col, saturate(mix(vec3(lg), col, 0.9) * tone * vec3(1.04, 1.0, 0.92)), dayG);
    // remonte les hauts-médiums (sable, neige, pierre au soleil) sans toucher au blanc : f(1)=1, monotone
    col += mix(0.6, 0.25, dayG) * col * col * (1.0 - col);

    // vignette
    vec2 vc = texcoord - 0.5;
    col *= 1.0 - VIGNETTE * smoothstep(0.25, 0.95, dot(vc, vc) * 2.2);

    if (FILM_GRAIN > 0.0) col += (hash12(gl_FragCoord.xy + fract(frameTimeCounter) * 100.0) - 0.5) * 0.04 * float(FILM_GRAIN);
    // tramage anti-banding
    col += (ign(gl_FragCoord.xy) - 0.5) / 255.0;
    fragColor = vec4(saturate(col), 1.0);
}
#endif
