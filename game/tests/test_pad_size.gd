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


## 패드 자리(2026-12-04 사용자 "수치로 변경하는게 아니라 실제 인게임 화면을 가정해서 보여주고 사람이 직접 이동해서 설정"):
## 오르기 화면에서 패드를 끌어 놓으면 화면 비율로 저장된다. 없으면 기본 자리.
func test_pad_pos_default_and_save() -> void:
	var size := Vector2(900, 1600)
	var r := PlayTest.pad_diameter(1.0, 3) * 0.5
	var p := Progress.new()
	var c: Dictionary = PlayTest.pad_centers(size, p.control_get("pad_pos"), r, 1.0)
	runner.check(c[&"LH"].x < c[&"RH"].x and c[&"LH"].y < c[&"LF"].y, "기본: 손 위·발 아래, 왼쪽·오른쪽")
	runner.check(c[&"LH"].y > size.y * 0.45, "기본: 엄지가 닿는 아래쪽 절반")
	c[&"RF"] = Vector2(600, 1300)
	p.set_control("pad_pos", PlayTest.pad_ratios(c, size))
	var back: Dictionary = PlayTest.pad_centers(size, Progress.from_dict(p.to_dict()).control_get("pad_pos"), r, 1.0)
	runner.check(back[&"RF"].distance_to(Vector2(600, 1300)) < 0.5, "옮긴 자리가 저장했다 읽어도 그대로")
	runner.check(back[&"LH"].distance_to(c[&"LH"]) < 0.5, "안 옮긴 패드도 그대로")
	p.set_control("pad_pos", {})
	runner.check((p.control_get("pad_pos") as Dictionary).is_empty(), "처음대로")


func test_pad_pos_clamped_and_bad_values() -> void:
	var size := Vector2(900, 1600)
	var r := PlayTest.pad_diameter(1.0, 5) * 0.5
	var c: Dictionary = PlayTest.pad_centers(size, {"LH": [-1.0, -1.0], "RF": [2.0, 2.0]}, r, 1.0)
	runner.check(c[&"LH"].x >= r - 0.01 and c[&"LH"].y >= PlayTest.PAD_TOP + r - 0.01, "화면 밖·위 띠로 못 감")
	runner.check(c[&"RF"].x <= size.x - r + 0.01 and c[&"RF"].y <= size.y - r + 0.01, "아래·오른쪽 밖으로 못 감")
	var p := Progress.new()
	p.set_control("pad_pos", {"LH": "x", "ZZ": [0.5, 0.5], "RH": [0.7, 0.4]})
	var d: Dictionary = p.control_get("pad_pos")
	runner.check(d.size() == 1 and d.has("RH"), "이상한 값은 버림")


## 패드 맞추기 화면(오르기 화면 그대로): 패드를 끌면 그 패드만 따라오고 손발은 움직이지 않는다. 떼면 저장할 자리.
func test_pad_setup_drag() -> void:
	var n: Node2D = PlayTest.new()
	n.route = RouteDef.load_json(PlayTest.DEFAULT_ROUTE)
	n.session = ClimbSession.new(n.route)
	n.pad_setup = true
	var size := Vector2(900, 1600)
	var r := PlayTest.pad_diameter(1.0, 3) * 0.5
	var c: Dictionary = PlayTest.pad_centers(size, {}, r, 1.0)
	for limb in c:
		n.router.set_pad(limb, c[limb], r * 2.0)
	var start: Vector2 = c[&"LF"]
	n._pad_setup_event(0, start + Vector2(10, 0), "down", size)
	n._pad_setup_event(0, start + Vector2(210, -90), "drag", size)
	runner.check(n.router.pads[&"LF"].center.distance_to(start + Vector2(200, -90)) < 0.5, "누른 자리 그대로 끌려옴")
	runner.check(n.router.active_limbs().is_empty() and n.session.limbs[&"LF"].state != "Dragging", "손발은 움직이지 않음")
	var saved: Dictionary = n._pad_setup_event(0, start + Vector2(210, -90), "up", size)
	runner.check(absf(float(saved["LF"][0]) - (start.x + 200) / size.x) < 0.001, "뗀 자리를 화면 비율로 저장")
	n._pad_setup_event(1, Vector2(450, 300), "down", size)
	n._pad_setup_event(1, Vector2(450, 600), "drag", size)
	runner.check(n.router.pads[&"RH"].center.distance_to(c[&"RH"]) < 0.5, "패드 밖에서 끌면 아무 패드도 안 움직임")
	n.free()
