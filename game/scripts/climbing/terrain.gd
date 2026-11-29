class_name Terrain
extends RefCounted
## 자연 암벽 지형(2026-11-29 사용자 "자연암벽처럼 지형을 튀어나오고 들어가게", "판정까지 바꾸기",
## docs/superpowers/specs/2026-11-29-rock-terrain-design.md). 벽면(판정 좌표 x, y) 위 깊이 d(x, y): + 튀어나옴, − 들어감.
## 혹 {id, x, y, rx, ry, d}의 합. 한 혹은 코사인 창: q = √(((x−cx)/rx)² + ((y−cy)/ry)²) < 1이면 d·½(1 + cos πq).
## 판정(PoseSolver·ClimbRules)은 정적 current를 읽는다. 세션·봇·탐색기가 문제를 열 때 정한다(ClimbRules.wall_deg와 같은 방식).

const MAX := 12
## 2026-11-29 사용자 "최대 2배 더 넓게 하고 2배 더 높게 솟거나 들어갈수있게": 반지름 2.0(너비 4m), 솟음 0.9, 들어감 0.5
const R_RANGE := Vector2(0.2, 2.0)
const D_OUT := Vector2(0.05, 0.9)      # 튀어나옴 깊이 범위
const D_IN := Vector2(-0.5, -0.05)     # 들어감 깊이 범위
const CLIP := Vector2(-0.5, 1.0)       # 합친 깊이
const SLOPE_DEPTH := 1.1               # 혹 하나의 가장 가파른 곳 = 깊이·π/(2·반지름): 60° 안이려면 깊이 ≤ 1.1 × 반지름
const MAX_SLOPE_DEG := 60.0
const CHECK_STEP := 0.05
## 만들기 크기: [반지름, 튀어나옴 깊이, 들어감 깊이]
const SIZES := {"S": [0.3, 0.15, -0.10], "M": [0.6, 0.30, -0.18], "L": [1.0, 0.45, -0.25]}

static var current: Array = []


## 반지름 r 혹(bump) 또는 움푹(dent)의 가장 큰 깊이(크기): 범위 최대와 경사 60° 한도 중 작은 것. 만들기 막대가 쓴다.
static func max_depth_for(r: float, bump: bool) -> float:
	return snappedf(minf(D_OUT.y if bump else -D_IN.x, SLOPE_DEPTH * r), 0.01)


static func make(id: String, x: float, y: float, rx: float, ry: float, d: float) -> Dictionary:
	return {"id": id, "x": x, "y": y, "rx": rx, "ry": ry, "d": d}


static func _raw(bumps: Array, p: Vector2) -> float:
	var s := 0.0
	for b in bumps:
		var u := (p.x - float(b.x)) / float(b.rx)
		var v := (p.y - float(b.y)) / float(b.ry)
		var q2 := u * u + v * v
		if q2 < 1.0:
			s += float(b.d) * 0.5 * (1.0 + cos(PI * sqrt(q2)))
	return s


static func depth_of(bumps: Array, p: Vector2) -> float:
	if bumps.is_empty():
		return 0.0
	return clampf(_raw(bumps, p), CLIP.x, CLIP.y)


## (∂d/∂x, ∂d/∂y). 잘린 곳(합이 범위 밖)은 평평하다.
static func gradient_of(bumps: Array, p: Vector2) -> Vector2:
	if bumps.is_empty():
		return Vector2.ZERO
	var raw := _raw(bumps, p)
	if raw < CLIP.x or raw > CLIP.y:
		return Vector2.ZERO
	var g := Vector2.ZERO
	for b in bumps:
		var rx := float(b.rx)
		var ry := float(b.ry)
		var dx := p.x - float(b.x)
		var dy := p.y - float(b.y)
		var q := sqrt((dx / rx) * (dx / rx) + (dy / ry) * (dy / ry))
		if q < 1.0 and q > 1e-6:
			var k := -float(b.d) * 0.5 * PI * sin(PI * q) / q  # d/dq × (1/q)
			g += Vector2(k * dx / (rx * rx), k * dy / (ry * ry))
	return g


## 위로 갈수록 튀어나오면 + (그만큼 더 가파른 오버행).
static func slope_deg_of(bumps: Array, p: Vector2) -> float:
	if bumps.is_empty():
		return 0.0
	return rad_to_deg(atan(gradient_of(bumps, p).y))


## 몸(골반·가슴 두 점) 아래 지형 깊이: 큰 쪽. 몸은 이만큼 벽에서 밀린다.
static func body_depth_of(bumps: Array, pelvis: Vector2) -> float:
	if bumps.is_empty():
		return 0.0
	return maxf(depth_of(bumps, pelvis), depth_of(bumps, pelvis + Vector2(0, RouteDef.CHEST_UP)))


## 몸이 받는 지형 경사(골반·가슴 두 점의 평균).
static func body_slope_deg_of(bumps: Array, pelvis: Vector2) -> float:
	if bumps.is_empty():
		return 0.0
	return 0.5 * (slope_deg_of(bumps, pelvis) + slope_deg_of(bumps, pelvis + Vector2(0, RouteDef.CHEST_UP)))


static func depth(p: Vector2) -> float:
	return depth_of(current, p)


static func slope_deg(p: Vector2) -> float:
	return slope_deg_of(current, p)


static func body_depth(pelvis: Vector2) -> float:
	return body_depth_of(current, pelvis)


static func body_slope_deg(pelvis: Vector2) -> float:
	return body_slope_deg_of(current, pelvis)


## 검사(문제·만들기 점검): 개수·반지름·깊이 범위, 면 경사(5cm 표본) 60° 이하.
static func errors(bumps: Array) -> Array[String]:
	var out: Array[String] = []
	if bumps.size() > MAX:
		out.append("지형은 %d개까지예요(%d개)" % [MAX, bumps.size()])
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	for b in bumps:
		var rx := float(b.rx)
		var ry := float(b.ry)
		var d := float(b.d)
		if rx < R_RANGE.x - 0.0001 or rx > R_RANGE.y + 0.0001 or ry < R_RANGE.x - 0.0001 or ry > R_RANGE.y + 0.0001:
			out.append("지형 %s: 반지름은 %.1f~%.1fm" % [b.id, R_RANGE.x, R_RANGE.y])
		if not ((d >= D_OUT.x - 0.0001 and d <= D_OUT.y + 0.0001) or (d >= D_IN.x - 0.0001 and d <= D_IN.y + 0.0001)):
			out.append("지형 %s: 깊이는 튀어나옴 %.2f~%.2fm, 들어감 %.2f~%.2fm" % [b.id, D_OUT.x, D_OUT.y, D_IN.x, D_IN.y])
		lo = Vector2(minf(lo.x, float(b.x) - rx), minf(lo.y, float(b.y) - ry))
		hi = Vector2(maxf(hi.x, float(b.x) + rx), maxf(hi.y, float(b.y) + ry))
	if out.is_empty() and not bumps.is_empty():
		var lim := tan(deg_to_rad(MAX_SLOPE_DEG))
		var y := lo.y
		var steep := false
		while y <= hi.y and not steep:
			var x := lo.x
			while x <= hi.x:
				if gradient_of(bumps, Vector2(x, y)).length() > lim:
					steep = true
					break
				x += CHECK_STEP
			y += CHECK_STEP
		if steep:
			out.append("지형이 너무 가팔라요(%d° 넘음): 혹을 떨어뜨리거나 작게 해 주세요" % int(MAX_SLOPE_DEG))
	return out
