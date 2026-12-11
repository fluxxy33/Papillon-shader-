// Réflexions en espace écran sur la scène opaque éclairée (colortex6)
#ifndef SSR_GLSL
#define SSR_GLSL
#include "/lib/common.glsl"

uniform sampler2D colortex6;
uniform sampler2D depthtex1;

// profondeur -> z en espace vue (exact, via la matrice inverse)
float depthToViewZ(float depth) {
    float ndc = depth * 2.0 - 1.0;
    return (gbufferProjectionInverse[2][2] * ndc + gbufferProjectionInverse[3][2])
         / (gbufferProjectionInverse[2][3] * ndc + gbufferProjectionInverse[3][3]);
}

float fetchDepth1(vec2 uv) {
    return texelFetch(depthtex1, ivec2(uv * vec2(viewWidth, viewHeight)), 0).r;
}

// renvoie (couleur, confiance)
vec4 traceSSR(vec3 viewPos, vec3 R, float dither) {
    // rayons revenant vers la caméra (verre vu de face) : le tampon de profondeur ne
    // contient pas ce qu'ils devraient toucher -> faux impacts étirés ; on les ignore
    float towardCam = 1.0 - smoothstep(0.0, 0.35, R.z);
    if (towardCam <= 0.0) return vec4(0.0);
    float stepLen = 0.35 + length(viewPos) * 0.012;
    vec3 pos = viewPos + R * stepLen * dither;
    vec3 prev = pos;
    for (int i = 0; i < SSR_STEPS; i++) {
        prev = pos;
        pos += R * stepLen;
        stepLen *= 1.0 + 5.76 / float(SSR_STEPS); // portée similaire quel que soit le nombre de pas (24 -> 1,24)
        if (pos.z > -near) break;
        vec3 sp = viewToScreen(pos);
        if (sp.x < 0.0 || sp.x > 1.0 || sp.y < 0.0 || sp.y > 1.0) break;
        float sd = fetchDepth1(sp.xy);
        if (sd >= 1.0 || sd < HAND_DEPTH) continue;
        float diff = depthToViewZ(sd) - pos.z;
        if (diff > 0.0 && diff < stepLen * 2.0 + 0.4) {
            vec3 a = prev, b = pos;
            for (int j = 0; j < 6; j++) {
                vec3 m = (a + b) * 0.5;
                vec3 ms = viewToScreen(m);
                if (depthToViewZ(fetchDepth1(ms.xy)) - m.z > 0.0) b = m; else a = m;
            }
            vec3 hs = viewToScreen(b);
            float edge = smoothstep(0.0, 0.06, min(min(hs.x, 1.0 - hs.x), min(hs.y, 1.0 - hs.y)));
            // terrain lointain caché par la brume de bord à l'écran : pas dans le reflet non plus
            float farFade = 1.0 - 0.8 * smoothstep(far * 0.93, far + 8.0, length(b)); // même limite que la brume de bord
            return vec4(texture(colortex6, hs.xy).rgb, edge * towardCam * farFade);
        }
    }
    return vec4(0.0);
}
#endif
