// Papillon Shaders 2.0 - ciel complet (dégradé, soleil, lune, étoiles, nuages peints, aurore)
#include "/lib/common.glsl"
#include "/lib/vclouds.glsl"
/*
const int colortex0Format = RGBA16F;
const int colortex3Format = RGBA16F;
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
    vec4 vc = volumetricClouds(dir, sunW, bayer8(gl_FragCoord.xy), CLOUD_STEPS);
    col = mix(col, vc.rgb, vc.a);
#endif
    return col;
#endif
}

void main() {
    ivec2 px = ivec2(gl_FragCoord.xy);
    vec3 col = texelFetch(colortex0, px, 0).rgb;
    float depth = texelFetch(depthtex0, px, 0).r;
    if (depth >= 1.0) {
        vec3 dir = normalize(mat3(gbufferModelViewInverse) * screenToView(texcoord, 1.0));
        col = renderSky(dir);
    }
    outColor = vec4(col, 1.0);
}
#endif
