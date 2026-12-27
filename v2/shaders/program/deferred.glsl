// Papillon Shaders - ciel complet (dégradé, soleil, lune, étoiles, nuages peints, aurore)
#include "/lib/common.glsl"
#include "/lib/vclouds.glsl"
/*
const int colortex0Format = RGBA16F;
const int colortex1Format = RGBA8;
const vec4 colortex1ClearColor = vec4(0.0, 0.0, 0.0, 0.0);
const int colortex3Format = RGB10_A2;
const int colortex4Format = RGBA16F;
const int colortex5Format = RGBA16F;
const bool colortex4Clear = false;
const bool colortex3Clear = true;
const vec4 colortex3ClearColor = vec4(0.0, 0.0, 0.0, 0.0);
*/

#ifdef VSH
out vec2 texcoord;
void main() { gl_Position = ftransform(); texcoord = gl_MultiTexCoord0.xy; }
#endif

#ifdef FSH
uniform sampler2D colortex0;
uniform sampler2D colortex1;
uniform sampler2D depthtex0;
uniform sampler2D colortex5; // demi-résolution : lumière rebondie (rgb) et occlusion (a), ou nuages sur le ciel ; encore tramé
in vec2 texcoord;
/* RENDERTARGETS: 0 */
layout(location = 0) out vec4 outColor;

// étoiles rondes, de tailles et de teintes variées ; rare = part des cases vides
vec3 stars(vec3 dir, float rare) {
    const float S = 150.0;
    vec3 id = floor(dir * S);
    float h = hash13(id + 7.0);
    if (h < rare) return vec3(0.0);
    vec3 c = normalize(id + 0.5 + (vec3(hash13(id + 31.0), hash13(id + 57.0), hash13(id + 83.0)) - 0.5) * 0.3);
    if (floor(c * S) != id) return vec3(0.0); // l'étoile tomberait à cheval sur deux cases
    float m = (h - rare) / (1.0 - rare); // éclat : beaucoup de petites, peu de grosses
    float r = mix(0.0011, 0.0021, m * m * m), d = length(cross(dir, c));
    float tw = 0.75 + 0.25 * sin(frameTimeCounter * 2.0 + m * 90.0);
    return mix(vec3(0.65, 0.8, 1.0), vec3(1.0, 0.88, 0.75), hash13(id + 11.0) * 0.8) * exp(-d * d / (r * r)) * (0.35 + 1.6 * m * m * m) * tw;
}

#if defined VOLUMETRIC_CLOUDS && !defined NETHER && !defined END
// nuages de la passe précédente (un pixel sur 4), remis à pleine résolution ; rgb prémultiplié
vec4 skyClouds(vec3 dir, vec3 sunW) {
    ivec2 px = ivec2(gl_FragCoord.xy) - cloudOffset(), hi = ivec2(viewWidth, viewHeight) / 2 - 1;
    ivec2 q0 = px >> 1;
    vec2 f = vec2(px & 1) * 0.5;
    vec4 s = vec4(0.0);
    float wsum = 0.0;
    for (int i = 0; i < 4; i++) {
        ivec2 o = ivec2(i & 1, i >> 1), q = clamp(q0 + o, ivec2(0), hi);
        float w = mix(1.0 - f.x, f.x, float(o.x)) * mix(1.0 - f.y, f.y, float(o.y));
        if (w > 0.0 && texelFetch(depthtex0, q * 2, 0).r >= 1.0) { s += texelFetch(colortex5, q, 0) * w; wsum += w; }
    }
    if (wsum > 0.2) return s / wsum;
    // trou dans un feuillage : aucun voisin de ciel, calcul direct
    s = volumetricClouds(dir, sunW, cloudDither(), CLOUD_STEPS, 1e6);
    return vec4(s.rgb * s.a, s.a);
}
#endif

#ifdef END
// aurores de l'End : de vrais rideaux verticaux, traversés de bas en haut ; base bleu-vert nette, sommet violet qui s'éteint
vec3 endAurora(vec3 dir) {
#ifdef AURORA
    float k = smoothstep(0.02, 0.22, dir.y) * AURORA_STRENGTH;
    if (k <= 0.0) return vec3(0.0);
    const int N = 20;
    float t = frameTimeCounter, n = cloudDither();
    vec2 d = dir.xz / (dir.y + 0.10);
    vec3 sum = vec3(0.0);
    for (int i = 0; i < N; i++) {
        float h = (float(i) + n) / float(N);
        vec2 p = d * (1.0 + h * 0.75); // point du monde à cette hauteur
        float zone = smoothstep(0.42, 0.62, endNoise(p * 0.45 + 11.3 - t * 0.004));
        if (zone <= 0.0) continue; // moitié du ciel sans aurore : une lecture au lieu de quatre
        float w = endNoise(p * 0.8 + vec2(t * 0.010, 0.0));
        float band = abs(endNoise(p * vec2(0.55, 1.1) + w * 1.6 + vec2(3.7, t * 0.006)) - 0.5); // les rideaux suivent une ligne de niveau du bruit
        float curtain = exp(-band * band * 2200.0) * zone;
        if (curtain < 0.004) continue;
        float rays = smoothstep(0.25, 0.75, endNoise(p * 13.0 + vec2(t * 0.06, 0.0)));
        rays = 0.2 + 1.3 * rays * rays;
        sum += mix(vec3(0.08, 1.0, 0.66), vec3(0.62, 0.16, 1.0), smoothstep(0.05, 0.6, h)) * curtain * rays * smoothstep(0.0, 0.06, h) * exp(-h * 3.0);
    }
    return sum / float(N) * 3.6 * k;
#else
    return vec3(0.0);
#endif
}
vec3 endSky(vec3 dir) {
    float t = frameTimeCounter;
    vec3 q = dir * 1.9 + vec3(0.0, t * 0.003, 0.0);
    vec3 w = vec3(vnoise3(q * 1.3 + 3.1), vnoise3(q * 1.3 + 17.7), vnoise3(q * 1.3 + 41.3)) - 0.5;
    vec3 qf = q + w * 0.35; // détail fin peu déformé : filaments, pas de traînées en rond
    q += w * 0.9;
    float big = vnoise3(q * 1.7) * 0.6 + vnoise3(q * 3.6 + 9.0) * 0.4;
    float fine = vnoise3(qf * 7.9) * 0.5 + vnoise3(qf * 16.7) * 0.3 + vnoise3(qf * 35.0) * 0.2;
    // la nébuleuse forme une arche en travers du ciel, le reste demeure sombre
    float arch = dot(dir, vec3(0.45, 0.51, -0.73)) + w.x * 0.4;
    arch = exp(-arch * arch * 9.0);
    float gas = smoothstep(0.46, 1.05, big * 0.62 + fine * 0.38 + arch * 0.32);
    float dust = smoothstep(0.45, 0.80, vnoise3(q * 2.9 + 23.0) * 0.6 + fine * 0.4) * arch; // traînées de poussière sombre
    float veil = 1.0 - abs(fine * 2.0 - 1.0);
    float teal = smoothstep(0.42, 0.62, vnoise3(q * 1.1 + 57.0));
    vec3 tint = mix(vec3(0.34, 0.07, 0.62), vec3(0.03, 0.30, 0.44), teal);
    vec3 neb = tint * gas * (0.35 + 0.65 * veil) * 0.44 + mix(vec3(0.85, 0.22, 0.50), vec3(0.05, 0.42, 0.50), teal) * gas * gas * arch * arch * veil * 0.26;
    neb *= 1.0 - 0.75 * dust;
    vec3 c = endHaze(dir) + (neb + stars(dir, mix(0.988, 0.965, arch)) * vec3(0.92, 0.85, 1.0) * (1.0 - 0.7 * dust)) * mix(0.25, 1.0, smoothstep(-0.45, 0.05, dir.y));
    return c + endAurora(dir);
}
#endif

vec3 renderSky(vec3 dir) {
#if defined NETHER
    return netherFog(dir, 56.0);
#elif defined END
    return endSky(dir);
#else
    vec3 sunW = sunDirW();
    float sunH = sunW.y;
    vec3 col = skyHaze(dir, sunW, 1.0);
    // étoiles (nuit claire), scintillement lent
    float n = nightF(sunH) * (1.0 - rainStrength) * smoothstep(0.0, 0.25, dir.y);
    if (n > 0.0) {
        col += stars(dir, 0.985) * 0.5 * n;
        col += aurora(dir, sunH);
    }
    // soleil et lune
    float mu = dot(dir, sunW);
    col += sunLight(sunH) * 14.0 * smoothstep(0.99955, 0.99975, mu);
    // éblouissement : la lumière déborde du disque en s'éteignant doucement
    col += sunLight(sunH) * 0.0011 / (1.0 - mu + 0.0005);
    float mm = dot(dir, -sunW);
    float moon = smoothstep(0.99945, 0.9996, mm);
    if (moon > 0.0) {
        vec3 mp = dir + sunW; // position sur le disque
        float craters = 0.75 + 0.25 * vnoise(mp.xy * 2500.0 + mp.z * 900.0);
        float phase = abs(float(moonPhase) - 4.0) / 4.0; // 1 pleine lune, 0 nouvelle lune
        col += vec3(0.75, 0.82, 1.0) * 1.4 * craters * moon * mix(0.15, 1.0, phase) * nightF(sunH);
    }
    // nuages devant le ciel
    vec4 cl = cloudLayer(dir, sunW, false);
    col = mix(col, cl.rgb, cl.a);
#ifdef VOLUMETRIC_CLOUDS
    vec4 vc = skyClouds(dir, sunW);
    col = col * (1.0 - vc.a) + vc.rgb;
#endif
    return col;
#endif
}

#if defined SSAO || defined SSGI
// moyenne 4x4 : exactement la taille du motif de tramage, sans déborder d'une surface à l'autre ; un point de colortex5 = 2x2 pixels
vec3 applyLocalLight(vec3 col, float depth) {
    ivec2 px = ivec2(gl_FragCoord.xy), hi = ivec2(viewWidth, viewHeight) / 2 - 1;
    float z = linearDepth(depth), wsum = 0.0;
    if (z > 125.0) return col; // locallight s'éteint à 110 blocs
    // pente du sol vue de biais : la profondeur change vite d'un pixel à l'autre sans changer de surface
    float slope = max(abs(dFdx(z)), abs(dFdy(z)));
    vec4 s = vec4(0.0);
    for (int y = -2; y < 2; y++) for (int x = -2; x < 2; x++) {
        ivec2 q = clamp((px + 1) / 2 + ivec2(x, y), ivec2(0), hi);
        float w = exp(-abs(linearDepth(texelFetch(depthtex0, q * 2, 0).r) - z) / (0.03 + 0.01 * z + 2.0 * min(slope, 0.05 * z))) + 1e-4;
        s += texelFetch(colortex5, q, 0) * w; wsum += w;
    }
    s /= wsum;
#ifdef SSAO
    col *= mix(1.0, s.a, 0.8 * SSAO_STRENGTH * (1.0 - smoothstep(3.0, 8.0, luma(col))));
#endif
#ifdef SSGI
    col += texelFetch(colortex1, px, 0).rgb * s.rgb * SSGI_STRENGTH;
#endif
    return col;
}
#endif

void main() {
    ivec2 px = ivec2(gl_FragCoord.xy);
    vec3 col = texelFetch(colortex0, px, 0).rgb;
    float depth = texelFetch(depthtex0, px, 0).r;
    if (depth >= 1.0) {
        vec3 dir = normalize(mat3(gbufferModelViewInverse) * screenToView(texcoord - taaJitter() * 0.5, 1.0));
        col = renderSky(dir);
    }
#if defined SSAO || defined SSGI
    else if (depth > 0.57) col = applyLocalLight(col, depth);
#endif
    outColor = vec4(col, 1.0);
}
#endif
