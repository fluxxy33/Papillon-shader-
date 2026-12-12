// =====================================================================
//  Papillon Shaders - réglages
//  Toutes ces valeurs sont modifiables dans le menu des shaders en jeu.
// =====================================================================
#ifndef SETTINGS_GLSL
#define SETTINGS_GLSL

// ---------- Ombres ----------
#define SHADOWS
const int shadowMapResolution = 2048; // [1024 1536 2048 3072 4096 6144 8192]
const float shadowDistance = 160.0; // [64.0 96.0 128.0 160.0 192.0 224.0 256.0 320.0]
const float shadowDistanceRenderMul = 1.0;
const float voxelDistance = 64.0; // blocs toujours rendus dans la passe d'ombre (lumière colorée)
const float sunPathRotation = -32.0; // [-45.0 -40.0 -35.0 -32.0 -30.0 -25.0 -20.0 -15.0 -10.0 -5.0 0.0 5.0 10.0 15.0 20.0 25.0 30.0 35.0 40.0 45.0]
const float ambientOcclusionLevel = 0.6; // [0.0 0.2 0.4 0.6 0.8 1.0]
const int noiseTextureResolution = 256;
#define SHADOW_DISTORT 0.85
#define SHADOW_SAMPLES 16 // [4 8 12 16 24 32]
#define SHADOW_SOFTNESS 1.0 // [0.0 0.5 1.0 1.5 2.0 3.0 4.0]
#define PCSS
#define COLORED_SHADOWS
#define WATER_CAUSTICS
#define CLOUD_SHADOWS
#ifdef CLOUD_SHADOWS
#endif

// ---------- Eclairage ----------
#define SUN_INTENSITY 1.0 // [0.5 0.75 1.0 1.25 1.5 2.0]
#define SKY_LIGHT_INTENSITY 1.0 // [0.5 0.75 1.0 1.25 1.5 2.0]
#define BLOCKLIGHT_INTENSITY 1.0 // [0.5 0.75 1.0 1.25 1.5 2.0 3.0]
#define BLOCKLIGHT_TEMP 1 // [0 1 2]
#define EMISSIVE_STRENGTH 1.0 // [0.0 0.5 1.0 1.5 2.0 3.0 4.0]
#define MIN_LIGHT 1.0 // [0.0 0.5 1.0 2.0 4.0]
#define HAND_LIGHT
#define COLORED_LIGHTING
#ifdef COLORED_LIGHTING
#endif
#define SUBSURFACE_SCATTERING
#define SSAO
#define SSAO_SAMPLES 12 // [4 6 8 12 16]
#define SSAO_STRENGTH 1.0 // [0.25 0.5 0.75 1.0 1.25 1.5 2.0]
#define SSAO_RADIUS 0.6 // [0.3 0.4 0.5 0.6 0.8 1.0 1.5]

// ---------- Ciel & atmosphère ----------
#define STARS
#define VOLUMETRIC_CLOUDS
//#define CLOUD_TEMPORAL // un quart des nuages recalculé par image, le reste reprojeté (expérimental : retard visible à bas fps)
#define CLOUD_STEPS 40 // [16 24 32 40 48 64 96]
#define CLOUD_HEIGHT 260.0 // [160.0 192.0 220.0 260.0 320.0 400.0 500.0]
#define CLOUD_THICKNESS 320.0 // [100.0 140.0 200.0 260.0 320.0]
#define HIGH_CLOUDS
#define CLOUD_HIGH_AMOUNT 0.3 // [0.0 0.3 0.5 0.7 1.0]
#define CLOUD_COVERAGE 0.5 // [0.2 0.3 0.35 0.4 0.45 0.5 0.55 0.6 0.7 0.8]
#define CLOUD_SPEED 1.0 // [0.0 0.5 1.0 2.0 4.0]
#define VOLUMETRIC_LIGHT
#ifdef VOLUMETRIC_LIGHT
#endif
#define VL_STEPS 12 // [6 8 12 16 24 32]
#define VL_STRENGTH 1.0 // [0.25 0.5 0.75 0.8 1.0 1.5 2.0 3.0]
#define FOG_DENSITY 1.0 // [0.0 0.5 1.0 1.5 2.0 3.0]
#define BORDER_FOG

// ---------- Eau ----------
#define WATER_WAVES
#define WAVE_HEIGHT 1.0 // [0.25 0.5 0.75 0.8 1.0 1.5 2.0]
#define WAVE_SPEED 1.0 // [0.5 1.0 1.5 2.0]
#define WATER_REFLECTIONS
#define WATER_CLOUD_REFLECTIONS
#define WATER_FOAM
#define SSR_STEPS 24 // [12 16 24 32 48]
#define WATER_REFRACTION
#define WATER_CLARITY 0.7 // [0.25 0.5 0.7 1.0 1.5 2.0 3.0]

// ---------- Végétation ----------
#define WAVING_PLANTS
#define WAVING_LEAVES
#define WAVING_SPEED 1.0 // [0.5 0.75 1.0 1.5 2.0]
#define WAVING_STRENGTH 1.0 // [0.25 0.5 0.75 0.8 1.0 1.5 2.0]

// ---------- Caméra & post-traitement ----------
#define BLOOM
#define BLOOM_STRENGTH 1.0 // [0.0 0.25 0.5 0.75 1.0 1.5 2.0 3.0]
#define AUTO_EXPOSURE
#define EXPOSURE 1.0 // [0.25 0.5 0.75 1.0 1.25 1.5 2.0 3.0]
#define TONEMAP 0 // [0 1 2]
#define SATURATION 1.15 // [0.0 0.5 0.8 0.9 1.0 1.05 1.1 1.15 1.2 1.3 1.5]
#define CONTRAST 1.05 // [0.8 0.9 1.0 1.05 1.1 1.2]
#define VIGNETTE 0.3 // [0.0 0.15 0.3 0.45 0.6]
#define SHARPEN 0.35 // [0.0 0.1 0.2 0.35 0.5 0.75 1.0]
#define TAA
#define FILM_GRAIN 0.0 // [0.0 0.25 0.5 1.0]

// ---------- Matériaux (packs de textures PBR) ----------
#define NORMAL_MAPPING
#define SPECULAR_MAPPING
#define GENERATED_NORMALS // relief déduit de la texture quand le pack n'a pas de normal map
#define GENERATED_NORMALS_STRENGTH 1.5 // [0.5 1.0 1.5 2.0 3.0]
#define RAIN_PUDDLES
//#define GLOWING_ORES

#endif
