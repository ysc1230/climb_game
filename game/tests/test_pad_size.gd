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
	runner.check(is_equal_approx(PlayTest.pad_diameter(1.0, 3), 160.0), "3단계 = 지금 크기 160")
	runner.check(PlayTest.pad_diameter(1.0, 1) < 140.0 and PlayTest.pad_diameter(1.0, 5) > 200.0, "1단계 작게, 5단계 크게")
	runner.check(PlayTest.pad_diameter(1.0, 5) < 0.30 * 900.0, "가장 커도 위아래 패드가 겹치지 않음(중심 간격 0.42 × 900)")


## 패드 위치(2026-12-03, UI 개선 목록 "패드 위치"): 화면 가장자리에서 얼마나 안쪽인지 1~5단계, 3 = 지금(0.11).
func test_pad_inset() -> void:
	var p := Progress.new()
	runner.check(int(p.control_get("pad_inset")) == 3, "기본 3")
	p.set_control("pad_inset", 7)
	runner.check(int(p.control_get("pad_inset")) == 5, "5까지")
	runner.check(is_equal_approx(PlayTest.pad_x(3), 0.11), "3단계 = 지금 위치")
	runner.check(PlayTest.pad_x(1) < 0.11 and PlayTest.pad_x(5) > 0.11, "1단계 바깥, 5단계 안쪽")
	for s in range(1, 6):
		runner.check(PlayTest.pad_x(1) * 1600.0 >= PlayTest.pad_diameter(1.0, s) * 0.5, "가장 바깥·가장 커도 화면 안(%d)" % s)
