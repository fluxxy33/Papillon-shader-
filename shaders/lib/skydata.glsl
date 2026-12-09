// Données de ciel précalculées une fois par image dans "prepare" (colortex8) :
//  - ligne 0 : couleurs de lumière (0 = lumière directe, 1 = ambiante, 2 = disque solaire)
//  - lignes 1..SKY_LUT_H : table du ciel (azimut relatif au soleil x élévation)
#ifndef SKYDATA_GLSL
#define SKYDATA_GLSL
#include "/lib/common.glsl"

#define SKY_LUT_W 160
#define SKY_LUT_H 90

vec2 sunHorizontalDir() {
    vec3 s = normalize(mat3(gbufferModelViewInverse) * sunPosition);
    float l = length(s.xz);
    return l > 1e-4 ? s.xz / l : vec2(1.0, 0.0);
}

vec2 skyLutCoord(vec3 d) {
    vec2 sh = sunHorizontalDir();
    float dl = length(d.xz);
    vec2 dh = dl > 1e-4 ? d.xz / dl : sh;
    float az = acos(clamp(dot(dh, sh), -1.0, 1.0)) / PI;
    float el = asin(clamp(d.y, -1.0, 1.0)) / (PI * 0.5);
    float v = 0.5 + 0.5 * sign(el) * sqrt(abs(el));
    return vec2(az, v);
}

vec3 skyLutDir(vec2 uv) {
    float az = uv.x * PI;
    float t = uv.y * 2.0 - 1.0;
    float el = sign(t) * t * t * (PI * 0.5);
    vec2 sh = sunHorizontalDir();
    vec2 h = vec2(sh.x * cos(az) - sh.y * sin(az), sh.x * sin(az) + sh.y * cos(az));
    return vec3(h.x * cos(el), sin(el), h.y * cos(el));
}

#ifndef NO_SKY_SAMPLER
uniform sampler2D colortex8;

vec3 skyLightColor()   { return texelFetch(colortex8, ivec2(0, 0), 0).rgb; }
vec3 skyAmbientColor() { return texelFetch(colortex8, ivec2(1, 0), 0).rgb; }
vec3 sunDiskColor()    { return texelFetch(colortex8, ivec2(2, 0), 0).rgb; }

vec3 skyFromLut(vec3 dirW) {
    vec2 uv = skyLutCoord(dirW) * vec2(SKY_LUT_W, SKY_LUT_H);
    uv = clamp(uv, vec2(0.5), vec2(SKY_LUT_W, SKY_LUT_H) - 0.5);
    uv.y += 1.0;
    return texture(colortex8, uv / vec2(viewWidth, viewHeight)).rgb;
}
#endif

#endif
