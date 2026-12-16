extends RefCounted
## 지친 몸 연출(docs/62): 숨 빠르기·폭, 위상 누적, 무릎만 떨림.

var runner
const SM := preload("res://scripts/presentation/strain_motion.gd")


func test_tiredness_and_breath() -> void:
	runner.check(SM.tiredness(100.0) == 0.0 and SM.tiredness(0.0) == 1.0, "손 힘 100 → 0, 0 → 1")
	runner.check(SM.tiredness(150.0) == 0.0 and SM.tiredness(-5.0) == 1.0, "범위 밖은 자른다")
	runner.check(SM.breath_hz(1.0) > SM.breath_hz(0.0), "지치면 숨이 빨라진다")
	runner.check(SM.breath_amp(1.0) > SM.breath_amp(0.0), "지치면 숨이 깊어진다")
	runner.check(is_equal_approx(SM.breath_lift(0.0, 1.0), 0.0), "위상 0은 내쉰 끝(0)")
	runner.check(is_equal_approx(SM.breath_lift(0.5, 1.0), SM.BREATH_AMP_TIRED), "위상 0.5는 들이쉰 끝(최대)")


func test_phase_accumulates() -> void:
	var p := 0.0
	for i in 60:
		p = SM.advance_phase(p, 0.0, 1.0 / 60.0)
	runner.check(absf(p - SM.BREATH_HZ_REST) < 1e-4, "1초에 0.25바퀴(%.4f)" % p)
	var q := SM.advance_phase(0.95, 1.0, 0.1)
	runner.check(q >= 0.0 and q < 1.0, "위상은 0~1로 돈다(%.3f)" % q)


func test_breath_moves_upper_body_only() -> void:
	var t := {"chest": Vector3.ZERO, "shoulder_L": Vector3.ZERO, "wrist_L": Vector3(1, 0, 0), "ankle_L": Vector3(0, -1, 0)}
	var n := SM.apply_breath(t, Vector3.UP, 0.5, 1.0)
	runner.check(n == 2, "가슴·어깨 2개만(%d)" % n)
	runner.check(is_equal_approx((t.chest as Vector3).y, SM.BREATH_AMP_TIRED), "가슴이 위로 오른다")
	runner.check(t.wrist_L == Vector3(1, 0, 0) and t.ankle_L == Vector3(0, -1, 0), "손목·발목(접점)은 그대로")


func test_knee_tremble_only_attached_in_danger() -> void:
	var t := {"knee_L": Vector3.ZERO, "knee_R": Vector3.ZERO, "ankle_L": Vector3.ZERO}
	runner.check(SM.apply_knee_tremble(t, false, {"L": true, "R": true}, 0.03) == 0, "위험 아니면 안 떤다")
	var n := SM.apply_knee_tremble(t, true, {"L": true, "R": false}, 0.03)
	runner.check(n == 1 and t.knee_R == Vector3.ZERO, "붙은 발 무릎만(%d)" % n)
	runner.check((t.knee_L as Vector3).length() <= SM.KNEE_TREMBLE.x * 1.5, "떨림 폭 ±4mm 안")
	runner.check(t.ankle_L == Vector3.ZERO, "발목(접점)은 그대로")
