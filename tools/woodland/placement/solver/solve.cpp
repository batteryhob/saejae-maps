// Build-time placement fitter. No native library or per-frame mesh queries in game.
#include "geometry.hpp"
#include <iomanip>
#include <iostream>
#include <numeric>
#include <set>

struct Color {
    float r, g, b, a;
};
struct UV {
    float u, v;
};
struct Surface {
    string shader;
    vector<V> verts;
    vector<unsigned> indices;
    vector<Color> colors;
    vector<UV> uv;
    bool crown = false;
};
using Asset = vector<Surface>;
struct Instance {
    string key;
    unsigned mesh, flags;
    V pos;
    Basis basis;
    Color data;
    bool stone() const { return flags & 1; }
    bool ledge() const { return flags & 2; }
    bool fixed() const { return flags & 4; }
    // Rim stones are placed against the cap, outside the mutable ledger.
    bool protected_stone() const { return fixed() || ledge(); }
};
using Coord = std::pair<float, float>;
using Stand = vector<Instance>;

float smooth(float a, float b, float v) {
    float x = std::clamp((v - a) / (b - a), 0.f, 1.f);
    return x * x * (3 - 2 * x);
}

// Mirrors silhouette.gdshaderinc, the two bent crown families.
V deform(V p, Color tag) {
    if (tag.a >= .10f && tag.a <= .85f && p.y > .9f) {
        float h = p.y - .9f, a = smooth(.9f, 5.2f, p.y), turn = a * (1 - a);
        if (tag.a < .42f) {
            p.x = p.x * (1 - .185f * a) + .088f * h + 1.14f * turn;
            p.z = p.z * (1 - .116f * a) - .083f * h;
            p.y += .099f * h * a;
        } else {
            p.x = p.x * (1 + .118f * a) - .132f * h;
            p.z = p.z * (1 + .039f * a) + .92f * turn;
            p.y -= .128f * h * a;
        }
    }
    return p;
}

// The widest circle inside a closed outline, seen from above.
struct Ring {
    V at{0, 0, 0};
    float r = 0;
};
Ring inner(const vector<std::array<V, 2>> &outline) {
    Ring best;
    V c{0, 0, 0};
    for (auto &[a, b] : outline)
        c = c + (a + b) * (.5f / outline.size());
    for (float step = .1f; step > .0005f; step *= .94f) { // back away from the nearest side
        V away{0, 0, 0};
        float near = 1e8f;
        for (auto &[a, b] : outline) {
            V side = b - a, from = c - a;
            V gap = from - side * std::clamp(from.dot(side) / max(side.dot(side), 1e-12f), 0.f, 1.f);
            float far = std::sqrt(gap.dot(gap));
            if (far < near) near = far, away = gap;
        }
        if (near > best.r) best = {c, near};
        c = c + away * (step / max(near, 1e-6f));
    }
    return best;
}

// The game lays the ridges of the foot along the ground and under loose stones
// (rooting.gdshaderinc). Only the stem and its boughs need room. Foot and stem are one
// skin (trees/flare.py): rows of equal length climb from the widest open hem under the
// ground to a ring of the stem, which has fewer points. The ridges are drawn in to the
// plain stem between them, which runs from the circle between the valleys on the ground
// to the farthest point of that ring. A second stem in the same foot is a skin of its own
// and keeps its full shape.
void draw_in(Surface &wood) {
    constexpr float soil = .10f, top = 1.4f; // ROOT_SOIL, and ROOT_TOP where the ground lets go
    constexpr float under = -.1f;            // a skin that reaches lower ends in the ground
    std::map<std::array<float, 3>, unsigned> spots;
    auto spot = [&](unsigned i) {
        V v = wood.verts[i];
        return spots.emplace(std::array<float, 3>{v.x, v.y, v.z}, i).first->second;
    };
    auto flat = [&](unsigned i) { return V{wood.verts[i].x, 0, wood.verts[i].z}; };
    std::map<unsigned, std::map<unsigned, int>> beside; // neighbour, and the faces on that edge
    for (auto t = wood.indices.begin(); t != wood.indices.end(); t += 3) {
        if (min({wood.verts[t[0]].y, wood.verts[t[1]].y, wood.verts[t[2]].y}) >= top) continue;
        for (int k = 0; k < 3; ++k) {
            unsigned i = spot(t[k]), j = spot(t[(k + 1) % 3]);
            ++beside[i][j], ++beside[j][i];
        }
    }
    vector<std::set<unsigned>> rows(1);
    std::set<unsigned> seen;
    float widest = 0;
    for (auto &[start, _] : beside) {
        if (wood.verts[start].y > under || seen.count(start)) continue;
        std::set<unsigned> hem; // of the skin that starts here
        float high = under;
        Box box;
        for (vector<unsigned> todo{start}; !todo.empty();) {
            unsigned i = todo.back();
            todo.pop_back();
            if (!seen.insert(i).second) continue;
            high = max(high, wood.verts[i].y);
            for (auto &[j, faces] : beside[i]) {
                todo.push_back(j);
                if (faces == 1 && max(wood.verts[i].y, wood.verts[j].y) < under) hem.insert(i), box.add(flat(i));
            }
        }
        if (high < top) throw std::runtime_error("a root apart from the stem");
        float width = hem.empty() ? 0 : std::hypot(box.hi.x - box.lo.x, box.hi.z - box.lo.z);
        if (width > widest) rows[0] = hem, widest = width;
    }
    std::set<unsigned> rest = rows[0]; // open points the first loop does not reach
    for (vector<unsigned> todo(rest.begin(), rest.empty() ? rest.end() : std::next(rest.begin())); !todo.empty();) {
        unsigned i = todo.back();
        todo.pop_back();
        if (!rest.erase(i)) continue;
        for (auto &[j, faces] : beside[i])
            if (faces == 1) todo.push_back(j);
    }
    if (rows[0].empty() || !rest.empty()) throw std::runtime_error("a foot without a single open hem");
    seen = rows[0];
    while (rows.back().size() == rows[0].size()) {
        std::set<unsigned> next;
        bool low = true;
        for (unsigned i : rows.back())
            for (auto &[j, _] : beside[i])
                if (!seen.count(j)) next.insert(j), low &= wood.verts[j].y < top;
        if (next.empty() || !low) throw std::runtime_error("no flared foot under a tree");
        seen.insert(next.begin(), next.end());
        rows.push_back(next);
    }
    auto height = [&](const std::set<unsigned> &row) {
        float sum = 0;
        for (unsigned i : row)
            sum += wood.verts[i].y;
        return sum / row.size();
    };
    auto circle = [&](const std::set<unsigned> &row) {
        vector<std::array<V, 2>> outline;
        for (unsigned i : row)
            for (auto &[j, _] : beside[i])
                if (row.count(j)) outline.push_back({flat(i), flat(j)});
        return inner(outline);
    };
    auto ring = rows.back();
    rows.pop_back();
    if (height(ring) < soil) throw std::runtime_error("no flared foot under a tree");
    Ring neck = circle(ring), foot = circle(*std::min_element(rows.begin(), rows.end(), [&](auto &a, auto &b) {
        return std::abs(height(a) - soil) < std::abs(height(b) - soil);
    }));
    auto far = [&](unsigned i, V from) { return std::sqrt((flat(i) - from).dot(flat(i) - from)); };
    for (unsigned i : ring)
        neck.r = max(neck.r, far(i, neck.at));
    std::map<unsigned, V> moved;
    for (auto &row : rows)
        for (unsigned i : row) {
            float y = wood.verts[i].y, t = std::clamp((y - soil) / (height(ring) - soil), 0.f, 1.f);
            V c = foot.at + (neck.at - foot.at) * t;
            float girth = max(neck.r, foot.r + (neck.r - foot.r) * t);
            V v = c + (flat(i) - c) * min(1.f, girth / max(far(i, c), 1e-6f));
            moved[i] = {v.x, y, v.z};
        }
    for (V &v : wood.verts)
        if (auto at = spots.find({v.x, v.y, v.z}); at != spots.end() && moved.count(at->second))
            v = moved[at->second];
}

struct Patch {
    vector<V> points;
    const vector<unsigned> *indices;
    float wind = 0;
};
struct Obstacle {
    Tri face;
    Box box;
    int stone;
};
struct Scene {
    vector<Asset> meshes;
    std::map<Coord, Stand> trees;
    vector<Instance> stones;
    vector<Obstacle> faces;
    std::map<std::pair<int, int>, vector<int>> bins;
    int representations = 0;
    static int bin(float x) { return int(std::floor(x / 8.f)); }
    void read_assets(Input &s) {
        meshes.resize(s.count());
        for (auto &mesh : meshes) {
            bool stone = s.count();
            mesh.resize(s.count());
            if (mesh.empty()) throw std::runtime_error("empty mesh");
            for (auto &surf : mesh) {
                surf.shader = s.text();
                surf.verts = s.list<V>(s.count());
                surf.indices = s.list<unsigned>(s.count());
                if (surf.indices.empty()) {
                    surf.indices.resize(surf.verts.size());
                    std::iota(surf.indices.begin(), surf.indices.end(), 0);
                }
                if (surf.indices.size() % 3 || surf.indices.empty() ||
                    *std::max_element(surf.indices.begin(), surf.indices.end()) >= surf.verts.size())
                    throw std::runtime_error("invalid mesh");
                // Colour attributes are present only for the tree meshes.
                string name = surf.shader.substr(surf.shader.rfind('/') + 1);
                surf.crown =
                    name == "leaves.gdshader" || name == "grove.gdshader" || name == "birch.gdshader";
                if (!stone) {
                    if (!surf.crown && name != "wood.gdshader" && name != "weathered.gdshader" &&
                        name != "birch_bark.gdshader")
                        throw std::runtime_error("unknown tree material " + surf.shader);
                    surf.colors = s.list<Color>(surf.verts.size());
                    if (surf.shader.find("/snow/leaves.gdshader") != string::npos)
                        surf.uv = s.list<UV>(surf.verts.size());
                    if (!surf.crown) draw_in(surf);
                }
            }
        }
    }
    void read_instances(Input &s) {
        unsigned count = s.count();
        for (unsigned i = 0; i < count; ++i) {
            Instance r{s.text(), s.count(), s.count(), s.get<V>(), s.get<Basis>(), s.get<Color>()};
            if (r.stone())
                stones.push_back(r);
            else {
                for (auto &m : meshes.at(r.mesh))
                    if (m.colors.empty()) throw std::runtime_error("unsupported tree shader: " + m.shader);
                trees[{r.pos.x, r.pos.z}].push_back(r);
                ++representations;
            }
        }
        if (trees.empty() || stones.empty() || s.file.peek() != EOF)
            throw std::runtime_error("incomplete survey");
    }
    void index_stones(bool grid = true) {
        for (int i = 0; i < int(stones.size()); ++i) {
            auto &r = stones[i];
            if (!grid && r.key == "horizon") continue;
            for (auto &m : meshes.at(r.mesh)) {
                auto p = [&](size_t k) { return r.pos + r.basis * m.verts[m.indices[k]]; };
                for (size_t j = 0; j < m.indices.size(); j += 3) {
                    Tri t{p(j), p(j + 1), p(j + 2)};
                    Box b = t.box();
                    if (grid)
                        for (int z = bin(b.lo.z); z <= bin(b.hi.z); ++z)
                            for (int x = bin(b.lo.x); x <= bin(b.hi.x); ++x)
                                bins[{x, z}].push_back(faces.size());
                    faces.push_back({t, b, i});
                }
            }
        }
    }
    vector<Patch> shape(const Stand &stand) const {
        vector<Patch> patches;
        for (auto &r : stand)
            for (auto &s : meshes.at(r.mesh)) {
                Patch part{{}, &s.indices};
                part.points.reserve(s.verts.size());
                for (size_t i = 0; i < s.verts.size(); ++i) {
                    Color c = s.colors[i];
                    V v = deform(s.verts[i], r.data);
                    if (!s.uv.empty() && c.a > .23f && c.a < .41f) {
                        v.x -= 5.9f * (s.uv[i].u - .113f);
                        v.z -= 5.9f * (s.uv[i].v - .125f);
                        v.y -= .157f * c.b;
                    }
                    if (s.crown) {
                        if (r.key.find("willow_") == 0) v.y += .90f * (1 - smooth(0.f, 2.4f, v.y));
                        float reach = (.032f + .007f * v.y) * c.b;
                        if (r.key.find("willow_") == 0 && c.a < .5f) reach = max(reach, .194f * c.b * c.b);
                        // Horizontal radius of the two-axis gust, bounded at any time.
                        part.wind = max(part.wind, 1.51f * reach * (s.uv.empty() ? 1.f : .44f));
                    }
                    part.points.push_back(r.basis * v);
                }
                part.wind *= max(std::hypot(r.basis.x.x, r.basis.x.z), std::hypot(r.basis.z.x, r.basis.z.z));
                patches.push_back(std::move(part));
            }
        return patches;
    }
};

#include "meadow.hpp"
#include "flora.hpp"

constexpr float collar = .45f; // root contact is intentional, high stem contact is not
constexpr float clearance = .003f;
enum Risk { SLOPE = 1, FIXED = 2, LOOSE = 4, CROWN = 8 };
struct Probe {
    const Scene &scene;
    const Terrain &land;
    V pos;
    float foot;
    bool crest;
    vector<Patch> parts;
    Probe(const Scene &s, const Terrain &g, const Stand &models)
        : scene(s), land(g), pos(models[0].pos), foot(models[0].ledge() ? pos.y + .09f : g.height(pos)),
          crest(models[0].ledge()), parts(s.shape(models)) {}

    // Select individual triangles by their full extent, never by centre distance.
    vector<const Obstacle *> nearby(Box b, bool fixed) const {
        std::set<int> ids;
        for (int z = Scene::bin(b.lo.z); z <= Scene::bin(b.hi.z); ++z)
            for (int x = Scene::bin(b.lo.x); x <= Scene::bin(b.hi.x); ++x) {
                auto bucket = scene.bins.find({x, z});
                if (bucket == scene.bins.end()) continue;
                for (int id : bucket->second) {
                    auto &o = scene.faces[id];
                    if (o.box.meets(b) && scene.stones[o.stone].protected_stone() == fixed) ids.insert(id);
                }
            }
        vector<const Obstacle *> found;
        for (auto id : ids)
            found.push_back(&scene.faces[id]);
        return found;
    }

    // Reject a bad proposal as soon as possible. Separate decoration from
    // permanent level geometry so it never forces a landmark to move.
    int inspect(Basis fit, bool fixed, std::set<int> *hits = nullptr) const {
        int result = 0;
        vector<V> verts;
        for (auto &m : parts) {
            float wind = m.wind * std::hypot(fit.x.x, fit.x.z);
            bool leaves = wind > 0;
            float limit = foot + collar;
            if (leaves) limit = -1e6f;
            Box bounds;
            verts.clear();
            for (auto local : m.points) {
                V v = pos + fit * local;
                if (fixed && !hits && v.y >= limit && v.y <= land.height(v) + clearance &&
                    land.col(v.x) >= 0 && land.row(v.z) >= 0 && land.col(v.x) < land.nx - 1 &&
                    land.row(v.z) < land.nz - 1)
                    return SLOPE;
                verts.push_back(v);
                bounds.add(v);
            }
            V pad{wind, 0, wind};
            auto near = nearby({bounds.lo - pad, bounds.hi + pad}, fixed);
            if (!fixed && near.empty()) continue;
            float highest = -1e6f;
            if (fixed) {
                for (int j = max(0, land.row(bounds.lo.z - wind));
                     j <= min(land.nz - 2, land.row(bounds.hi.z + wind)); ++j)
                    for (int i = max(0, land.col(bounds.lo.x - wind));
                         i <= min(land.nx - 2, land.col(bounds.hi.x + wind)); ++i)
                        highest = max(highest, land.peak(i, j) + clearance);
                if (near.empty() && highest < max(bounds.lo.y, limit)) continue;
            }
            auto &ids = *m.indices;
            for (size_t i = 0; i < ids.size(); i += 3) {
                Tri t{verts[ids[i]], verts[ids[i + 1]], verts[ids[i + 2]]};
                Box box = t.box(wind);
                if (fixed && highest >= max(limit, box.lo.y) && box.hi.y >= limit &&
                    land.hits(t, box, limit, wind)) {
                    result |= SLOPE | (leaves ? CROWN : 0);
                    if (!hits) return result;
                }
                for (auto obstacle : near) {
                    if (!box.meets(obstacle->box)) continue;
                    int id = obstacle->stone;
                    const auto &rock = scene.stones[id];
                    auto visible = [&](V p) {
                        // Planted roots meet the supporting wall cap or the
                        // continuation of the terrain grid at the outer seam.
                        if (rock.key == "horizon") return p.y >= foot + collar;
                        if (rock.key == "wall" && crest && p.y <= foot + .16f) return false;
                        if (rock.key == "wall" && std::abs(p.y - foot) < .16f) {
                            auto f = obstacle->face;
                            V n = (f.b - f.a).cross(f.c - f.a);
                            if (n.y * n.y > .5f * n.dot(n)) return false;
                        }
                        return p.y > land.height(p) + .0001f;
                    };
                    // A leaf card's swept bounds include the transparent corners.
                    if (leaves ? swept(t, obstacle->face, wind)
                               : edges(t, obstacle->face, visible) || edges(obstacle->face, t, visible)) {
                        result |= (fixed ? FIXED : LOOSE) | (leaves ? CROWN : 0);
                        if (!hits) return result;
                        hits->insert(id);
                    }
                }
            }
        }
        return result;
    }
    float rock_fit(int id, Basis fit) const {
        const auto &r = scene.stones[id];
        // Reduce only the obstructing fragment, preserving its original
        // contact depth. An occupied centre cannot support a smaller stone.
        if (std::hypot(r.pos.x - pos.x, r.pos.z - pos.z) < .38f) return 0;
        for (float size : {.90f, .78f, .66f, .55f, .45f}) {
            bool blocked = false;
            Box b;
            vector<Tri> rock;
            for (auto &s : scene.meshes[r.mesh]) {
                auto p = [&](size_t k) { return r.pos + r.basis * (s.verts[s.indices[k]] * size); };
                for (size_t k = 0; k < s.indices.size(); k += 3) {
                    rock.push_back({p(k), p(k + 1), p(k + 2)});
                    auto box = rock.back().box();
                    b.add(box.lo);
                    b.add(box.hi);
                }
            }
            for (auto &m : parts) {
                auto &idx = *m.indices;
                for (size_t k = 0; k < idx.size(); k += 3) {
                    auto p = [&](size_t j) { return pos + fit * m.points[idx[k + j]]; };
                    Tri t{p(0), p(1), p(2)};
                    Box box = t.box(m.wind);
                    if (!box.meets(b)) continue;
                    for (auto face : rock) {
                        if (face.box().meets(box) && swept(t, face, max(.025f, m.wind))) {
                            blocked = true;
                            break;
                        }
                    }
                    if (blocked) break;
                }
                if (blocked) break;
            }
            if (!blocked) return size;
        }
        return 0;
    }
    V downhill() const {
        V dir{0, 0, 0};
        for (float d : {1.f, 2.f, 4.f}) {
            float x = land.height(pos - V{d, 0, 0}) - land.height(pos + V{d, 0, 0});
            float z = land.height(pos - V{0, 0, d}) - land.height(pos + V{0, 0, d});
            dir = dir + V{x, 0, z} * (1 / d);
        }
        return dir * (1.f / max(.01f, std::hypot(dir.x, dir.z)));
    }
    bool solve(Basis &fit) const {
        V down = downhill();
        for (auto option : std::array<Coord, 9>{{{1, 0},
                                                 {1, .14f},
                                                 {.9f, .19f},
                                                 {.8f, .23f},
                                                 {.7f, .28f},
                                                 {.60f, .32f},
                                                 {.5f, .32f},
                                                 {.42f, .34f},
                                                 {.35f, .34f}}}) {
            for (int n : {0, 1, -1, 2, -2, 3, -3, 4, -4, 5, -5, 6}) {
                float angle = n * .5235987756f;
                float c = std::cos(angle) * option.first, s = std::sin(angle) * option.first;
                V tip = down * option.second;
                Basis test{{c, 0, s}, {tip.x, 1, tip.z}, {-s, 0, c}};
                if (!inspect(test, true)) {
                    fit = test;
                    return true;
                }
            }
        }
        return false;
    }
};

int main(int argc, char **argv) try {
    if (argc != 2 && argc != 3 && !(argc == 5 && string(argv[2]) == "--flora")) return 2;
    Input data(argv[1]);
    Scene scene;
    scene.read_assets(data);
    Terrain ground(data);
    scene.read_instances(data);
    if (argc == 5) {
        Input plants(argv[3]);
        scene.index_stones(false);
        return flora::fit(scene, ground, plants, argv[4]);
    }
    if (argc == 3) {
        Input grass(argv[2]);
        scene.index_stones(false);
        return meadow::fit(scene, ground, grass);
    }
    scene.index_stones();
    int locked = 0;
    for (auto &s : scene.stones)
        if (s.fixed()) ++locked;
    std::cout << std::setprecision(10) << "COUNT " << scene.trees.size() << " " << scene.representations
              << " " << scene.stones.size() - locked << " " << locked << std::endl;
    for (auto &entry : scene.trees) {
        auto &models = entry.second;
        Probe test(scene, ground, models);
        std::set<int> hits;
        int original = test.inspect(identity, true, &hits);
        original |= test.inspect(identity, false, &hits);
        if (!original) continue;
        Basis fit = identity;
        bool ok = true;
        if (original & (SLOPE | FIXED)) ok = !models[0].fixed() && test.solve(fit);
        hits.clear();
        test.inspect(fit, false, &hits);
        std::cout << "TREE " << test.pos.x << " " << test.pos.z << " " << models[0].key << " " << original
                  << " " << ok << " " << fit.x.x << " " << fit.x.z << " " << fit.y.x << " " << fit.y.z
                  << "\n";
        for (int id : hits) {
            const auto &r = scene.stones[id];
            std::cout << "STONE " << r.pos.x << " " << r.pos.z << " " << r.key << " "
                      << test.rock_fit(id, fit) << "\n";
        }
    }
} catch (const std::exception &error) {
    std::cerr << "Clearance: " << error.what() << "\n";
    return 1;
}
