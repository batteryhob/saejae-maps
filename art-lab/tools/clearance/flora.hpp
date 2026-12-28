// Whole-plant clearance for the understory. Near and mid meshes share one
// decision per root. There is no flexible-tip exception for leaves or flowers.
#pragma once
#include <tuple>

namespace flora {
using namespace meadow;
using Point = std::tuple<float, float, float>;
struct Plant {
    Tuft tuft;
    int mid = -1;
};
struct Model {
    string kind;
    bool gold;
    vector<Fan> parts;
    explicit Model(Input &s) {
        string key = s.text();
        kind = key.substr(0, key.find('_'));
        gold = kind == "azalea" && key.back() == '1';
        unsigned n = s.count();
        if (n != (kind == "berry" ? 2u : 1u)) throw std::runtime_error("review surfaces of " + key);
        for (unsigned i = 0; i < n; ++i) parts.emplace_back(s, kind);
    }
};
float length(V a) {
    return std::sqrt(a.dot(a));
}
V unit(V a) {
    return a * (1.f / length(a));
}

struct Check {
    Probe probe;
    const vector<Model> &models;
    vector<Box> solids;
    Check(Scene &s, const Terrain &g, const vector<Model> &m)
        : probe(s, g), models(m), solids(s.stones.size()) {
        for (auto &f : s.faces) {
            solids[f.stone].add(f.box.lo);
            solids[f.stone].add(f.box.hi);
        }
    }

    Contact surface(const Tuft &t, const Model &model, const Fan &fan, bool raised, float floor) {
        V o = t.p;
        auto b = t.axes;
        float scale = length(b.x);
        bool tilted = b.x.y != 0 || b.z.y != 0;
        float extent = std::hypot(fan.radius, max(fan.height, -fan.bottom)) * scale + .005f;
        V r{extent, extent, extent};
        // Find closed components near the whole clump, ignoring the horizon.
        // The centre has already been tested, so a completely distant surface
        // cannot separate any two vertices in this sphere.
        Box zone{o - r, o + r};
        if (!probe.index.visit(zone, [](const Obstacle &) { return true; })) return CLEAR;
        // A fern on a slope sways in its own plane, including world Y.
        // Rotate both triangles into that frame AFTER clipping against terrain.
        auto local = [&](V p) {
            V d = p - o;
            return V{d.dot(b.x), d.dot(b.y), d.dot(b.z)} * (1.f / scale);
        };
        bool reed = model.kind == "reed", berry = model.kind == "berry";
        auto &v = probe.bent;
        auto &pad = probe.reach;
        if (reed || berry) {
            v.resize(fan.mesh.verts.size());
            pad.resize(v.size());
            for (size_t i = 0; i < v.size(); ++i) {
                V p = fan.mesh.verts[i];
                float h = max(0.f, p.y);
                v[i] = o + b * p;
                // reed.gdshader and the berry twig/fruit material (parts 2,3).
                float wave = reed ? .068f * h * h * 1.39f : .018f * h * 1.35f;
                pad[i] = std::abs(fan.wind) * scale * wave + .0002f;
            }
        } else {
            fan.bend(t, v, pad);
            // Bound the vector sum of both independent wind components.
            // Projecting onto a tilted fan cannot increase the vector length.
            for (float &d : pad) d *= 1.04f;
        }
        auto &idx = fan.mesh.indices;
        for (size_t i = 0; i < idx.size(); i += 3) {
            auto a = idx[i], c = idx[i + 1], d = idx[i + 2];
            float reach = max(pad[a], max(pad[c], pad[d]));
            Tri triangle{v[a], v[c], v[d]};
            Box area = triangle.box(1.42f * reach);
            if (tilted) {
                float dy = reach * (std::abs(b.x.y) + std::abs(b.z.y)) / scale;
                area.lo.y -= dy;
                area.hi.y += dy;
            }
            Tri moving{local(v[a]), local(v[c]), local(v[d])};
            bool wall = false;
            auto hit = [&](const Obstacle &f) {
                wall = probe.scene.stones[f.stone].key == "wall";
                if (t.special && !berry && wall && min(area.hi.y, f.box.hi.y) - o.y < .28f) {
                    V n = (f.face.b - f.face.a).cross(f.face.c - f.face.a);
                    if (n.y * n.y > .76f * .76f * n.dot(n)) return false; // walkable cap
                }
                return probe.exposed_in(moving, reach, f.face, area, raised, floor, local, .005f);
            };
            if (probe.index.visit(area, hit)) return wall ? WALL : BLADE;
        }
        // A separate frond can be wholly enclosed while the root is outside.
        // With the swept surface test clear, an enclosed vertex can only
        // change sides underground. Include the wind margin near the soil.
        Box plant;
        for (V point : v) plant.add(point);
        vector<int> nearby;
        probe.index.visit(zone, [&](const Obstacle &f) {
            if (probe.scene.stones[f.stone].key != "wall" && solids[f.stone].meets(plant) &&
                std::find(nearby.begin(), nearby.end(), f.stone) == nearby.end())
                nearby.push_back(f.stone);
            return false;
        });
        if (!nearby.empty()) {
            for (size_t i = 0; i < v.size(); ++i) {
                V q = v[i];
                float soil = raised ? floor : probe.land.height(q);
                if (q.y + 2.f * pad[i] < soil + .005f) continue;
                for (int id : nearby) {
                    if (!solids[id].meets({q, q})) continue;
                    if (probe.inside(q)) return BLADE;
                    break;
                }
            }
        }
        return CLEAR;
    }

    Contact test(const Plant &plant) {
        const auto &t = plant.tuft;
        V p = t.p;
        float floor = probe.land.height(p);
        bool raised = t.special && models[t.model].kind != "berry" && std::abs(p.y - floor) > 1;
        if (raised) floor = p.y + .03f;
        if (probe.inside({p.x, floor + .03f, p.z})) return ROOT;
        for (int id : {int(t.model), plant.mid}) {
            if (id < 0) continue;
            const auto &model = models.at(id);
            for (auto &fan : model.parts) {
                Contact issue = surface(t, model, fan, raised, floor);
                if (issue != CLEAR) return issue;
            }
        }
        return CLEAR;
    }
};

bool groundcover(const string &kind) {
    return kind == "clubmat" || kind == "rockfern";
}

// Shift locally, with the original habitat, access and water masks. Keep
// stalks on their own tile so loading neighbouring tiles cannot duplicate one.
struct Habitat {
    const Terrain &land;
    const string region;
    int tile, pixels, width, height;
    float x0, z0;
    vector<uint8_t> mask, eco;
    std::unordered_map<uint64_t, vector<V>> occupied;
    Habitat(Input &s, const Terrain &g, const string &id) : land(g), region(id) {
        tile = s.count();
        pixels = s.count();
        x0 = s.get<float>();
        z0 = s.get<float>();
        width = s.count();
        height = s.count();
        if (!tile || (pixels != 1 && pixels != 2) || !width || !height || uint64_t(width) * height > 50000000)
            throw std::runtime_error("invalid flora mask");
        mask = s.list<uint8_t>(4 * width * height);
        if (pixels == 2) eco = s.list<uint8_t>(mask.size());
        if (s.file.peek() != EOF) throw std::runtime_error("unexpected flora data");
    }
    void reserve(V p) { occupied[Sites::key(std::floor(p.x), std::floor(p.z))].push_back(p); }
    bool gap(V original, V q, float radius) const {
        int i = std::floor(q.x), j = std::floor(q.z);
        for (int u = i - 1; u <= i + 1; ++u)
            for (int v = j - 1; v <= j + 1; ++v) {
                auto p = occupied.find(Sites::key(u, v));
                if (p == occupied.end()) continue;
                for (auto r : p->second) {
                    if (r.x == original.x && r.y == original.y && r.z == original.z) continue;
                    if (std::abs(q.y - r.y) < .85f && std::hypot(q.x - r.x, q.z - r.z) < radius) return false;
                }
            }
        return true;
    }
    int cell(V p) const {
        int i = std::floor((p.x - x0) * pixels), j = std::floor((p.z - z0) * pixels);
        if (i < 0 || j < 0 || i >= width || j >= height) return -1;
        return 4 * (i + width * j);
    }
    // Mirror grove.gd::_spring_herb, including the uphill shelter samples.
    // Test whether this species can grow here, without redrawing the RNG.
    bool grove(V q, V normal, float slope, const string &kind) const {
        float x = q.x, z = q.z;
        float sweep = sin(.96 * x - .52 * z) + .68 * sin(.97 * z + .464 * x) + .4 * sin(2.4 * x);
        if (region == "c") return kind == "azalea" && sweep > .91f;
        V key = unit({-.386f, 0, .559f});
        float rise = -normal.dot(key);
        for (float d : {4.f, 10.f}) {
            V p = q + key * d;
            if (cell(p) >= 0) rise = max(rise, (land.height(p) - q.y) / d);
        }
        float shade = smooth(.10f, .92f, rise);
        float patch = sin(.45 * x + .24 * z) + .77 * sin(.75 * z - .27 * x);
        if (region == "e") {
            if (kind == "fern" || kind == "clubmat") return shade > .36f && sweep > -.46f;
            return patch > -.28f && sweep > .04f && (shade <= .36f || (kind == "flower" && slope >= .24f));
        }
        if (kind == "fern") return shade >= .65f && sweep > -.21f;
        if (shade >= .65f) return false;
        return kind == "yellow" ? patch < -.32f && sweep > -.12f : patch > .29f && sweep > -.21f;
    }

    // D uses a half-metre habitat raster plus the patch and light bands of
    // field.gd::tile. Keep shade ferns, rock rosettes and stream reeds distinct.
    bool gorge(V q, int k, float path, float water, const string &kind) const {
        float x = q.x, z = q.z;
        float shade = 1.f - smooth(1.f, 4.7f, eco[k] * 9.f / 255);
        float light = mask[k + 2] / 255.f * (1 - .77f * shade);
        float band = sin(.76 * x - .39 * z) + .72 * cos(1.15 * z + .52 * x) + .34 * sin(2.27 * x + .97 * z);
        float cluster = .65f * eco[k + 2] / 255.f + .35f * smooth(-1.04f, 1.13f, band);
        float patch = sin(.91 * x + .54 * z) + .79 * sin(.63 * z - .19 * x) + .31 * cos(band * 2);
        float outcrop = eco[k + 3] * (3.2f / 255);
        bool low = patch > -.31f && outcrop > .36f && outcrop < 1.12f && water > .47f;
        if (groundcover(kind)) return low && ((light < .37f || water < 2.1f) == (kind == "clubmat"));
        if (kind == "reed") return water < 1.6f && band > -.45f;
        if (water < .46f) return false;
        bool fern = (water < 4.2f || light < .35f) && cluster > .36f;
        if (kind == "fern") return !low && fern;
        if (kind == "azalea")
            return !low && !fern && path > 1.94f && water > 1.36f && eco[k + 2] > .35f * 255 && band > .51f;
        if (kind == "flower" || kind == "yellow")
            return band > .69f && light > .34f && cluster > .45f &&
                   ((eco[k + 2] > .642f * 255) == (kind == "yellow"));
        throw std::runtime_error("review unregistered seasonal habitat " + kind);
    }

    bool place(const Tuft &src, Tuft &target, const Model &model) const {
        const string &kind = model.kind;
        V p = src.p;
        V &q = target.p;
        bool berry = kind == "berry";
        int span = berry ? 38 : tile;
        if (std::floor(p.x / span) != std::floor(q.x / span) ||
            std::floor(p.z / span) != std::floor(q.z / span))
            return false;
        int k = cell(q), from = cell(p);
        if (k < 0 || from < 0) return false;
        q.y = land.height(q);
        auto normal = [&](float d) {
            return V{land.height(q - V{d, 0, 0}) - land.height(q + V{d, 0, 0}), 2 * d,
                     land.height(q - V{0, 0, d}) - land.height(q + V{0, 0, d})};
        };
        bool low = groundcover(kind);
        if (pixels == 1) {
            V n = normal(.5f);
            float slope = std::hypot(n.x, n.z);
            if (mask[k + 2] > 127 || mask[k + 3] > (berry ? .60f : .38f) * 255) return false;
            if (berry) {
                if (slope >= .58f || mask[k] > .39f * 255) return false;
                q.y -= .04f * length(src.axes.y);
            } else {
                if (q.x < x0 + .6f || q.z < z0 + .6f || q.x >= x0 + width - .6f || q.z >= z0 + height - .6f)
                    return false;
                // Keep the new root off the path. Do not trade deep shade for
                // a sunny opening or carry spring flowers into the dry lane.
                if (mask[k] > (region == "c" ? .57f : .25f) * 255 || slope > .81f || (low && slope >= .24f))
                    return false;
                if (!grove(q, n, slope, kind)) return false;
                q.y -= .035f + .06f * slope;
            }
        } else {
            float path = (1.f - mask[k] / 255.f) * 4.5f, water = (.5f - mask[k + 1] / 255.f) * 20.f;
            float m = std::hypot(land.height(q + V{.24f, 0, 0}) - q.y, land.height(q + V{0, 0, .24f}) - q.y);
            if (m > (low ? .241f : .315f) || path < 1.33f || water < .08f || eco[k + 1] < 128 ||
                eco[k + 3] < .069f * 255)
                return false;
            if (model.gold && eco[k + 2] < .69f * 255) return false;
            if (!gorge(q, k, path, water, kind)) return false;
            q.y -= .028f + .19f * m;
        }
        if (low) {
            q.y = land.height(q) - (kind == "clubmat" ? .005f : .01f);
            // Shortest rotation between the two support normals. Transport
            // the entire basis together to preserve the original yaw and scale.
            V u = unit(src.axes.y), v = unit(normal(pixels == 1 ? .5f : .15f)), w = u.cross(v);
            auto turn = [&](V x) { return x + w.cross(x) + w.cross(w.cross(x)) * (1.f / (1.f + u.dot(v))); };
            target.axes = {turn(src.axes.x), turn(src.axes.y), turn(src.axes.z)};
        }
        return gap(p, q, berry || kind == "azalea" ? .37f : .19f);
    }

    bool replant(Plant &p, Check &check) {
        auto src = p.tuft;
        auto &kind = check.models[src.model].kind;
        bool special = src.special && kind != "berry";
        bool roof = special && src.p.y - land.height(src.p) > 1;
        if (roof && check.probe.seat(p.tuft) && check.test(p) == CLEAR) return true;
        // A raised ledge must never fall back to the valley heightfield.
        if (special && !roof) return false;
        float angle = std::atan2(src.axes.x.z, src.axes.x.x);
        for (float radius : {.12f, .22f, .34f, .50f, .69f, .91f, 1.16f}) {
            if (roof && radius > .34f) break;
            for (int i = 0; i < 12; ++i) {
                angle += .523598776f;
                p.tuft = src;
                p.tuft.p = src.p + V{radius * std::cos(angle), 0, radius * std::sin(angle)};
                if (roof) {
                    if (!check.probe.seat(p.tuft) || !gap(src.p, p.tuft.p, .12f)) continue;
                } else if (!place(src, p.tuft, check.models[src.model]))
                    continue;
                if (check.test(p) == CLEAR) {
                    reserve(p.tuft.p);
                    return true;
                }
            }
            angle += .261799388f;
        }
        return false;
    }
};

int fit(Scene &scene, const Terrain &land, Input &s, const string &id) {
    vector<Plant> plants;
    std::map<Point, size_t> by_origin;
    unsigned total = s.count();
    for (unsigned left = total; left;) {
        unsigned slot = s.count(), flag = s.count(), n = s.count();
        if (flag > 2 || !n || n > left) throw std::runtime_error("invalid plant batch");
        left -= n;
        for (unsigned i = 0; i < n; ++i) {
            V p = s.get<V>();
            Basis b = s.get<Basis>();
            Point key{p.x, p.y, p.z};
            if (flag == 2) {
                auto &a = plants.at(by_origin.at(key));
                if (a.mid >= 0 || a.tuft.special || length(a.tuft.axes.x - b.x) > .0001f ||
                    length(a.tuft.axes.y - b.y) > .0001f || length(a.tuft.axes.z - b.z) > .0001f)
                    throw std::runtime_error("plant distance bands disagree");
                a.mid = slot;
            } else {
                if (!by_origin.emplace(key, plants.size()).second)
                    throw std::runtime_error("duplicate plant");
                float scale = length(b.x);
                if (scale < .001f || length(b.x.cross(b.y) - b.z * scale) > .0001f ||
                    std::abs(length(b.y) - scale) > .0001f || std::abs(length(b.z) - scale) > .0001f)
                    throw std::runtime_error("review plant basis");
                plants.push_back({{p, b, slot, bool(flag)}});
            }
        }
    }
    vector<Model> models;
    for (unsigned count = s.count(); count; --count) models.emplace_back(s);
    Habitat sites(s, land, id);
    Check check(scene, land, models);
    std::map<string, std::array<unsigned, 3>> groups;
    for (auto &p : plants) {
        auto &kind = models.at(p.tuft.model).kind;
        if (p.mid >= 0 && models.at(p.mid).kind != kind) throw std::runtime_error("plant changed kind");
        auto &counts = groups[kind];
        counts[0]++;
        counts[1] += p.mid >= 0;
        counts[2] += p.tuft.special;
        sites.reserve(p.tuft.p);
    }
    std::cout << std::setprecision(10) << "COUNT " << plants.size() << " " << total << "\n";
    for (auto &row : groups)
        std::cout << "GROUP " << row.first << " " << row.second[0] << " " << row.second[1] << " "
                  << row.second[2] << "\n";
    auto write = [](V p) { std::cout << " " << p.x << " " << p.y << " " << p.z; };
    for (auto &p : plants) {
        Contact issue = check.test(p);
        if (issue == CLEAR) continue;
        auto &kind = models[p.tuft.model].kind;
        std::cout << (issue == ROOT   ? "root"
                      : issue == WALL ? "wall"
                                      : "body")
                  << " " << kind << " "
                  << (p.tuft.special ? 1
                      : p.mid >= 0   ? 2
                                     : 0);
        write(p.tuft.p);
        if (sites.replant(p, check)) {
            write(p.tuft.p);
            if (groundcover(kind)) {
                write(p.tuft.axes.x);
                write(p.tuft.axes.y);
                write(p.tuft.axes.z);
            }
        }
        std::cout << "\n";
    }
    return 0;
}
} // namespace flora
