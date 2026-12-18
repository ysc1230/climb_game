# Tripo 자동 리깅(2026-12-18 사용자 "tripo studio를 통해 리깅을 맡겨봐" → "ㄱㄱ"). 키는 환경 변수 TRIPO_API_KEY에서만 읽는다.
# 사용: python3 tools/tripo_rig.py 출력폴더 원본작업ID [--check-only] [--spec tripo|mixamo] [--model v3.0-20260909]
# 리그 검사는 무료, 리깅은 약 25크레딧. v3(openapi.tripo3d.com)를 먼저 쓰고 안 되면 v2(api.tripo3d.ai, animate_rig).
import argparse, json, os, sys, time, urllib.request, urllib.error
UA = {"User-Agent": "curl/8.7.1"}  # 파이썬 기본 값은 Cloudflare가 막음(1010)


def req(url, key, body=None):
    h = dict(UA, Authorization="Bearer " + key)
    data = None
    if body is not None:
        data = json.dumps(body).encode()
        h["Content-Type"] = "application/json"
    try:
        return json.loads(urllib.request.urlopen(urllib.request.Request(url, data=data, headers=h), timeout=120).read())
    except urllib.error.HTTPError as e:
        return {"code": e.code, "http_error": e.read().decode(errors="replace")[:400]}


def poll(get_url, key):
    t0 = time.time()
    while True:
        r = req(get_url, key)
        d = r.get("data", r)
        st = d.get("status")
        if st in ("success", "failed", "cancelled", "banned", "expired", "unknown") or "http_error" in r:
            return r, d
        if time.time() - t0 > 900:
            sys.exit("15분 넘게 끝나지 않음")
        time.sleep(6)


def run(kind, src, key, a):
    """kind: check|rig. 돌려줌 (결과 데이터, 사용한 API)."""
    v3 = "https://openapi.tripo3d.com/v3/animations/"
    body = {"input": src}
    if kind == "rig":
        body.update({"model": a.model, "rig_type": "biped", "spec": a.spec, "out_format": "glb"})
    r = req(v3 + ("rig-check" if kind == "check" else "rig"), key, body)
    tid = (r.get("data") or {}).get("task_id") if isinstance(r.get("data"), dict) else None
    if tid:
        _, d = poll("https://openapi.tripo3d.com/v3/tasks/" + tid, key)
        if d.get("status"):
            return d, "v3"
    print("v3 안 됨:", json.dumps(r, ensure_ascii=False)[:300], flush=True)
    v2 = "https://api.tripo3d.ai/v2/openapi/"
    body = {"type": "animate_prerigcheck" if kind == "check" else "animate_rig", "original_model_task_id": src}
    if kind == "rig":
        body.update({"out_format": "glb", "spec": a.spec})
    r = req(v2 + "task", key, body)
    if r.get("code") != 0:
        sys.exit("v2 오류: " + json.dumps(r, ensure_ascii=False)[:400])
    _, d = poll(v2 + "task/" + r["data"]["task_id"], key)
    return d, "v2"


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("out")
    ap.add_argument("src")
    ap.add_argument("--check-only", action="store_true")
    ap.add_argument("--spec", default="tripo")
    ap.add_argument("--model", default="v3.0-20260909")
    a = ap.parse_args()
    key = os.environ.get("TRIPO_API_KEY", "")
    if not key:
        sys.exit("TRIPO_API_KEY가 없어요.")
    os.makedirs(a.out, exist_ok=True)
    d, api = run("check", a.src, key, a)
    print("리그 검사(%s):" % api, d.get("status"), json.dumps(d.get("output"), ensure_ascii=False), flush=True)
    if a.check_only:
        return
    if not (d.get("output") or {}).get("riggable", True):
        sys.exit("리깅 불가로 나옴: 멈춤")
    t0 = time.time()
    d, api = run("rig", a.src, key, a)
    if d.get("status") != "success":
        sys.exit("리깅 실패: " + json.dumps(d, ensure_ascii=False)[:400])
    out = d.get("output") or {}
    url = out.get("model_url") or out.get("model")
    p = os.path.join(a.out, "rigged.glb")
    with urllib.request.urlopen(urllib.request.Request(url, headers=UA), timeout=300) as r:
        open(p, "wb").write(r.read())
    rec = {"task_id": d.get("task_id"), "api": api, "source_task_id": a.src, "spec": a.spec, "model": a.model if api == "v3" else "v2 기본",
           "credits_consumed": d.get("credits_consumed", d.get("consumed_credit")), "seconds": round(time.time() - t0)}
    json.dump(rec, open(os.path.join(a.out, "task.json"), "w"), ensure_ascii=False, indent=1)
    print("저장:", p, rec)


main()
