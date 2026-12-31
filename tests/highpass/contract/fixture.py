"""G, H, I의 지형을 빌려 4·5스테이지의 임시 맵을 만든다. 검사용 사본에만 쓰고 저장소의 maps/에는 쓰지 않는다.

지형, 길, 벽은 그대로 두고 id의 앞글자, 출입구, 차는 지물, 부탁, 관문만 새 스테이지의 규약으로 바꾼다.
진짜 J~O가 없어도 공통 코드를 시험하려는 것이다. 이 맵의 모양은 J~O의 설계와 아무 관계가 없다.
"""
import re

SOURCE = "ghi"
STAGES = {
    4: {"maps": "jkl", "doors": {"GH": "JK", "HI": "KL"}, "scenery": "leaf", "requires": '["help", "story"]',
        "quest": {"g": ("j_story", "story"), "i": ("l_help", "help")}},
    5: {"maps": "mno", "doors": {"GH": "MN", "HI": "NO"}, "scenery": "snow", "requires": "[]", "quest": {}},
}


def convert(text, stage):
    """한 파일을 옮긴다. 옮기지 못한 앞 스테이지의 이름이 남으면 멈춘다."""
    rule = STAGES[stage]
    letter = dict(zip(SOURCE, rule["maps"]))
    text = text.replace('"requires": ["trace_g", "trace_h", "trace_i"]', '"requires": ' + rule["requires"])
    for old, new in letter.items():
        id_, item = rule["quest"].get(old, (new + "_find", "herb"))  # 부탁이 없는 맵에서는 평범한 약초다
        text = text.replace(f'"{old}_trace"', f'"{id_}"').replace(f'"trace_{old}"', f'"{item}"')
    text = text.replace('"kind": "splash"', f'"kind": "{rule["scenery"]}"')
    text = re.sub(r'"([ghi])_(?:kick|splash)(\d+)"', lambda m: f'"{letter[m[1]]}_{rule["scenery"]}{m[2]}"', text)
    text = re.sub(r'"([ghi])_', lambda m: f'"{letter[m[1]]}_', text)
    text = re.sub(r'"(map|to)": "([ghi])"', lambda m: f'"{m[1]}": "{letter[m[2]]}"', text)
    for old, new in rule["doors"].items():
        text = text.replace(f'"{old}"', f'"{new}"')
    text = re.sub(r'("map": "(\w)", "title": )"[^"]*"', lambda m: f'{m[1]}"임시 {m[2].upper()}"', text)
    left = re.findall(r'"[ghi]_\w*"|"trace_\w"|"splash"|"GH"|"HI"', text)
    if left:
        raise SystemExit(f"임시 맵에 옮기지 못한 이름이 남았다: {left[:5]}")
    return text


def build(maps, stage):
    """maps는 사본의 maps 폴더다. 그 스테이지의 맵 파일을 모두 새로 쓴다."""
    for old, new in zip(SOURCE, STAGES[stage]["maps"]):
        for path in maps.glob(new + "[._]*"):
            path.unlink()
        for tail in ("_data.gd", "_water.gd"):
            (maps / (new + tail)).write_text(convert((maps / (old + tail)).read_text("utf-8"), stage), "utf-8")
        scene = (maps / (old + ".tscn")).read_text("utf-8")
        scene = scene.replace(f"maps/{old}_data.gd", f"maps/{new}_data.gd").replace(f'"{old.upper()}"', f'"{new.upper()}"')
        (maps / (new + ".tscn")).write_text(scene, "utf-8")
