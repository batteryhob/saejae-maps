import json, sys, math

path = sys.argv[1]
rs = [json.loads(line) for line in open(path + ".jsonl")]
ticks = [json.loads(line) for line in open(path + ".jsonl.ticks")]
expected = {
    "AB-round": ("h_f3", "h_f2"),
    "B-round": ("h_f2", "h_f2"),
    "C-round-25": ("h_f23", "h_f23"),
}
assert {r["id"] for r in rs} == set(expected)
for r in rs:
    s = r["id"]
    assert (r["first"]["floor"], r["final"]["floor"]) == expected[s]
    assert r["ok"] and r["first"]["ground"] and r["final"]["ground"] and not r["resets"]
    tx = [row for row in ticks if row[0] == s]
    assert len(tx) == r["final"]["t"]
    assert all(row[4] and row[5] == r["final"]["floor"] for row in tx[-30:])
    assert all(st["held"]["ground"] for st in r["stops"] if "held" in st)
    info = [(st["target"], st["held"]["p"]) for st in r["stops"] if "held" in st]
    assert all(math.dist(xz, (p[0], p[2])) <= 0.35 for xz, p in info)
    print(
        s,
        r["first"]["floor"],
        r["first"]["p"],
        "via",
        info,
        "to",
        r["final"]["floor"],
        r["final"]["p"],
        "ticks",
        len(tx),
        "jumps",
        len(r["jump"]),
        "reset",
        len(r["resets"]),
        "max Δm",
        round(r["max_step"], 4),
        "length",
        round(r["m"], 2),
        "last 30 ticks grounded",
    )
