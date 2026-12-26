// Lighter orders of a mesh's triangles (tools/true_lods.gd), none of them anywhere further from the whole one than it says.
// Those that are usually made go by a mean over each thing's area: a long bar loses its end, that weighs nothing in it, and
// is a metre shorter; and nothing is made of many small things side by side. Here a corner goes into its neighbour only
// if that one is within the measure of every face there ever was about the first, borders too; if no triangle turns over;
// and if the paint and the shading there come out the same, or the step is itself within the measure.
//     g++ -O3 -march=native -pthread -o lods lods.cpp && ./lods in.bin out.bin
#include <algorithm>
#include <array>
#include <atomic>
#include <cmath>
#include <cstdint>
#include <cstdio>
#include <cstdlib>
#include <map>
#include <queue>
#include <thread>
#include <tuple>
#include <vector>
using namespace std;
struct V { float x, y, z; };
static V operator+(V a, V b) { return {a.x + b.x, a.y + b.y, a.z + b.z}; }
static V operator-(V a, V b) { return {a.x - b.x, a.y - b.y, a.z - b.z}; }
static V operator*(V a, float k) { return {a.x * k, a.y * k, a.z * k}; }
static float dot(V a, V b) { return a.x * b.x + a.y * b.y + a.z * b.z; }
static V cross(V a, V b) { return {a.y * b.z - a.z * b.y, a.z * b.x - a.x * b.z, a.x * b.y - a.y * b.x}; }
static float len(V a) { return sqrt(dot(a, a)); }
static V unit(V a) { return a * (1 / max(len(a), 1e-20f)); }
struct Plane { V n; float d; float in; }; // (n looks into the thing; what goes that way counts so many times: a label would be behind its wall)
struct Job { vector<V> v, nr; vector<float> co, uv; vector<uint32_t> ix; vector<vector<uint32_t>> few; vector<float> far; vector<uint32_t> more; int kind = 0; }; // (more: corners to add, each the place of one and the looks of another)

// the order that has the fewest corners worked out twice (Forsyth's, on a cache of 24)
static vector<uint32_t> ordered_one(const vector<uint32_t> &ix, size_t nv) {
	int n = ix.size() / 3; vector<vector<int>> at(nv); for (int i = 0; i < n * 3; i++) at[ix[i]].push_back(i / 3);
	vector<int> left(nv), place(nv, -1); for (size_t i = 0; i < nv; i++) left[i] = at[i].size();
	auto worth = [&](uint32_t q) { if (!left[q]) return -1.f; float s = 0; int p = place[q]; if (p >= 0) s = p < 3 ? 0.75f : pow(1 - (p - 3) / 21.f, 1.5f); return s + 2 * pow(float(left[q]), -0.5f); };
	vector<char> gone(n); vector<uint32_t> cache, o; int from = 0;
	while ((int)o.size() < n * 3) {
		int best = -1; float most = -1;
		for (uint32_t q : cache) for (int t : at[q]) if (!gone[t]) { float s = worth(ix[t * 3]) + worth(ix[t * 3 + 1]) + worth(ix[t * 3 + 2]); if (s > most) most = s, best = t; }
		if (best < 0) { while (gone[from]) from++; best = from; }
		gone[best] = 1;
		for (int c = 0; c < 3; c++) { uint32_t q = ix[best * 3 + c]; o.push_back(q); left[q]--; auto it = find(cache.begin(), cache.end(), q); if (it != cache.end()) cache.erase(it); cache.insert(cache.begin(), q); }
		for (size_t i = 0; i < cache.size(); i++) place[cache[i]] = i < 24 ? int(i) : -1;
		if (cache.size() > 24) cache.resize(24);
	}
	return o;
}

// (each patch by itself, and the patches as they came: where two lie on one another, the last one drawn is the one seen)
static vector<uint32_t> ordered(const vector<uint32_t> &ix, size_t nv) {
	vector<int> up(nv); for (size_t i = 0; i < nv; i++) up[i] = i; auto root = [&](int i) { while (up[i] != i) i = up[i] = up[up[i]]; return i; };
	for (size_t i = 0; i + 2 < ix.size(); i += 3) { up[root(ix[i + 1])] = root(ix[i]); up[root(ix[i + 2])] = root(ix[i]); }
	vector<int> turn(nv, -1); vector<vector<uint32_t>> patch; for (size_t i = 0; i + 2 < ix.size(); i += 3) { int r = root(ix[i]); if (turn[r] < 0) turn[r] = patch.size(), patch.push_back({}); auto &l = patch[turn[r]]; l.insert(l.end(), {ix[i], ix[i + 1], ix[i + 2]}); }
	vector<uint32_t> o; vector<int> small(nv, -1); for (auto &l : patch) { vector<uint32_t> name, x; for (uint32_t q : l) { if (small[q] < 0) small[q] = name.size(), name.push_back(q); x.push_back(small[q]); } for (uint32_t q : ordered_one(x, name.size())) o.push_back(name[q]); for (uint32_t q : name) small[q] = -1; }
	return o;
}

struct Maker {
	Job &j; int nv; vector<int> of; vector<V> p; vector<vector<uint32_t>> there; vector<array<int, 3>> t; vector<array<uint32_t, 3>> looks; vector<V> way; vector<char> dead; vector<vector<int>> at; vector<vector<Plane>> pl; vector<int> age; vector<float> lost; int alive = 0;
	Maker(Job &job) : j(job) {
		auto key = [&](V a) { return make_tuple(lrint(a.x * 5e3), lrint(a.y * 5e3), lrint(a.z * 5e3)); }; map<tuple<long, long, long>, int> seen; of.resize(j.v.size(), -1);
		for (uint32_t q : j.ix) if (of[q] < 0) { auto it = seen.emplace(key(j.v[q]), (int)p.size()); if (it.second) { p.push_back(j.v[q]); there.push_back({}); } of[q] = it.first->second; there[of[q]].push_back(q); }
		nv = p.size(); at.resize(nv); pl.resize(nv); age.resize(nv); lost.resize(nv);
		map<pair<int, int>, vector<int>> edge;
		for (size_t i = 0; i + 2 < j.ix.size(); i += 3) { array<int, 3> c{of[j.ix[i]], of[j.ix[i + 1]], of[j.ix[i + 2]]}; if (c[0] == c[1] || c[1] == c[2] || c[0] == c[2]) continue; int k = t.size(); t.push_back(c); looks.push_back({j.ix[i], j.ix[i + 1], j.ix[i + 2]}); way.push_back(unit(cross(p[c[1]] - p[c[0]], p[c[2]] - p[c[0]]))); for (int q : c) at[q].push_back(k); for (int m = 0; m < 3; m++) edge[{min(c[m], c[(m + 1) % 3]), max(c[m], c[(m + 1) % 3])}].push_back(k); }
		dead.resize(t.size()); alive = t.size();
		for (auto &c : t) { V n = cross(p[c[1]] - p[c[0]], p[c[2]] - p[c[0]]); if (len(n) < 1e-10f) continue; n = unit(n); for (int q : c) put(pl[q], {n, dot(n, p[c[0]]), 1.3f}); }
		// (an edge past which a face does not go on holds it: a border, or the fold of a sheet painted on both sides)
		for (auto &e : edge) { V a = p[e.first.first], b = p[e.first.second], way = unit(b - a); vector<pair<V, V>> side; // (into each of its faces; and that face's own)
			for (int k : e.second) { auto &c = t[k]; int o = c[0]; for (int q : c) if (q != e.first.first && q != e.first.second) o = q; V d = p[o] - a; side.push_back({unit(d - way * dot(d, way)), unit(cross(p[c[1]] - p[c[0]], p[c[2]] - p[c[0]]))}); }
			for (size_t i = 0; i < side.size(); i++) { bool on = false; for (size_t k = 0; k < side.size(); k++) if (k != i && dot(side[i].first, side[k].first) < 0.1f) on = true; if (!on && len(side[i].first) > 0.5f) { V m = side[i].first; put(pl[e.first.first], {m, dot(m, a), 1}); put(pl[e.first.second], {m, dot(m, a), 1}); } } }
	}
	static void put(vector<Plane> &l, Plane q) { for (auto &o : l) if (fabs(dot(o.n, q.n) - 1) < 2e-6f && fabs(o.d - q.d) < 2e-4f) { o.in = max(o.in, q.in); return; } l.push_back(q); }
	// What has a picture on it: a corner may only go along its own patch of it, to the end of an edge; how it looks there is
	// how that one looks. How far picture, paint and light then are from their place where the corner was, in metres.
	bool pairs(int u, int v, map<uint32_t, uint32_t> &to) {
		for (int k : at[u]) if (!dead[k]) { int cu = -1, cv = -1; for (int c = 0; c < 3; c++) { if (t[k][c] == u) cu = c; if (t[k][c] == v) cv = c; } if (cu >= 0 && cv >= 0) to[looks[k][cu]] = looks[k][cv]; }
		for (int k : at[u]) if (!dead[k]) for (int c = 0; c < 3; c++) if (t[k][c] == u && !to.count(looks[k][c])) return false;
		return true;
	}
	float slid(int u, int v, map<uint32_t, uint32_t> &to) {
		map<uint32_t, pair<float, float>> best; // (of each patch, the new triangle that the corner's place falls in the most)
		for (int k : at[u]) if (!dead[k]) {
			int c = t[k][0] == u ? 0 : t[k][1] == u ? 1 : 2; if (t[k][0] == v || t[k][1] == v || t[k][2] == v) continue;
			uint32_t a = looks[k][c], w[3] = {to[a], looks[k][(c + 1) % 3], looks[k][(c + 2) % 3]}; V A = j.v[w[0]], B = j.v[w[1]] - A, C = j.v[w[2]] - A, n = cross(B, C), P = p[u] - A; float nn = dot(n, n); if (nn < 1e-14f) continue;
			float y = dot(cross(P, C), n) / nn, z = dot(cross(B, P), n) / nn, x = 1 - y - z, in = min(x, min(y, z)); auto it = best.find(a); if (it != best.end() && it->second.first >= in) continue;
			V D = j.v[w[1]] - p[u], E = j.v[w[2]] - p[u]; float big = len(cross(D, E)), e = 0, step = len(p[u] - p[v]);
			for (int s = 0; s < 4; s += 2) { const float *q0 = &j.uv[a * 4 + s], *q1 = &j.uv[w[0] * 4 + s], *q2 = &j.uv[w[1] * 4 + s], *q3 = &j.uv[w[2] * 4 + s]; float dx = q1[0] * x + q2[0] * y + q3[0] * z - q0[0], dy = q1[1] * x + q2[1] * y + q3[1] * z - q0[1], flat = fabsf((q2[0] - q0[0]) * (q3[1] - q0[1]) - (q2[1] - q0[1]) * (q3[0] - q0[0])); if (flat > 1e-12f) e = max(e, min(step, sqrtf(dx * dx + dy * dy) * sqrtf(big / flat))); }
			for (int m = 0; m < 4; m++) e = max(e, step * min(1.f, 5 * max(0.f, fabsf(j.co[w[0] * 4 + m] * x + j.co[w[1] * 4 + m] * y + j.co[w[2] * 4 + m] * z - j.co[a * 4 + m]) - 0.03f)));
			e = max(e, step * min(1.f, 4 * max(0.f, 0.97f - dot(unit(j.nr[w[0]] * x + j.nr[w[1]] * y + j.nr[w[2]] * z), j.nr[a])))); best[a] = {in, e};
		}
		float e = 0; for (auto &b : best) e = max(e, b.second.second); return e;
	}
	// what it would cost to have corner u go into v
	float cost(int u, int v) {
		float e = 0; for (auto &q : pl[u]) { float d = dot(q.n, p[v]) - q.d; e = max(e, d > 0 ? d * q.in : -d); }
		float step = len(p[u] - p[v]);
		bool hit = false; float had = 0, has_now = 0;
		for (int k : at[u]) { if (dead[k]) continue; auto c = t[k]; bool has = c[0] == v || c[1] == v || c[2] == v; if (has) { hit = true; had += len(cross(p[c[1]] - p[c[0]], p[c[2]] - p[c[0]])); continue; }
			V n = cross(p[c[1]] - p[c[0]], p[c[2]] - p[c[0]]); for (int &q : c) if (q == u) q = v; V m = cross(p[c[1]] - p[c[0]], p[c[2]] - p[c[0]]);
			float ln = len(n), lm = len(m); had += ln; has_now += lm; if (lm < 1e-9f || (ln > 1e-9f && (dot(n, m) < 0.35f * ln * lm || dot(way[k], m) < 0.2f * lm))) return 1e9f;
		}
		if (!hit) return 1e9f;
		// (a rail thinner than a point still darkens it: it may lose sides, not its breadth)
		if (lost[u] + lost[v] + max(0.f, had - has_now) > (j.kind == 2 ? 0.6f : 0.25f) * has_now) return 1e9f;
		if (j.kind == 3) { map<uint32_t, uint32_t> to; return pairs(u, v, to) ? max(e, slid(u, v, to)) : 1e9f; }
		// (paint: of all that either has at its point, the likest pair; how each side is lit goes with it)
		float apart = 0; for (uint32_t a : there[u]) { float like = 9; for (uint32_t b : there[v]) { float d = 0; for (int c = 0; c < 4; c++) d = max(d, fabsf(j.co[a * 4 + c] - j.co[b * 4 + c]) * 3); like = min(like, d); } apart = max(apart, like); }
		return apart > 0.12f ? max(e, step * min(4.f, apart * 8)) : e;
	}
	void run() {
		typedef tuple<float, int, int, int, int> Q; priority_queue<Q, vector<Q>, greater<Q>> q;
		auto ask = [&](int u) { vector<int> by; for (int k : at[u]) if (!dead[k]) for (int c : t[k]) if (c != u) by.push_back(c); sort(by.begin(), by.end()); by.erase(unique(by.begin(), by.end()), by.end()); float best = 1e8f; int to = -1; for (int v : by) { float e = cost(u, v); if (e < best) best = e, to = v; } if (to >= 0) q.push({best, u, to, age[u], age[to]}); };
		for (int u = 0; u < nv; u++) ask(u);
		size_t was = j.ix.size() / 3; float e = j.kind == 2 ? 0.05f : 0.003f;
		while (e < 1.f && alive > 12) {
			while (!q.empty() && get<0>(q.top()) <= e) {
				auto [c, u, v, au, av] = q.top(); q.pop(); if (at[u].empty() || au != age[u]) continue; if (av != age[v] || at[v].empty()) { ask(u); continue; }
				if (j.kind == 3) { map<uint32_t, uint32_t> to; pairs(u, v, to); for (int k : at[u]) if (!dead[k]) for (int m = 0; m < 3; m++) if (t[k][m] == u) looks[k][m] = to[looks[k][m]]; }
				float was_big = 0, is_big = 0; auto big = [&](int k) { auto &x = t[k]; return len(cross(p[x[1]] - p[x[0]], p[x[2]] - p[x[0]])); }; for (int k : at[u]) if (!dead[k]) was_big += big(k);
				for (int k : at[u]) { if (dead[k]) continue; auto &x = t[k]; if (x[0] == v || x[1] == v || x[2] == v) { dead[k] = 1; alive--; } else { for (int &m : x) if (m == u) m = v; at[v].push_back(k); is_big += big(k); } }
				lost[v] += lost[u] + max(0.f, was_big - is_big);
				at[u].clear(); age[u]++; for (auto &o : pl[u]) put(pl[v], o); pl[u].clear();
				vector<int> about; auto &l = at[v]; l.erase(remove_if(l.begin(), l.end(), [&](int k) { return dead[k]; }), l.end()); for (int k : l) for (int m : t[k]) about.push_back(m);
				sort(about.begin(), about.end()); about.erase(unique(about.begin(), about.end()), about.end()); age[v]++; if (l.empty()) continue; for (int m : about) { if (m != v) age[m]++; ask(m); }
			}
			small(e);
			if (alive && alive <= was * 0.68f) { j.few.push_back(shown()); j.far.push_back(e); was = alive; if (j.few.size() == 7) break; }
			e *= 1.25f;
		}
	}
	// what hangs together and is itself smaller than the measure goes
	void small(float e) { // (of a tree, a twig thinner than a seventh of it too)
		vector<int> up(nv); for (int i = 0; i < nv; i++) up[i] = i; auto root = [&](int i) { while (up[i] != i) i = up[i] = up[up[i]]; return i; };
		for (size_t k = 0; k < t.size(); k++) if (!dead[k]) { up[root(t[k][1])] = root(t[k][0]); up[root(t[k][2])] = root(t[k][0]); }
		map<int, pair<V, V>> box; for (size_t k = 0; k < t.size(); k++) if (!dead[k]) for (int c : t[k]) { auto it = box.emplace(root(c), make_pair(p[c], p[c])).first; V &a = it->second.first, &b = it->second.second, q = p[c]; a = {min(a.x, q.x), min(a.y, q.y), min(a.z, q.z)}; b = {max(b.x, q.x), max(b.y, q.y), max(b.z, q.z)}; }
		map<int, float> skin; if (j.kind == 2) for (size_t k = 0; k < t.size(); k++) if (!dead[k]) skin[root(t[k][0])] += 0.5f * len(cross(p[t[k][1]] - p[t[k][0]], p[t[k][2]] - p[t[k][0]]));
		for (size_t k = 0; k < t.size(); k++) if (!dead[k]) { int q = root(t[k][0]); float l = len(box[q].second - box[q].first); if (l < e * 0.35f || (j.kind == 2 && skin[q] < 3.14f * l * e * 0.14f)) { dead[k] = 1; alive--; } }
	}
	map<pair<int, uint32_t>, uint32_t> named;
	vector<uint32_t> shown() { // each corner looks as it did, wherever it is now: there is one like it at that point, or it is one more
		vector<uint32_t> o; for (size_t k = 0; k < t.size(); k++) if (!dead[k]) for (int c = 0; c < 3; c++) {
			int q = t[k][c]; uint32_t a = looks[k][c]; if (of[a] == q || j.kind == 3) { o.push_back(a); continue; }
			auto it = named.find({q, a}); if (it != named.end()) { o.push_back(it->second); continue; }
			auto like = [&](uint32_t b) { if (dot(j.nr[a], j.nr[b]) < 0.985f) return false; for (int m = 0; m < 4; m++) if (fabsf(j.co[a * 4 + m] - j.co[b * 4 + m]) > 0.02f) return false; return true; };
			uint32_t is = ~0u; for (uint32_t b : there[q]) if (like(b)) { is = b; break; }
			for (auto &x : also[q]) if (is == ~0u && like(x.first)) is = x.second;
			if (is == ~0u) { is = j.v.size() + j.more.size() / 2; j.more.push_back(there[q][0]); j.more.push_back(a); also[q].push_back({a, is}); }
			named[{q, a}] = is; o.push_back(is);
		}
		return ordered(o, j.v.size() + j.more.size() / 2);
	}
	map<int, vector<pair<uint32_t, uint32_t>>> also;
};

int main(int, char **a) {
	FILE *f = fopen(a[1], "rb"); int32_t n; auto num = [&]() { int32_t k = 0; if (fread(&k, 4, 1, f) != 1) exit(1); return k; };
	auto rd = [&](auto &x) { if (x.size() && fread(x.data(), sizeof(x[0]), x.size(), f) != x.size()) exit(1); }; vector<Job> jobs; n = num(); vector<int> keep;
	for (int i = 0; i < n; i++) { Job j; int k = num(); j.v.resize(k); j.nr.resize(k); j.co.resize(k * 4); rd(j.v); rd(j.nr); rd(j.co); j.ix.resize(num()); rd(j.ix); keep.push_back(num()); j.kind = keep.back(); if (j.kind == 3) { j.uv.resize(k * 4); rd(j.uv); } jobs.push_back(move(j)); }
	fclose(f); atomic<int> next(0); vector<thread> th;
	for (unsigned t = 0; t < thread::hardware_concurrency(); t++) th.emplace_back([&] { for (int i; (i = next++) < n;) { Job &j = jobs[i]; j.ix = ordered(j.ix, j.v.size()); if (keep[i] != 1 && j.ix.size() >= 180) Maker(j).run(); } });
	for (auto &t : th) t.join();
	auto put = [&](const vector<uint32_t> &x) { int32_t k = x.size(); fwrite(&k, 4, 1, f); fwrite(x.data(), 4, k, f); };
	f = fopen(a[2], "wb"); for (auto &j : jobs) { put(j.ix); int32_t k = j.few.size(); fwrite(&k, 4, 1, f); for (int q = 0; q < k; q++) { fwrite(&j.far[q], 4, 1, f); put(j.few[q]); } put(j.more); } fclose(f);
}
