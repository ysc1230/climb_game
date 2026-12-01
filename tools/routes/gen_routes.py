#!/usr/bin/env python3
"""일반 문제 생성기(docs/superpowers/specs/2026-11-19-5-routes-design.md §5.2). 2026-11-26부터 concept_specs.CONCEPTS를 쓴다
(옛 route_specs.py 문제는 지움).

문제마다 짧은 표를 game/data/routes/general/<id>.json으로 쓴다. 기존 파일의 score_ref·score_gates는
tools/score_ref.gd가 따로 쓰므로 그대로 둔다(덮어쓰지 않음).
사용: python3 tools/routes/gen_routes.py [route_id ...]
"""
import json
import os
import sys

ROOT = os.path.join(os.path.dirname(__file__), "..", "..", "game", "data", "routes", "general")
FOOT_TYPES = ("foot_chip", "foot_big")


def hold(hid, t, size, x, y, rot=0, allowed=None, matchable=False):
    return {"hid": hid, "t": t, "size": size, "x": x, "y": y, "rot": rot, "allowed": allowed, "matchable": matchable}


def build(r):
    rid = r["id"]
    holds = []
    slot_of = {}
    for h in r["holds"]:
        foot = h["t"] in FOOT_TYPES or h["hid"].startswith("F")  # 발 쓰임 홀드(F…)는 칸 이름 foot_1
        sid = "foot_1" if foot else "hand_1"
        # 2026-11-26 사용자 "모든 홀드들이 손홀드이자 발홀드": 발판도 손 칸(발은 RouteDef가 모든 손 칸에 더함). 칸 이름은 그대로
        s = {"slot_id": sid, "pos": [h["x"], h["y"]], "allowed": h["allowed"] or ["LH", "RH"],
             "hold_type": h["t"], "size": h["size"], "rot_deg": h["rot"]}
        if h["matchable"]:
            s["hand_area"] = {"matchable": True}
        holds.append({"hold_id": h["hid"], "slots": [s]})
        slot_of[h["hid"]] = "%s/%s/%s" % (rid, h["hid"], sid)
    # 볼륨(2026-12-02, Volumes.edges·face와 같은 규칙): (id, shape, x, y, size, rot). 모서리는 합손 칸, 위를 보는 삼각 면은 발 비비기 칸.
    # moves·start에서는 "V01/edge_t"처럼 부른다.
    vols = []
    for vid, shape, vx, vy, size, rot in r.get("volumes", []):
        side = {"S": 0.3, "M": 0.5, "L": 0.8}[size] * 0.5
        dx, dy = {0: (0, 1), 90: (1, 0), 180: (0, -1), 270: (-1, 0)}[rot % 360]
        es = []
        for sid, nx, ny, erot in (("edge_t", 0, 1, 0), ("edge_r", 1, 0, 90), ("edge_b", 0, -1, 180), ("edge_l", -1, 0, 270)):
            if shape == "wedge" and nx * dx + ny * dy < -0.5:
                continue
            es.append({"slot_id": sid, "pos": [round(vx + nx * side, 3), round(vy + ny * side, 3)], "allowed": ["LH", "RH"], "hold_type": "volume",
                       "size": size, "rot_deg": erot, "hand_area": {"matchable": True}, "no_feet": sid == "edge_b"})
            slot_of["%s/%s" % (vid, sid)] = "%s/%s/%s" % (rid, vid, sid)
        if shape == "wedge" and dy <= -0.5:
            es.append({"slot_id": "face", "pos": [vx, vy], "allowed": ["LF", "RF"], "hold_type": "volume_face", "size": size, "rot_deg": 0})
            slot_of["%s/face" % vid] = "%s/%s/face" % (rid, vid)
        holds.append({"hold_id": vid, "slots": es})
        vols.append({"id": vid, "shape": shape, "x": vx, "y": vy, "size": size, "rot": rot})
    if "top" in r:
        # 탑 하나(2026-11-26 사용자 "탑홀드는 무조건 하나", 종류는 제각각): 두 손이 같은 합손 칸을 잡으면 완등
        t = r["top"]
        holds.append({"hold_id": "G01", "slots": [{"slot_id": "hand_1", "pos": [t["x"], t["y"]], "allowed": ["LH", "RH"],
            "hold_type": t["t"], "size": t["size"], "rot_deg": t["rot"], "hand_area": {"matchable": True}}]})
        slot_of["TOP"] = "%s/G01/hand_1" % rid
        goal_slots = [slot_of["TOP"]]
        top_y = t["y"]
    else:
        gx, gy = r["goal"]
        holds.append({"hold_id": "G01", "slots": [
            {"slot_id": "goal_left", "pos": [round(gx - 0.2, 3), gy], "allowed": ["LH", "RH"], "hold_type": "goal", "size": "M", "rot_deg": 0},
            {"slot_id": "goal_right", "pos": [round(gx + 0.2, 3), gy], "allowed": ["LH", "RH"], "hold_type": "goal", "size": "M", "rot_deg": 0}]})
        slot_of["GL"] = "%s/G01/goal_left" % rid
        slot_of["GR"] = "%s/G01/goal_right" % rid
        goal_slots = [slot_of["GL"], slot_of["GR"]]
        top_y = gy

    def key(v):
        return slot_of[v] if isinstance(v, str) and v in slot_of else v

    moves = []
    for m in r["moves"]:
        moves.append([m[0]] + [key(v) for v in m[1:]])
    st = r["start"]
    d = {
        "route_id": rid, "mode": "general", "grade": r["grade"], "order": r["order"], "name_ko": r["name"],
        "content_version": r.get("version", 1), "validation_status": "Draft", "note": r["note"],
        "bounds": {"x_min": -1.5, "x_max": 1.5, "y_min": 0.0, "y_max": max(4.5, round(top_y + 1.5, 2))}, "fail_line_y": -0.5,
        "check_swapped": False, "time_medal_seconds": r.get("time_medal", 120),
        "goal_slots": goal_slots,
        "start_pose": {"angle": 0.0, "pelvis": st.get("pelvis", [0.05, 0.75]), "slots": {l: slot_of[st[l]] for l in ("LH", "RH", "LF", "RF")}},
        "platforms": [{"platform_id": "P00", "foot_slot_keys": [slot_of[st["LF"]], slot_of[st["RF"]]], "top_y": 0.1, "x_range": [-0.5, 0.6]}],
        "intended_moves": moves,
        "required_techniques": r.get("required", []),
        "crux_steps": r.get("crux", {}),
        "holds": holds,
    }
    if "walls" in r:  # 벽 각도 구간 [(from_y m, 오버행 deg)]: 등급이 아니라 문제가 정한다(2026-11-26 사용자 "각도가 난이도가 되고있어")
        d["wall_sections"] = [{"from_y": float(y), "deg": float(a)} for y, a in r["walls"]]
    if "style" in r:
        d["wall_style"] = r["style"]
    if vols:
        d["volumes"] = vols
    if "terrain" in r:  # 자연 암벽 지형(2026-11-29): (x, y, rx, ry, d), id는 T01부터
        d["terrain"] = [{"id": "T%02d" % (i + 1), "x": t[0], "y": t[1], "rx": t[2], "ry": t[3], "d": t[4]} for i, t in enumerate(r["terrain"])]
    if "gates" in r:
        d["score_gates"] = [{"slot": slot_of[s], "technique": t} for s, t in r["gates"]]
    path = os.path.join(ROOT, rid + ".json")
    if os.path.exists(path):
        old = json.load(open(path))
        for k in ("score_ref",):
            if k in old:
                d[k] = old[k]
        if "score_gates" not in d and "score_gates" in old:
            d["score_gates"] = old["score_gates"]
    with open(path, "w") as f:
        json.dump(d, f, ensure_ascii=False, indent=1, sort_keys=True)
        f.write("\n")
    print("wrote", rid)


sys.path.insert(0, os.path.dirname(__file__))

if __name__ == "__main__":
    from concept_specs import CONCEPTS  # noqa: E402
    want = sys.argv[1:]
    for r in CONCEPTS:
        if not want or r["id"] in want:
            build(r)
