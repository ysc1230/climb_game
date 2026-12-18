class_name CharacterAssembler
extends RefCounted
## 캐릭터 외형 고르기(docs/34 §7, 2026-11-11). data/characters.json의 파츠 목록과 저장된 선택(look)으로
## 모듈 glb 안의 메시 중 고른 것만 보이게 한다. 모든 파츠가 같은 뼈대(ClimberCommonRig, RigPose.BONES 17개)에
## 스키닝돼 있어 자세 계산(ClimberPose·RigPose)은 그대로다. 노드는 만들지 않고 보이기만 바꾼다.
## look: {body, hair, top, bottom, chalk, shoes} — 빠지거나 모르는 값은 몸의 기본값으로.

const CATALOG_PATH := "res://data/characters.json"
const SLOTS: Array[String] = ["hair", "top", "bottom", "chalk", "shoes"]

var data := {}


static func load_catalog(path := CATALOG_PATH) -> CharacterAssembler:
	var a := CharacterAssembler.new()
	if FileAccess.file_exists(path):
		var d = JSON.parse_string(FileAccess.get_file_as_string(path))
		if d is Dictionary:
			a.data = d
	return a


## 몸(body)마다 model이 있으면 그것, 없으면 목록의 기본 model.
func model_path(body_id := "") -> String:
	var b := body(body_id) if body_id != "" else {}
	return str(b.get("model", data.get("model", "")))


func bodies() -> Array:
	return data.get("bodies", [])


func slot(id: String) -> Dictionary:
	for s in data.get("slots", []):
		if s.id == id:
			return s
	return {}


func body(id: String) -> Dictionary:
	for b in bodies():
		if b.id == id:
			return b
	return bodies()[0] if not bodies().is_empty() else {}


## 그 몸에서 고를 수 있는 슬롯 파츠: bodies가 없으면 모든 몸, 있으면 그 몸들만(2026-11-16 여성 옷).
func parts_for(sid: String, body_id: String) -> Array:
	var bid := str(body(body_id).get("id", ""))
	return slot(sid).get("parts", []).filter(func(p): return not p.has("bodies") or (p.bodies as Array).has(bid))


## 빠진 값·모르는 값을 채운 완전한 선택.
func normalize(look: Dictionary) -> Dictionary:
	var b := body(str(look.get("body", "")))
	var out := {"body": str(b.get("id", ""))}
	var defs: Dictionary = b.get("defaults", {})
	for sid in SLOTS:
		var parts: Array = parts_for(sid, out.body)
		var want := str(look.get(sid, defs.get(sid, "")))
		var ok := parts.any(func(p): return p.id == want)
		out[sid] = want if ok else (str(defs.get(sid, "")) if parts.any(func(p): return p.id == defs.get(sid, "")) else (str(parts[0].id) if not parts.is_empty() else ""))
	return out


## 슬롯에서 지금 것 다음(step=±1) 파츠 id.
func cycle(look: Dictionary, sid: String, step: int) -> String:
	if sid == "body":
		var ids := bodies().map(func(b): return str(b.id))
		return str(ids[posmod(ids.find(str(look.body)) + step, ids.size())])
	var parts: Array = parts_for(sid, str(look.get("body", "")))
	if parts.is_empty():
		return ""
	var ids := parts.map(func(p): return str(p.id))
	return str(ids[posmod(ids.find(str(look.get(sid, ""))) + step, ids.size())])


func part_name(sid: String, id: String) -> String:
	if sid == "body":
		return str(body(id).get("name_ko", id))
	for p in slot(sid).get("parts", []):
		if p.id == id:
			return str(p.get("name_ko", id))
	return id


## 보일 메시 이름(P_*) 목록.
func visible_meshes(look: Dictionary) -> Array[String]:
	var n := normalize(look)
	var out: Array[String] = [str(body(n.body).get("mesh", ""))]
	for sid in SLOTS:
		for p in parts_for(sid, n.body):
			if p.id == n[sid]:
				out.append_array(part_meshes(p))
	return out


## 파츠가 보이게 할 메시 이름들: meshes(목록), 없으면 mesh 하나(빈 문자열이면 없음).
static func part_meshes(p: Dictionary) -> Array[String]:
	var out: Array[String] = []
	if p.has("meshes"):
		for m in p.meshes:
			out.append(str(m))
	elif str(p.get("mesh", "")) != "":
		out.append(str(p.mesh))
	return out


## 모델 아래 P_* 메시를 고른 것만 보이게 한다. 목록에 없는 P_* 메시도 숨긴다. 반환: 보이게 한 메시 수.
func apply(model: Node, look: Dictionary) -> int:
	var show := visible_meshes(look)
	var shown := 0
	for mi in model.find_children("P_*", "MeshInstance3D", true, false):
		var on := show.has(String(mi.name))
		mi.visible = on
		if on:
			shown += 1
	return shown


## 얼굴 재질(외곽선 없음, 어둡게 칠하지 않음). 시제품은 M_eye·M_mouth·M_pupil, CH02는 M_face_*.
static func is_face_material(mname: String) -> bool:
	return mname.begins_with("M_face") or mname in ["M_eye", "M_mouth", "M_pupil"]


const OUTLINE_DEPTH_PUSH := 0.04  # 텍스처 캐릭터 윤곽 껍데기를 카메라 반대로 미는 거리(m, docs/60 §11)


## 모델의 모든 메시 표면을 툰 셰이더 + 외곽선으로 바꾼다. 색은 colors[재질 이름]이 있으면 그것, 없으면 glb 기본색.
static func style(model: Node, toon_shader: Shader, outline_shader: Shader, ink: Color, colors := {}) -> void:
	for mi in model.find_children("*", "MeshInstance3D", true, false):
		for i in mi.mesh.get_surface_count():
			var m: Material = mi.mesh.surface_get_material(i)
			var mname: String = m.resource_name if m else ""
			var c: Color = colors.get(mname, (m as BaseMaterial3D).albedo_color if m is BaseMaterial3D else Color.GRAY)
			var face := is_face_material(mname)
			var t := ShaderMaterial.new()
			t.shader = toon_shader
			t.set_shader_parameter("wall_pattern", false)
			var tex: Texture2D = (m as BaseMaterial3D).albedo_texture if m is BaseMaterial3D else null
			if tex != null:  # 텍스처 캐릭터(Tripo, docs/36): 색은 텍스처, 그늘은 밝기 비율
				t.set_shader_parameter("use_texture", true)
				t.set_shader_parameter("albedo_tex", tex)
				t.set_shader_parameter("albedo", Color.WHITE)
			else:
				t.set_shader_parameter("albedo", c)
				t.set_shader_parameter("shade", c.darkened(0.15 if face else 0.45))
			var o := ShaderMaterial.new()
			o.shader = outline_shader
			o.set_shader_parameter("ink", ink)
			o.set_shader_parameter("width", 0.0 if face else 0.012)
			if tex != null:
				# 0.04(2026-12-18 사용자 "떨어질때 … 까맣게 몸에서 보이는게 있어"): 착지해 뒤로 누운 자세에서 팔이 몸통 뒤로 가
				# 어깨 살이 접히면 0.025는 껍데기가 겉면을 뚫어 검은 네모·톱니가 보였다. 0.06은 몸에 붙인 팔과 몸통 사이 선이 사라진다.
				o.set_shader_parameter("depth_push", OUTLINE_DEPTH_PUSH)
				o.set_shader_parameter("use_vertex_width", true)
			t.next_pass = o
			mi.set_surface_override_material(i, t)


## 팔을 내린 서 있는 자세(캐릭터 고르기 미리보기, 2026-11-23 사용자 "팔을 들고 있지 말고 내려"). 모델은 T자라
## 위팔을 down_deg만큼 내리고 팔꿈치를 앞(−z)으로 bend_deg 굽힌다. 쉬는 자세(rest)에서 계산해 몇 번 불러도 같다.
static func relax_arms(model: Node, down_deg := 78.0, bend_deg := 12.0) -> void:
	var found := model.find_children("*", "Skeleton3D", true, false)
	if found.is_empty():
		return
	var sk: Skeleton3D = found[0]
	for s in ["L", "R"]:
		var u := sk.find_bone("upperarm_" + s)
		var f := sk.find_bone("forearm_" + s)
		if u < 0 or f < 0:
			continue
		var p_rest := _global_rest(sk, sk.get_bone_parent(u))
		var u_rest := _global_rest(sk, u)
		var f_rest := _global_rest(sk, f)
		# 왼팔(−x)은 +z축으로, 오른팔(+x)은 −z축으로 돌리면 아래로 내려간다
		var u_new := Transform3D(Basis(Vector3.BACK, deg_to_rad(down_deg) * (1.0 if s == "L" else -1.0)) * u_rest.basis, u_rest.origin)
		var f_mid := u_new * (u_rest.affine_inverse() * f_rest)
		var f_new := Transform3D(Basis(Vector3.RIGHT, deg_to_rad(bend_deg)) * f_mid.basis, f_mid.origin)
		sk.set_bone_pose_rotation(u, (p_rest.affine_inverse() * u_new).basis.get_rotation_quaternion())
		sk.set_bone_pose_rotation(f, (u_new.affine_inverse() * f_new).basis.get_rotation_quaternion())


## 뼈의 전역 쉬는 자세(부모 쪽 get_bone_rest를 곱한다). Godot 4.7에서 get_bone_global_rest를 먼저 부르면 그 뒤에 바꾼
## 뼈 자세가 전역 자세에 반영되지 않아(2026-11-23 확인: 손이 T자 그대로) 쓰지 않는다.
static func _global_rest(sk: Skeleton3D, b: int) -> Transform3D:
	var t := Transform3D()
	while b >= 0:
		t = sk.get_bone_rest(b) * t
		b = sk.get_bone_parent(b)
	return t


## 모델 뼈 길이가 지금 판정 몸(Tuning)과 맞는가(±1cm). 다르면 관절에서 메시가 벌어지므로 쓰지 않는다
## (2026-11-11 B안으로 몸 비율을 바꾼 뒤, 옛 비율 모델 CH02·시제품은 캡슐 인형으로 대신한다).
static func compatible(sk: Skeleton3D) -> bool:
	var pairs := [["upperarm_L", "forearm_L", Tuning.ARM_UPPER], ["forearm_L", "hand_L", Tuning.ARM_LOWER]]
	for pr in pairs:
		var a := sk.find_bone(pr[0])
		var b := sk.find_bone(pr[1])
		if a < 0 or b < 0:
			return false
		if absf(sk.get_bone_global_rest(a).origin.distance_to(sk.get_bone_global_rest(b).origin) - float(pr[2])) > 0.01:
			return false
	var leg := leg_shape(sk)
	if leg.is_empty():
		return false
	# 다리(docs/37 §7): 화면 다리 관절은 판정 고관절보다 raise 위, 허벅지+정강이 = 판정 다리 + raise, 발목은 판정 높이
	if leg.raise < -0.001 or absf(float(leg.upper) + float(leg.lower) - (Tuning.LEG_UPPER + Tuning.LEG_LOWER + float(leg.raise))) > 0.01:
		return false
	if absf(float(leg.ankle_y) + Tuning.LEG_UPPER + Tuning.LEG_LOWER) > 0.02:
		return false
	var sh := sk.find_bone("upperarm_R")
	if sh < 0:
		return false
	var o := sk.get_bone_global_rest(sh).origin  # 벽면(x, y)만 본다. 깊이는 모델 팔 중심선을 따른다(Tripo y −0.03)
	return Vector2(o.x, o.y).distance_to(Tuning.SHOULDER_OFFSET) <= 0.02


## 모델 다리 모양(왼다리 휴지 뼈대): raise(골반 관절 위 화면 다리 관절 높이), upper(허벅지), lower(정강이), ankle_y.
static func leg_shape(sk: Skeleton3D) -> Dictionary:
	var ids := ["pelvis", "thigh_L", "shin_L", "foot_L"].map(func(n): return sk.find_bone(n))
	if ids.has(-1):
		return {}
	var p: Array = ids.map(func(i): return sk.get_bone_global_rest(i).origin)
	return {"raise": p[1].y - p[0].y, "upper": p[1].distance_to(p[2]), "lower": p[2].distance_to(p[3]), "ankle_y": p[3].y - p[0].y}


## 파츠 목록의 모델(없으면 path)이 지금 몸과 맞는가. 화면에서 쓸 수 있는 모델인지 미리 볼 때.
func model_compatible(body_id := "") -> bool:
	var path := model_path(body_id)
	if path == "" or not ResourceLoader.exists(path):
		return false
	var m: Node3D = load(path).instantiate()
	var found := m.find_children("*", "Skeleton3D", true, false)
	var ok := found.size() > 0 and compatible(found[0])
	m.free()
	return ok
