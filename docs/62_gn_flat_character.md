# 62. 그래픽 노블 평면 캐릭터 gn_flat·지친 몸 연출(2026-12-17)

## 0. Mac 세션 base4와 겹침(2026-12-17 확인)

- 같은 날 사용자 Mac의 Claude Code 세션이 OpenAI로 새 대머리 캐릭터 4면 그림(**애니 선화**, T자, 양팔 폭 키의 1.19배)을 만들고, 사용자 확인 후 Tripo v3.1(30크레딧)로 `art_source/character/gn_flat/tripo_v1/model.glb`를 만들었다. 그 세션 기록에서 확인했고, 이 글을 쓸 때 원격 브랜치에는 아직 올라오지 않았다.
- 이 문서의 캐릭터도 처음에 base4라고 불러서 폴더가 겹쳤다. **`base4`는 Mac 세션 것으로 두고, 이 문서 것은 `gn_flat`으로 바꿨다**(그림 스크립트 `tools/make_gn_flat_refs.sh`, 폴더 `art_source/character/gn_flat/`). 스크립트는 그림이 이미 있으면 덮어쓰지 않고 멈춘다.
- 그 세션에서 사용자가 정한 규칙(사용자 말): "절대 이후에 트리포에 작업을 맡기기 전에 비율을 다시 수정해선 안돼", "절대 조금의 연장을 해서 어디서 이상하면 안돼". 아래 §4의 3번(뼈대 맞추기로 팔다리 길이를 판정 몸에 맞춤)은 이 규칙과 부딪히므로, 그 세션이 사용자에게 묻고 있는 뼈대 방식(1 모든 캐릭터 새 뼈대, 2 캐릭터별 판정 몸, 3 새 캐릭터만 남기기) 결정을 따른다.
- 스타일은 서로 다르다: 사용자가 이 작업에서 고른 것은 "그래픽 노블 평면", Mac 세션 base4는 애니 선화. 어느 쪽을 쓸지는 사용자 결정이다. 텍스처 평면화(`flatten_tex.py`, CFG `flatten`)와 지친 몸 연출(`strain_motion.gd`)은 캐릭터와 상관없이 쓸 수 있다. base4에 평면화를 켜면 선화의 선도 지워진다.
- 문서 번호도 Mac 세션에서 새로 쓴 문서와 겹칠 수 있다. 합칠 때 번호를 확인한다.

## 1. 사용자 요구

- "캐릭터는 다시 해야할거같아", "cairn 게임 참고해" → 방향안 docs/61.
- "하나씩 진행해보자" → 스타일 "그래픽 노블 평면", 그림 "OpenAI로 만들어"(약 $0.18 안내 후), 지친 연출(숨·떨림) "넣어".

## 2. 정한 것(설계)

- 그림 자세는 **T자 유지**(docs/61 §11.2 정리). 지금 리그 스크립트·게임 코드가 T자를 가정하고, A자 이점은 아직 확인하지 못했다.
- 그림은 평면 색만(음영·근육 선·윤곽선 없음). 그래도 남는 선은 텍스처 평면화가 지운다.
- 손·발은 작은 화면 가독을 위해 키 대비 손 0.11, 발 0.16(그림 요청값). 판정 접점은 그대로(뼈대 맞추기가 맞춘다).

## 3. 만든 것

| 파일 | 내용 | 확인 |
|---|---|---|
| `tools/make_gn_flat_refs.sh` | OpenAI 정면(base3 정면 참고)·뒤·왼쪽 옆 + 오른쪽은 뒤집기. docs/60 §2 그림 규칙 + 평면 색 | **실행 안 함**(이 작업 환경에 OPENAI_API_KEY 없음) |
| `art_source/character/flatten_tex.py` | 색 묶기(k-평균) → 다수결 창으로 가는 선 지우기 → 밝기만 다른 묶음(피부 밝은 면·그늘) 합치기 → 묶음마다 중앙값 한 색 | 합성 그림 시험 통과(피부·회색 한 색, 2px 근육 선·주름 선 지워짐). base3 텍스처로 미리 보기: 선과 그늘 얼룩이 사라지고 피부·속옷 두 색이 됨 |
| `build_tripo_rig.py` `flatten_image` + CFG `flatten` | 재질 단계 끝(채도 다음)에 평면화. CFG에 `"flatten": {"k": 5, "radius": 3}`을 넣은 캐릭터만 | 문법 검사만(Blender 실행 안 함) |
| `game/scripts/presentation/strain_motion.gd` | 숨: 두 손 중 낮은 손 힘으로 지친 정도(0~1) → 0.25~0.8Hz, 폭 3~10mm, 가슴·목·머리·어깨를 몸 위로. 무릎 떨림: 손 힘 위험 경고 중 붙은 발만 ±4mm 10Hz, 발목·발끝(접점)은 그대로 | Godot 실행 안 함 |
| `play_3d.gd` `_pose_targets` | 위 두 가지를 기존 떨림 뒤에 더함. 숨은 떨어지는 중 끔. 무릎 떨림은 경고를 켠 난이도만(고급은 경고 없음 규칙, 기존 손 떨림과 같음) | Godot 실행 안 함 |
| `game/tests/test_strain_motion.gd` | 빠르기·폭 증가, 위상 누적, 숨은 위쪽만, 무릎은 위험·붙은 발만 | **실행 안 함** |

기존 손 떨림(GripWarning 2026-11-19 사용자 지정, 손목·손 ±3/6mm)과 떨어지기 직전 몸통 떨림은 바꾸지 않았다.

## 4. 남은 순서

0. 사용자가 스타일(그래픽 노블 평면 gn_flat / Mac 세션 base4 애니 선화)과 뼈대 방식을 정한다. gn_flat을 안 쓰면 1~4는 건너뛴다.
1. Mac에서 `sh tools/make_gn_flat_refs.sh`(약 $0.18) → 4장 확인.
2. Tripo `multiview_to_model`(**30크레딧**, 사용자 확인 후) → `art_source/character/gn_flat/tripo_v1/model.glb`.
3. 기준점 재기(docs/60 §5 방식) → `CFGS["gn_flat"]`(+ `"flatten": {"k": 5, "radius": 3}`) → `TRIPO_CHAR=gn_flat blender -b --python art_source/character/build_tripo_rig.py`.
4. `data/characters.json`에 gn_flat 추가, `test_character_assembler`에 gn_flat.
5. 통합 확인: 전체 헤드리스 테스트(`godot --headless --path game --script res://tests/run_tests.gd`), 고르기 화면·오르는 자세 캡처, 지친 상태 숨·무릎 떨림 눈으로 확인, 폰 화면.
