// Papillon Shaders 2.0 - réglages (menu Iris)
#define SHADOWS
const int shadowMapResolution = 4096; // [1024 1536 2048 3072 4096]
const float shadowDistance = 192.0; // [64.0 96.0 128.0 160.0 192.0 224.0]
const bool shadowHardwareFiltering = true;
const float shadowDistanceRenderMul = 1.0;
const float sunPathRotation = -28.0; // [-40.0 -28.0 -15.0 0.0 15.0 28.0 40.0]
const float ambientOcclusionLevel = 1.0;

#define SHADOW_SOFTNESS 1.0 // [0.5 1.0 1.5 2.0]
#define SHADOW_SAMPLES 16 // [4 8 16 24]
#define WAVING_PLANTS
#define PBR // packs de textures LabPBR (normal map, spéculaire)
#define GODRAYS
#define GODRAY_STRENGTH 1.0 // [0.0 0.5 1.0 1.5 2.0]
#define CLOUDS
#define CLOUD_COVERAGE 0.45 // [0.2 0.3 0.45 0.6 0.75]
#define VOLUMETRIC_CLOUDS
#define CLOUD_SHADOWS
#define CLOUD_STEPS 48 // [8 12 16 24 32 48 64]
#define CLOUD_LIGHT_STEPS 6 // [3 4 6 8]
#define AURORA
#define AURORA_STRENGTH 1.0 // [0.0 0.5 1.0 1.5 2.0]
#define WATER_REFLECTIONS
#define SSR_STEPS 32 // [8 12 16 24 32 48]
#define TAA
#define SSAO
#define SSAO_STRENGTH 1.0 // [0.5 0.75 1.0 1.25 1.5]
#define SSGI
#define SSGI_STRENGTH 1.0 // [0.5 0.75 1.0 1.25 1.5]
#define WET_GROUND
#define FOG_DENSITY 1.0 // [0.0 0.5 1.0 1.5 2.0 3.0]
#define BLOOM
#define BLOOM_STRENGTH 1.0 // [0.0 0.5 1.0 1.5 2.0]
#define EXPOSURE 1.0 // [0.5 0.75 1.0 1.25 1.5 2.0]
#define SATURATION 1.1 // [0.8 0.9 1.0 1.1 1.2 1.3]
#define VIGNETTE 0.35 // [0.0 0.2 0.35 0.5]
#define GOLDEN_TINT 1.0 // [0.0 0.5 1.0 1.5]
