// What can be seen from each place of a map, found beforehand (tools/bake_seen.gd): rays by the hundred thousand from
// wherever an eye may be, each as far as the first wall, and every half metre of air they go through written down.
//     g++ -O3 -march=native -pthread -o seen seen.cpp && ./seen in.bin out.bin [rays a cell]
#include <algorithm>
#include <atomic>
#include <cmath>
#include <cstdint>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <random>
#include <thread>
#include <unordered_map>
#include <vector>
#include <sys/mman.h>
using namespace std;
struct V { float x, y, z; };
static V operator+(V a, V b) { return {a.x + b.x, a.y + b.y, a.z + b.z}; }
static V operator-(V a, V b) { return {a.x - b.x, a.y - b.y, a.z - b.z}; }
static V operator*(V a, float k) { return {a.x * k, a.y * k, a.z * k}; }
static float dot(V a, V b) { return a.x * b.x + a.y * b.y + a.z * b.z; }
static V cross(V a, V b) { return {a.y * b.z - a.z * b.y, a.z * b.x - a.x * b.z, a.x * b.y - a.y * b.x}; }
static float at(const V &v, int k) { return (&v.x)[k]; }
struct Tri { V a, e1, e2; };
struct Box { V lo{1e9f, 1e9f, 1e9f}, hi{-1e9f, -1e9f, -1e9f};
	void add(V p) { lo = {min(lo.x, p.x), min(lo.y, p.y), min(lo.z, p.z)}; hi = {max(hi.x, p.x), max(hi.y, p.y), max(hi.z, p.z)}; } };
struct Node { Box b; int from, n, right; };
static vector<Tri> T; static vector<Node> N;
static Box boxof(const Tri &t) { Box b; b.add(t.a); b.add(t.a + t.e1); b.add(t.a + t.e2); return b; }
static int build(int from, int n) {
	int me = N.size(); N.push_back({});
	Box b, c;
	for (int i = from; i < from + n; i++) { Box k = boxof(T[i]); b.add(k.lo); b.add(k.hi); c.add((k.lo + k.hi) * 0.5f); }
	N[me].b = b; N[me].from = from; N[me].n = n; N[me].right = -1;
	if (n <= 4) return me;
	V s = c.hi - c.lo; int ax = s.x > s.y && s.x > s.z ? 0 : (s.y > s.z ? 1 : 2);
	int mid = from + n / 2;
	nth_element(T.begin() + from, T.begin() + mid, T.begin() + from + n, [ax](const Tri &p, const Tri &q) { Box a = boxof(p), b = boxof(q); return at(a.lo, ax) + at(a.hi, ax) < at(b.lo, ax) + at(b.hi, ax); });
	N[me].n = 0; build(from, mid - from); int r = build(mid, from + n - mid); N[me].right = r;
	return me;
}
static float ray(V o, V d, float far) {
	V inv = {1 / d.x, 1 / d.y, 1 / d.z}; int st[64], k = 0; st[k++] = 0;
	while (k) {
		const Node &n = N[st[--k]];
		float x0 = (n.b.lo.x - o.x) * inv.x, x1 = (n.b.hi.x - o.x) * inv.x, y0 = (n.b.lo.y - o.y) * inv.y, y1 = (n.b.hi.y - o.y) * inv.y, z0 = (n.b.lo.z - o.z) * inv.z, z1 = (n.b.hi.z - o.z) * inv.z;
		float a = max(max(min(x0, x1), min(y0, y1)), max(min(z0, z1), 0.f)), b = min(min(max(x0, x1), max(y0, y1)), min(max(z0, z1), far));
		if (a > b) continue;
		if (n.n) {
			for (int i = n.from; i < n.from + n.n; i++) {
				const Tri &t = T[i]; V p = cross(d, t.e2); float det = dot(t.e1, p); if (fabs(det) < 1e-9f) continue;
				float f = 1 / det; V s = o - t.a; float u = dot(s, p) * f; if (u < 0 || u > 1) continue;
				V q = cross(s, t.e1); float v = dot(d, q) * f; if (v < 0 || u + v > 1) continue;
				float w = dot(t.e2, q) * f; if (w > 1e-4f && w < far) far = w;
			}
		} else { st[k++] = n.right; st[k++] = int(&n - &N[0]) + 1; }
	}
	return far;
}
template <class X> static vector<X> rd(FILE *f) { int32_t n; if (fread(&n, 4, 1, f) != 1) exit(1); vector<X> v(n); if (n && fread(v.data(), sizeof(X), n, f) != (size_t)n) exit(1); return v; }
template <class X> static void wr(FILE *f, const vector<X> &v) { int32_t n = v.size(); fwrite(&n, 4, 1, f); fwrite(v.data(), sizeof(X), n, f); }

int main(int c, char **a) {
	FILE *f = fopen(a[1], "rb"); auto vs = rd<V>(f); auto ix = rd<int32_t>(f); auto ways = rd<V>(f); /* triangles one can walk on */ auto pc = rd<V>(f); /* pieces: lowest and highest corner */ auto k = rd<float>(f); fclose(f);
	float C = k[0], CY = k[1], FAR = k[2], X = k[3]; // a cell's side and height, how far to look, the side of a bit of air
	int per = c > 3 ? atoi(a[3]) : 120000;
	for (size_t i = 0; i + 2 < ix.size(); i += 3) T.push_back({vs[ix[i]], vs[ix[i + 1]] - vs[ix[i]], vs[ix[i + 2]] - vs[ix[i]]});
	N.reserve(T.size() * 2); build(0, T.size());
	// wherever an eye may be: over the ways, from lying to jumping, and as far behind and beside him as the camera goes
	Box w; for (V p : ways) w.add(p);
	V lo = w.lo - V{4, 1.5f, 4}, hi = w.hi + V{4, 5, 4};
	int nx = ceil((hi.x - lo.x) / C), ny = ceil((hi.y - lo.y) / CY), nz = ceil((hi.z - lo.z) / C);
	vector<vector<V>> eyes(size_t(nx) * ny * nz); mt19937 r(5); uniform_real_distribution<float> u(0, 1);
	auto cell = [&](V p) { int x = (p.x - lo.x) / C, y = (p.y - lo.y) / CY, z = (p.z - lo.z) / C; return x < 0 || y < 0 || z < 0 || x >= nx || y >= ny || z >= nz ? -1 : (y * nz + z) * nx + x; };
	auto dir = [&](mt19937 &g) { float z = u(g) * 2 - 1, t = u(g) * 6.2831853f, s = sqrt(max(0.f, 1 - z * z)); return V{s * cosf(t), z, s * sinf(t)}; };
	const size_t MOST = 40;
	auto put = [&](V p) { int i = cell(p); if (i < 0) return; auto &e = eyes[i]; if (e.size() < MOST) e.push_back(p); else if (u(r) < 0.2f) e[r() % MOST] = p; };
	for (size_t i = 0; i + 2 < ways.size(); i += 3) {
		V p = ways[i], q = ways[i + 1] - p, s = ways[i + 2] - p; float area = sqrt(dot(cross(q, s), cross(q, s))) * 0.5f;
		for (int n = ceil(area * 60) + 4; n > 0; n--) {
			float x = u(r), y = u(r); if (x + y > 1) x = 1 - x, y = 1 - y;
			V o = p + q * x + s * y; float h = 0.3f + 2.1f * u(r), up = ray(o + V{0, 0.25f, 0}, {0, 1, 0.0001f}, 3);
			V e = o + V{0, min(h, max(0.3f, up + 0.25f - 0.12f)), 0}; put(e);
			for (int m = 0; m < 3; m++) { V d = dir(r); d.y *= 0.6f; float l = 3.4f * u(r), t = ray(e, d, l + 0.15f); put(e + d * max(0.f, min(l, t - 0.15f))); }
		}
	}
	vector<int32_t> who(eyes.size(), -1); vector<int> cells; for (size_t i = 0; i < eyes.size(); i++) if (eyes[i].size() >= 3) { who[i] = cells.size(); cells.push_back(i); }
	int P = pc.size() / 2, PB = (P + 7) / 8, n = cells.size(), CB = (eyes.size() + 7) / 8;
	printf("%d triangles, %d pieces, %d cells of %dx%dx%d\n", (int)T.size(), P, n, nx, ny, nz);
	// the air, bit by bit
	Box all; for (V p : pc) all.add(p); all.lo = {max(all.lo.x, lo.x - FAR), max(all.lo.y, lo.y - 30), max(all.lo.z, lo.z - FAR)}; all.hi = {min(all.hi.x, hi.x + FAR), min(all.hi.y, hi.y + 60), min(all.hi.z, hi.z + FAR)};
	int ax = ceil((all.hi.x - all.lo.x) / X) + 1, ay = ceil((all.hi.y - all.lo.y) / X) + 1, az = ceil((all.hi.z - all.lo.z) / X) + 1;
	int bx = (ax + 7) / 8, by = (ay + 7) / 8, bz = (az + 7) / 8;
	vector<uint8_t> sees(size_t(n) * PB), air(n > 6000 ? 0 : size_t(n) * CB); atomic<int> next(0); vector<thread> th;
	for (int t = 0; t < (int)thread::hardware_concurrency(); t++) th.emplace_back([&, t] {
		mt19937 g(100 + t); size_t many = (size_t(bx) * by * bz * 512 + (2 << 20)) & ~size_t((2 << 20) - 1); uint8_t *m = (uint8_t *)aligned_alloc(2 << 20, many); madvise(m, many, MADV_HUGEPAGE); memset(m, 0, many); // (in large pages: half the time went in finding the place)
		vector<uint8_t> brick(size_t(bx) * by * bz); vector<uint32_t> got_in; // (in bricks of 8x8x8: only those a ray goes through are looked at, and wiped)
		auto at = [&](int x, int y, int z) -> uint8_t & { size_t b = (size_t(y >> 3) * bz + (z >> 3)) * bx + (x >> 3); if (!brick[b]) brick[b] = 1, got_in.push_back(b); return m[b * 512 + ((y & 7) << 6 | (z & 7) << 3 | (x & 7))]; };
		auto any = [&](int x0, int x1, int y0, int y1, int z0, int z1) {
			// (a brick wholly within, and a ray through it: enough)
			for (int Y = (y0 + 7) >> 3; Y < (y1 + 1) >> 3; Y++) for (int Z = (z0 + 7) >> 3; Z < (z1 + 1) >> 3; Z++) { int q0 = (x0 + 7) >> 3, q1 = (x1 + 1) >> 3; if (q1 > q0 && memchr(&brick[(size_t(Y) * bz + Z) * bx + q0], 1, q1 - q0)) return true; }
			for (int Y = y0 >> 3; Y <= y1 >> 3; Y++) for (int Z = z0 >> 3; Z <= z1 >> 3; Z++) for (int Q = x0 >> 3; Q <= x1 >> 3; Q++) {
				size_t b = (size_t(Y) * bz + Z) * bx + Q; if (!brick[b]) continue;
				int xa = max(x0 - Q * 8, 0), xb = min(x1 - Q * 8, 7);
				for (int y = max(y0 - Y * 8, 0); y <= min(y1 - Y * 8, 7); y++) for (int z = max(z0 - Z * 8, 0); z <= min(z1 - Z * 8, 7); z++)
					if (memchr(&m[b * 512 + (y << 6 | z << 3 | xa)], 1, xb - xa + 1)) return true;
			}
			return false;
		};
		for (int i; (i = next++) < n;) { if (i % 1000 == 0) fprintf(stderr, "%d of %d\n", i, n);
			for (uint32_t b : got_in) memset(&m[size_t(b) * 512], 0, 512), brick[b] = 0; got_in.clear(); auto &e = eyes[cells[i]];
			for (int q = 0; q < per; q++) {
				V o = e[q % e.size()], d = dir(g); float l = ray(o, d, FAR);
				// (each bit of air on the way)
				V p = (o - all.lo) * (1 / X); int x = floor(p.x), y = floor(p.y), z = floor(p.z), sx = d.x > 0 ? 1 : -1, sy = d.y > 0 ? 1 : -1, sz = d.z > 0 ? 1 : -1;
				float ix = X / fabs(d.x), iy = X / fabs(d.y), iz = X / fabs(d.z), tx = (d.x > 0 ? x + 1 - p.x : p.x - x) * ix, ty = (d.y > 0 ? y + 1 - p.y : p.y - y) * iy, tz = (d.z > 0 ? z + 1 - p.z : p.z - z) * iz, s = 0;
				while (s <= l + 0.02f) {
					if (x >= 0 && y >= 0 && z >= 0 && x < ax && y < ay && z < az) at(x, y, z) = 1;
					else if ((sx > 0 ? x >= ax : x < 0) || (sy > 0 ? y >= ay : y < 0) || (sz > 0 ? z >= az : z < 0)) break; // (gone from the map for good)
					if (tx < ty && tx < tz) { s = tx; tx += ix; x += sx; } else if (ty < tz) { s = ty; ty += iy; y += sy; } else { s = tz; tz += iz; z += sz; }
				}
			}
			// (far off, between one ray and the next there is room for more than one: a bit with one beside it counts)
			for (int k = 0; k < P; k++) {
				V b0 = pc[k * 2] - V{0.03f, 0.03f, 0.03f}, b1 = pc[k * 2 + 1] + V{0.03f, 0.03f, 0.03f}; V mid = (b0 + b1) * 0.5f, away = mid - e[0]; float far = sqrt(dot(away, away)); float more = far > 12 ? max(X, far * 3.6f / sqrt(float(per))) : 0;
				int x0 = max(0, (int)floor((b0.x - more - all.lo.x) / X)), x1 = min(ax - 1, (int)floor((b1.x + more - all.lo.x) / X)), y0 = max(0, (int)floor((b0.y - more - all.lo.y) / X)), y1 = min(ay - 1, (int)floor((b1.y + more - all.lo.y) / X)), z0 = max(0, (int)floor((b0.z - more - all.lo.z) / X)), z1 = min(az - 1, (int)floor((b1.z + more - all.lo.z) / X));
				bool got = b0.x < all.lo.x || b1.x > all.hi.x || b0.z < all.lo.z || b1.z > all.hi.z; // (past where was looked)
				if (!got && x1 >= x0 && y1 >= y0 && z1 >= z0) got = any(x0, x1, y0, y1, z0, z1);
				if (got) sees[size_t(i) * PB + k / 8] |= 1 << (k & 7);
			}
			if (!air.empty()) for (int y = 0; y < ny; y++) for (int z = 0; z < nz; z++) for (int x = 0; x < nx; x++) {
				V b0 = lo + V{x * C, y * CY, z * C}; int x0 = max(0, (int)floor((b0.x - all.lo.x) / X)), x1 = min(ax - 1, (int)floor((b0.x + C - all.lo.x) / X)), y0 = max(0, (int)floor((b0.y - all.lo.y) / X)), y1 = min(ay - 1, (int)floor((b0.y + CY - all.lo.y) / X)), z0 = max(0, (int)floor((b0.z - all.lo.z) / X)), z1 = min(az - 1, (int)floor((b0.z + C - all.lo.z) / X)); bool got = false;
				got = x1 >= x0 && y1 >= y0 && z1 >= z0 && any(x0, x1, y0, y1, z0, z1);
				size_t j = (size_t(y) * nz + z) * nx + x; if (got) air[size_t(i) * CB + j / 8] |= 1 << (j & 7);
			}
		}
	});
	for (auto &t : th) t.join();
	double sum = 0; for (uint8_t b : sees) sum += __builtin_popcount(b);
	double cs = 0; for (uint8_t b : air) cs += __builtin_popcount(b);
	printf("a cell sees %.0f pieces of %d, and %.0f cells of %d\n", sum / n, P, cs / n, (int)eyes.size());
	f = fopen(a[2], "wb"); wr(f, vector<float>{lo.x, lo.y, lo.z, C, CY}); wr(f, vector<int32_t>{nx, ny, nz, P, n}); wr(f, who); wr(f, sees); /* (in the open there is none: larger than the map) */ wr(f, air); fclose(f);
}
