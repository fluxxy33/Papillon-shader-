// Brouillards (atmosphère, eau, lave, neige poudreuse, cécité) + lumière volumétrique
#define SHADOW_SAMPLERS
#include "/lib/common.glsl"
#include "/lib/taa.glsl"
#include "/lib/shadows.glsl"
#include "/lib/skydata.glsl"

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
uniform sampler2D depthtex0;
uniform float darknessFactor;

in vec2 texcoord;

/* RENDERTARGETS: 0 */
layout(location = 0) out vec4 outColor;

const vec3 WATER_ABSORB = vec3(0.30, 0.085, 0.065);
const vec3 WATER_SCATTER = vec3(0.012, 0.055, 0.075);

vec3 lightDirW() { return normalize(mat3(gbufferModelViewInverse) * shadowLightPosition); }

// Rayons de lumière : marche dans la carte d'ombre
vec3 volumetricLight(vec3 dirW, float dist, float dither, bool underwater) {
#if defined VOLUMETRIC_LIGHT && defined SHADOWS && !defined NETHER && !defined END
    vec3 lightCol = skyLightColor();
    if (dot(lightCol, vec3(1.0)) < 1e-4) return vec3(0.0);
    float maxD = min(dist, underwater ? 48.0 : shadowDistance * 0.9);
    float stepLen = maxD / float(VL_STEPS);
    vec3 Lw = lightDirW();
    float mu = dot(dirW, Lw);
    vec3 start = gbufferModelViewInverse[3].xyz;
    vec3 sum = vec3(0.0);
    for (int i = 0; i < VL_STEPS; i++) {
        vec3 p = start + dirW * ((float(i) + dither) * stepLen);
        float h = p.y + cameraPosition.y;
        float dens = underwater ? 1.0 : exp(-max(h - 62.0, 0.0) / 70.0);
        sum += getShadowFast(p) * dens;
    }
    sum *= stepLen;
    float eyeSky = float(eyeBrightnessSmooth.y) / 240.0;
    if (underwater) {
        float phase = phaseHG(mu, 0.55) * 0.7 + 0.3 / (4.0 * PI);
        return lightCol * vec3(0.25, 0.75, 1.0) * phase * sum * 0.012 * VL_STRENGTH;
    }
    float phase = phaseHG(mu, 0.68) * 0.6 + phaseHG(mu, -0.2) * 0.1 + 0.3 / (4.0 * PI);
    // plus dense au lever/coucher du soleil et sous la pluie
    float timeF = mix(1.6, 0.55, smoothstep(0.05, 0.45, abs(Lw.y)));
    float sigma = 0.0022 * VL_STRENGTH * timeF * (1.0 + rainStrength * 2.0);
    return lightCol * phase * sum * sigma * mix(0.15, 1.0, eyeSky);
#else
    return vec3(0.0);
#endif
}

void main() {
    ivec2 px = ivec2(gl_FragCoord.xy);
    vec3 col = texelFetch(colortex0, px, 0).rgb;
    float depth = texelFetch(depthtex0, px, 0).r;
    bool sky = depth >= 1.0;
    bool hand = depth < HAND_DEPTH;
    vec3 viewPos = screenToView(texcoord, depth);
    vec3 dirW = normalize(mat3(gbufferModelViewInverse) * viewPos);
    float dist = sky ? far * 1.5 : length(viewPos);
    float dither = temporalDither(gl_FragCoord.xy);
    float eyeSky = float(eyeBrightnessSmooth.y) / 240.0;

    if (isEyeInWater == 1) {
        // ---------------- SOUS L'EAU ----------------
        vec3 lightCol = skyLightColor();
        vec3 skyAmb = skyAmbientColor();
        float d = sky ? 96.0 : dist;
        vec3 scatterLight = skyAmb * (0.25 + 0.75 * eyeSky) * 0.9 + lightCol * 0.3 * eyeSky;
        vec3 fogCol = WATER_SCATTER * scatterLight * 5.0;
        col = col * exp(-WATER_ABSORB * d * 1.2 / WATER_CLARITY) + fogCol * (1.0 - exp(-d * 0.12 / WATER_CLARITY));
        if (!hand) col += volumetricLight(dirW, d, dither, true);
    } else if (isEyeInWater == 2) {
        col = mix(col, vec3(1.0, 0.28, 0.04) * 2.0, 1.0 - exp(-dist * 1.5));
    } else if (isEyeInWater == 3) {
        col = mix(col, vec3(0.55, 0.65, 0.8) * (skyAmbientColor() + 0.1), 1.0 - exp(-dist * 0.9));
    } else if (!hand) {
        // ---------------- ATMOSPHÈRE ----------------
#if defined NETHER
        vec3 fogCol = toLinear(fogColor) * 0.55;
        float fog = 1.0 - exp(-dist * 0.010 * FOG_DENSITY);
        fog = max(fog, smoothstep(far * 0.5, far, dist));
        if (!sky) col = mix(col, fogCol, fog);
#elif defined END
        vec3 fogCol = vec3(0.04, 0.025, 0.06);
        float fog = 1.0 - exp(-dist * 0.003 * FOG_DENSITY);
#ifdef BORDER_FOG
        fog = max(fog, smoothstep(far * 0.6, far, dist));
#endif
        if (!sky) col = mix(col, fogCol, fog);
#else
        if (!sky) {
            vec3 fogCol = skyFromLut(dirW);
            vec3 wp = viewToPlayer(viewPos) + cameraPosition;
            float heightF = exp(-max(wp.y - 64.0, 0.0) / 45.0);
            float density = (0.0009 + 0.007 * rainStrength) * FOG_DENSITY * heightF * mix(0.25, 1.0, eyeSky);
            float fog = 1.0 - exp(-dist * density);
#ifdef BORDER_FOG
            float border = smoothstep(far * 0.65, far, length(viewToPlayer(viewPos).xz));
            fog = max(fog, border);
#endif
            // dans les grottes, le brouillard s'assombrit (lumière du ciel du pixel)
            float pixelSky = unpackLightmap(texelFetch(colortex1, px, 0).z).y;
            fogCol *= mix(0.06, 1.0, smoothstep(0.0, 0.7, pixelSky));
            col = mix(col, fogCol, fog);
        }
#endif
        col += volumetricLight(dirW, dist, dither, false);
    }

    // cécité / effet d'obscurité (Warden)
    float dark = blindness * 0.8 + darknessFactor * 0.35;
    if (dark > 0.0) col *= exp(-dist * dark);

    outColor = vec4(max(col, vec3(0.0)), 1.0);
}
#endif
