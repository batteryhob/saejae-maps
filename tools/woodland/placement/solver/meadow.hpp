// Second pass, after the tree solver has finished resizing rocks. Use that
// exact scene, including streamed and protected stones, for every tuft.
#pragma once
#include <unordered_map>

namespace meadow {
struct Tuft {
    V p;
    Basis axes;
    unsigned model;
    bool special;
};
struct Fan {
    bool silver, frost, gust;
    float wind, radius = 0, height = 0, bottom = 0;
    Surface mesh;
    explicit Fan(Input &data) {
        string key = data.text();
        silver = key.find("silver_") == 0;
        if ((!silver && key.find("grass_") != 0) || data.count() != 1)
            throw std::runtime_error("review fan " + key);
        read_surface(data);
    }
    Fan(Input &data, const string &kind) : silver(false) {
        read_surface(data);
        if (kind == "berry" || kind == "reed") {
            radius = 0;
            for (size_t i = 0; i < mesh.verts.size(); ++i) {
                V &p = mesh.verts[i];
                // Reed seed heads collapse in the registered spring study.
                if (kind == "reed" && mesh.colors[i].b > .8f) p = {};
                float h = max(0.f, p.y);
                float r = kind == "reed" ? .10f * h * h : .027f * h;
                radius = max(radius, std::hypot(p.x, p.z) + r * std::abs(wind));
            }
        }
    }
    void read_surface(Input &data) {
        frost = data.count();
        gust = data.count();
        wind = data.get<float>();
        mesh.verts = data.list<V>(data.count());
        mesh.indices = data.list<unsigned>(data.count());
        if (mesh.indices.empty()) {
            mesh.indices.resize(mesh.verts.size());
            std::iota(mesh.indices.begin(), mesh.indices.end(), 0);
        }
        if (mesh.indices.empty() || mesh.indices.size() % 3 ||
            *std::max_element(mesh.indices.begin(), mesh.indices.end()) >= mesh.verts.size())
            throw std::runtime_error("invalid grass geometry");
        mesh.uv = data.list<UV>(mesh.verts.size());
        mesh.colors = data.list<Color>(mesh.verts.size());
        for (auto &u : mesh.uv)
            u.u = std::clamp((u.v - std::floor(u.v) - .065f) / .87f, 0.f, 1.f);
        // Bound the broad and fine waves by one. Part 3 adds the seed plume arch.
        for (size_t i = 0; i < mesh.verts.size(); ++i) {
            V p = mesh.verts[i];
            float h = max(0.f, p.y);
            float reach = h * (.55f + .23f * h) + (std::floor(mesh.uv[i].v) == 3 ? .56f : 0.f);
            radius = max(radius, std::hypot(p.x, p.z) + reach * std::abs(wind));
            height = max(height, h);
            bottom = min(bottom, p.y);
        }
    }

    // Full-size meadow.gdshaderinc. The selected look adds a shared wind front.
    void bend(const Tuft &t, vector<V> &out, vector<float> &reach) const {
        V o = t.p;
        auto &b = t.axes;
        float phase = .76f * o.x + .42f * o.z;
        float swell = std::sin(phase * .56f + .6f * std::sin(.76f * o.z));
        float seed = std::sin(1.09f * o.z - 1.482f * o.x + 1.79f);
        float scale = wind / max(.001f, std::sqrt(b.x.dot(b.x)));
        out.resize(mesh.verts.size());
        reach.resize(mesh.verts.size());
        for (size_t i = 0; i < out.size(); ++i) {
            V p = mesh.verts[i];
            float h = max(0.f, p.y), s = mesh.colors[i].a;
            int part = int(std::floor(mesh.uv[i].v));
            float lean = part >= 1 && part <= 3 ? .049f + .138f * h : .136f + .227f * h;
            if (part > 3) lean *= .46f;
            float f = h * (lean + .096f * swell);
            if (part == 3) f += s * (.124f + .368f * s);
            float side = h * (.097f * seed);
            V dir{.904f * f - .427f * side, 0, .427f * f + .904f * side};
            float k = scale * (part >= 10 ? .24f : 1.f);
            p.x += k * dir.dot(b.x);
            p.z += k * dir.dot(b.z);
            if (frost) p.y *= .873f - .122f * smooth(.72f, 1.51f, h);
            out[i] = o + b * p;
            // Each wave stays in [-1,1]. Bound its contribution along the
            // breeze. Across it only the .036 wave contributes (4x below).
            float flutter = gust ? .21f + .70f * smooth(.08f, .51f, h) : 1.f;
            float drift = h * (.119f + .038f * flutter) + (part == 3 ? .063f * s * s : 0.f);
            reach[i] = std::abs(k) * b.x.dot(b.x) * drift + .0002f;
        }
    }
};

// A hierarchy avoids repeating large cliff triangles in every grass-sized cell.
struct Index {
    struct Node {
        Box box;
        int first, end, left = -1, right = -1;
    };
    vector<Node> nodes;
    vector<Obstacle> &faces;
    explicit Index(vector<Obstacle> &f) : faces(f) { build(0, f.size()); }
    int build(int first, int end) {
        int id = nodes.size();
        Box b;
        for (int i = first; i < end; ++i) {
            b.add(faces[i].box.lo);
            b.add(faces[i].box.hi);
        }
        nodes.push_back({b, first, end});
        if (end - first > 12) {
            V span = b.hi - b.lo;
            V axis = span.y > max(span.x, span.z) ? V{0, 1, 0} : span.x > span.z ? V{1, 0, 0} : V{0, 0, 1};
            int mid = (end + first) / 2;
            auto at = [&](const Obstacle &a) { return axis.dot(a.box.lo + a.box.hi); };
            std::nth_element(faces.begin() + first, faces.begin() + mid, faces.begin() + end,
                             [&](const Obstacle &a, const Obstacle &b) { return at(a) < at(b); });
            nodes[id].left = build(first, mid);
            nodes[id].right = build(mid, end);
        }
        return id;
    }
    template <class F> bool visit(Box b, const F &accept, int id = 0) const {
        const Node &n = nodes[id];
        if (!b.meets(n.box)) return false;
        if (n.left >= 0) return visit(b, accept, n.left) || visit(b, accept, n.right);
        for (int i = n.first; i < n.end; ++i)
            if (faces[i].box.meets(b) && accept(faces[i])) return true;
        return false;
    }
};

// Signed upward crossings retain overlapping components of a gravel cluster.
// Count a shared edge once. Vertical walls are open sheets, never solids.
int crossing(Tri t, V p, float &y) {
    V a = t.a - p, b = t.b - p, c = t.c - p;
    auto det = [](V u, V v) { return double(u.x) * v.z - double(u.z) * v.x; };
    double A = det(b, c), B = det(c, a), C = det(a, b), D = A + B + C;
    if (std::abs(D) < 1e-14 || ((A < 0 || B < 0 || C < 0) && (A > 0 || B > 0 || C > 0))) return 0;
    auto closed = [&](V u, V v) {
        return D > 0 ? (v.z > u.z || (v.z == u.z && v.x < u.x)) : (v.z < u.z || (v.z == u.z && v.x > u.x));
    };
    if ((!A && !closed(b, c)) || (!B && !closed(c, a)) || (!C && !closed(a, b))) return 0;
    y = float((A * a.y + B * b.y + C * c.y) / D);
    return D > 0 ? 1 : -1;
}

enum Contact { CLEAR, ROOT, BLADE, WALL };
struct Probe {
    const Scene &scene;
    const Terrain &land;
    Index index;
    vector<V> bent;
    vector<float> reach;
    vector<Box> solids;
    vector<V> clipped;
    vector<float> clipped_reach;
    explicit Probe(Scene &s, const Terrain &g) : scene(s), land(g), index(s.faces), solids(s.stones.size()) {
        for (auto &f : s.faces) {
            solids[f.stone].add(f.box.lo);
            solids[f.stone].add(f.box.hi);
        }
    }

    bool inside(V p) const {
        std::map<int, int> winding;
        index.visit({p, {p.x, index.nodes[0].box.hi.y, p.z}}, [&](const Obstacle &f) {
            if (scene.stones[f.stone].key == "wall") return false;
            float y = 0;
            int sign = crossing(f.face, p, y);
            if (sign && y > 0) winding[f.stone] += sign;
            return false;
        });
        for (auto &v : winding)
            if (v.second) return true;
        return false;
    }

    // A disconnected blade or frond can be entirely inside a solid even
    // when the clump centre is clear and no exposed triangle crosses a face.
    bool enclosed(Box zone, const vector<V> &points, bool raised, float floor, float burial,
                  const vector<float> &sway, bool upright = false) const {
        if (points.empty()) return false;
        Box plant;
        for (V q : points) plant.add(q);
        vector<int> nearby;
        index.visit(zone, [&](const Obstacle &f) {
            if (scene.stones[f.stone].key != "wall" && solids[f.stone].meets(plant) &&
                std::find(nearby.begin(), nearby.end(), f.stone) == nearby.end())
                nearby.push_back(f.stone);
            return false;
        });
        if (nearby.empty()) return false;
        for (size_t i = 0; i < points.size(); ++i) {
            V q = points[i];
            for (int id : nearby) {
                if (!solids[id].meets({q, q})) continue;
                float soil = raised ? floor : land.height(q);
                float pad = sway[i];
                // A tilted frond may rise. An upright blade stays at the same
                // height, but the ground underneath it can fall away in a gust.
                if (!upright) {
                    if (q.y + 2.f * pad >= soil + burial && inside(q)) return true;
                } else if (q.y >= soil + burial) {
                    if (inside(q)) return true;
                } else if (!raised && inside(q)) {
                    // Same four wind limits as wind_axes, in world space.
                    for (float a : {-pad, pad})
                        for (float b : {-.25f * pad, .25f * pad}) {
                            V d{.904f * a - .427f * b, 0, .427f * a + .904f * b};
                            if (q.y >= land.height(q + d) + burial) return true;
                        }
                }
                break;
            }
        }
        return false;
    }

    // Only the authored roof tufts have a supporting rock in this band.
    bool seat(Tuft &t) const {
        V p = t.p;
        float top = -1;
        index.visit({p - V{0, .10f, 0}, p + V{0, .65f, 0}}, [&](const Obstacle &f) {
            if (scene.stones[f.stone].key != "grotto") return false;
            float y = 0;
            if (crossing(f.face, p, y) && y <= .65f) top = max(top, y);
            return false;
        });
        if (top < -.10f) return false;
        t.p.y += top - .03f;
        return true;
    }

    // The swept test uses a square. Stretch the transverse axis fourfold
    // so tall slender fans do not reserve a circle around the whole rock.
    static V wind_axes(V p) { return {.904f * p.x + .427f * p.z, p.y, 4.f * (.904f * p.z - .427f * p.x)}; }

    template<class Frame>
    bool exposed_in(Tri blade, float pad, Tri stone, Box area, bool raised, float floor,
                    const Frame &project, float burial) const {
        auto meet = [&](const Polygon &poly) {
            for (int j = 2; j < poly.n; ++j) {
                Tri face{project(poly.p[0]), project(poly.p[j - 1]), project(poly.p[j])};
                if (swept(blade, face, pad)) return true;
            }
            return false;
        };
        // Cut the obstacle at the actual ground. A buried pebble must not
        // open a gap in a meadow on the hill above it.
        if (raised) {
            Polygon poly(stone);
            poly.clip({0, 1, 0}, {0, floor + burial, 0}, 0);
            return meet(poly);
        }
        for (int j = max(0, land.row(area.lo.z)); j <= min(land.nz - 2, land.row(area.hi.z)); ++j)
            for (int i = max(0, land.col(area.lo.x)); i <= min(land.nx - 2, land.col(area.hi.x)); ++i)
                for (auto g : land.faces(i, j)) {
                    Polygon poly(stone);
                    if (!poly.inside(g.a, g.b, 0) || !poly.inside(g.b, g.c, 0) || !poly.inside(g.c, g.a, 0))
                        continue;
                    V up = (g.c - g.a).cross(g.b - g.a);
                    poly.clip(up, g.a, -burial * up.y);
                    if (meet(poly)) return true;
                }
        return false;
    }

    Contact test(const Tuft &t, const Fan &fan) {
        V p = t.p;
        float floor = land.height(p);
        bool raised = t.special && std::abs(p.y - floor) > 1;
        if (raised) floor = p.y + .03f;
        float scale = std::sqrt(t.axes.x.dot(t.axes.x));
        // The horizontal bound assumes the same upright uniform yaw used by
        // both providers. Reject a future change to tilted or skewed fans.
        if (scale < .001f || t.axes.x.y != 0 || t.axes.z.y != 0 || std::abs(t.axes.y.y - scale) > .0001f ||
            std::abs(t.axes.x.x - t.axes.z.z) > .0001f || std::abs(t.axes.x.z + t.axes.z.x) > .0001f ||
            t.axes.y.x != 0 || t.axes.y.z != 0)
            throw std::runtime_error("review meadow orientation");
        float r = fan.radius * scale + .005f;
        // On a steep slope the downhill blade base can be below the tuft origin
        // while still protruding above the ground. Include the whole model.
        Box extent{p - V{r, .02f - fan.bottom * scale, r}, p + V{r, fan.height * scale + .15f, r}};
        // A small fan entirely buried in a boulder has no nearby surface.
        if (inside({p.x, floor + .03f, p.z})) return ROOT;
        if (!index.visit(extent, [](const Obstacle &) { return true; })) return CLEAR;
        auto &idx = fan.mesh.indices;
        auto &uv = fan.mesh.uv;
        fan.bend(t, bent, reach);
        clipped.clear();
        clipped_reach.clear();
        for (size_t i = 0; i < idx.size(); i += 3) {
            // Clip in blade space. Silvergrass bristles have independent
            // UVs, so their bases are not treated as flexible leaf tips.
            V poly[4];
            float margin[4];
            int count = 0;
            float pad = 0;
            unsigned a = idx[i + 2];
            for (size_t j = i; j < i + 3; ++j) {
                unsigned b = idx[j];
                float u = fan.silver ? 0 : uv[a].u, v = fan.silver ? 0 : uv[b].u;
                if ((u < .75f) != (v < .75f)) {
                    float f = (.75f - u) / (v - u);
                    margin[count] = reach[a] + (reach[b] - reach[a]) * f;
                    pad = max(pad, margin[count]);
                    poly[count++] = bent[a] + (bent[b] - bent[a]) * f;
                }
                if (v < .75f) {
                    margin[count] = reach[b];
                    poly[count++] = bent[b];
                    pad = max(pad, reach[b]);
                }
                a = b;
            }
            // Include the cut at 75% even if the only original vertex
            // above ground is an exempt tip. Silvergrass keeps every point.
            if (!fan.silver && count >= 3) {
                clipped.insert(clipped.end(), poly, poly + count);
                clipped_reach.insert(clipped_reach.end(), margin, margin + count);
            }
            for (int j = 2; j < count; ++j) {
                Tri blade{poly[0], poly[j - 1], poly[j]};
                Box area = blade.box(pad * 1.14f);
                Tri sweep{wind_axes(blade.a), wind_axes(blade.b), wind_axes(blade.c)};
                bool wall = false;
                auto hit = [&](const Obstacle &f) {
                    wall = scene.stones[f.stone].key == "wall";
                    // On the hand-planted cap, resting on a walkable wall top is intentional.
                    if (t.special && wall && min(area.hi.y, f.box.hi.y) - p.y < .28f) {
                        V n = (f.face.b - f.face.a).cross(f.face.c - f.face.a);
                        if (n.y * n.y > .76f * .76f * n.dot(n)) return false;
                    }
                    return exposed_in(sweep, pad, f.face, area, raised, floor, wind_axes, .02f);
                };
                if (index.visit(area, hit)) return wall ? WALL : BLADE;
            }
        }
        const auto &points = fan.silver ? bent : clipped;
        const auto &sway = fan.silver ? reach : clipped_reach;
        return enclosed(extent, points, raised, floor, .02f, sway, true) ? BLADE : CLEAR;
    }
};

// Search only mask pixels which already supported ordinary meadow grass.
// This preserves path, water and habitat exclusions without a second copy
// of the game's image masks. Keep the original stream tile and seeding.
struct Sites {
    unsigned tile, pixels;
    float x0, z0;
    const Terrain &land;
    std::unordered_map<uint64_t, vector<V>> cells;
    unsigned width = 0, height = 0;
    vector<uint8_t> mask;
    Sites(Input &s, const Terrain &g)
        : tile(s.count()), pixels(s.count()), x0(s.get<float>()), z0(s.get<float>()), land(g) {
        if (pixels == 1) {
            width = s.count();
            height = s.count();
            if (!width || !height || uint64_t(width) * height > 50000000)
                throw std::runtime_error("invalid meadow mask");
            mask = s.list<uint8_t>(4 * width * height);
        }
        if (!tile || (pixels != 1 && pixels != 2) || s.file.peek() != EOF)
            throw std::runtime_error("invalid meadow grid");
    }
    int x(V p) const { return int(std::floor((p.x - x0) * pixels)); }
    int z(V p) const { return int(std::floor((p.z - z0) * pixels)); }
    static uint64_t key(int i, int j) { return uint64_t(uint32_t(i)) << 32 | uint32_t(j); }
    void reserve(V p) { cells[key(x(p), z(p))].push_back(p); }

    unsigned lane(V p) const {
        if (unsigned(x(p)) >= width || unsigned(z(p)) >= height)
            throw std::runtime_error("plant outside meadow mask");
        return mask[4 * (z(p) * width + x(p)) + 3];
    }

    bool plant(V p, V &q) const {
        if (std::floor(p.x / tile) != std::floor(q.x / tile) ||
            std::floor(p.z / tile) != std::floor(q.z / tile))
            return false;
        int i = x(q), j = z(q);
        if (!cells.count(key(i, j))) return false;
        // A cell may contain only shortened grass. Never carry a taller
        // clump or silvergrass deeper into the protected gully.
        if (pixels == 1 && lane(q) > .38f * 255 && lane(q) > lane(p)) return false;
        q.y = land.height(q);
        // Keep a gap both to existing clumps and to previously moved ones.
        for (int u = i - 1; u <= i + 1; ++u)
            for (int v = j - 1; v <= j + 1; ++v) {
                auto pos = cells.find(key(u, v));
                if (pos == cells.end()) continue;
                for (auto r : pos->second)
                    if (std::hypot(q.x - r.x, q.z - r.z) < .22f) return false;
            }
        if (pixels == 1) {
            float dx = land.height(q + V{.5f, 0, 0}) - land.height(q - V{.5f, 0, 0});
            float dz = land.height(q + V{0, 0, .5f}) - land.height(q - V{0, 0, .5f});
            float slope = std::hypot(dx, dz);
            if (slope > .81f) return false;
            q.y -= .035f + .06f * slope;
        } else {
            float slope =
                std::hypot(land.height(q + V{.24f, 0, 0}) - q.y, land.height(q + V{0, 0, .24f}) - q.y);
            if (slope > .315f) return false;
            q.y -= .028f + .19f * slope;
        }
        return true;
    }

    bool relocate(Tuft &t, const Fan &fan, Probe &probe) {
        V p = t.p;
        if (t.special) {
            // Never slide a ledge tuft sideways onto the valley heightfield.
            if (p.y - land.height(p) <= 1 || !probe.seat(t)) return false;
            if (probe.test(t, fan) == CLEAR) return true;
            // Shift across the roof only if the new point also has a support.
            for (float r : {.09f, .18f, .27f})
                for (int i = 0; i < 12; ++i) {
                    t.p = p + V{r * std::cos(.523599f * i), 0, r * std::sin(.523599f * i)};
                    if (probe.seat(t) && probe.test(t, fan) == CLEAR) return true;
                }
            return false;
        }
        float angle = std::atan2(t.axes.x.z, t.axes.x.x);
        for (float radius : {.16f, .29f, .46f, .68f, .92f}) {
            for (int i = 0; i < 10; ++i) {
                angle += .62831853f;
                t.p = p + V{std::cos(angle) * radius, 0, std::sin(angle) * radius};
                if (plant(p, t.p) && probe.test(t, fan) == CLEAR) {
                    reserve(t.p);
                    return true;
                }
            }
            angle += .31415927f;
        }
        return false;
    }
};

int fit(Scene &scene, const Terrain &land, Input &s) {
    vector<Tuft> tufts(s.count());
    if (tufts.empty()) throw std::runtime_error("missing meadow");
    for (size_t i = 0; i < tufts.size();) {
        auto slot = s.count(), special = s.count(), n = s.count();
        if (!n || n > tufts.size() - i) throw std::runtime_error("invalid grass batch");
        for (unsigned j = 0; j < n; ++j) {
            tufts[i++] = {s.get<V>(), s.get<Basis>(), slot, bool(special)};
        }
    }
    vector<Fan> fans;
    for (unsigned i = s.count(); i; --i)
        fans.emplace_back(s);
    Sites sites(s, land);
    Probe probe(scene, land);
    unsigned silver = 0, special = 0;
    for (auto &t : tufts) {
        silver += fans.at(t.model).silver;
        special += t.special;
        if (!t.special) sites.reserve(t.p);
    }
    std::cout << std::setprecision(10) << "COUNT " << tufts.size() << " " << silver << " " << special << "\n";
    for (auto &t : tufts) {
        const auto &fan = fans[t.model];
        Contact issue = probe.test(t, fan);
        if (issue == CLEAR) continue;
        V p = t.p;
        bool keep = sites.relocate(t, fan, probe);
        std::cout << (issue == ROOT   ? "root"
                      : issue == WALL ? "wall"
                                      : "body")
                  << " " << (fan.silver ? "silver" : "grass") << " " << int(t.special) << " " << p.x << " "
                  << p.y << " " << p.z;
        if (keep) std::cout << " " << t.p.x << " " << t.p.y << " " << t.p.z;
        std::cout << "\n";
    }
    return 0;
}
} // namespace meadow
