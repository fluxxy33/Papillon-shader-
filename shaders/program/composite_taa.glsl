// Anti-aliasing temporel : reprojection + écrêtage de variance en YCoCg
#include "/lib/common.glsl"

#ifdef VSH
out vec2 texcoord;
void main() {
    gl_Position = ftransform();
    texcoord = gl_MultiTexCoord0.xy;
}
#endif

#ifdef FSH
uniform sampler2D colortex0;
uniform sampler2D colortex7;
uniform sampler2D depthtex0;
uniform mat4 gbufferPreviousModelView;
uniform mat4 gbufferPreviousProjection;
uniform vec3 previousCameraPosition;

in vec2 texcoord;

/* RENDERTARGETS: 0,7 */
layout(location = 0) out vec4 outColor;
layout(location = 1) out vec4 outHistory;

vec3 toYCoCg(vec3 c) {
    return vec3(0.25 * c.r + 0.5 * c.g + 0.25 * c.b, 0.5 * c.r - 0.5 * c.b, -0.25 * c.r + 0.5 * c.g - 0.25 * c.b);
}
vec3 fromYCoCg(vec3 c) {
    return vec3(c.x + c.y - c.z, c.x + c.z, c.x - c.y - c.z);
}
// compression HDR pour éviter le scintillement des pixels très lumineux
vec3 compress(vec3 c) { return c / (1.0 + luma(c)); }
vec3 expand(vec3 c) { return c / max(1.0 - luma(c), 1e-3); }

vec2 reproject(vec2 uv, float depth) {
    if (depth < HAND_DEPTH) return uv;
    vec3 view = screenToView(uv, depth);
    vec4 pc;
    if (depth >= 1.0) {
        vec3 dirW = mat3(gbufferModelViewInverse) * normalize(view);
        vec3 prevView = mat3(gbufferPreviousModelView) * dirW;
        pc = gbufferPreviousProjection * vec4(prevView, 0.0);
    } else {
        vec3 player = viewToPlayer(view) + cameraPosition - previousCameraPosition;
        vec3 prevView = (gbufferPreviousModelView * vec4(player, 1.0)).xyz;
        pc = gbufferPreviousProjection * vec4(prevView, 1.0);
    }
    if (abs(pc.w) < 1e-6) return vec2(-1.0);
    return pc.xy / pc.w * 0.5 + 0.5;
}

// Catmull-Rom bicubique en 9 échantillons bilinéaires (historique net)
vec3 sampleHistory(vec2 uv) {
    vec2 res = vec2(viewWidth, viewHeight);
    vec2 pos = uv * res;
    vec2 c = floor(pos - 0.5) + 0.5;
    vec2 f = pos - c;
    vec2 w0 = f * (-0.5 + f * (1.0 - 0.5 * f));
    vec2 w1 = 1.0 + f * f * (-2.5 + 1.5 * f);
    vec2 w2 = f * (0.5 + f * (2.0 - 1.5 * f));
    vec2 w3 = f * f * (-0.5 + 0.5 * f);
    vec2 w12 = w1 + w2;
    vec2 o12 = w2 / w12;
    vec2 t0 = (c - 1.0) / res;
    vec2 t3 = (c + 2.0) / res;
    vec2 t12 = (c + o12) / res;
    vec3 r = vec3(0.0);
    r += texture(colortex7, vec2(t0.x,  t0.y)).rgb  * w0.x  * w0.y;
    r += texture(colortex7, vec2(t12.x, t0.y)).rgb  * w12.x * w0.y;
    r += texture(colortex7, vec2(t3.x,  t0.y)).rgb  * w3.x  * w0.y;
    r += texture(colortex7, vec2(t0.x,  t12.y)).rgb * w0.x  * w12.y;
    r += texture(colortex7, vec2(t12.x, t12.y)).rgb * w12.x * w12.y;
    r += texture(colortex7, vec2(t3.x,  t12.y)).rgb * w3.x  * w12.y;
    r += texture(colortex7, vec2(t0.x,  t3.y)).rgb  * w0.x  * w3.y;
    r += texture(colortex7, vec2(t12.x, t3.y)).rgb  * w12.x * w3.y;
    r += texture(colortex7, vec2(t3.x,  t3.y)).rgb  * w3.x  * w3.y;
    return max(r, vec3(0.0));
}

void main() {
    ivec2 px = ivec2(gl_FragCoord.xy);
    vec3 current = texelFetch(colortex0, px, 0).rgb;
#ifndef TAA
    outColor = vec4(current, 1.0);
    outHistory = vec4(current, 1.0);
#else
    ivec2 maxPx = ivec2(viewWidth, viewHeight) - 1;
    // voisinage 3x3 : statistiques + profondeur la plus proche
    vec3 m1 = vec3(0.0), m2 = vec3(0.0);
    float closest = 1.0;
    ivec2 closestOff = ivec2(0);
    for (int y = -1; y <= 1; y++) {
        for (int x = -1; x <= 1; x++) {
            ivec2 p = clamp(px + ivec2(x, y), ivec2(0), maxPx);
            vec3 s = toYCoCg(compress(texelFetch(colortex0, p, 0).rgb));
            m1 += s;
            m2 += s * s;
            float d = texelFetch(depthtex0, p, 0).r;
            if (d < closest) { closest = d; closestOff = ivec2(x, y); }
        }
    }
    vec3 mean = m1 / 9.0;
    vec3 sigma = sqrt(max(m2 / 9.0 - mean * mean, 0.0));

    float centerDepth = texelFetch(depthtex0, px, 0).r;
    float rd = centerDepth < HAND_DEPTH ? centerDepth : closest;
    vec2 prevUV = reproject(texcoord, rd);
    vec3 curY = toYCoCg(compress(current));

    vec3 result;
    if (prevUV.x < 0.0 || prevUV.x > 1.0 || prevUV.y < 0.0 || prevUV.y > 1.0) {
        result = curY;
    } else {
        vec3 hist = toYCoCg(compress(sampleHistory(prevUV)));
        if (any(isnan(hist)) || any(isinf(hist))) hist = curY;
        // écrêtage vers la moyenne dans la boîte de variance
        vec3 boxMin = mean - sigma * 1.25;
        vec3 boxMax = mean + sigma * 1.25;
        vec3 center = (boxMin + boxMax) * 0.5;
        vec3 ext = max((boxMax - boxMin) * 0.5, vec3(1e-5));
        vec3 v = hist - center;
        vec3 a = abs(v / ext);
        float maxA = max(a.x, max(a.y, a.z));
        if (maxA > 1.0) hist = center + v / maxA;

        float velPx = length((texcoord - prevUV) * vec2(viewWidth, viewHeight));
        float blend = mix(0.08, 0.22, saturate(velPx / 12.0));
        result = mix(hist, curY, blend);
    }
    vec3 outC = expand(max(fromYCoCg(result), vec3(0.0)));
    if (any(isnan(outC))) outC = current;
    outColor = vec4(outC, 1.0);
    outHistory = vec4(outC, 1.0);
#endif
}
#endif
