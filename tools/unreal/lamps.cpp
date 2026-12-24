// What the lamps of a migrated map give to all that stands still, with what stands in their way: worked out
// once by lamps.py and laid into the light baked for the map, so that the card need not do it at every pixel of
// every picture. Shadows go by the faces turned to the lamp, as the engine's own do: a bulb is not in its own way.
//   g++ -O3 -march=native -fopenmp -shared -fPIC lamps.cpp -o liblamps.so
#include <algorithm>
#include <cmath>
#include <cstdint>
#include <cstring>
#include <vector>
struct V {
	float x, y, z;
	V operator+(V b) const { return {x + b.x, y + b.y, z + b.z}; }
	V operator-(V b) const { return {x - b.x, y - b.y, z - b.z}; }
	V operator*(float k) const { return {x * k, y * k, z * k}; }
};
static inline float dot(V a, V b) { return a.x * b.x + a.y * b.y + a.z * b.z; }
static inline V cross(V a, V b) { return {a.y * b.z - a.z * b.y, a.z * b.x - a.x * b.z, a.x * b.y - a.y * b.x}; }
static inline V unit(V a) {
	float l = std::sqrt(dot(a, a));
	return l > 0 ? a * (1 / l) : V{0, 1, 0};
}
static inline float &at(V &v, int k) { return (&v.x)[k]; }
struct Tri { V a, e1, e2; int two; };
struct Node { V lo, hi; int32_t left, n; }; // n > 0: triangles from left
static std::vector<Tri> T;
static std::vector<Node> N;
static std::vector<int> O; // which of those given each triangle is

extern "C" void build(int n, const float *v, const uint8_t *two) {
	std::vector<V> c(n), lo(n), hi(n);
	std::vector<int> ix(n);
#pragma omp parallel for
	for (int i = 0; i < n; i++) {
		const V *p = (const V *)(v + i * 9);
		lo[i] = {std::min({p[0].x, p[1].x, p[2].x}), std::min({p[0].y, p[1].y, p[2].y}), std::min({p[0].z, p[1].z, p[2].z})};
		hi[i] = {std::max({p[0].x, p[1].x, p[2].x}), std::max({p[0].y, p[1].y, p[2].y}), std::max({p[0].z, p[1].z, p[2].z})};
		c[i] = (lo[i] + hi[i]) * 0.5f;
		ix[i] = i;
	}
	N.clear();
	N.reserve(2 * n);
	N.push_back({{0, 0, 0}, {0, 0, 0}, 0, n});
	std::vector<int> todo{0};
	while (!todo.empty()) {
		int k = todo.back();
		todo.pop_back();
		int f = N[k].left, m = N[k].n;
		V a{1e9, 1e9, 1e9}, b{-1e9, -1e9, -1e9}, ca = a, cb = b;
		for (int i = f; i < f + m; i++)
			for (int q = 0; q < 3; q++) {
				at(a, q) = std::min(at(a, q), at(lo[ix[i]], q));
				at(b, q) = std::max(at(b, q), at(hi[ix[i]], q));
				at(ca, q) = std::min(at(ca, q), at(c[ix[i]], q));
				at(cb, q) = std::max(at(cb, q), at(c[ix[i]], q));
			}
		N[k].lo = a;
		N[k].hi = b;
		if (m <= 3)
			continue;
		// the cheapest of sixteen cuts along each way
		float best = 1e30;
		int way = -1, cut = 0;
		for (int q = 0; q < 3; q++) {
			float s = at(cb, q) - at(ca, q);
			if (s < 1e-6)
				continue;
			int cnt[16] = {};
			V bl[16], bh[16];
			for (int j = 0; j < 16; j++) bl[j] = {1e9, 1e9, 1e9}, bh[j] = {-1e9, -1e9, -1e9};
			for (int i = f; i < f + m; i++) {
				int j = std::min(15, int((at(c[ix[i]], q) - at(ca, q)) / s * 16));
				cnt[j]++;
				for (int r = 0; r < 3; r++) at(bl[j], r) = std::min(at(bl[j], r), at(lo[ix[i]], r)), at(bh[j], r) = std::max(at(bh[j], r), at(hi[ix[i]], r));
			}
			float ar[16];
			int cn[16];
			V l{1e9, 1e9, 1e9}, h{-1e9, -1e9, -1e9};
			int t = 0;
			auto size = [](V l, V h) { V d = h - l; return d.x * d.y + d.y * d.z + d.z * d.x; };
			for (int j = 15; j > 0; j--) {
				for (int r = 0; r < 3; r++) at(l, r) = std::min(at(l, r), at(bl[j], r)), at(h, r) = std::max(at(h, r), at(bh[j], r));
				t += cnt[j];
				ar[j] = t ? size(l, h) : 0, cn[j] = t;
			}
			l = {1e9, 1e9, 1e9}, h = {-1e9, -1e9, -1e9}, t = 0;
			for (int j = 0; j < 15; j++) {
				for (int r = 0; r < 3; r++) at(l, r) = std::min(at(l, r), at(bl[j], r)), at(h, r) = std::max(at(h, r), at(bh[j], r));
				t += cnt[j];
				if (!t || !cn[j + 1])
					continue;
				float w = size(l, h) * t + ar[j + 1] * cn[j + 1];
				if (w < best) best = w, way = q, cut = j;
			}
		}
		int mid = f + m / 2;
		if (way >= 0) {
			float s = at(cb, way) - at(ca, way), o = at(ca, way);
			mid = std::partition(ix.begin() + f, ix.begin() + f + m, [&](int i) { return std::min(15, int((at(c[i], way) - o) / s * 16)) <= cut; }) - ix.begin();
		}
		if (mid == f || mid == f + m)
			mid = f + m / 2;
		int l = N.size();
		N.push_back({{}, {}, f, mid - f});
		N.push_back({{}, {}, mid, f + m - mid});
		N[k].left = l;
		N[k].n = 0;
		todo.push_back(l);
		todo.push_back(l + 1);
	}
	T.resize(n);
	O = ix;
#pragma omp parallel for
	for (int i = 0; i < n; i++) {
		const V *p = (const V *)(v + ix[i] * 9);
		T[i] = {p[0], p[1] - p[0], p[2] - p[0], two[ix[i]]};
	}
}

// is anything between a point and a lamp? (faces that look away from the lamp are not; any: they are too)
static bool blocked(V o, V to, float far, bool any = false) {
	V inv{1 / (std::fabs(to.x) < 1e-9f ? 1e-9f : to.x), 1 / (std::fabs(to.y) < 1e-9f ? 1e-9f : to.y), 1 / (std::fabs(to.z) < 1e-9f ? 1e-9f : to.z)};
	int st[96], n = 0;
	st[n++] = 0;
	while (n) {
		const Node &k = N[st[--n]];
		float x0 = (k.lo.x - o.x) * inv.x, x1 = (k.hi.x - o.x) * inv.x, y0 = (k.lo.y - o.y) * inv.y, y1 = (k.hi.y - o.y) * inv.y, z0 = (k.lo.z - o.z) * inv.z, z1 = (k.hi.z - o.z) * inv.z;
		float a = std::max({std::min(x0, x1), std::min(y0, y1), std::min(z0, z1), 0.0f}), b = std::min({std::max(x0, x1), std::max(y0, y1), std::max(z0, z1), far});
		if (a > b)
			continue;
		if (!k.n) {
			st[n++] = k.left;
			st[n++] = k.left + 1;
			continue;
		}
		for (int i = k.left; i < k.left + k.n; i++) {
			const Tri &t = T[i];
			V p = cross(to, t.e2);
			float d = dot(t.e1, p);
			// (ours are drawn when they run clockwise: d > 0 where the face looks the way the ray goes, to the lamp)
			if (std::fabs(d) < 1e-12f || (d < 0 && !t.two && !any))
				continue;
			float id = 1 / d;
			V s = o - t.a;
			float u = dot(s, p) * id;
			if (u < 0 || u > 1)
				continue;
			V q = cross(s, t.e1);
			float w = dot(to, q) * id;
			if (w < 0 || u + w > 1)
				continue;
			float r = dot(t.e2, q) * id;
			if (r > 1e-4f && r < far)
				return true;
		}
	}
	return false;
}

struct Lamp { // kind 0 point, 1 spot, 2 a lit rectangle
	int kind, shade;
	V at, to, up, col;
	float reach, fall, cone, sx, sy, soft;
};
static inline float ran(uint32_t &s) {
	s ^= s << 13, s ^= s >> 17, s ^= s << 5;
	return (s & 0xFFFFFF) / 16777216.0f;
}
static inline float att(float d, float reach, float fall) {
	float k = d / reach;
	k *= k, k *= k;
	k = std::max(1 - k, 0.0f);
	return k * k * std::pow(std::max(d, 1e-2f), -fall);
}
// what comes of one of a lamp's places: how much (of a face turned to it), and from where
static float from(const Lamp &l, V p, int i, int n, uint32_t &s, V &d, V &src) {
	src = l.at;
	V right = unit(cross(l.to, l.up)), up = cross(right, l.to);
	float a = ran(s), b = ran(s);
	if (l.kind == 2) {
		int m = std::max(1, int(std::sqrt(float(n)))), r = (n + m - 1) / m;
		src = src + right * ((((i % m) + a) / m - 0.5f) * l.sx) + up * ((((i / m) % r + b) / r - 0.5f) * l.sy);
	} else if (l.soft > 0) {
		float z = 2 * a - 1, f = 6.2831853f * b, q = std::sqrt(std::max(0.0f, 1 - z * z));
		src = src + V{q * std::cos(f), z, q * std::sin(f)} * l.soft;
	}
	V o = l.kind == 2 ? src - p : l.at - p;
	float len = std::sqrt(dot(o, o));
	d = o * (1 / std::max(len, 1e-6f));
	float w = 1;
	if (l.kind == 2) {
		float c = -dot(d, l.to);
		if (c <= 0)
			return 0;
		V q = p - l.at;
		float x = dot(q, right), y = dot(q, up), z = dot(q, l.to);
		V near{std::max(std::fabs(x) - l.sx / 2, 0.0f), std::max(std::fabs(y) - l.sy / 2, 0.0f), z};
		float e = std::sqrt(dot(near, near));
		return c * att(e, l.reach, l.fall) * e * e / std::max(len * len, l.sx * l.sy / n * 0.3f);
	}
	if (l.kind == 1) {
		float c = -dot(d, l.to);
		if (c <= l.cone)
			return 0;
		w = 1 - std::max(1e-4f, (1 - c) / (1 - l.cone));
	}
	return w * att(len, l.reach, l.fall);
}

// n places with the way each faces (and that of its face): what they get, and from where most of it comes
extern "C" void lit(int n, const float *P, const float *Nn, const float *Ng, int nl, const Lamp *L, int each, float *E, float *D) {
#pragma omp parallel for schedule(dynamic, 256)
	for (int i = 0; i < n; i++) {
		V p = ((const V *)P)[i], m = ((const V *)Nn)[i], g = ((const V *)Ng)[i], e{0, 0, 0}, lean{0, 0, 0};
		uint32_t s = 2463534242u ^ (uint32_t(i) * 2654435761u);
		if (!s) s = 1;
		for (int k = 0; k < nl; k++) {
			const Lamp &l = L[k];
			V q = l.at - p;
			float far = l.reach + (l.kind == 2 ? 0.5f * std::hypot(l.sx, l.sy) : 0);
			if (dot(q, q) > far * far)
				continue;
			float lum = l.col.x * 0.2126f + l.col.y * 0.7152f + l.col.z * 0.0722f;
			for (int j = 0; j < each; j++) {
				V d, src;
				float w = from(l, p, j, each, s, d, src) / each;
				if (w <= 0)
					continue;
				float c = dot(m, d);
				if (c <= 0)
					continue;
				if (l.shade) {
					V o = p + g * (dot(g, d) > 0 ? 0.004f : -0.004f) + m * 0.004f, r = src - o;
					float t = std::sqrt(dot(r, r));
					if (blocked(o, r * (1 / t), t - 0.01f))
						continue;
				}
				e = e + l.col * (w * c);
				lean = lean + d * (w * lum);
			}
		}
		((V *)E)[i] = e;
		((V *)D)[i] = lean;
	}
}

// the same of places in the air, as spherical harmonics of what comes to them (box: how far about each is taken with it)
extern "C" void air(int n, const float *P, int nl, const Lamp *L, int each, const float *box, float *out) {
#pragma omp parallel for schedule(dynamic, 16)
	for (int i = 0; i < n; i++) {
		V p0 = ((const V *)P)[i], b = ((const V *)box)[i];
		uint32_t s = 88172645u ^ (uint32_t(i) * 2654435761u);
		if (!s) s = 1;
		float a[27] = {};
		int m = 0;
		for (int j = 0; j < each; j++) {
			V o = j ? V{(ran(s) - 0.5f) * b.x, (ran(s) - 0.5f) * b.y, (ran(s) - 0.5f) * b.z} : V{0, 0, 0};
			float ol = std::sqrt(dot(o, o));
			if (ol > 1e-4f && blocked(p0, o * (1 / ol), ol, true))
				continue; // (behind a wall)
			V p = p0 + o;
			m++;
			for (int k = 0; k < nl; k++) {
				const Lamp &l = L[k];
				V q = l.at - p, d, src;
				if (dot(q, q) > (l.reach + 1) * (l.reach + 1))
					continue;
				float w = from(l, p, int(ran(s) * 16), 16, s, d, src);
				if (w <= 0)
					continue;
				w = std::min(w, 6.0f); // (what is right at the lamp is not to light a whole metre about it)
				if (l.shade) {
					V r = src - p;
					float t = std::sqrt(dot(r, r));
					if (blocked(p, r * (1 / t), t - 0.01f))
						continue;
				}
				float Y[9] = {0.282095f, 0.488603f * d.y, 0.488603f * d.z, 0.488603f * d.x, 1.092548f * d.x * d.y, 1.092548f * d.y * d.z, 0.315392f * (3 * d.z * d.z - 1), 1.092548f * d.x * d.z, 0.546274f * (d.x * d.x - d.y * d.y)};
				for (int h = 0; h < 9; h++)
					a[h * 3] += Y[h] * w * l.col.x, a[h * 3 + 1] += Y[h] * w * l.col.y, a[h * 3 + 2] += Y[h] * w * l.col.z;
			}
		}
		for (int h = 0; h < 27; h++)
			out[i * 27 + h] = a[h] / std::max(m, 1);
	}
}

// which triangle each texel of a sheet belongs to, and where on it: the nearest where it is just beside one
extern "C" void lay(int n, const float *uv, int w, int h, float wide, int32_t *who, float *bary, float *off) {
	for (int i = 0; i < n; i++) {
		const float *p = uv + i * 6;
		float ax = p[0], ay = p[1], bx = p[2], by = p[3], cx = p[4], cy = p[5];
		int x0 = std::max(0, int(std::floor(std::min({ax, bx, cx}) - wide - 0.5f))), x1 = std::min(w - 1, int(std::ceil(std::max({ax, bx, cx}) + wide - 0.5f)));
		int y0 = std::max(0, int(std::floor(std::min({ay, by, cy}) - wide - 0.5f))), y1 = std::min(h - 1, int(std::ceil(std::max({ay, by, cy}) + wide - 0.5f)));
		float d = (bx - ax) * (cy - ay) - (by - ay) * (cx - ax);
		for (int y = y0; y <= y1; y++)
			for (int x = x0; x <= x1; x++) {
				float px = x + 0.5f, py = y + 0.5f, best = 1e9f, u = 0, v = 0;
				bool in = false;
				if (std::fabs(d) > 1e-9f) {
					u = ((px - ax) * (cy - ay) - (py - ay) * (cx - ax)) / d;
					v = ((bx - ax) * (py - ay) - (by - ay) * (px - ax)) / d;
					in = u >= 0 && v >= 0 && u + v <= 1;
				}
				if (in)
					best = 0;
				else {
					const float e[3][4] = {{ax, ay, bx, by}, {bx, by, cx, cy}, {cx, cy, ax, ay}};
					for (int k = 0; k < 3; k++) {
						float dx = e[k][2] - e[k][0], dy = e[k][3] - e[k][1], l = dx * dx + dy * dy;
						float t = l > 0 ? std::min(1.0f, std::max(0.0f, ((px - e[k][0]) * dx + (py - e[k][1]) * dy) / l)) : 0;
						float qx = e[k][0] + dx * t - px, qy = e[k][1] + dy * t - py, q = std::sqrt(qx * qx + qy * qy);
						if (q < best) {
							best = q;
							u = k == 0 ? t : k == 1 ? 1 - t : 0;
							v = k == 0 ? 0 : k == 1 ? t : 1 - t;
						}
					}
					if (best > wide)
						continue;
				}
				int o = y * w + x;
				if (best < off[o]) {
					off[o] = best;
					who[o] = i;
					bary[o * 2] = u;
					bary[o * 2 + 1] = v;
				}
			}
	}
}
