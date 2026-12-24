// The light of the day where the sky does not all reach (tools/bake_open.gd): of the light the
// engine gives a thing from all round, the part that finds it between the stacks. By night, one.
global uniform sampler3D g_open : filter_linear, repeat_disable;
#define TT_DAY
global uniform vec4 g_day; // the light of the air by day, and 1 (by night nothing)
float tt_open(vec3 p, vec3 n) {
	if (g_day.w < 0.5) return 1.0;
	vec3 q = p + n * 0.55;
	vec4 o = textureLod(g_open, vec3((q.x + 128.0) / 256.0, q.y / 16.0, (q.z + 71.0) / 128.0), 0.0);
	float under = 0.3 * (0.5 - 0.5 * n.y); // (what the ground gives back)
	float got = max(0.5 * o.a + dot(o.rgb - 0.5, n), 0.0) + under * o.a;
	return clamp((got + 0.03) / (0.5 + 0.5 * n.y + under + 0.03), 0.0, 1.0);
}
