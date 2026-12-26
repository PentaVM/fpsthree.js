// For what is no part of a migrated map but stands, walks or is held in it, where the lighter renderer draws (a phone):
// the rooms as what shines sees them, for the engine to lay on it (ROOMS), and, where a thing is told to (SITE:
// scripts/own_light.gd), the lamps that move or flare, summed by itself (LAMPS): the engine's lamps pass it by. What is
// left to the engine is the light of the air about it. (after spark.gdshaderinc)
#if CURRENT_RENDERER == RENDERER_MOBILE
#include "res://shaders/map/own.gdshaderinc"
// (the turntable of the arsenal is another place: its eye has not this layer)
#define O_HERE ((CAMERA_VISIBLE_LAYERS & 2048u) != 0u)
#define O_WAY(n) (mat3(INV_VIEW_MATRIX) * (n))
#define O_AT ((INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz)
#define ROOMS { RADIANCE = vec4(0.0); if (g_room_n.x > 0.0 && O_HERE) RADIANCE = vec4(o_rooms(O_AT, O_WAY(NORMAL), O_WAY(VIEW), o_dull(NORMAL, ROUGHNESS)), 1.0); }
#ifdef SITE
vec3 o_on(vec3 p, vec3 n, vec3 v, vec3 albedo, float metal, float rough, float gloss, bool torch) {
	vec3 f0 = mix(vec3(0.16 * gloss * gloss), albedo, metal);
	return o_lamps(p, n, v, max(dot(n, v), 0.0001), albedo * (1.0 - metal), f0, clamp(dot(f0, vec3(16.5)), metal, 1.0), o_dull(n, rough), vec3(0.0), torch);
}
#ifdef HELD
#define O_TORCH (g_lamp_held > 0.5)
#else
#define O_TORCH true
#endif
#define LAMPS if (O_HERE) EMISSION += o_on(O_AT, O_WAY(NORMAL), O_WAY(VIEW), ALBEDO, METALLIC, ROUGHNESS, SPECULAR, O_TORCH) * mix(1.0, AO, AO_LIGHT_AFFECT);
#else
#define LAMPS
#endif
#else
#define ROOMS
#define LAMPS
#endif
