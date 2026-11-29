# 자연 암벽 지형 구현 계획

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 벽 면이 둥글게 튀어나오고 들어가는 지형(깊이 지도)을 문제에 넣고, 손발 닿기·몸 깊이·힘·발 판정이 그 지형을 따르게 한다.

**Architecture:** 지형은 혹 목록 `[{id, x, y, rx, ry, d}]`이고, 벽면 위 깊이 d(x, y)를 코사인 창의 합으로 정의한다.
- 판정: 정적 `Terrain.current`(문제를 열 때 `ClimbRules.wall_deg`와 같은 자리에서 정함)를 PoseSolver·ClimbRules가 읽는다.
- 화면: 벽을 격자로 나눠 깊이만큼 민다. 볼륨 깊이 함수에 지형 깊이를 더한다.
- 지형이 없으면 모든 함수가 0을 돌려줘 지금과 같다.

**Tech Stack:** Godot 4.7.2 GDScript, 헤드리스 시험(`res://tests/run_tests.gd`), Python 문제 생성기(`tools/routes`).

**Spec:** `docs/superpowers/specs/2026-11-29-rock-terrain-design.md`

## Global Constraints

- 지형이 없는 문제(지금 모든 문제)의 판정·봇 결과가 바뀌면 실패다. Task 2 앞에 기준값을 떠 두고 뒤에 같은지 본다.
- 혹: 반지름 rx·ry 0.2~1.5m, 깊이 d +0.05~+0.45(튀어나옴) 또는 −0.25~−0.05(들어감), 최대 12개.
  - 합친 깊이는 −0.25~+0.5로 자른다. 면 경사 60° 넘으면 검사 오류.
- 만들기 크기: S·M·L = 반지름 0.3·0.6·1.0m. 튀어나옴 깊이 0.15·0.30·0.45, 들어감 −0.10·−0.18·−0.25.
- 볼륨(상자·삼각)은 바꾸지 않는다. 홀드 방향(rot) 판정은 지형이 바꾸지 않는다.
- 답·문서·커밋 메시지는 한국어. 커밋 끝에 Co-Authored-By·Claude-Session 줄.

## Review Focus

1. 지형 없는 문제가 바뀌지 않음: 일반 9문제·수업 10개의 봇 결과(완등·실패 단계·최저 손 힘·도달 여유)와 시험 543개 → Task 2 Step 1·6.
2. 옛 저장 초안·공유 문제(terrain 키 없음)가 그대로 열림 → Task 4 시험 `test_draft_without_terrain_loads`.
3. 겹친 혹이 깊이·경사 한계를 넘음 → 검사 오류 문구로 막고 터지지 않음 → Task 1 시험 `test_terrain_validation`.
4. 움푹한 곳 깊이 놓은 홀드에 손이 안 닿음 → 만들기 점검(경로 탐색)이 "닿지 않음"으로 알림 → Task 4 시험 `test_unreachable_in_dent_reported`.
5. 지형을 떠난 뒤 다음 문제에 지형이 남음(정적 값) → 세션을 열 때마다 `Terrain.current`를 덮어씀 → Task 2 시험 `test_current_reset_on_new_session`.

---

### Task 1: Terrain 계산과 문제 JSON

**Files:**
- Create: `game/scripts/climbing/terrain.gd`
- Modify: `game/scripts/climbing/route_def.gd` (`var terrain`, `_read`에서 읽기, `_validate`에서 검사)
- Test: `game/tests/test_terrain.gd`

**Interfaces:**
- Produces (`class_name Terrain`, 모두 static):
  - `const MAX := 12`, `const SIZES := {"S": [0.3, 0.15, -0.10], "M": [0.6, 0.30, -0.18], "L": [1.0, 0.45, -0.25]}`(반지름, 튀어나옴, 들어감)
  - `static var current: Array = []`
  - `make(id: String, x: float, y: float, rx: float, ry: float, d: float) -> Dictionary`
  - `depth_of(bumps: Array, p: Vector2) -> float`: 합, −0.25~0.5로 자름
  - `gradient_of(bumps: Array, p: Vector2) -> Vector2`: (∂d/∂x, ∂d/∂y), 해석식
  - `slope_deg_of(bumps: Array, p: Vector2) -> float`: `rad_to_deg(atan(∂d/∂y))`(+ = 위로 갈수록 나옴 = 더 가파름)
  - `body_depth_of(bumps: Array, pelvis: Vector2) -> float`: 골반과 가슴(pelvis + (0, RouteDef.CHEST_UP))의 깊이 중 큰 것
  - `body_slope_deg_of(bumps: Array, pelvis: Vector2) -> float`: 그 두 점 경사의 평균
  - `depth(p)`·`slope_deg(p)`·`body_depth(pelvis)`·`body_slope_deg(pelvis)`: `current`를 쓰는 짧은 판
  - `errors(bumps: Array) -> Array[String]`: 개수·반지름·깊이 범위, 5cm 격자 표본의 최대 경사 > 60°
- 한 혹의 모양: q = √(((x−cx)/rx)² + ((y−cy)/ry)²), q < 1이면 d·½(1 + cos πq), 아니면 0.
- `RouteDef.terrain: Array`. JSON 키 `terrain`, 항목 `{id, x, y, rx, ry, d}`. 오류는 `errors`에 "지형: …"으로 넣는다.

- [ ] **Step 1: 실패하는 시험 작성** `test_terrain.gd`
  - `test_shape`: 혹 하나 (0, 2, rx 0.6, ry 0.6, d 0.3)
    - 가운데 깊이 0.3, q=0.5에서 0.15, 반지름 밖 0.
    - 가운데 경사 0. 아래쪽 (0, 1.7)에서 `slope_deg_of` > 0(위로 갈수록 나옴), 위쪽 (0, 2.3)에서 < 0.
  - `test_empty_is_zero`: 빈 목록이면 depth·gradient·slope·body_depth 모두 0.
  - `test_body_depth`: 골반 (0, 1.5) 위 가슴 높이에 혹 → `body_depth_of` = 가슴 깊이.
  - `test_terrain_validation`
    - 13개 → 오류. rx 0.1 → 오류. d 0.6 → 오류.
    - 같은 자리 L 혹 둘(합 0.9) → 깊이는 0.5로 자르고, 경사 60° 넘으면 오류.
    - S·M·L 하나씩은 오류 없음.
  - `test_route_reads_terrain`: `RouteDef.from_dict`(시험 고정 문제 + `terrain` 한 개) → `r.terrain.size() == 1`, 오류 없음. 잘못된 d → `r.errors`에 "지형:".
- [ ] **Step 2: 실행해 실패 확인** — `godot --headless --path game --script res://tests/run_tests.gd -- test_terrain.gd` → `Terrain` 없음으로 실패
- [ ] **Step 3: `terrain.gd`와 RouteDef 읽기·검사 구현**
- [ ] **Step 4: 통과 확인** — 같은 명령 → 실패 0. 전체 시험도 실패 0.
- [ ] **Step 5: 커밋** — "지형 계산(Terrain)과 문제 JSON terrain"

### Task 2: 판정에 지형 넣기

**Files:**
- Modify: `game/scripts/climbing/pose_solver.gd`
  - `contact_dz_range`, `can_reach`, `body_depth`, `body_depth_range`, `clamp_endpoint`, `_search_context`, `_candidate_cost`
  - 모든 `Tuning.CONTACT_DEPTH`·`PELVIS_DEPTH_RANGE`·`PELVIS_DEPTH_PREFERRED` 사용처
- Modify: `game/scripts/climbing/route_def.gd`: `body_angle_at(pelvis: Vector2) -> float`
- Modify: `game/scripts/climbing/climb_session.gd:60,514`, `game/scripts/climbing/route_bot.gd:35,142`, `game/scripts/content/path_explorer.gd:28,237`
- Modify: `game/scripts/climbing/climb_rules.gd` `_apply_fatigue`(발마다 각도)
- Modify: `game/scripts/content/session_bot.gd` `reach_margin`
- Test: `game/tests/test_terrain_rules.gd`

**Interfaces:**
- Consumes: Task 1의 `Terrain.*`, `RouteDef.terrain`
- Produces:
  - `PoseSolver.contact_depth(point: Vector2) -> float` = `Tuning.CONTACT_DEPTH + Terrain.depth(point)`
  - `PoseSolver.pelvis_range(pelvis: Vector2) -> Vector2` = `Tuning.PELVIS_DEPTH_RANGE + Vector2.ONE * Terrain.body_depth(pelvis)`
  - `PoseSolver.pelvis_preferred(pelvis: Vector2) -> float` = `PREFERRED + Terrain.body_depth(pelvis)`
  - `PoseSolver.contact_dz_range(pelvis: Vector2, point: Vector2) -> Vector2` (인자 추가, 호출처 can_reach·session_bot.reach_margin)
  - `RouteDef.body_angle_at(pelvis: Vector2) -> float` = `body_angle(pelvis.y) + Terrain.body_slope_deg_of(terrain, pelvis)`
- 자리마다 바꾸는 값
  - 세션·봇·탐색기가 `ClimbRules.wall_deg`를 처음 정하는 곳에서 `Terrain.current = route.terrain`.
  - 틱마다 각도는 `body_angle_at(pos)`.
- 발: `foot_support`를 합친 뒤 cos을 한 번 곱하던 것을 발마다 곱한다.
  - 각도 = `wall_deg − Terrain.body_slope_deg(body.pos) + Terrain.slope_deg(발 자리)`, cos(clamp 0~90).
  - 지형이 없으면 합·곱이 같아 값이 같다.
- `_candidate_cost`는 뜨거운 길이다. 붙은 접점의 접촉 깊이는 `_search_context`에서 한 번 구해 ctx에 넣는다.

- [ ] **Step 1: 기준값 뜨기**
  - 스크래치 `bots.gd`(일반·수업 모든 문제, 도움 켬/끔: 완등·실패 단계·최저 손 힘·최대 손 사용률·도달 여유)
  - `tools/route_check.gd` 측정값
  - 둘을 `…/scratchpad/terrain/base_*.log`로 저장
- [ ] **Step 2: 실패하는 시험 작성** `test_terrain_rules.gd`
  - `test_hold_on_bump_reachable`: 평면에서 `can_reach` 거짓인 거리의 손 홀드가 그 홀드 아래 혹(d 0.3, 골반 아래에는 없음)이 있으면 참.
  - `test_hold_in_dent_unreachable`: 평면에서 참인 거리(최대 거리 −2cm)가 들어간 곳(d −0.18)이면 거짓.
  - `test_body_pushed_out`: 골반 아래 혹 d 0.3이면 `body_depth_range(...)`의 아래 끝 ≥ 0.20 + 0.3 − 0.001.
  - `test_underside_is_steeper`: 혹 아랫면에 골반 → `route.body_angle_at(p) > route.body_angle(p.y)`. 윗면이면 작다.
  - `test_foot_on_bump_top_supports_more`: 같은 자세에서 발 자리만 혹 윗면 vs 아랫면 → 윗면의 `foot_support`가 크다(`ClimbRules` 한 틱).
  - `test_current_reset_on_new_session`: 지형 문제로 `ClimbSession`을 연 뒤 지형 없는 문제로 열면 `Terrain.current.is_empty()`.
- [ ] **Step 3: 실패 확인** — `-- test_terrain_rules.gd` → 위 시험 실패
- [ ] **Step 4: 구현**(위 Interfaces 그대로)
- [ ] **Step 5: 통과 확인** — `-- test_terrain_rules.gd` 실패 0, 전체 시험 실패 0
- [ ] **Step 6: 기준값과 같음 확인**
  - Step 1 두 로그를 다시 떠 `diff`. 차이 없음이 통과다.
  - 차이가 있으면 지형 0일 때 식이 달라진 곳을 찾아 고친다.
- [ ] **Step 7: 커밋** — "판정이 지형을 따름: 접촉 깊이·몸 깊이·벽 각도·발 각도"

### Task 3: 화면(벽·홀드·몸·카메라·떨어짐)

**Files:**
- Modify: `game/scenes/play_3d.gd` `_build_wall`
  - 지형이 있으면 `_fold_strip` 대신 `_terrain_grid(a, b, from_s, to_s)`를 쓴다.
  - 5cm 격자, z = −0.02 + `Terrain.depth(x, s)`.
- Modify: `game/scripts/climbing/volumes.gd` `depth_near`·`mount_depth`: 결과에 `Terrain.depth(p)`를 더한다. 홀드·몸(ClimberPose)·카메라·떨어지는 몸이 같이 따른다.
- Modify: `game/scripts/presentation/climber_pose.gd`, `game/scenes/play_3d.gd`: `Tuning.CONTACT_DEPTH`만 쓰고 볼륨 깊이를 더하지 않는 곳(조사 목록 play_3d 16·1432·1443·1459·1509·1554, climber_pose 300·316·356·364·413·446)을 하나씩 본다. 벽면 접점이면 `PoseSolver.contact_depth(p)`로 바꾼다.
- 홀드 기울기: `_on_wall`로 붙이는 홀드 basis를 지형 법선 쪽으로 돌린다. 법선 = normalize(−∂d/∂x, −∂d/∂y, 1).

**Interfaces:**
- Consumes: Task 1·2 (`Terrain.depth`, `Terrain.gradient_of`, `PoseSolver.contact_depth`)
- Produces: `play_3d._terrain_grid(a: Vector2, b: Vector2, from_s: float, to_s: float) -> ArrayMesh`

- [ ] **Step 1: 실패하는 시험 작성** `test_terrain_view.gd`
  - `test_grid_follows_depth`: 지형 문제로 play_3d를 띄운다(시험 고정 문제 + 혹). `_terrain_grid` 정점 중 혹 가운데에 가장 가까운 정점의 벽 법선 방향 거리가 0.3 ± 0.02.
  - `test_hold_on_bump_mounted`: 혹 위 홀드 노드 위치의 벽 깊이가 `contact_depth`와 ± 0.02.
  - 띄우기는 기존 시험이 play_3d를 쓰는 방식을 따른다(`grep -l play_3d.tscn game/tests`).
- [ ] **Step 2: 실패 확인**
- [ ] **Step 3: 구현**
- [ ] **Step 4: 통과 + 전체 시험 실패 0**
- [ ] **Step 5: 눈으로 확인**
  - 스크래치 `shot.gd`로 지형 고정 문제를 1600×720으로 찍는다(혹 아래·위·움푹한 곳에 몸이 있을 때).
  - 몸이 벽을 뚫거나 홀드가 떠 있으면 고친다.
- [ ] **Step 6: 커밋** — "지형 화면: 벽 격자, 홀드·몸·카메라가 지형 깊이를 따름"

### Task 4: 만들기 화면

**Files:**
- Modify: `game/scripts/editor/route_draft.gd`
  - `var terrain`, `place_terrain`, `move_terrain`, `remove_terrain`
  - 스냅샷·`to_dict`·`from_dict`·문제 사전(`"terrain"`)·변경 키
  - `problems()`에 `Terrain.errors`
- Modify: `game/scenes/editor_ui.gd`
  - `TYPES`에 "terrain"(이름 "지형")
  - 모양 버튼 "튀어나옴"/"들어감"(볼륨의 상자/삼각 자리), 크기 S·M·L
  - 놓기·끌기·지우기는 볼륨과 같은 흐름
- Modify: `game/scenes/editor_view.gd`: 지형이 바뀌면 벽·홀드를 다시 만든다(볼륨처럼 `deco` 키에 `str(d.terrain)`).
- Test: 만들기 초안 시험 파일(`grep -l "place_volume" game/tests`)에 추가

**Interfaces:**
- Consumes: Task 1 `Terrain.make`, `Terrain.SIZES`, `Terrain.errors`, `Terrain.MAX`
- Produces:
  - `RouteDraft.place_terrain(kind: String, x: float, y: float, size: String) -> String`(kind "bump"/"dent", id "T01"…, MAX면 "")
  - `move_terrain(id: String, x: float, y: float) -> void`
  - `remove_terrain(id: String) -> void`
  - `terrain_at(p: Vector2) -> String`(가장 깊이 절댓값이 큰 혹)

- [ ] **Step 1: 실패하는 시험 작성**
  - `test_place_move_remove_terrain`: 놓기 → 문제 사전 `terrain`에 {rx 0.6, d 0.3}(M 튀어나옴). 옮기기 → x·y. 지우기 → 빔. 되돌리기·다시하기(스냅샷) 왕복.
  - `test_draft_without_terrain_loads`: `terrain` 키 없는 옛 사전 `from_dict` → 오류 없이 빈 목록.
  - `test_unreachable_in_dent_reported`: 시작 자리 위 1.6m 손홀드 하나를 큰 움푹(d −0.25) 가운데에 둔다 → `problems()`에 그 홀드가 닿지 않는다는 항목. 같은 자리 평면이면 그 항목이 없다.
  - `test_terrain_limit`: 13번째 `place_terrain` → "".
- [ ] **Step 2: 실패 확인**
- [ ] **Step 3: 구현**(RouteDraft → editor_ui → editor_view)
- [ ] **Step 4: 통과 + 전체 시험 실패 0**
- [ ] **Step 5: 눈으로 확인**: 스크래치에서 `tools/capture_editor.gd`로 만들기 화면 캡처. 팔레트에 "지형", 혹이 벽에 보임.
- [ ] **Step 6: 커밋** — "만들기: 지형 도구(튀어나옴·들어감, S·M·L)"

### Task 5: 공식 바위 문제와 배포

**Files:**
- Modify: `tools/routes/gen_routes.py`(`"terrain" in r` → `d["terrain"]`), `tools/routes/concept_specs.py`(새 문제)
- Create(생성): `game/data/routes/general/G_V5_12.json`
- Modify: `docs/52_overhang_experiment.md`, `game/project.godot`, `game/export_presets.cfg`(0.64)

**Interfaces:**
- Consumes: Task 1~4 전부

- [ ] **Step 1: 문제 설계**
  - G_V5_12 "바위 혹", wall_style "rock", 수직 벽.
  - 1.4~2.4m 가운데 큰 혹(L, d 0.45, rx 1.0·ry 0.7).
  - 혹 아랫면 언더·사이드풀로 들어가 혹 윗면 발로 올라선다. 탑은 혹 위 저그.
- [ ] **Step 2: 생성·검사**
  - `tools/routes/check.sh G_V5_12`: 통과, 봇 완등(도움 켬/끔), 최저 손 힘 V5 근처(39) ~ V6(26) 사이.
  - 안 되면 홀드 위치만 고친다(측정값을 0까지 좇지 않음).
- [ ] **Step 3: 점수 기준값** — `godot --headless --path game --script res://tools/score_ref.gd -- --write G_V5_12 | python3 tools/score_ref_write.py`
- [ ] **Step 4: 전체 시험 실패 0**, 플레이 캡처(혹 아래·혹 위)
- [ ] **Step 5: 기록·버전 0.64·커밋·푸시·APK·릴리스**(배포 절차 그대로)
