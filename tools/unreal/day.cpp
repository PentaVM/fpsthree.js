// A migrated map by day: what the sky and the sun give to all that stands still, straight and off other things,
// gone after ray by ray (day.py). Leaves stop what their pictures say they stop.
//   g++ -O3 -march=native -ffast-math -fopenmp -shared -fPIC day.cpp -o libday.so
#include "lamps.cpp"

struct Cut { int w, h; const uint8_t *a; };
static const int32_t *Mat; // of each triangle given
static const float *Uv, *Uv2; // its corners on its pictures (6), and on the sheets (6)
static const int16_t *Sheet; // which sheet, or -1
static std::vector<Cut> Cuts; // by material: its holes, if it has any
static const float *Alb; // by material: its colour
static const float *Got; // the sheets so far: rgb
static const uint8_t *Lean; // and what of the sun gets there, in the fourth
static int W, H;
static V Sun, Sunk; // the way to it, its strength
static const float *Ax[3], *Air; // the places of the air whose light is known: what has none of its own takes theirs
static int An[3];

extern "C" void world(const int32_t *mat, const float *uv, const float *uv2, const int16_t *sheet, int nm, const int32_t *cw, const int32_t *ch, const uint8_t **ca, const float *alb, int w, int h, const float *sun, const float *sunk) {
	Mat = mat, Uv = uv, Uv2 = uv2, Sheet = sheet, Alb = alb, W = w, H = h;
	Cuts.clear();
	for (int i = 0; i < nm; i++) Cuts.push_back({cw[i], ch[i], ca[i]});
	Sun = *(const V *)sun, Sunk = *(const V *)sunk;
}
extern "C" void breath(const float *x, int nx, const float *y, int ny, const float *z, int nz, const float *air) {
	Ax[0] = x, Ax[1] = y, Ax[2] = z, An[0] = nx, An[1] = ny, An[2] = nz, Air = air;
}
static V breathed(V p) {
	int i[3];
	for (int k = 0; k < 3; k++) {
		const float *a = Ax[k];
		int j = std::upper_bound(a, a + An[k], (&p.x)[k]) - a;
		i[k] = j <= 0 ? 0 : j >= An[k] ? An[k] - 1 : ((&p.x)[k] - a[j - 1] < a[j] - (&p.x)[k] ? j - 1 : j);
	}
	return ((const V *)Air)[(i[0] * An[1] + i[1]) * An[2] + i[2]];
}
extern "C" void sheets(const float *got, const uint8_t *lean) { Got = got, Lean = lean; }

struct Hit { float r; int t; float u, w; };
// the first thing on the way (or, any: whether there is one)
static bool find(V o, V to, float far, Hit &h, bool any) {
	V inv{1 / (std::fabs(to.x) < 1e-9f ? 1e-9f : to.x), 1 / (std::fabs(to.y) < 1e-9f ? 1e-9f : to.y), 1 / (std::fabs(to.z) < 1e-9f ? 1e-9f : to.z)};
	auto in = [&](const Node &k) {
		float x0 = (k.lo.x - o.x) * inv.x, x1 = (k.hi.x - o.x) * inv.x, y0 = (k.lo.y - o.y) * inv.y, y1 = (k.hi.y - o.y) * inv.y, z0 = (k.lo.z - o.z) * inv.z, z1 = (k.hi.z - o.z) * inv.z;
		float a = std::max(std::max(std::min(x0, x1), std::min(y0, y1)), std::max(std::min(z0, z1), 0.0f)), b = std::min(std::min(std::max(x0, x1), std::max(y0, y1)), std::min(std::max(z0, z1), h.r));
		return a <= b ? a : 1e30f;
	};
	h.r = far, h.t = -1;
	int st[96], n = 0, at = 0;
	if (in(N[0]) > 1e29f)
		return false;
	for (;;) {
		const Node &k = N[at];
		if (!k.n) {
			float a = in(N[k.left]), b = in(N[k.left + 1]);
			if (a < 1e29f && b < 1e29f) {
				st[n++] = a < b ? k.left + 1 : k.left;
				at = a < b ? k.left : k.left + 1;
				continue;
			}
			if (a < 1e29f || b < 1e29f) {
				at = a < 1e29f ? k.left : k.left + 1;
				continue;
			}
		} else
			for (int i = k.left; i < k.left + k.n; i++) {
				const Tri &t = T[i];
				V p = cross(to, t.e2);
				float d = dot(t.e1, p);
				if (std::fabs(d) < 1e-12f)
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
				if (r < 1e-4f || r >= h.r)
					continue;
				int j = O[i];
				const Cut &c = Cuts[Mat[j]];
				if (c.a) {
					const float *f = Uv + j * 6;
					float x = f[0] * (1 - u - w) + f[2] * u + f[4] * w, y = f[1] * (1 - u - w) + f[3] * u + f[5] * w;
					x -= std::floor(x), y -= std::floor(y);
					if (c.a[std::min(c.h - 1, int(y * c.h)) * c.w + std::min(c.w - 1, int(x * c.w))] < 85)
						continue;
				}
				h = {r, i, u, w};
				if (any)
					return true;
			}
		if (!n)
			break;
		at = st[--n];
	}
	return h.t >= 0;
}
// a summer morning's sky with thin cloud about; under it the ground, beyond where ours ends
static V sky(V d) {
	if (d.y < -0.02f)
		return {0.16f, 0.17f, 0.13f};
	float y = std::max(d.y, 0.0f), s = std::max(dot(d, Sun), 0.0f), k = std::pow(1 - y, 3.0f);
	V c{0.42f + 0.62f * k, 0.62f + 0.52f * k, 1.0f + 0.22f * k};
	float g = 0.45f * std::pow(s, 6.0f) + 0.8f * std::pow(s, 48.0f);
	return c + V{g * 1.05f, g, g * 0.88f};
}
static float seen(V p) {
	Hit h;
	return find(p, Sun, 400.0f, h, true) ? 0.0f : 1.0f;
}
static V back(const Hit &h, V d) { // what comes off what was met
	const Tri &t = T[h.t];
	int j = O[h.t];
	V n = unit(cross(t.e2, t.e1));
	bool from_behind = dot(n, d) > 0;
	V a = *(const V *)(Alb + Mat[j] * 3);
	float ns = dot(n, Sun);
	V got;
	int sh = Sheet[j];
	if (sh >= 0) {
		if (from_behind && !t.two)
			return {0, 0, 0}; // (the back of a wall: nothing is seen there)
		const float *f = Uv2 + j * 6;
		float x = (f[0] * (1 - h.u - h.w) + f[2] * h.u + f[4] * h.w), y = (f[1] * (1 - h.u - h.w) + f[3] * h.u + f[5] * h.w);
		int px = std::min(W - 1, std::max(0, int(x))), py = std::min(H - 1, std::max(0, int(y)));
		size_t at = (size_t(sh) * H + py) * W + px;
		got = *(const V *)(Got + at * 3);
		float s = std::min(1.0f, std::max(0.0f, Lean[at * 4 + 3] / 255.0f * 20 - 9.5f));
		if (ns > 0 && s > 0) got = got + Sunk * (ns * s * s);
	} else {
		if (from_behind) ns = -ns;
		V p = T[h.t].a + t.e1 * h.u + t.e2 * h.w - d * 0.01f;
		got = breathed(p - d * 0.4f);
		float thin = Cuts[Mat[j]].a ? 0.4f : 0.0f; // (a leaf lets some of it through)
		float s = std::max(ns, -ns * thin);
		if (s > 0) got = got + Sunk * (s * seen(p));
	}
	return {got.x * a.x, got.y * a.y, got.z * a.z};
}
static V along(V o, V d) {
	Hit h;
	return find(o, d, 400.0f, h, false) ? back(h, d) : sky(d);
}
static void frame(V n, V &a, V &b) {
	a = unit(std::fabs(n.y) < 0.9f ? cross(n, V{0, 1, 0}) : cross(n, V{1, 0, 0}));
	b = cross(n, a);
}

// what each of n places gets, facing as it does, and how that changes as it leans. each: how many rays (by place)
extern "C" void gather(int n, const float *P, const float *Nn, const float *Ng, const int32_t *each, float *E, float *D) {
#pragma omp parallel for schedule(dynamic, 256)
	for (int i = 0; i < n; i++) {
		V p = ((const V *)P)[i], m = ((const V *)Nn)[i], g = ((const V *)Ng)[i], e{0, 0, 0}, lean{0, 0, 0}, a, b;
		if (dot(m, g) < 0) g = g * -1;
		p = p + g * 0.006f;
		frame(m, a, b);
		uint32_t s = 2463534242u ^ (uint32_t(i) * 2654435761u);
		if (!s) s = 1;
		int q = std::max(1, int(std::sqrt(float(each[i]))));
		for (int y = 0; y < q; y++)
			for (int x = 0; x < q; x++) {
				float r2 = (x + ran(s)) / q, f = 6.2831853f * (y + ran(s)) / q, r = std::sqrt(r2), c = std::sqrt(1 - r2);
				V d = a * (r * std::cos(f)) + b * (r * std::sin(f)) + m * c;
				if (dot(d, g) < 0.01f)
					continue;
				V l = along(p, d);
				e = e + l;
				lean = lean + d * ((l.x * 0.2126f + l.y * 0.7152f + l.z * 0.0722f) / std::max(c, 0.2f));
			}
		((V *)E)[i] = e * (1.0f / (q * q));
		((V *)D)[i] = lean * (1.0f / (q * q));
	}
}
// what comes to places in the air, as spherical harmonics (box: how far about each is taken with it; own: how much of the
// sun a plant's own leaves are let hide)
extern "C" void about(int n, const float *P, const float *box, int each, int suns, float *out) {
#pragma omp parallel for schedule(dynamic, 16)
	for (int i = 0; i < n; i++) {
		V p0 = ((const V *)P)[i], b = ((const V *)box)[i];
		uint32_t s = 88172645u ^ (uint32_t(i) * 2654435761u);
		if (!s) s = 1;
		double a[27] = {};
		auto add = [&](V d, V l) {
			float Y[9] = {0.282095f, 0.488603f * d.y, 0.488603f * d.z, 0.488603f * d.x, 1.092548f * d.x * d.y, 1.092548f * d.y * d.z, 0.315392f * (3 * d.z * d.z - 1), 1.092548f * d.x * d.z, 0.546274f * (d.x * d.x - d.y * d.y)};
			for (int h = 0; h < 9; h++) a[h * 3] += Y[h] * l.x, a[h * 3 + 1] += Y[h] * l.y, a[h * 3 + 2] += Y[h] * l.z;
		};
		auto spot = [&]() {
			for (int t = 0; t < 4; t++) {
				V o{(ran(s) - 0.5f) * b.x, (ran(s) - 0.5f) * b.y, (ran(s) - 0.5f) * b.z};
				float ol = std::sqrt(dot(o, o));
				Hit h;
				if (ol < 1e-4f || !find(p0, o * (1 / ol), ol, h, true))
					return p0 + o;
			}
			return p0;
		};
		int in = 0, all = 0; // (a place within a wall or under the ground sees the backs of things)
		for (int j = 0; j < each; j++) {
			float z = 1 - 2 * (j + ran(s)) / each, f = 2.3999632f * j + ran(s) * 0.3f, r = std::sqrt(std::max(0.0f, 1 - z * z));
			V d{r * std::cos(f), z, r * std::sin(f)};
			Hit h;
			V p = spot();
			bool met = find(p, d, 400.0f, h, false);
			all++;
			if (met && !T[h.t].two && dot(cross(T[h.t].e2, T[h.t].e1), d) > 0) in++;
			add(d, (met ? back(h, d) : sky(d)) * (12.566371f / each));
		}
		float v = 0;
		for (int j = 0; j < suns; j++) v += seen(spot()) / suns;
		if (v > 0) add(Sun, Sunk * (3.1415927f * v));
		for (int h = 0; h < 27; h++) out[i * 28 + h] = a[h];
		out[i * 28 + 27] = float(in) / all;
	}
}
// the grain of so few rays taken off: each texel by those about it that lie on the same face
extern "C" void smooth(int w, int h, const float *P, const float *Nn, const uint8_t *has, float *E, float *D, int step, float near) {
	std::vector<V> e(w * h), d(w * h);
#pragma omp parallel for schedule(dynamic, 8)
	for (int y = 0; y < h; y++)
		for (int x = 0; x < w; x++) {
			int i = y * w + x;
			if (!has[i])
				continue;
			V p = ((const V *)P)[i], n = ((const V *)Nn)[i], a{0, 0, 0}, b{0, 0, 0};
			float t = 0;
			for (int v = -2; v <= 2; v++)
				for (int u = -2; u <= 2; u++) {
					int X = x + u * step, Y = y + v * step;
					if (X < 0 || Y < 0 || X >= w || Y >= h || !has[Y * w + X])
						continue;
					int j = Y * w + X;
					V q = ((const V *)P)[j] - p;
					float k = std::max(dot(n, ((const V *)Nn)[j]), 0.0f);
					k = std::pow(k, 24.0f) * std::exp(-dot(q, q) / (near * near)) * std::exp(-std::fabs(dot(q, n)) / (near * 0.1f)) * (u ? (std::abs(u) == 1 ? 0.25f : 0.0625f) : 0.375f) * (v ? (std::abs(v) == 1 ? 0.25f : 0.0625f) : 0.375f);
					a = a + ((const V *)E)[j] * k, b = b + ((const V *)D)[j] * k, t += k;
				}
			e[i] = a * (1 / t), d[i] = b * (1 / t);
		}
	for (int i = 0; i < w * h; i++)
		if (has[i]) ((V *)E)[i] = e[i], ((V *)D)[i] = d[i];
}
