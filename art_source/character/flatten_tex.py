"""텍스처 색 영역 평평하게 하기(그래픽 노블 평면, docs/61 §11.3·docs/62).

그림에 남은 근육 선·음영을 지워 큰 색 면만 남긴다. numpy만 쓴다(Blender 안팎 모두 실행).
1) 색을 k개로 묶는다(결정적 초기값의 k-평균). 2) 가는 선처럼 작은 묶음을 주변 다수 색으로 덮는다(다수결 창).
3) 묶음마다 원래 색의 중앙값 한 색으로 칠한다.
"""
import numpy as np


def _kmeans(x, k, iters=12, sample=20000, seed=0):
    rng = np.random.default_rng(seed)
    s = x if len(x) <= sample else x[rng.choice(len(x), sample, replace=False)]
    # 가장 먼 점 고르기로 초기값(결정적)
    c = [s[np.argmin(s.sum(1))]]
    for _ in range(1, k):
        d = np.min(((s[:, None, :] - np.array(c)[None]) ** 2).sum(2), axis=1)
        c.append(s[np.argmax(d)])
    c = np.array(c, dtype=np.float32)
    for _ in range(iters):
        lab = np.argmin(((s[:, None, :] - c[None]) ** 2).sum(2), axis=1)
        for j in range(k):
            m = lab == j
            if m.any():
                c[j] = s[m].mean(0)
    return c


def _box_sum(a, r):
    """2차원 배열의 (2r+1)² 창 합(가장자리는 0으로 채움)."""
    p = np.pad(a, r)
    cs = p.cumsum(0).cumsum(1)
    cs = np.pad(cs, ((1, 0), (1, 0)))
    n = 2 * r + 1
    return cs[n:, n:] - cs[:-n, n:] - cs[n:, :-n] + cs[:-n, :-n]


def _merge_shades(cent, lab, m, tol):
    """밝기만 다르고 색 비율이 같은 묶음(같은 피부의 밝은 면·그늘 면)을 한 묶음으로. 큰 묶음 번호로 합친다."""
    k = len(cent)
    norm = cent / np.maximum(cent.max(1, keepdims=True), 1e-4)
    size = np.array([(lab == j).sum() for j in range(k)])
    root = list(range(k))
    for a in np.argsort(-size):
        for b in range(k):
            if b != a and root[b] == b and size[b] <= size[a] and root[a] == a and np.abs(norm[a] - norm[b]).max() < tol:
                root[b] = a
    out = lab.copy()
    for j in range(k):
        out[lab == j] = root[j]
    out[~m] = -1
    return out


def flatten(rgb, k=5, radius=2, passes=2, mask=None, merge_tol=0.1):
    """rgb: (h, w, 3) float 0~1. mask: 칠할 화소(None이면 전부). merge_tol: 색 비율이 이보다 가까운 묶음은 하나로(0이면 안 합침).
    반환: (평평한 rgb, 묶음 번호)."""
    h, w, _ = rgb.shape
    m = np.ones((h, w), bool) if mask is None else mask.astype(bool)
    cent = _kmeans(rgb[m].astype(np.float32), k)
    lab = np.argmin(((rgb[..., None, :] - cent[None, None]) ** 2).sum(3), axis=2)
    lab[~m] = -1
    if merge_tol > 0:
        lab = _merge_shades(cent, lab, m, merge_tol)
    for _ in range(passes):
        counts = np.stack([_box_sum((lab == j).astype(np.int32), radius) for j in range(k)], 0)
        new = np.argmax(counts, 0)
        lab = np.where(m, new, -1)
    out = rgb.copy()
    for j in range(k):
        sel = lab == j
        if sel.any():
            out[sel] = np.median(rgb[sel], axis=0)
    return out, lab
