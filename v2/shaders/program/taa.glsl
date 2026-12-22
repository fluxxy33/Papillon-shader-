// Papillon Shaders 2.0 - lissage temporel : contours sans escalier, ombres et nuages sans grain
#include "/lib/common.glsl"
#ifdef VSH
out vec2 texcoord;
void main() { gl_Position = ftransform(); texcoord = gl_MultiTexCoord0.xy; }
#endif
#ifdef FSH
uniform sampler2D colortex0;
uniform sampler2D colortex4; // image lissée précédente (jamais effacée)
uniform sampler2D depthtex0;
uniform mat4 gbufferPreviousModelView;
uniform mat4 gbufferPreviousProjection;
uniform vec3 previousCameraPosition;
in vec2 texcoord;
/* RENDERTARGETS: 0,4 */
layout(location = 0) out vec4 outColor;
layout(location = 1) out vec4 outHistory;

// compression réversible : un point très brillant ne scintille pas ; YCoCg : bornes serrées sur la couleur
vec3 enc(vec3 c) {
    c /= 1.0 + luma(c);
    return vec3(dot(c, vec3(0.25, 0.5, 0.25)), c.r - c.b, c.g - 0.5 * (c.r + c.b));
}
vec3 dec(vec3 e) {
    float t = e.x - e.z * 0.5;
    vec3 c = max(vec3(t + e.y * 0.5, e.x + e.z * 0.5, t - e.y * 0.5), vec3(0.0));
    return c / max(1.0 - luma(c), 1e-3);
}
// relecture bicubique (Catmull-Rom, 5 lectures) : l'image ne devient pas floue en bougeant
vec3 historyAt(vec2 uv) {
    vec2 res = vec2(viewWidth, viewHeight);
    vec2 p = uv * res, c = floor(p - 0.5) + 0.5, f = p - c;
    vec2 w0 = f * (-0.5 + f * (1.0 - 0.5 * f)), w1 = 1.0 + f * f * (-2.5 + 1.5 * f);
    vec2 w2 = f * (0.5 + f * (2.0 - 1.5 * f)), w3 = f * f * (-0.5 + 0.5 * f);
    vec2 w12 = w1 + w2, t12 = (c + w2 / w12) / res, t0 = (c - 1.0) / res, t3 = (c + 2.0) / res;
    vec4 s = vec4(texture(colortex4, t12).rgb, 1.0) * w12.x * w12.y
           + vec4(texture(colortex4, vec2(t12.x, t0.y)).rgb, 1.0) * w12.x * w0.y
           + vec4(texture(colortex4, vec2(t0.x, t12.y)).rgb, 1.0) * w0.x * w12.y
           + vec4(texture(colortex4, vec2(t3.x, t12.y)).rgb, 1.0) * w3.x * w12.y
           + vec4(texture(colortex4, vec2(t12.x, t3.y)).rgb, 1.0) * w12.x * w3.y;
    return max(s.rgb / s.a, vec3(0.0));
}

void main() {
    ivec2 px = ivec2(gl_FragCoord.xy), hi = ivec2(viewWidth, viewHeight) - 1;
    vec3 cur = texelFetch(colortex0, px, 0).rgb;
#ifdef TAA
    vec3 m1 = vec3(0.0), m2 = vec3(0.0);
    float depth = 1.0;
    for (int y = -1; y <= 1; y++) for (int x = -1; x <= 1; x++) {
        ivec2 q = clamp(px + ivec2(x, y), ivec2(0), hi);
        vec3 e = enc(texelFetch(colortex0, q, 0).rgb);
        m1 += e; m2 += e * e;
        depth = min(depth, texelFetch(depthtex0, q, 0).r); // le bord suit l'objet de devant
    }
    m1 /= 9.0;
    vec3 dev = sqrt(max(m2 / 9.0 - m1 * m1, vec3(0.0)));
    // où était ce point à l'image d'avant ? (main : fixe à l'écran ; ciel : rotation seule)
    vec2 prev = texcoord;
    if (depth > 0.57) {
        vec3 player = mat3(gbufferModelViewInverse) * screenToView(texcoord, depth);
        if (depth < 1.0) player += gbufferModelViewInverse[3].xyz + cameraPosition - previousCameraPosition;
        vec4 c = gbufferPreviousProjection * vec4((gbufferPreviousModelView * vec4(player, depth < 1.0 ? 1.0 : 0.0)).xyz, 1.0);
        prev = c.xy / c.w * 0.5 + 0.5;
    }
    vec3 res = cur;
    if (prev == clamp(prev, 0.0, 1.0)) {
        vec3 h = enc(historyAt(prev));
        // l'ancienne couleur est ramenée dans le voisinage actuel : pas de traînées
        vec3 d = h - m1, r = abs(d) / max(dev * 1.25, vec3(1e-4));
        h = m1 + d / max(1.0, max(r.x, max(r.y, r.z)));
        float speed = length((prev - texcoord) * vec2(viewWidth, viewHeight));
        res = dec(mix(enc(cur), h, mix(0.93, 0.86, saturate(speed * 0.1))));
    }
    if (any(isnan(res)) || any(isinf(res))) res = cur;
    cur = res;
#endif
    outColor = vec4(cur, 1.0);
    outHistory = vec4(cur, 1.0);
}
#endif
