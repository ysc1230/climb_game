extends RefCounted
## 잡는 손맛(docs/superpowers/specs/2026-11-19-1-feel-design.md §1.4): 사건 → 소리·진동·가루.

var runner


func _hand_slot(hw: float, matchable := false) -> Dictionary:
	return {"hand_area": {"half_width": hw, "matchable": matchable}}


func test_pick_hand_sizes() -> void:
	var ev := {"type": "grab", "limb": &"LH"}
	var big := GrabFeel.pick(ev, _hand_slot(0.12))
	runner.check(big.sound == &"grab_big" and big.vib_ms == 22 and is_equal_approx(big.vib_amp, 0.7) and big.puff == &"chalk_heavy", "큰 홀드 %s" % [big])
	var mid := GrabFeel.pick(ev, _hand_slot(0.06))
	runner.check(mid.sound == &"grab_mid" and mid.vib_ms == 18 and is_equal_approx(mid.vib_amp, 0.5) and mid.puff == &"chalk", "보통 %s" % [mid])
	var small := GrabFeel.pick(ev, _hand_slot(0.04))
	runner.check(small.sound == &"grab_small" and small.vib_ms == 12 and is_equal_approx(small.vib_amp, 0.35) and small.puff == &"chalk_small", "작은 %s" % [small])
	var m := GrabFeel.pick(ev, _hand_slot(0.04, true))
	runner.check(m.sound == &"grab_big" and m.puff == &"chalk_heavy", "합손 홀드는 큰 홀드 피드백 %s" % [m])


func test_airborne_catch_uses_one_larger_burst() -> void:
	var catch_effect := GrabFeel.pick({"type": "grab", "limb": &"LH", "airborne_catch": true}, _hand_slot(0.04))
	runner.check(catch_effect.puff == &"chalk_dyno", "다이노 손 잡기는 홀드 크기와 무관하게 큰 초크")
	runner.check(GrabFeel.pick({"type": "dyno_catch", "limb": &"LH"}, {}).is_empty(), "같은 잡기에 효과를 중복하지 않음")


func test_pick_foot_and_miss() -> void:
	var f := GrabFeel.pick({"type": "grab", "limb": &"RF"}, {"foot_area": {"half_height": 0.04}})
	runner.check(f.sound == &"step_foot" and f.vib_ms == 12 and is_equal_approx(f.vib_amp, 0.3) and f.puff == &"dust", "발 %s" % [f])
	var miss := GrabFeel.pick({"type": "miss", "limb": &"LH"}, {})
	runner.check(miss.sound == &"miss" and miss.vib_ms == 0 and miss.puff == &"", "헛놓기 %s" % [miss])
	runner.check(GrabFeel.pick({"type": "fall"}, {}).is_empty(), "다른 사건은 없음")


func test_feel_dedupe_same_window() -> void:
	var g := GrabFeel.Gate.new()
	runner.check(g.allow(&"grab_mid", 0.00), "처음 소리")
	runner.check(not g.allow(&"grab_mid", 0.03), "0.08초 안 같은 소리 막음")
	runner.check(g.allow(&"grab_mid", 0.09), "0.08초 뒤 다시")
	runner.check(g.allow(&"step_foot", 0.091), "다른 소리는 따로")
	runner.check(g.allow_vibe(0.00), "처음 진동")
	runner.check(not g.allow_vibe(0.05), "0.08초 안 진동 하나만")


## 한 틱에 여러 손발이 잡으면 가장 센 것 하나만(소리·진동, 작업 1 최종 검토 #4).
func test_strongest_of_tick() -> void:
	var foot := {"sound": &"step_foot", "vib_ms": 12, "vib_amp": 0.3, "puff": &"dust"}
	var big := {"sound": &"grab_big", "vib_ms": 22, "vib_amp": 0.7, "puff": &"chalk"}
	var miss := {"sound": &"miss", "vib_ms": 0, "vib_amp": 0.0, "puff": &""}
	runner.check(GrabFeel.strongest([foot, big]) == big, "발보다 큰 손홀드")
	runner.check(GrabFeel.strongest([miss, foot]) == foot, "헛놓기보다 발")
	runner.check(GrabFeel.strongest([]).is_empty(), "없으면 빈 것")
