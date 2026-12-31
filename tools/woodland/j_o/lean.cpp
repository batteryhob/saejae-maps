// 맵이 정한 소나무는 뺄 수 없다. solve.cpp는 비탈 아래로만 기울이므로, 그것으로 풀리지 않는 한 그루를 열여섯 방향으로 다시 기울여 본다.
// 덜 기울고 덜 여윈 자세부터 찾는다. 판정은 배치 검사기의 것을 그대로 쓰고, 출력도 solve.cpp의 TREE, STONE 줄과 같다.
#define main solver_main
#include "../placement/solver/solve.cpp"
#undef main

int main(int argc, char **argv) try {
    if (argc != 4) return 2;
    Input data(argv[1]);
    Scene scene;
    scene.read_assets(data);
    Terrain ground(data);
    scene.read_instances(data);
    scene.index_stones();
    vector<std::pair<float, Coord>> poses;
    for (float width : {1.f, .92f, .86f, .80f})
        for (int n = 0; n <= 9; ++n)
            poses.push_back({.06f * n + 1.2f * (1 - width), {width, .06f * n}});
    std::sort(poses.begin(), poses.end());
    for (auto &entry : scene.trees) {
        Probe test(scene, ground, entry.second);
        if (std::hypot(test.pos.x - std::stof(argv[2]), test.pos.z - std::stof(argv[3])) > .01f) continue;
        for (auto &pose : poses)
            for (int way = 0; way < (pose.second.second > 0 ? 16 : 1); ++way)
                for (int turn = 0; turn < 12; ++turn) {
                    float a = turn * .5235987756f, b = way * .3926990817f;
                    float c = std::cos(a) * pose.second.first, s = std::sin(a) * pose.second.first;
                    float x = std::cos(b) * pose.second.second, z = std::sin(b) * pose.second.second;
                    Basis fit{{c, 0, s}, {x, 1, z}, {-s, 0, c}};
                    if (test.inspect(fit, true)) continue;
                    std::set<int> hits;
                    test.inspect(fit, false, &hits);
                    std::cout << std::setprecision(10) << "TREE " << test.pos.x << " " << test.pos.z << " "
                              << entry.second[0].key << " 0 1 " << c << " " << s << " " << x << " " << z << "\n";
                    for (int id : hits) {
                        const auto &r = scene.stones[id];
                        std::cout << "STONE " << r.pos.x << " " << r.pos.z << " " << r.key << " 0\n";
                    }
                    return 0;
                }
    }
    return 1;
} catch (const std::exception &error) {
    std::cerr << "Lean: " << error.what() << "\n";
    return 2;
}
