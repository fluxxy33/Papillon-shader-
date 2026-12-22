// Papillon Shaders 2.0 - vrais nuages en volume (cumulus marchés en 3D, éclairés par le soleil)
// Seulement sur les pixels de ciel : le coût ne touche pas le terrain.
#ifndef VCLOUDS_GLSL
#define VCLOUDS_GLSL

const float VC_BOTTOM = 260.0;
const float VC_TOP = 520.0;

float hash13(vec3 p) {
    p = fract(p * 0.1031);
    p += dot(p, p.zyx + 31.32);
    return fract((p.x + p.y) * p.z);
}
float vnoise3(vec3 p) {
    vec3 i = floor(p), f = fract(p);
    f = f * f * (3.0 - 2.0 * f);
    return mix(mix(mix(hash13(i), hash13(i + vec3(1, 0, 0)), f.x),
                   mix(hash13(i + vec3(0, 1, 0)), hash13(i + vec3(1, 1, 0)), f.x), f.y),
               mix(mix(hash13(i + vec3(0, 0, 1)), hash13(i + vec3(1, 0, 1)), f.x),
                   mix(hash13(i + vec3(0, 1, 1)), hash13(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

// bruit incliné : la verticale suit la diagonale de sa grille, donc pas de doigts verticaux
const mat3 VC_TILT = mat3(0.789, -0.577, -0.211, 0.577, 0.577, 0.577, -0.211, -0.577, 0.789);

// densité en un point du monde (y absolu)
float vcDensity(vec3 p, bool detail) {
    float h = (p.y - VC_BOTTOM) / (VC_TOP - VC_BOTTOM);
    if (h <= 0.0 || h >= 1.0) return 0.0;
    vec3 wind = vec3(frameTimeCounter * 3.0, 0.0, frameTimeCounter * 1.0);
    vec3 q = (p + wind) * 0.0016;
    // forme : grandes masses en 2D (où sont les nuages) + bosses en 3D (choux-fleurs)
    float base = fbm(q.xz * 2.2, 3);
    float cov = CLOUD_COVERAGE + rainStrength * 0.3;
    // profil cumulus : base plate, dôme (plus on monte, plus il faut de matière)
    float shape = base + 0.13 - (1.0 - cov) - h * h * 0.30 - (1.0 - smoothstep(0.0, 0.06, h)) * 0.2;
    if (shape <= 0.0) return 0.0;
    // bourgeonnement 3D : choux-fleurs sur les flancs et les sommets
    q = VC_TILT * q;
    float b = vnoise3(q * 3.0) * 0.55 + vnoise3(q * 7.0) * 0.3 + vnoise3(q * 15.0) * 0.15;
    shape -= (1.0 - b) * 0.36 * (0.52 + 0.5 * h);
    // détail fin sur les bords : volutes nettes au lieu d'un flou lisse
    if (detail && shape > 0.0 && shape < 0.35) {
        vec3 w = vec3(0.0, frameTimeCounter * 0.02, 0.0);
        // au loin le détail passe sous la taille des pas : on le fond dans sa moyenne
        float lod = exp(-distance(p, cameraPosition) * 0.0006);
        float d = abs(vnoise3(q * 22.0 + w) * 2.0 - 1.0) * 0.5 + mix(0.4, abs(vnoise3(q * 47.0 + w) * 2.0 - 1.0), min(lod * 2.0, 1.0)) * 0.3
                + mix(0.4, abs(vnoise3(q * 103.0) * 2.0 - 1.0), lod) * 0.2;
        shape -= (1.0 - d) * 0.15 * mix(0.7, 1.0, lod) - 0.03;
        return saturate(shape * 16.0); // montée douce : frange duveteuse et translucide
    }
    return saturate(shape * 18.0);
}

// ombre des nuages au sol : densité traversée par le rayon vers le soleil (2 hauteurs)
float cloudShadow(vec3 wp, vec3 Lw) {
    if (Lw.y < 0.05) return 1.0;
    float od = 0.0;
    for (int i = 0; i < 2; i++) {
        float y = mix(VC_BOTTOM + 40.0, VC_TOP - 120.0, float(i));
        od += vcDensity(wp + Lw * ((y - wp.y) / Lw.y), false);
    }
    return mix(1.0, exp(-od * 2.2), 0.85 * smoothstep(0.05, 0.25, Lw.y));
}

// rend les nuages pour un rayon de ciel ; rgb = lumière, a = opacité
// tramage ordonné 8x8 : bruit régulier et fin, bien moins visible qu'un bruit blanc
float bayer2(vec2 a) { a = floor(a); return fract(dot(a, vec2(0.5, a.y * 0.75))); }
float bayer8(vec2 a) { return bayer2(0.25 * a) * 0.0625 + bayer2(0.5 * a) * 0.25 + bayer2(a); }

#ifdef FSH
float cloudDither() { return temporal(bayer8(gl_FragCoord.xy)); }
#endif

// maxDist : distance du premier obstacle (terrain), pour les nuages traversés ou vus d'en haut
vec4 volumetricClouds(vec3 dir, vec3 sunW, float dither, int STEPS, float maxDist) {
    float cy = cameraPosition.y;
    float dy = abs(dir.y) < 1e-4 ? 1e-4 : dir.y;
    float ta = (VC_BOTTOM - cy) / dy, tb = (VC_TOP - cy) / dy;
    float t0 = max(min(ta, tb), 0.0);
    // trajet borné : pas de grain à l'horizon
    float t1 = min(min(max(ta, tb), t0 + 1400.0), maxDist);
    // à l'horizon tout se fond dans la brume, sauf les nuages juste à côté
    float edge = max(smoothstep(0.01, 0.08, abs(dir.y)), exp(-t0 * 0.02));
    if (t1 <= t0 || edge * exp(-t0 * 0.0006) < 0.004) return vec4(0.0); // hors couche, ou invisible dans la brume
    // vers le haut ou le bas la couche est mince : pas fins d'au moins 3,5 blocs (au-delà, grain sur les lambeaux) ;
    // après 700 blocs le détail est fondu, le pas grandit avec la distance
    float dt = max((t1 - t0) / float(STEPS), 13.0 + clamp(t0 - 700.0, 0.0, 2300.0) * 0.045);

    float sunH = sunW.y;
    vec3 Lw = sunH > 0.0 ? sunW : -sunW;
    vec3 L = sunH > 0.0 ? sunLight(sunH) : moonLight(sunH) * 1.5;
    vec3 amb = skyAmbient(sunH);
    float mu = dot(dir, Lw);
    // diffusion vers l'avant (liseré lumineux face au soleil) + part isotrope
    float phase = pow(max(mu, 0.0), 6.0) * 1.5 + 0.45;

    vec3 lit = vec3(0.0);
    float T = 1.0, tSum = 0.0;
    // grands pas dans le vide, petits pas dans la matière : bords nets, sans pointillé
    float fineDt = dt * 0.27; // 3,7 x STEPS suffit pour tout traverser : la boucle (x4) ne s'épuise jamais
    float t = t0 + dither * dt;
    int miss = 99; // petits pas vides d'affilée ; au-delà de 6 on repart en grands pas
    bool jumped = false;
    for (int i = 0; i < STEPS * 4; i++) {
        if (t > t1 || T < 0.03) break;
        vec3 p = cameraPosition + dir * t;
        if (miss > 6) {
            if (vcDensity(p, false) > 0.0) { miss = 0; if (jumped) t -= dt * 0.8; jumped = false; }
            else { t += dt; jumped = true; }
            continue;
        }
        float d = vcDensity(p, true) * smoothstep(1400.0, 1100.0, t - t0);
        if (d > 0.01) {
            miss = 0;
            // ombre propre : pas de plus en plus longs vers la lumière, pesés par leur longueur
            float od = 0.0, s0 = 0.0;
            for (int j = 1; j <= CLOUD_LIGHT_STEPS; j++) {
                float s1 = float(j) / float(CLOUD_LIGHT_STEPS);
                s1 *= s1 * 180.0;
                od += vcDensity(p + Lw * mix(s0, s1, 0.7), j <= 2) * (s1 - s0) * 0.035;
                s0 = s1;
            }
            float h = (p.y - VC_BOTTOM) / (VC_TOP - VC_BOTTOM);
            float beer = max(exp(-od * 0.9), 0.55 * exp(-od * 0.25)); // + diffusion multiple : coeurs pas noirs
            float powder = 1.0 - exp(-d * 4.0);
            vec3 S = (L * beer * phase * mix(0.6, 1.0, powder) * 1.95 * vec3(1.0, 0.97, 0.92)
                   + vec3(1.0, 0.25, 0.06) * goldenF(sunH) * beer * 1.2) // embrasement du couchant
                   + amb * vec3(1.06, 0.96, 1.04) * mix(0.6, 1.15, h) // dessous gris lavande, sommets clairs
                   + vec3(0.9, 0.32, 0.38) * goldenF(sunH) * (1.0 - h) * 0.7; // bases rosées au couchant
            float a = 1.0 - exp(-d * fineDt * 0.11);
            lit += T * S * a;
            tSum += T * a * t;
            T *= 1.0 - a;
        } else miss++;
        t += fineDt;
    }
    // brume : les nuages lointains se fondent dans l'horizon
    float td = mix(t0, tSum / max(1.0 - T, 1e-4), smoothstep(VC_BOTTOM - 60.0, VC_BOTTOM, cy));
    float fade = exp(-td * 0.0006) * edge;
    float alpha = (1.0 - T) * fade;
    lit *= mix(0.45, 1.0, dayF(sunH));
    return vec4(alpha > 0.0 ? lit / max(1.0 - T, 1e-4) : vec3(0.0), alpha);
}
#endif
