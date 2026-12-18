// Papillon Shaders 2.0 - eau (réfraction, absorption turquoise, reflets en espace écran + ciel) et verres
#include "/lib/lighting.glsl"

#ifdef VSH
in vec4 mc_Entity;
out vec2 uv;
out vec2 lm;
out vec4 tint;
out vec3 playerPos;
out vec3 worldN;
flat out float isWater;
void main() {
    uv = (gl_TextureMatrix[0] * gl_MultiTexCoord0).xy;
    lm = lmNormalize((gl_TextureMatrix[1] * gl_MultiTexCoord1).xy);
    tint = gl_Color;
    vec4 viewPos = gl_ModelViewMatrix * gl_Vertex;
    playerPos = (gbufferModelViewInverse * viewPos).xyz;
    worldN = normalize(mat3(gbufferModelViewInverse) * (gl_NormalMatrix * gl_Normal));
    isWater = mc_Entity.x == 10010.0 ? 1.0 : 0.0;
    gl_Position = gl_ProjectionMatrix * viewPos;
}
#endif

#ifdef FSH
uniform sampler2D gtexture;
uniform sampler2D colortex2; // scène opaque + ciel (copie de la passe différée)
uniform sampler2D depthtex1; // profondeur sans les translucides
in vec2 uv;
in vec2 lm;
in vec4 tint;
in vec3 playerPos;
in vec3 worldN;
flat in float isWater;
/* RENDERTARGETS: 0 */
layout(location = 0) out vec4 outColor;

float waveH(vec2 p) {
    float t = frameTimeCounter;
    return sin(p.x * 0.9 + t * 1.3) * 0.25 + sin(p.y * 1.1 - t * 1.1 + p.x * 0.4) * 0.2
         + vnoise(p * 1.7 + t * vec2(0.6, 0.4)) * 0.35 + vnoise(p * 4.3 - t * vec2(0.9, 1.2)) * 0.12;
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
        if (any(lessThan(s.xy, vec2(0.0))) || any(greaterThan(s.xy, vec2(1.0))) || s.z > 1.0) break;
        float diff = -p.z - linearDepth(texture(depthtex1, s.xy).r);
        if (diff > 0.0) {
            // impact entre prev et p : 5 dichotomies
            vec3 a = prev, b = p;
            for (int j = 0; j < 5; j++) {
                vec3 m = (a + b) * 0.5;
                vec3 ms = viewToScreen(m);
                if (-m.z > linearDepth(texture(depthtex1, ms.xy).r)) b = m; else a = m;
            }
            s = viewToScreen(b);
            float d = -b.z - linearDepth(texture(depthtex1, s.xy).r);
            // trop loin derrière la surface touchée : faux impact (objet fin au premier plan)
            if (d > 0.25 + 0.03 * -b.z) break;
            vec2 e = smoothstep(vec2(0.0), vec2(0.08), s.xy) * smoothstep(vec2(1.0), vec2(0.92), s.xy);
            return vec4(texture(colortex2, s.xy).rgb, e.x * e.y * fade);
        }
        stepL *= 1.3;
    }
    return vec4(0.0);
}

void main() {
    vec2 suv = gl_FragCoord.xy / vec2(viewWidth, viewHeight);
    vec3 viewPos = screenToView(suv, gl_FragCoord.z);
    vec3 V = normalize(playerPos);
    vec3 sunW = sunDirW();
    vec3 N = normalize(worldN);
    vec4 tex = texture(gtexture, uv) * tint;

    if (isWater > 0.5) {
        // normale des vagues (différences finies sur la hauteur)
        vec2 wp = (playerPos + cameraPosition).xz;
        float h0 = waveH(wp), hx = waveH(wp + vec2(0.08, 0.0)), hz = waveH(wp + vec2(0.0, 0.08));
        float k = N.y > 0.5 ? 0.9 : 0.25;
        N = normalize(N + vec3(h0 - hx, 0.0, h0 - hz) * k * 2.0);
        vec3 Nv = mat3(gbufferModelView) * N;

        // réfraction + absorption selon l'épaisseur d'eau
        vec2 ruv = suv + Nv.xy * 0.035;
        if (texture(depthtex1, ruv).r < gl_FragCoord.z) ruv = suv;
        float depthBehind = linearDepth(texture(depthtex1, ruv).r) - linearDepth(gl_FragCoord.z);
        if (isEyeInWater == 1) depthBehind = 0.0;
        vec3 behind = texture(colortex2, ruv).rgb;
        float sunH = sunW.y;
        vec3 scatterCol = vec3(0.02, 0.16, 0.20) * (skyAmbient(sunH) * 1.5 + directLight(sunH) * 0.15) * lm.y;
        vec3 absorb = exp(-max(depthBehind, 0.0) * vec3(0.42, 0.11, 0.075));
        vec3 refr = behind * absorb + scatterCol * (1.0 - exp(-max(depthBehind, 0.0) * 0.25));

        // reflet : ciel + nuages, puis écran par-dessus
        vec3 R = reflect(V, N);
        vec3 Rw = R; Rw.y = abs(Rw.y);
        vec4 cl = cloudLayer(Rw, sunW, true);
        vec3 refl = mix(skyGradient(Rw, sunW), cl.rgb, cl.a) * smoothstep(0.3, 0.9, lm.y);
#ifdef WATER_REFLECTIONS
        vec4 sr = ssr(viewPos, normalize(mat3(gbufferModelView) * R));
        refl = mix(refl, sr.rgb, sr.a);
#endif
        float fres = 0.02 + 0.98 * pow(1.0 - max(dot(-V, N), 0.0), 5.0);
        if (isEyeInWater == 1) fres *= 0.3;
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
        outColor = vec4(col, 1.0);
    } else {
        // verres, glace : teinte + reflet discret du ciel
        if (tex.a < 0.01) discard;
        vec3 albedo = toLinear(tex.rgb);
        vec3 lit = shade(albedo, playerPos, N, lm, 0.0, 0.0);
        vec3 R = reflect(V, N);
        float fres = 0.04 + 0.96 * pow(1.0 - max(dot(-V, N), 0.0), 5.0);
        vec3 refl = skyGradient(vec3(R.x, abs(R.y), R.z), sunW) * smoothstep(0.3, 0.9, lm.y);
        outColor = vec4(lit + refl * fres * 0.6, mix(tex.a, 1.0, fres * 0.5));
    }
}
#endif
