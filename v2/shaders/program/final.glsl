// Papillon Shaders - bloom (niveaux de réduction), exposition, tonemap, étalonnage maison
#include "/lib/common.glsl"
const bool colortex0MipmapEnabled = true;
#ifdef VSH
out vec2 texcoord;
void main() { gl_Position = ftransform(); texcoord = gl_MultiTexCoord0.xy; }
#endif
#ifdef FSH
uniform sampler2D colortex0;
uniform sampler2D depthtex0;
uniform float fogStart;
uniform float fogEnd;
uniform bool isSpectator;
in vec2 texcoord;
layout(location = 0) out vec4 fragColor;

vec3 tonemap(vec3 x) {
    // courbe filmique douce (épaule longue : ciels et soleils sans aplats blancs)
    x *= 0.85;
    return saturate((x * (2.51 * x + 0.03)) / (x * (2.43 * x + 0.59) + 0.14));
}

void main() {
    vec3 col = texture(colortex0, texcoord).rgb;
#ifdef TAA
    // netteté : rend le piqué que le lissage enlève, sans halo (borné par les voisins)
    vec2 e = 1.0 / vec2(viewWidth, viewHeight);
    vec3 n1 = textureLod(colortex0, texcoord + vec2(e.x, 0.0), 0.0).rgb, n2 = textureLod(colortex0, texcoord - vec2(e.x, 0.0), 0.0).rgb;
    vec3 n3 = textureLod(colortex0, texcoord + vec2(0.0, e.y), 0.0).rgb, n4 = textureLod(colortex0, texcoord - vec2(0.0, e.y), 0.0).rgb;
    col = clamp(col + (col - (n1 + n2 + n3 + n4) * 0.25) * 0.45, min(col, min(min(n1, n2), min(n3, n4))), max(col, max(max(n1, n2), max(n3, n4))));
#endif
#ifdef BLOOM
    vec2 px = 1.0 / vec2(viewWidth, viewHeight);
    vec3 b = vec3(0.0);
    float wsum = 0.0;
    for (int l = 2; l <= 6; l++) {
        vec2 o = px * exp2(float(l)) * 0.5;
        // 2 lectures en diagonale (sens alterné d'un niveau à l'autre) : flou rond pour 10 lectures au total
        vec2 od = (l & 1) == 0 ? o : vec2(o.x, -o.y);
        vec3 s = textureLod(colortex0, texcoord + od, float(l)).rgb
               + textureLod(colortex0, texcoord - od, float(l)).rgb;
        float w = 1.0 + float(l) * 0.3;
        b += s * 0.5 * w; wsum += w;
    }
    col = mix(col, b / wsum, 0.07 * BLOOM_STRENGTH * (1.0 + rainStrength));
#endif
    float sunH = sunDirW().y;
    float eyeSky = float(eyeBrightnessSmooth.y) / 240.0;
#if defined NETHER
    float expo = 1.65;
#elif defined END
    float expo = 1.4;
#else
    // exposition fixe selon l'heure (pas de mesure de l'image : stable et gratuit)
    // l'œil ne s'ouvre qu'une fois le soleil couché (couchant pas surexposé)
    float expo = timeExposure(sunH) * mix(2.2, 1.0, eyeSky);
#endif
    if (isEyeInWater == 2) expo *= 0.28; // dans la lave tout est éclairé au maximum : sans ça, la vue en spectateur est brûlée
    col = tonemap(col * expo * EXPOSURE);

    // étalonnage maison : ombres légèrement bleu-sarcelle, lumières dorées
    float l = luma(col);
    // teintes ternes un peu ravivées ; celles déjà vives (herbe au soleil) ne bougent pas, sinon elles virent au fluo
    float hiC = max(col.r, max(col.g, col.b)), dull = min(col.r, min(col.g, col.b)) / max(hiC, 1e-4);
    col = mix(vec3(l), col, SATURATION + 0.22 * dull);
    float day = dayF(sunH);
    // doré franc au couchant, à peine marqué à midi (herbe pas jaunie)
    vec3 gold = mix(vec3(1.19, 1.0, 0.82), vec3(1.04, 1.0, 0.92), goldenF(sunH));
    // tons moyens en linéaire (herbe ~0.1) ; seulement les surfaces nettement chaudes : ciel, eau et nuages blancs épargnés
    vec3 warm = mix(vec3(1.0), gold, smoothstep(0.005, 0.06, l) * smoothstep(0.3, 0.6, (col.r - col.b) / (col.r + 1e-3)) * day * GOLDEN_TINT);
#ifndef END
    col *= warm;
#endif
#ifdef END
    col += vec3(0.0045, 0.0015, 0.0105) * (1.0 - smoothstep(0.0, 0.3, l)); // ombres violettes : l'obsidienne n'est pas bleu-vert
#elif defined NETHER
    col += vec3(0.003, 0.002, 0.005) * (1.0 - smoothstep(0.0, 0.3, l)); // ombres prune : pas de bleu-vert dans le Nether
#else
    col += vec3(0.0, 0.006, 0.012) * (1.0 - smoothstep(0.0, 0.3, l)) * (1.0 - goldenF(sunH));
#endif
#ifndef END
    // plein jour : neige et nuages au soleil plus lumineux, le reste ne bouge pas
    col *= 1.0 + 0.3 * smoothstep(0.35, 0.8, l) * day * (1.0 - goldenF(sunH)) * (1.0 - rainStrength);
#endif
    vec2 vc = texcoord - 0.5;
    col *= 1.0 - VIGNETTE * smoothstep(0.2, 0.9, dot(vc, vc) * 2.0);
    col = pow(saturate(col), vec3(1.0 / 2.2));
    if (isEyeInWater == 2) {
        // tête dans la lave : brouillard du jeu, même couleur et mêmes distances (posé après les réglages d'image, qui le changeraient)
        float d0 = texelFetch(depthtex0, ivec2(gl_FragCoord.xy), 0).r;
        vec2 r = isSpectator ? vec2(-8.0, far * 0.5)                              // spectateur
               : fogEnd > 1.5 && fogEnd < 8.0 ? vec2(max(fogStart, 0.0), fogEnd)  // résistance au feu : on voit à 5 blocs
               : vec2(0.25, 1.0);
        float dist = d0 >= 1.0 ? far : length(screenToView(texcoord, d0));
        col = mix(col, vec3(0.6, 0.1, 0.0), saturate((dist - r.x) / (r.y - r.x)));
    }
    col += (hash12(gl_FragCoord.xy) - 0.5) / 255.0;
    fragColor = vec4(col, 1.0);
}
#endif
