// Papillon Shaders 2.0 - surface de l'eau, calculée dans composite (colortex0 y est toujours lisible)
#ifndef WATER_GLSL
#define WATER_GLSL
#include "/lib/lighting.glsl"
uniform sampler2D colortex0; // image sans l'eau (opaque + verres)
uniform sampler2D colortex3; // marqueur d'eau (normale * (1 + ciel))
uniform sampler2D depthtex1; // profondeur sans les translucides

float waveH(vec2 p) {
    float t = frameTimeCounter;
    return sin(p.x * 0.9 + t * 1.3) * 0.25 + sin(p.y * 1.1 - t * 1.1 + p.x * 0.4) * 0.2
         + vnoise(p * 1.7 + t * vec2(0.6, 0.4)) * 0.35 + vnoise(p * 4.3 - t * vec2(0.9, 1.2)) * 0.03;
}

// ronds des gouttes de pluie : pente de la surface, une goutte par case, relancée sans cesse
vec2 rainRipples(vec2 p) {
    vec2 n = vec2(0.0);
    for (int i = 0; i < 2; i++) {
        vec2 q = p * (1.6 + float(i) * 0.9) + float(i) * 17.3, id = floor(q);
        float h = hash12(id), ti = frameTimeCounter * 1.3 + h * 7.0, t = fract(ti);
        vec2 f = q - id - 0.5 - (vec2(hash12(id + floor(ti)), hash12(id - floor(ti) + 9.1)) - 0.5) * 0.4;
        float r = length(f), w = r - t * 0.32;
        n += f / max(r, 1e-3) * sin(w * 60.0) * smoothstep(0.07, 0.0, abs(w)) * (1.0 - t);
    }
    return n * rainStrength * rainBiome;
}

vec3 viewToScreen(vec3 v) {
    vec4 c = gbufferProjection * vec4(v, 1.0);
    return c.xyz / c.w * 0.5 + 0.5;
}

// reflet en espace écran : marche à pas croissants, puis affinage binaire sur l'impact
vec4 ssr(vec3 viewPos, vec3 R) {
    // rayon qui revient vers la caméra : l'écran n'a pas l'info, on garde le ciel
    float fade = smoothstep(0.15, -0.05, R.z);
    if (fade <= 0.0) return vec4(0.0);
    vec3 p = viewPos;
    float stepL = 0.4;
    for (int i = 0; i < SSR_STEPS; i++) {
        vec3 prev = p;
        p += R * stepL;
        vec3 s = viewToScreen(p);
        // hors de l'écran sur les côtés : on prolonge le bord, sinon le reflet s'arrête net sur du ciel
        float side = max(-s.x, s.x - 1.0);
        if (s.y < 0.0 || s.y > 1.0 || s.z > 1.0 || side > 0.35) break;
        s.x = clamp(s.x, 0.002, 0.998);
        float diff = -p.z - linearDepth(texture(depthtex1, s.xy).r);
        if (diff > 0.0) {
            // impact entre prev et p : 5 dichotomies
            vec3 a = prev, b = p;
            for (int j = 0; j < 5; j++) {
                vec3 m = (a + b) * 0.5;
                vec3 ms = viewToScreen(m);
                ms.x = clamp(ms.x, 0.002, 0.998);
                if (-m.z > linearDepth(texture(depthtex1, ms.xy).r)) b = m; else a = m;
            }
            s = viewToScreen(b);
            s.x = clamp(s.x, 0.002, 0.998);
            float ds = texture(depthtex1, s.xy).r, d = -b.z - linearDepth(ds);
            // trop loin derrière la surface touchée : faux impact (objet fin au premier plan)
            if (d < 1.0 + 0.05 * -b.z) { // assez large pour les berges basses vues de biais
                float e = smoothstep(0.0, 0.08, s.y) * smoothstep(1.0, ds < 1.0 ? 0.92 : 0.78, s.y) * smoothstep(0.35, 0.1, side);
                // ciel rasant : moitié ciel bleu de l'appelant, sinon la mer au loin prend le gris de la brume
                if (ds >= 1.0) e *= mix(0.45, 1.0, smoothstep(0.02, 0.2, dot(R, gbufferModelView[1].xyz)));
                return vec4(texture(colortex0, s.xy).rgb, e * fade);
            }
            // on continue derrière l'objet fin
        }
        stepL *= 1.3;
    }
    return vec4(0.0);
}

// col : image derrière l'eau ; playerPos/viewPos : surface ; N : normale géométrique monde
vec3 waterShade(vec2 suv, float depth, vec3 viewPos, vec3 playerPos, vec3 N, vec2 lm) {
    vec3 worldN = N;
    vec3 V = normalize(playerPos);
    vec3 sunW = sunDirW();
    // normale des vagues (différences finies sur la hauteur)
    vec2 wp = (playerPos + cameraPosition).xz;
    float h0 = waveH(wp), hx = waveH(wp + vec2(0.08, 0.0)), hz = waveH(wp + vec2(0.0, 0.08));
    float k = N.y > 0.5 ? 0.2 : 0.25;
    N = normalize(N + vec3(h0 - hx, 0.0, h0 - hz) * k * 2.0);
    if (rainStrength > 0.0 && lm.y > 0.8 && worldN.y > 0.5) N = normalize(N + vec3(rainRipples(wp), 0.0).xzy * 0.12);
    vec3 Nv = mat3(gbufferModelView) * N;

    // réfraction + absorption selon l'épaisseur d'eau
    vec2 ruv = clamp(suv + Nv.xy * 0.035, 0.002, 0.998);
    if (texture(depthtex1, ruv).r < depth) ruv = suv;
    float depthBehind = linearDepth(texture(depthtex1, ruv).r) - linearDepth(depth);
    if (isEyeInWater == 1) depthBehind = 0.0;
    vec3 behind = texture(colortex0, ruv).rgb;
    float sunH = sunW.y;
    vec3 scatterCol = vec3(0.02, 0.16, 0.20) * (skyAmbient(sunH) * 1.5 + directLight(sunH) * 0.15) * lm.y;
    vec3 absorb = exp(-max(depthBehind, 0.0) * vec3(0.42, 0.11, 0.075));
    vec3 refr = behind * absorb + scatterCol * (1.0 - exp(-max(depthBehind, 0.0) * 0.25));

    // reflet : ciel + nuages, puis écran par-dessus
    bool under = isEyeInWater == 1;
    if (under && dot(V, N) > 0.0) N = -N;
    vec3 R = reflect(V, N);
    vec3 Rw = R; Rw.y = abs(Rw.y);
    // vu de dessous : tout le ciel réfracté dans une fenêtre ronde, miroir du fond autour (au-delà de l'angle limite)
    float window = smoothstep(0.66, 0.74, -dot(V, N));
    if (under && window > 0.0) Rw = refract(V, N, 1.33);
#ifdef VOLUMETRIC_CLOUDS
#ifdef FSH
    vec4 cl = under && window <= 0.0 ? vec4(0.0) : volumetricClouds(Rw, sunW, cloudDither(), max(CLOUD_STEPS / 3, 8), 1e6); // vrais nuages reflétés (les vagues floutent : moins de pas)
#else
    vec4 cl = vec4(0.0);
#endif
#else
    vec4 cl = cloudLayer(Rw, sunW, true);
#endif
    float skyVis = smoothstep(0.3, 0.9, max(lm.y, float(eyeBrightnessSmooth.y) / 240.0)); // marqueur seul pas fiable en jeu
    vec3 Rh = normalize(vec3(Rw.x, Rw.y * (under ? 1.0 : 0.3), Rw.z)); // ciel reflété ramené vers l'horizon : miroir clair, pas bleu nuit
    vec3 refl = mix(skyGradient(Rh, sunW), cl.rgb, cl.a) * skyVis;
    if (under) {
        vec3 up = texture(depthtex1, ruv).r < 1.0 ? behind : refl + directLight(sunH) * pow(max(dot(Rw, lightDirW()), 0.0), 900.0) * 12.0 * (1.0 - cl.a);
        up = mix(up, behind, nightF(sunH)); // étoiles et aurores : seulement dans l'image du ciel
        vec3 mirror = vec3(0.03, 0.26, 0.32) * (1.0 + 0.7 * dayF(sunH)) * (skyAmbient(sunH) * 1.6 + directLight(sunH) * 0.2) * skyVis * (0.7 + h0);
#ifdef WATER_REFLECTIONS
        vec4 bottom = ssr(viewPos, normalize(mat3(gbufferModelView) * R));
        mirror = mix(mirror, bottom.rgb, bottom.a * 0.4);
#endif
        return mix(mirror, up, window);
    }
#ifdef WATER_REFLECTIONS
    vec4 sr = ssr(viewPos, normalize(mat3(gbufferModelView) * R));
    refl = mix(refl, sr.rgb, sr.a);
#endif
    float fres = 0.6 + 0.4 * pow(1.0 - max(dot(-V, N), 0.0), 2.5); // miroir clair : beaucoup de ciel
    vec3 col = mix(refr, refl, fres);
    // reflet du soleil (doré au couchant), éteint dans l'ombre
    float sh = luma(shadowAt(playerPos, worldN, 1.0)) * smoothstep(0.3, 0.8, lm.y);
    float spec = pow(max(dot(R, lightDirW()), 0.0), 380.0) * 18.0 + pow(max(dot(R, lightDirW()), 0.0), 40.0) * 0.4;
    col += directLight(sunH) * spec * sh;
    // nuit : scintillements bioluminescents bleu papillon à la surface
    float nf = nightF(sunH) * lm.y;
    if (nf > 0.0 && isEyeInWater == 0) {
        float g = vnoise(wp * 2.3 + frameTimeCounter * vec2(0.25, -0.18)) * vnoise(wp * 5.1 - frameTimeCounter * 0.3);
        col += vec3(0.10, 0.55, 0.85) * pow(g, 6.0) * 0.35 * nf;
    }
    return col;
}
#endif
