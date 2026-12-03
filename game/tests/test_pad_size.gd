extends RefCounted
## 패드 크기 설정(2026-12-03, UI 개선 목록 "패드 크기 설정"): 1~5단계, 기본 3(지금 크기). 저장되고 플레이 화면 패드 지름에 걸린다.

var runner
const PlayTest := preload("res://scenes/play_test.gd")


func test_default_and_clamp() -> void:
	var p := Progress.new()
	runner.check(int(p.control_get("pad_size")) == 3, "기본 3")
	p.set_control("pad_size", 9)
	runner.check(int(p.control_get("pad_size")) == 5, "5까지")
	p.set_control("pad_size", 0)
	runner.check(int(Progress.from_dict(p.to_dict()).control_get("pad_size")) == 1, "1부터, 저장했다 읽어도 그대로")


func test_pad_diameter() -> void:
	# 2026-12-04 사용자 "버튼 크기를 2/3으로 줄여줘": 3단계 160 → 107
	runner.check(is_equal_approx(PlayTest.pad_diameter(1.0, 3), 160.0 * 2.0 / 3.0), "3단계 = 예전 크기의 2/3")
	runner.check(PlayTest.pad_diameter(1.0, 1) < PlayTest.pad_diameter(1.0, 3) and PlayTest.pad_diameter(1.0, 5) > PlayTest.pad_diameter(1.0, 3), "1단계 작게, 5단계 크게")


## 패드 위치(2026-12-03, UI 개선 목록 "패드 위치"): 화면 가장자리에서 얼마나 안쪽인지 1~5단계, 3 = 지금(0.11).
func test_pad_inset() -> void:
	var p := Progress.new()
	runner.check(int(p.control_get("pad_inset")) == 3, "기본 3")
	p.set_control("pad_inset", 7)
	runner.check(int(p.control_get("pad_inset")) == 5, "5까지")
	runner.check(is_equal_approx(PlayTest.pad_x(3), 0.11), "3단계 = 지금 위치")
	runner.check(PlayTest.pad_x(1) < 0.11 and PlayTest.pad_x(5) > 0.11, "1단계 바깥, 5단계 안쪽")
	for s in range(1, 6):
		runner.check(PlayTest.pad_x(1) * 900.0 >= PlayTest.pad_diameter(1.0, s) * 0.5, "세로 화면: 가장 바깥·가장 커도 화면 안(%d)" % s)


## 패드 높이(2026-12-04 사용자 "세로버전", "패드위치 조정을 할수있게"): 손·발 패드를 함께 위아래로 1~5단계, 3이 기본, 클수록 위.
func test_pad_rise() -> void:
	var p := Progress.new()
	runner.check(int(p.control_get("pad_rise")) == 3, "기본 3")
	p.set_control("pad_rise", 8)
	runner.check(int(Progress.from_dict(p.to_dict()).control_get("pad_rise")) == 5, "5까지, 저장했다 읽어도 그대로")
	runner.check(PlayTest.pad_ys(5).x < PlayTest.pad_ys(3).x and PlayTest.pad_ys(1).x > PlayTest.pad_ys(3).x, "클수록 위")
	runner.check(PlayTest.pad_ys(3).x > 0.45, "세로 화면 기본: 엄지가 닿는 아래쪽 절반")
	for rise in range(1, 6):
		var y: Vector2 = PlayTest.pad_ys(rise)
		for s in range(1, 6):
			var r := PlayTest.pad_diameter(1.0, s) * 0.5
			runner.check(y.x * 1600.0 - r > 120.0 and y.y * 1600.0 + r < 1600.0, "세로 900×1600: 위 띠 아래, 화면 안(%d, %d)" % [rise, s])
			runner.check((y.y - y.x) * 1600.0 > 2.0 * r, "손·발 패드 겹치지 않음(%d, %d)" % [rise, s])
