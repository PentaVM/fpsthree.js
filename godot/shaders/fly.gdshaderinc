// Where a thing thrown is by now, worked out from how it was thrown (fx.gd tells it once): its weight,
// the air's drag, and where it strikes the ground.
const float FALL = 9.81;
vec3 fly(vec3 p, vec3 v, float k, float t) {
	float e = (1.0 - exp(-k * t)) / k;
	return p + v * e + vec3(0.0, FALL / k * (e - t), 0.0);
}
vec3 flown(vec3 v, float k, float t) {
	float e = exp(-k * t);
	return vec3(v.x * e, (v.y + FALL / k) * e - FALL / k, v.z * e);
}
// seconds until what is h over the ground, going up at vy, is on it
float lands(float h, float vy, float k) {
	h = max(h, 0.0);
	float t = (vy + sqrt(vy * vy + 2.0 * FALL * h)) / FALL;
	for (int i = 0; i < 3; i++) {
		float e = exp(-k * t), y = h + (vy + FALL / k) * (1.0 - e) / k - FALL * t / k, dy = (vy + FALL / k) * e - FALL / k;
		t = max(0.0, t - y / min(dy, -1e-3));
	}
	return t;
}
// (low: the floor under it in a migrated map; 0 is the yard, with its quay's edge)
float ground_at(float z, float low) { return low != 0.0 ? low : z < -70.0 ? -3.0 : 0.0; }
