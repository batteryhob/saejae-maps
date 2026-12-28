// Offline only. Input is survey.gd's little-endian, single-precision Godot snapshot.
#pragma once
#include <algorithm>
#include <array>
#include <cmath>
#include <cstdint>
#include <fstream>
#include <map>
#include <stdexcept>
#include <string>
#include <vector>

using std::max;
using std::min;
using std::string;
using std::vector;

struct Input {
    std::ifstream file;
    explicit Input(const char *path) : file(path, std::ios::binary) {
        file.exceptions(std::ios::badbit | std::ios::failbit);
    }
    template <class T> void read(T *p, size_t n) {
        if (n) file.read(reinterpret_cast<char *>(p), sizeof(T) * n);
    }
    template <class T> T get() {
        T t;
        read(&t, 1);
        return t;
    }
    uint32_t count() {
        auto n = get<uint32_t>();
        if (n > 50000000) throw std::runtime_error("invalid array length");
        return n;
    }
    string text() {
        string s(count(), ' ');
        read(s.data(), s.size());
        return s;
    }
    template <class T> vector<T> list(size_t n) {
        vector<T> v(n);
        read(v.data(), n);
        return v;
    }
};

struct V {
    float x, y, z;
    V operator+(V b) const { return {x + b.x, y + b.y, z + b.z}; }
    V operator-(V b) const { return {x - b.x, y - b.y, z - b.z}; }
    V operator*(float s) const { return {x * s, y * s, z * s}; }
    float dot(V b) const { return x * b.x + y * b.y + z * b.z; }
    V cross(V b) const { return {y * b.z - z * b.y, z * b.x - x * b.z, x * b.y - y * b.x}; }
    V low(V b) const { return {min(x, b.x), min(y, b.y), min(z, b.z)}; }
    V high(V b) const { return {max(x, b.x), max(y, b.y), max(z, b.z)}; }
};
struct Basis {
    V x, y, z;
    V operator*(V p) const { return x * p.x + y * p.y + z * p.z; }
};
constexpr Basis identity{{1, 0, 0}, {0, 1, 0}, {0, 0, 1}};
struct Box {
    V lo{1e8f, 1e8f, 1e8f}, hi{-1e8f, -1e8f, -1e8f};
    void add(V p) {
        lo = lo.low(p);
        hi = hi.high(p);
    }
    bool meets(Box b) const {
        return hi.x >= b.lo.x && lo.x <= b.hi.x && hi.z >= b.lo.z && lo.z <= b.hi.z && hi.y >= b.lo.y &&
               lo.y <= b.hi.y;
    }
};
struct Tri {
    V a, b, c;
    Box box(float pad = 0) const {
        V w{pad, 0, pad};
        return {a.low(b).low(c) - w, a.high(b).high(c) + w};
    }
};

// A triangle over a terrain face only needs testing on their common footprint.
// Clip in world space, including the horizontal wind allowance for foliage.
// For a linear height field the minimum clearance is on a clipped vertex.
struct Polygon {
    V p[10];
    int n;
    explicit Polygon(Tri t) : p{t.a, t.b, t.c}, n(3) {}
    void clip(V norm, V origin, float margin) {
        V q[10];
        int m = 0;
        V a = p[n - 1];
        float f = norm.dot(a - origin) + margin;
        for (int i = 0; i < n; ++i) {
            V b = p[i];
            float g = norm.dot(b - origin) + margin;
            if ((f < 0) != (g < 0)) q[m++] = a + (b - a) * (f / (f - g));
            if (g >= 0) q[m++] = b;
            a = b;
            f = g;
        }
        n = m;
        std::copy_n(q, m, p);
    }
    bool inside(V a, V b, float pad) {
        V normal{a.z - b.z, 0, b.x - a.x};
        clip(normal, a, pad * (std::abs(normal.x) + std::abs(normal.z)));
        return n > 0;
    }
};

struct Terrain {
    float x0, z0, step;
    int nx, nz;
    vector<float> h;
    explicit Terrain(Input &s) {
        x0 = s.get<float>();
        z0 = s.get<float>();
        step = s.get<float>();
        nx = s.count();
        nz = s.count();
        if (nx < 2 || nz < 2 || step <= 0 || size_t(nx) * nz > 50000000)
            throw std::runtime_error("invalid terrain");
        h = s.list<float>(size_t(nx) * nz);
    }
    int col(float x) const { return int(std::floor((x - x0) / step)); }
    int row(float z) const { return int(std::floor((z - z0) / step)); }
    // Use the short diagonal used by Ground.height, including ties.
    std::array<Tri, 2> faces(int i, int j) const {
        int k = j * nx + i;
        float x = x0 + i * step, z = z0 + j * step;
        V a{x, h[k], z}, b{x + step, h[k + 1], z}, c{x, h[k + nx], z + step},
            d{x + step, h[k + nx + 1], z + step};
        if (std::abs(a.y - d.y) <= std::abs(b.y - c.y)) return {Tri{a, b, d}, Tri{a, d, c}};
        return {Tri{a, b, c}, Tri{d, c, b}};
    }
    float height(V p) const {
        int i = std::clamp(col(p.x), 0, nx - 2), j = std::clamp(row(p.z), 0, nz - 2);
        auto pair = faces(i, j);
        const Tri &f = pair[0];
        // The common edge can be a-d or b-c.
        const Tri &t =
            (f.a.x == pair[1].a.x ? p.x - f.a.x >= p.z - f.a.z : (p.x - f.a.x) + (p.z - f.a.z) <= step)
                ? f
                : pair[1];
        V normal = (t.b - t.a).cross(t.c - t.a);
        return t.a.y - ((p.x - t.a.x) * normal.x + (p.z - t.a.z) * normal.z) / normal.y;
    }
    float peak(int i, int j) const {
        int k = j * nx + i;
        return max(max(h[k], h[k + 1]), max(h[k + nx], h[k + nx + 1]));
    }
    bool hits(Tri t, const Box &b, float start, float pad) const {
        if (b.hi.y < start) return false;
        int endx = min(nx - 2, col(b.hi.x)), endz = min(nz - 2, row(b.hi.z));
        for (int j = max(0, row(b.lo.z)); j <= endz; ++j)
            for (int i = max(0, col(b.lo.x)); i <= endx; ++i) {
                if (peak(i, j) < max(start, b.lo.y)) continue;
                for (auto f : faces(i, j)) {
                    Polygon p(t);
                    if (b.lo.y < start) p.clip({0, 1, 0}, {0, start, 0}, 0);
                    if (!p.n || !p.inside(f.a, f.b, pad) || !p.inside(f.b, f.c, pad) ||
                        !p.inside(f.c, f.a, pad))
                        continue;
                    V up = (f.c - f.a).cross(f.b - f.a);
                    float margin = pad * (std::abs(up.x) + std::abs(up.z));
                    for (int k = 0; k < p.n; ++k)
                        if (up.dot(p.p[k] - f.a) <= margin) return true;
                }
            }
        return false;
    }
};

// Check both directions: the thin edge of a slab may cross the centre of a
// trunk triangle even when no edge of the trunk hits that particular face.
template <class Accept> bool edges(Tri a, Tri b, const Accept &accept) {
    V u = b.b - b.a, v = b.c - b.a, normal = u.cross(v);
    V p = a.c;
    for (V q : {a.a, a.b, a.c}) {
        V dir = q - p, offset = p - b.a;
        float det = -normal.dot(dir);
        if (std::abs(det) > 1e-12f) {
            float t = offset.dot(normal) / det;
            if (t >= 0 && t <= 1) {
                V s = offset.cross(dir);
                float x = s.dot(v) / det, y = -s.dot(u) / det;
                if (x >= 0 && y >= 0 && x + y <= 1 && accept(p + dir * t)) return true;
            }
        }
        p = q;
    }
    return false;
}

// Separating axes for a triangle swept horizontally by gusts. Testing only
// boxes here would reject trees beside long, thin cliff or horizon faces.
inline bool swept(Tri a, Tri b, float wind) {
    auto apart = [&](V axis) {
        float pad = wind * (std::abs(axis.x) + std::abs(axis.z));
        float a1 = axis.dot(a.b - a.a), a2 = axis.dot(a.c - a.a);
        float b0 = axis.dot(b.a - a.a), b1 = axis.dot(b.b - a.a), b2 = axis.dot(b.c - a.a);
        return max(0.f, max(a1, a2)) + pad < min(b0, min(b1, b2)) ||
               min(0.f, min(a1, a2)) - pad > max(b0, max(b1, b2));
    };
    if (apart((b.b - b.a).cross(b.c - b.a)) || apart((a.b - a.a).cross(a.c - a.a))) return false;
    for (V e : {a.b - a.a, a.c - a.b, a.a - a.c, V{1, 0, 0}, V{0, 0, 1}})
        for (V f : {b.b - b.a, b.c - b.b, b.a - b.c, V{1, 0, 0}, V{0, 0, 1}})
            if (apart(e.cross(f))) return false;
    return true;
}
