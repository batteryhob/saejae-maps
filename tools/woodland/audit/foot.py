"""한 그물로 벌어진 밑동을 읽고, 게임에서 서는 자리의 삼각면을 땅에 대어 본다. small_trees.py가 쓴다.

줄기의 아랫단은 그대로 넓어져 4~6갈래로 땅에 들고, 땅속에서 트인 밑단 하나로 끝난다(trees/flare.py). 낮은 데서 갈라진 옆줄기는
밑동의 속을 지나 제 밑단으로 끝난다. 줄기에 따로 꽂은 뿌리가 있는 그물은 읽지 않고 멈춘다.

땅은 칸마다 대각선으로 꺾이므로 면을 격자선과 대각선에서 나누면, 나눈 면 위에서는 땅까지의 높이가 곧게 변한다. 그러면 가장 높은 데는
나눈 면의 꼭짓점이고, 땅 위로 나온 부분이 이어지는지도 꼭짓점과 변으로 알 수 있다. 사이를 건너뛰는 표본은 쓰지 않는다.
"""
import numpy as np
from scipy.sparse import coo_matrix
from scipy.sparse.csgraph import connected_components

from tools.woodland.audit.rooting import TOP

COUNT = 4, 6  # 밑동 하나의 갈래. 가장 적은 것과 많은 것
UNDER = -.1  # 가장 낮은 점이 이보다 낮은 조각은 땅속에서 끝난다(m). charcheck.py와 같다
SUNK = .01  # 땅 위로 이만큼을 넘지 않은 데는 묻힌 것으로 본다(m)


def pieces(count, links):
    """점마다 든 조각의 번호"""
    return connected_components(coo_matrix((np.ones(len(links)), links.T), (count, count)), directed=False)[1]


def sides(faces):
    return faces[:, [0, 1, 1, 2, 2, 0]].reshape(-1, 2)


def deep(verts, faces):
    """(점마다 든 조각의 번호, 땅속에서 끝나는 조각들)"""
    part, used = pieces(len(verts), sides(faces)), np.unique(faces)
    return part, np.unique(part[used[verts[used, 1] < UNDER]])


def roots(verts, faces):
    """줄기에서 떨어져 땅속에서 끝나고 셰이더가 앉히는 높이를 넘지 못하는 조각의 점들. 밑동이 한 그물이면 비어 있다."""
    part, low = deep(verts, faces)
    return [np.flatnonzero(part == k) for k in low if verts[part == k, 1].max() < TOP]


def read(verts, faces):
    """(땅에 닿는 면, 땅속에서 트인 변, 갈래의 수). 면과 변은 같은 자리에 겹친 점을 하나로 모은 번호다."""
    first, at = np.unique(verts.round(4), axis=0, return_index=True, return_inverse=True)[1:]
    faces = first[at.reshape(-1)][faces]
    if loose := roots(verts, faces):
        raise ValueError(f'줄기에서 떨어진 뿌리가 {len(loose)}개 있다')
    part, low = deep(verts, faces)
    edges, used = np.unique(np.sort(sides(faces), axis=1), axis=0, return_counts=True)
    rim = edges[used == 1]
    loop = pieces(len(verts), rim)
    rim = rim[np.isin(loop[rim[:, 0]], loop[np.unique(rim)][verts[np.unique(rim), 1] < UNDER])]
    hems = [rim[loop[rim[:, 0]] == k] for k in np.unique(loop[rim[:, 0]])]
    if not hems or sorted(part[h[0, 0]] for h in hems) != list(low):
        raise ValueError(f'땅속에서 끝나는 조각 {len(low)}개에 트인 밑단이 {len(hems)}개다. 조각마다 하나여야 한다')
    if (np.bincount(rim.ravel())[np.unique(rim)] != 2).any():
        raise ValueError('트인 밑단이 닫힌 고리가 아니다. 땅속의 면이 빠졌거나 겹친 점이 어긋났다')
    hem = max(hems, key=lambda h: np.linalg.norm(np.ptp(verts[h.ravel()], axis=0)))
    # 밑단을 따라 가운데에서 가장 멀어지는 데가 갈래다
    far = np.linalg.norm((verts - verts[np.unique(hem)].mean(0))[:, [0, 2]], axis=1)
    beside = np.zeros(len(verts))
    for a, b in hem.T, hem.T[::-1]:
        np.maximum.at(beside, a, far[b])
    ids = np.unique(hem)
    return faces[np.isin(part[faces[:, 0]], low) & (verts[faces, 1] < TOP).any(1)], rim, int((far[ids] > beside[ids]).sum())


def split(nodes, faces, side):
    """점마다의 값 side가 0을 지나는 면을 그 선에서 셋으로 나눈다. 이웃한 면은 함께 쓰는 변에서 같은 점을 얻는다."""
    s = side[faces]
    hit = (s.min(1) < 0) & (s.max(1) > 0)
    s, cut = s[hit], faces[hit]
    lone = np.where((s < 0).sum(1) == 1, s.argmin(1), s.argmax(1))  # 선의 한쪽에 혼자 선 점
    a, b, c = np.take_along_axis(cut, (lone[:, None] + np.arange(3)) % 3, 1).T
    pairs = np.sort(np.stack([np.r_[a, a], np.r_[b, c]], 1), axis=1)
    edge, at = np.unique(pairs @ [len(nodes), 1], return_inverse=True)
    i, j = np.divmod(edge, len(nodes))
    fresh = nodes[i] + (side[i] / (side[i] - side[j]))[:, None] * (nodes[j] - nodes[i])
    p, q = at.reshape(2, -1) + len(nodes)
    return np.r_[nodes, fresh], np.r_[faces[~hit], np.stack([a, p, q, p, b, c, p, c, q], 1).reshape(-1, 3)]


def lay(land, spots, faces):
    """나무마다 세운 점(나무 × 점 × 열, 앞의 셋이 자리)의 면을 땅이 꺾이는 선에서 나눈다.
    나눈 (점, 면, 점마다 땅 위로 나온 높이, 점마다 나무의 번호). 점의 열은 그대로 이어진다."""
    grid = (spots[..., [0, 2]] - land.origin) / land.cell
    tree = np.broadcast_to(np.arange(len(spots))[:, None, None], (*spots.shape[:2], 1))
    nodes = np.concatenate([spots, grid, tree], 2).reshape(-1, spots.shape[2] + 3)
    faces = (faces + spots.shape[1] * np.arange(len(spots))[:, None, None]).reshape(-1, 3)
    for way in np.array([(1, 0), (0, 1), (1, -1), (1, 1)]):  # 칸의 두 변과 두 대각선. 땅이 쓰지 않는 대각선은 점만 늘린다
        reach = grid @ way
        start = np.floor(reach.min(1)) + 1
        for k in range(int((np.ceil(reach.max(1)) - start).max())):
            side = nodes[:, -3:-1] @ way - (start + k)[nodes[:, -1].astype(int)]
            nodes, faces = split(nodes, faces, np.where(np.abs(side) < 1e-9, 0, side))
    return nodes[:, :-3], faces, nodes[:, 1] - land.soil(nodes[:, [0, 2]])[0], nodes[:, -1].astype(int)


def measure(land, spots, high, faces, rim):
    """나무마다 (트인 밑단이 땅 위로 가장 높이 나온 만큼, 줄기와 이어지지 않은 조각의 가장 높은 데와 그 자리).
    spots는 나무 × 점 × 3, high는 점마다 그물에서의 높이다. 밑단이 묻혔으면 음수이고, 떨어진 조각이 없으면 0이다."""
    bare, again = np.full(len(spots), -np.inf), np.zeros((len(spots), 4))
    _, line, gap, tree = lay(land, spots, rim[:, [0, 1, 1]])
    line = np.unique(line)
    np.maximum.at(bare, tree[line], gap[line])
    nodes, faces, gap, tree = lay(land, np.concatenate([spots, np.broadcast_to(high[:, None], (*spots.shape[:2], 1))], 2), faces)
    links = sides(faces)
    part = pieces(len(nodes), links[(gap[links] > SUNK).all(1)])
    used = np.unique(faces)
    used = used[gap[used] > SUNK]
    loose = used[~np.isin(part[used], part[used[nodes[used, 3] >= TOP]])]
    loose = loose[gap[loose].argsort(kind='stable')]
    again[tree[loose]] = np.c_[gap[loose], nodes[loose, :3]]  # 나무마다 가장 높은 것이 마지막에 남는다
    return bare, again
