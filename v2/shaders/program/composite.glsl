// Papillon Shaders - brume colorée par le ciel, rayons de soleil en espace écran, sous l'eau
#include "/lib/water.glsl"
#ifdef VSH
out vec2 texcoord;
flat out vec3 shStart; // rayons de soleil : la projection d'ombre est linéaire, départ et matrice calculés une fois par image
flat out mat3 shDir;
void main() {
    gl_Position = ftransform(); texcoord = gl_MultiTexCoord0.xy;
    mat4 m = shadowProjection * shadowModelView;
    shStart = (m * vec4(gbufferModelViewInverse[3].xyz, 1.0)).xyz; shDir = mat3(m);
}
#endif

#ifdef FSH
uniform sampler2D colortex1;
uniform sampler2D depthtex0;
in vec2 texcoord;
flat in vec3 shStart;
flat in mat3 shDir;
/* RENDERTARGETS: 0 */
layout(location = 0) out vec4 outColor;

#ifdef GODRAYS
#if !defined NETHER && !defined END
// rayons en volume : l'air est éclairé là où la carte d'ombre voit le soleil (juste même soleil hors de l'écran)
vec3 sunShafts(vec3 dirW, float dist, float sunH) {
    vec3 L = sunH > 0.0 ? sunLight(sunH) : moonLight(sunH) * 0.15; // la nuit reste sombre
    float len = min(dist, 110.0), vis = 1.0, mu = max(dot(dirW, lightDirW()), 0.0);
    float phase = 0.03 * dayF(sunH) + 0.45 * pow(mu, 4.0) + 0.8 * pow(mu, 24.0);
    if (L.b * phase < 1e-5) return vec3(0.0); // nuit, dos à la lune : rien à voir, pas de lecture d'ombre
#ifdef USE_SHADOWS
    vec3 b = shDir * dirW;
    float n = cloudDither();
    vis = 0.0;
    for (int i = 0; i < 8; i++) {
        float t = (float(i) + n) / 8.0 * len;
        vis += t > shadowDistance * 0.95 ? 1.0 : texture(shadowtex1, distortShadow(shStart + b * t) * 0.5 + 0.5);
    }
    vis /= 8.0;
#endif
    float dens = mix(0.0035, 0.0055, goldenF(sunH));
    return L * vis * phase * (1.0 - exp(-len * dens)) * GODRAY_STRENGTH;
}
#endif
#endif

void main() {
    ivec2 px = ivec2(gl_FragCoord.xy);
    vec3 col = texelFetch(colortex0, px, 0).rgb;
    float depth = texelFetch(depthtex0, px, 0).r;
    bool sky = depth >= 1.0;
    vec3 viewPos = screenToView(texcoord, depth);
    vec3 dirW = normalize(mat3(gbufferModelViewInverse) * viewPos);
    float dist = sky ? far * 2.0 : length(viewPos);
    float eyeSky = float(eyeBrightnessSmooth.y) / 240.0;
    vec3 wn;
    float wsky;
    if (waterAt(px, wn, wsky) && !sky) {
        vec3 playerPos = mat3(gbufferModelViewInverse) * viewPos + gbufferModelViewInverse[3].xyz;
        col = waterShade(texcoord, depth, viewPos, playerPos, wn, vec2(0.0, wsky));
    }

#if defined WET_GROUND && !defined NETHER && !defined END
    // sol mouillé : reflet du décor et du ciel, plus fort en vue rasante, troublé par les gouttes
    else if (rainStrength * rainBiome > 0.0 && !sky && isEyeInWater == 0 && texelFetch(depthtex1, px, 0).r == depth) {
        float a = texelFetch(colortex1, px, 0).a, wet = a > 0.4 ? saturate((1.0 - a) * 2.0) : 0.0;
        if (wet > 0.01) {
            vec3 wp = mat3(gbufferModelViewInverse) * viewPos + gbufferModelViewInverse[3].xyz + cameraPosition;
            vec3 N = normalize(vec3(0.0, 1.0, 0.0) + vec3(rainRipples(wp.xz), 0.0).xzy * 0.1 * smoothstep(40.0, 10.0, dist));
            vec3 R = reflect(dirW, N); R.y = abs(R.y);
            vec3 refl = skyGradient(R, sunDirW());
            vec4 sr = ssr(viewPos + mat3(gbufferModelView) * N * 0.05, normalize(mat3(gbufferModelView) * R));
            refl = mix(refl, sr.rgb, sr.a);
            col = mix(col, refl, wet * wet * (0.15 + 0.8 * pow(1.0 - max(dot(-dirW, N), 0.0), 2.5)));
        }
    }
#endif

    if (isEyeInWater == 1) {
        // sous l'eau : absorption turquoise
        float sunH = sunDirW().y;
        vec3 wcol = vec3(0.02, 0.17, 0.22) * (skyAmbient(sunH) * 1.6 + directLight(sunH) * 0.2) * (0.3 + 0.7 * eyeSky);
        float d = min(dist, 64.0);
        col = col * exp(-d * vec3(0.30, 0.09, 0.07)) + wcol * (1.0 - exp(-d * 0.09));
#if defined GODRAYS && defined USE_SHADOWS
        // rais de lumière : larges faisceaux qui descendent de la surface en suivant le soleil, coupés par les ombres
        if (eyeSky * dayF(sunH) > 0.0) {
        vec3 Lw = lightDirW(), b = shDir * dirW;
        float len = min(dist, 24.0), n = cloudDither(), s = 0.0;
        for (int i = 0; i < 10; i++) {
            float t = (float(i) + n) / 10.0 * len;
            vec3 p = gbufferModelViewInverse[3].xyz + dirW * t;
            float vis = texture(shadowtex1, distortShadow(shStart + b * t) * 0.5 + 0.5);
            p += cameraPosition;
            vec2 q = p.xz - Lw.xz / max(Lw.y, 0.2) * p.y; // constant le long d'un rayon de soleil
            float a = vnoise(q * 0.55 + frameTimeCounter * 0.12) * 0.65 + vnoise(q * 1.4 - frameTimeCounter * 0.17) * 0.35;
            s += vis * smoothstep(0.52, 0.8, a) * exp(-t * 0.07);
        }
        col += directLight(sunH) * vec3(0.10, 0.55, 0.60) * s * len * 0.0045 * (1.0 + 2.0 * pow(max(dot(dirW, Lw), 0.0), 3.0)) * GODRAY_STRENGTH * eyeSky * dayF(sunH);
        }
#endif
    } else if (isEyeInWater != 2) { // tête dans la lave : fait dans final.glsl
#if defined NETHER
        vec3 fc = netherFog(dirW, dist);
        float f = 1.0 - exp(-dist * 0.012 * FOG_DENSITY);
        f = max(f, smoothstep(far * 0.5, far, dist));
        if (!sky) col = mix(col, fc, f);
#elif defined END
        float f = 1.0 - exp(-dist * 0.004 * FOG_DENSITY);
        // brume plus sombre que le ciel : les îles gardent leur silhouette, seul le bord du rendu s'y fond (distance à plat : vue d'en haut, l'île d'en dessous reste là)
        if (!sky) col = mix(mix(col, endHaze(dirW) * 0.4, f), endHaze(dirW), smoothstep(far * 0.85, far, dist * length(dirW.xz)));
#else
        vec3 sunW = sunDirW();
        float sunH = sunW.y;
        if (!sky) {
            // brume de hauteur, couleur du ciel à l'horizon (dorée vers le soleil)
            float y = cameraPosition.y + dirW.y * dist * 0.5;
            float dens = (0.0025 + 0.0012 * goldenF(sunH) + 0.008 * rainStrength) * exp(-max(y - 63.0, 0.0) / 55.0) * FOG_DENSITY;
            float f = 1.0 - exp(-dist * dens);
            // fondu vers le ciel au bord de la distance de rendu
            // bleue à moyenne distance, couleur de l'horizon tout au loin : la mer ne vire pas au gris
            vec3 fd = normalize(vec3(dirW.x, max(dirW.y, 0.0) * 0.5 + 0.02, dirW.z));
            vec3 fc = skyHaze(fd, sunW, f * f);
            fc *= mix(0.15, 1.0, eyeSky);
            fc *= mix(vec3(1.0), vec3(1.05, 0.95, 0.55), goldenF(sunH)); // brume du couchant dorée, pas grise
            col = mix(col, fc, f);
            // bord de la distance de rendu : fondu vers le ciel exact de ce pixel (pas de silhouettes pâles sous l'horizon)
            if (dist > far * 0.72) col = mix(col, skyHaze(dirW, sunW, 1.0), smoothstep(far * 0.72, far, dist));
#ifdef VOLUMETRIC_CLOUDS
            // sommets dans les nuages, ou vue d'en haut : les nuages passent devant le terrain
            if (max(cameraPosition.y, cameraPosition.y + dirW.y * dist) > VC_BOTTOM) {
                vec4 vc = volumetricClouds(dirW, sunW, cloudDither(), CLOUD_STEPS, dist);
                col = mix(col, vc.rgb, vc.a);
            }
#endif
        }
#ifdef GODRAYS
        if (eyeSky > 0.0) col += sunShafts(dirW, dist, sunH) * eyeSky;
#endif
#endif
    }

    float dark = blindness * 0.8 + darknessFactor * 0.35;
    if (dark > 0.0) col *= exp(-dist * dark);
    outColor = vec4(max(col, vec3(0.0)), 1.0);
}
#endif
