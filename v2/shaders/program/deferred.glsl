// Papillon Shaders 2.0 - ciel complet (dégradé, soleil, lune, étoiles, nuages peints, aurore)
#include "/lib/common.glsl"
#include "/lib/vclouds.glsl"
/*
const int colortex0Format = RGBA16F;
const int colortex3Format = RGBA16F;
const int colortex4Format = RGBA16F;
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
uniform sampler2D depthtex0;
in vec2 texcoord;
/* RENDERTARGETS: 0 */
layout(location = 0) out vec4 outColor;

vec3 renderSky(vec3 dir) {
#if defined NETHER
    return toLinear(fogColor) * 0.6;
#elif defined END
    vec3 c = vec3(0.025, 0.012, 0.04) + vec3(0.06, 0.03, 0.1) * pow(1.0 - abs(dir.y), 3.0);
    vec2 cell = floor(dir.xz / (abs(dir.y) + 0.6) * 220.0);
    float st = step(0.996, hash12(cell + floor(dir.y * 50.0)));
    return c + st * vec3(0.8, 0.7, 1.0) * 0.6;
#else
    vec3 sunW = sunDirW();
    float sunH = sunW.y;
    vec3 col = skyGradient(dir, sunW);
    // étoiles (nuit claire), scintillement lent
    float n = nightF(sunH) * (1.0 - rainStrength) * smoothstep(0.0, 0.25, dir.y);
    if (n > 0.0) {
        vec3 q = dir * 260.0;
        vec2 cell = floor(q.xz / (abs(q.y) * 0.004 + 1.0) + floor(q.y) * 13.7);
        float h = hash12(cell);
        float tw = 0.6 + 0.4 * sin(frameTimeCounter * 2.0 + h * 40.0);
        col += vec3(0.75, 0.85, 1.0) * step(0.9975, h) * tw * 0.22 * n;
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
    vec4 vc = volumetricClouds(dir, sunW, cloudDither(), CLOUD_STEPS, 1e6);
    col = mix(col, vc.rgb, vc.a);
#endif
    return col;
#endif
}

#ifdef SSAO
vec3 viewAt(ivec2 q) {
    q = clamp(q, ivec2(0), ivec2(viewWidth, viewHeight) - 1);
    return screenToView((vec2(q) + 0.5) / vec2(viewWidth, viewHeight), texelFetch(depthtex0, q, 0).r);
}
// occlusion ambiante : creux, coins, pieds des plantes et dessous des feuillages
float ambientOcclusion(float depth) {
    const float R = 1.3; // rayon en blocs
    ivec2 px = ivec2(gl_FragCoord.xy);
    vec3 P = viewAt(px);
    float fade = smoothstep(110.0, 60.0, -P.z);
    if (fade <= 0.0) return 1.0;
    // normale d'après la profondeur : du côté le plus proche, pour ne pas déborder des arêtes
    vec3 l = P - viewAt(px - ivec2(1, 0)), r = viewAt(px + ivec2(1, 0)) - P;
    vec3 d = P - viewAt(px - ivec2(0, 1)), u = viewAt(px + ivec2(0, 1)) - P;
    vec3 N = normalize(cross(abs(l.z) < abs(r.z) ? l : r, abs(d.z) < abs(u.z) ? d : u));
    float rad = min(R * gbufferProjection[1][1] * 0.5 * viewHeight / -P.z, viewHeight * 0.3);
    float ign = temporal(fract(52.9829189 * fract(dot(gl_FragCoord.xy, vec2(0.06711056, 0.00583715)))));
    float s = 0.0;
    for (int i = 0; i < 16; i++) {
        float f = (float(i) + ign) / 16.0, a = float(i) * 2.39996 + ign * 6.2832;
        vec3 v = viewAt(px + ivec2(vec2(cos(a), sin(a)) * (f * rad + 1.0))) - P;
        float d2 = dot(v, v), k = saturate(1.0 - d2 / (R * R));
        s += max(dot(v, N) - 0.02 - 0.0015 * -P.z, 0.0) / sqrt(d2 + 1e-4) * k;
    }
    return mix(1.0, saturate(1.0 - s / 16.0 * 2.2), fade);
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
#ifdef SSAO
    else if (depth > 0.57) col *= mix(1.0, ambientOcclusion(depth), 0.8 * SSAO_STRENGTH * (1.0 - smoothstep(3.0, 8.0, luma(col))));
#endif
    outColor = vec4(col, 1.0);
}
#endif
