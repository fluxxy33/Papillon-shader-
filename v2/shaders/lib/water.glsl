// Papillon Shaders - surface de l'eau, calculée dans composite (colortex0 y est toujours lisible)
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


// reflet en espace écran : marche à pas croissants, puis affinage binaire sur l'impact
vec4 ssr(vec3 viewPos, vec3 R) {
    // rayon qui revient vers la caméra : l'écran n'a pas l'info, on garde le ciel
    float fade = smoothstep(0.15, -0.05, R.z);
    if (fade <= 0.0) return vec4(0.0);
    // la projection est linéaire le long du rayon : on avance le point projeté au lieu de le reprojeter
    vec4 c0 = gbufferProjection * vec4(viewPos, 1.0), cR = gbufferProjection * vec4(R, 0.0);
    float t = 0.0; // distance parcourue
    float stepL = 0.05; // 3 petits pas d'abord : sinon le reflet se détache d'un bloc qui affleure
    for (int i = 0; i < SSR_STEPS + 3; i++) {
        float prev = t;
        t += stepL;
        vec4 c = c0 + cR * t;
        vec3 s = c.xyz / c.w * 0.5 + 0.5;
        // hors de l'écran sur les côtés : on prolonge le bord, sinon le reflet s'arrête net sur du ciel
        float side = max(-s.x, s.x - 1.0);
        if (s.y < 0.0 || s.y > 1.0 || s.z > 1.0 || side > 0.35) break;
        s.x = clamp(s.x, 0.002, 0.998);
        float diff = -(viewPos.z + R.z * t) - linearDepth(texture(depthtex1, s.xy).r);
        if (diff > 0.0) {
            // impact entre prev et t : 5 dichotomies
            float a = prev, b = t;
            for (int j = 0; j < 5; j++) {
                float m = (a + b) * 0.5;
                c = c0 + cR * m;
                vec2 ms = c.xy / c.w * 0.5 + 0.5;
                ms.x = clamp(ms.x, 0.002, 0.998);
                if (-(viewPos.z + R.z * m) > linearDepth(texture(depthtex1, ms).r)) b = m; else a = m;
            }
            c = c0 + cR * b;
            s = c.xyz / c.w * 0.5 + 0.5;
            s.x = clamp(s.x, 0.002, 0.998);
            float ds = texture(depthtex1, s.xy).r, bz = -(viewPos.z + R.z * b), d = bz - linearDepth(ds);
            // trop loin derrière la surface touchée : faux impact (objet fin au premier plan)
            // bloc vu à travers l'eau : il est au fond, il ne peut pas se refléter à la surface
            vec2 wm = texelFetch(colortex3, ivec2(s.xy * vec2(viewWidth, viewHeight)), 0).rg;
            if (d < 1.0 + 0.05 * bz && (ds >= 1.0 || wm.r + wm.g < 0.1)) { // assez large pour les berges basses vues de biais
                float e = smoothstep(0.0, 0.08, s.y) * smoothstep(1.0, ds < 1.0 ? 0.92 : 0.78, s.y) * smoothstep(0.35, 0.1, side);
                vec3 hit = texture(colortex0, s.xy).rgb;
                if (ds >= 1.0) {
                    // ciel rasant : moitié ciel bleu sans brume, sinon la mer au loin prend le gris de l'horizon
                    vec3 w = mat3(gbufferModelViewInverse) * R;
                    hit = mix(skyGradient(normalize(vec3(w.x, w.y * 0.3, w.z)), sunDirW()), hit, mix(0.45, 1.0, smoothstep(0.02, 0.2, w.y)));
                }
                return vec4(hit, e * fade);
            }
            // on continue derrière l'objet fin ou l'eau
        }
        stepL *= i < 3 ? 2.0 : 1.3;
    }
    return vec4(0.0);
}

// normale des vagues (différences finies sur la hauteur) ; h0 : hauteur de la vague
vec3 waterNormal(vec3 worldN, vec2 wp, float sky, out float h0) {
    h0 = waveH(wp);
    float hx = waveH(wp + vec2(0.08, 0.0)), hz = waveH(wp + vec2(0.0, 0.08));
    float k = worldN.y > 0.5 ? 0.2 : 0.25;
    vec3 N = normalize(worldN + vec3(h0 - hx, 0.0, h0 - hz) * k * 2.0);
    if (rainStrength > 0.0 && sky > 0.8 && worldN.y > 0.5) N = normalize(N + vec3(rainRipples(wp), 0.0).xzy * 0.12);
    return N;
}
// direction du ciel vu dans l'eau ; vu de dessous : tout le ciel réfracté dans une fenêtre ronde (window), rien au-delà de l'angle limite
vec3 waterSkyDir(vec3 V, vec3 N, out float window) {
    window = 1.0;
    vec3 Rw = reflect(V, N); Rw.y = abs(Rw.y);
    if (isEyeInWater == 1) {
        window = smoothstep(0.66, 0.74, -dot(V, N));
        if (window > 0.0) Rw = refract(V, N, 1.33);
    }
    return Rw;
}
// reflet de l'écran ; une vague penchée ne renvoie jamais le rayon sous la surface, sinon il touche le fond
vec4 waterSsr(vec3 viewPos, vec3 V, vec3 N, vec3 worldN) {
#ifdef WATER_REFLECTIONS
    vec3 R = reflect(V, N);
    if (worldN.y > 0.5) R = normalize(vec3(R.x, max(R.y, 0.02), R.z));
    if (isEyeInWater != 1) return ssr(viewPos, normalize(mat3(gbufferModelView) * R));
#endif
    return vec4(0.0);
}
// lit le marqueur d'eau : false = pas d'eau (verre devant, ou rien) ; N.x = N.z = -1 est impossible pour une normale
bool waterAt(ivec2 px, out vec3 wn, out float wsky) {
    vec4 wd = texelFetch(colortex3, px, 0);
    vec2 nxz = wd.rg * (1023.0 / 511.0) - 1.0;
    float upper = step(0.5, wd.b);
    wsky = saturate((wd.b - 0.5 * upper) / 0.49);
    wn = normalize(vec3(nxz.x, sqrt(saturate(1.0 - dot(nxz, nxz))) * (upper * 2.0 - 1.0), nxz.y));
    return wd.r + wd.g > 0.1;
}

#if defined FSH && defined VOLUMETRIC_CLOUDS
uniform sampler2D colortex5; // nuages reflétés, un pixel sur 4 (reflets.glsl) ; alpha -1 : pas calculé ici
vec4 waterClouds(vec3 dir, vec3 sunW) {
    ivec2 px = ivec2(gl_FragCoord.xy) - cloudOffset(), hi = ivec2(viewWidth, viewHeight) / 2 - 1;
    vec2 f = vec2(px & 1) * 0.5;
    vec4 s = vec4(0.0);
    float wsum = 0.0;
    for (int i = 0; i < 4; i++) {
        ivec2 o = ivec2(i & 1, i >> 1);
        float w = mix(1.0 - f.x, f.x, float(o.x)) * mix(1.0 - f.y, f.y, float(o.y));
        vec4 c = texelFetch(colortex5, clamp((px >> 1) + o, ivec2(0), hi), 0);
        if (w > 0.0 && c.a >= 0.0) { s += c * w; wsum += w; }
    }
    s /= max(wsum, 1e-4);
    if (wsum > 0.2) return vec4(s.rgb / max(s.a, 1e-4), s.a);
    return volumetricClouds(dir, sunW, cloudDither(), max(CLOUD_STEPS / 3, 8), 1e6); // aucun voisin : calcul direct
}
#endif

// col : image derrière l'eau ; playerPos/viewPos : surface ; N : normale géométrique monde
vec3 waterShade(vec2 suv, float depth, vec3 viewPos, vec3 playerPos, vec3 N, vec2 lm) {
    vec3 worldN = N;
    vec3 V = normalize(playerPos);
    vec3 sunW = sunDirW();
    vec2 wp = (playerPos + cameraPosition).xz;
    float h0, window;
    N = waterNormal(worldN, wp, lm.y, h0);

    // réfraction + absorption selon l'épaisseur d'eau
    // seules les vagues décalent l'image du fond ; la surface plate ne la déplace pas, sinon la berge apparaît dans l'eau
    vec2 ruv = clamp(suv + (mat3(gbufferModelView) * (N - worldN)).xy * 0.035, 0.002, 0.998);
    vec2 rm = texelFetch(colortex3, ivec2(ruv * vec2(viewWidth, viewHeight)), 0).rg;
    if (rm.r + rm.g < 0.1 || texture(depthtex1, ruv).r < depth) ruv = suv; // hors de l'eau ou devant elle : ce n'est pas le fond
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
    vec3 R = reflect(V, N), Rw = waterSkyDir(V, N, window);
    vec4 sr = waterSsr(viewPos, V, N, worldN); // écran d'abord : les nuages ne servent que là où il n'a pas la réponse
#ifdef VOLUMETRIC_CLOUDS
#ifdef FSH
    vec4 cl = window <= 0.0 || sr.a > 0.98 ? vec4(0.0) : waterClouds(Rw, sunW);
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
        return mix(mirror, up, window);
    }
    refl = mix(refl, sr.rgb, sr.a);
    float fres = 0.30 + 0.15 * goldenF(sunH) + 0.45 * pow(1.0 - max(dot(-V, N), 0.0), 3.0); // on voit l'eau de près, le ciel se reflète au loin
    vec3 col = mix(refr, refl, fres);
    // reflet du soleil (doré au couchant), éteint dans l'ombre
    float spec = pow(max(dot(R, lightDirW()), 0.0), 380.0) * 10.0 + pow(max(dot(R, lightDirW()), 0.0), 40.0) * 0.25;
    if (spec > 0.002) col += directLight(sunH) * spec * luma(shadowAt(playerPos, worldN, 1.0)) * smoothstep(0.3, 0.8, lm.y);
    // nuit : scintillements bioluminescents bleu papillon à la surface
    float nf = nightF(sunH) * lm.y;
    if (nf > 0.0 && isEyeInWater == 0) {
        float g = vnoise(wp * 2.3 + frameTimeCounter * vec2(0.25, -0.18)) * vnoise(wp * 5.1 - frameTimeCounter * 0.3);
        col += vec3(0.10, 0.55, 0.85) * pow(g, 6.0) * 0.35 * nf;
    }
    return col;
}
#endif
