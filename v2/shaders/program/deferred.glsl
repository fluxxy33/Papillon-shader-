// Papillon Shaders 2.0 - ciel complet (dégradé, soleil, lune, étoiles, nuages peints, aurore)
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

vec3 renderSky(vec3 dir) {
#if defined NETHER
    return netherFog(dir, 56.0);
#elif defined END
    vec3 c = vec3(0.025, 0.012, 0.04) + vec3(0.06, 0.03, 0.1) * pow(1.0 - abs(dir.y), 3.0);
    // voiles de nébuleuse, dans les mêmes violets
    vec3 q = dir * 2.2;
    q += (vnoise3(q * 1.7) - 0.5) * 1.4;
    float neb = vnoise3(q * 1.6) * 0.55 + vnoise3(q * 3.7) * 0.3 + vnoise3(q * 8.1) * 0.15;
    c *= 0.65 + 1.3 * smoothstep(0.35, 0.8, neb);
    c += vec3(0.05, 0.012, 0.05) * pow(smoothstep(0.5, 0.85, neb), 2.0);
    return c + stars(dir, 0.985) * vec3(0.9, 0.75, 1.0) * 0.8;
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
