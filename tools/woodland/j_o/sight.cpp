// 실제 나무와 돌의 면이 게임이 비워 둔 공간을 넘는지 잰다. 입력은 survey.gd의 표본과 sight.gd의 선분이다.
// 모델을 읽고 바람과 기울기를 입히는 코드는 배치 검사기의 것을 그대로 쓴다.
#define main solver_main
#include "../placement/solver/solve.cpp"
#undef main
#include <unordered_map>

struct Ray {
    V a, b;
    float pad;
    int name;
};
struct Hit {
    int rays = 0;
    V at{0, 0, 0};
};

// 선분이 상자를 지나는가. 바람과 굵기는 상자를 옆으로 넓혀 센다.
bool through(const Ray &r, Box b, float pad) {
    V lo = b.lo - V{pad, 0, pad}, hi = b.hi + V{pad, 0, pad}, d = r.b - r.a;
    float from = 0, to = 1;
    for (auto axis : {std::array<float, 4>{r.a.x, d.x, lo.x, hi.x}, std::array<float, 4>{r.a.y, d.y, lo.y, hi.y},
                      std::array<float, 4>{r.a.z, d.z, lo.z, hi.z}}) {
        if (std::abs(axis[1]) < 1e-9f) {
            if (axis[0] < axis[2] || axis[0] > axis[3]) return false;
            continue;
        }
        float s = (axis[2] - axis[0]) / axis[1], t = (axis[3] - axis[0]) / axis[1];
        from = max(from, min(s, t));
        to = min(to, max(s, t));
        if (from > to) return false;
    }
    return true;
}

struct Space {
    vector<string> names;
    vector<int> counts;
    vector<Ray> rays;
    std::map<Coord, bool> pines;
    std::unordered_map<int64_t, vector<int>> bins;
    static constexpr float cell = 6;
    static int64_t key(int x, int z) { return (int64_t(x) << 32) ^ uint32_t(z); }
    static int bin(float v) { return int(std::floor(v / cell)); }

    explicit Space(const char *path) {
        Input in(path);
        auto fixed = in.list<Coord>(in.count());
        for (auto p : fixed)
            pines[p] = true;
        names.resize(in.count());
        for (size_t n = 0; n < names.size(); ++n) {
            names[n] = in.text();
            unsigned count = in.count();
            counts.push_back(count);
            for (unsigned i = 0; i < count; ++i) {
                Ray r{in.get<V>(), in.get<V>(), in.get<float>(), int(n)};
                add(r);
            }
        }
    }
    void add(Ray r) {
        int id = int(rays.size());
        rays.push_back(r);
        float length = std::hypot(r.b.x - r.a.x, r.b.z - r.a.z);
        int steps = 1 + int(length / (cell * .4f));
        std::set<int64_t> seen;
        for (int i = 0; i <= steps; ++i) {
            V p = r.a + (r.b - r.a) * (float(i) / steps);
            for (float dx : {-r.pad - .9f, r.pad + .9f})
                for (float dz : {-r.pad - .9f, r.pad + .9f})
                    seen.insert(key(bin(p.x + dx), bin(p.z + dz)));
        }
        for (auto k : seen)
            bins[k].push_back(id);
    }
    vector<int> near(Box b, float pad) const {
        std::set<int> ids;
        for (int z = bin(b.lo.z - pad); z <= bin(b.hi.z + pad); ++z)
            for (int x = bin(b.lo.x - pad); x <= bin(b.hi.x + pad); ++x) {
                auto found = bins.find(key(x, z));
                if (found == bins.end()) continue;
                for (int id : found->second)
                    if (through(rays[id], b, pad + rays[id].pad)) ids.insert(id);
            }
        return {ids.begin(), ids.end()};
    }
    // 이 면들이 넘은 공간. 이름마다 넘은 선분의 수와 첫 자리를 적는다.
    void test(const vector<Tri> &faces, float wind, std::map<int, Hit> &hits, std::set<int> &crossed) const {
        Box all;
        for (auto &t : faces) {
            all.add(t.a);
            all.add(t.b);
            all.add(t.c);
        }
        auto ids = near(all, wind);
        for (auto &t : faces) {
            if (ids.empty()) return;
            Box box = t.box();
            for (int id : ids) {
                const Ray &r = rays[id];
                if (crossed.count(id) || !through(r, box, wind + r.pad)) continue;
                if (!swept(Tri{r.a, r.b, r.b}, t, wind + r.pad)) continue;
                crossed.insert(id);
                auto &h = hits[r.name];
                if (!h.rays++) h.at = (t.a + t.b + t.c) * (1.f / 3);
            }
        }
    }
};

int main(int argc, char **argv) try {
    if (argc != 3) return 2;
    Input data(argv[1]);
    Scene scene;
    scene.read_assets(data);
    Terrain ground(data);
    scene.read_instances(data);
    Space space(argv[2]);
    std::map<int, int> crossings;
    int soft = 0, hard = 0;
    std::cout << std::setprecision(10);
    auto report = [&](const char *what, const Instance &r, const std::map<int, Hit> &hits) {
        for (auto &[name, h] : hits) {
            // 맵이 세운 소나무는 뺄 수 없다. 넘는 자리만 따로 적어 사람이 본다.
            if (space.pines.count({r.pos.x, r.pos.z})) {
                std::cout << "PINE " << r.pos.x << " " << r.pos.z << " " << r.key << " " << space.names[name] << " " << h.rays
                          << " at " << h.at.x << " " << h.at.y << " " << h.at.z << "\n";
                continue;
            }
            // 카메라가 드는 자리는 잎이 옅어지며 비켜 준다. 수만 적는다.
            bool light = space.names[name] == "camera";
            (light ? soft : hard) += 1;
            crossings[name] += 1;
            std::cout << (light ? "NEAR " : "CROSS ") << what << " " << r.pos.x << " " << r.pos.z << " " << r.key << " "
                      << space.names[name] << " " << h.rays << " at " << h.at.x << " " << h.at.y << " " << h.at.z << "\n";
        }
    };
    for (auto &[_, models] : scene.trees) {
        std::map<int, Hit> hits;
        std::set<int> crossed;
        for (auto &part : scene.shape(models)) {
            vector<Tri> faces;
            auto p = [&](size_t k) { return models[0].pos + part.points[(*part.indices)[k]]; };
            for (size_t k = 0; k < part.indices->size(); k += 3)
                faces.push_back({p(k), p(k + 1), p(k + 2)});
            space.test(faces, part.wind, hits, crossed);
        }
        report("TREE", models[0], hits);
    }
    for (auto &r : scene.stones) {
        if (r.protected_stone()) continue;
        std::map<int, Hit> hits;
        std::set<int> crossed;
        vector<Tri> faces;
        for (auto &s : scene.meshes[r.mesh])
            for (size_t k = 0; k < s.indices.size(); k += 3)
                faces.push_back({r.pos + r.basis * s.verts[s.indices[k]], r.pos + r.basis * s.verts[s.indices[k + 1]],
                                 r.pos + r.basis * s.verts[s.indices[k + 2]]});
        space.test(faces, 0, hits, crossed);
        report("STONE", r, hits);
    }
    std::cout << "SPACE trees=" << scene.trees.size() << " stones=" << scene.stones.size() << " crossed=" << hard
              << " near=" << soft;
    for (size_t n = 0; n < space.names.size(); ++n)
        std::cout << " " << space.names[n] << "=" << crossings[int(n)] << "/" << space.counts[n];
    std::cout << std::endl;
    return hard ? 1 : 0;
} catch (const std::exception &error) {
    std::cerr << "Sight: " << error.what() << "\n";
    return 2;
}
