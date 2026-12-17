#!/bin/sh
# 그래픽 노블 평면 캐릭터 gn_flat(docs/62) 4면 그림 만들기. OpenAI 3번(정면·뒤·옆) + 옆 좌우 뒤집기.
# 2026-12-17 사용자: 스타일 "그래픽 노블 평면", 그림 "OpenAI로 만들어"(약 $0.18 안내 후).
# 키는 환경 변수 OPENAI_API_KEY에서만 읽는다(tools/openai_image.py). 저장소 맨 위에서 실행:
#   sh tools/make_gn_flat_refs.sh
set -e
OUT=art_source/character/gn_flat/references
# base4는 Mac 세션이 만든 애니 선화 캐릭터 폴더다(docs/62 §0). 이미 그림이 있으면 덮어쓰지 않고 멈춘다.
if [ -e "$OUT/front.png" ]; then echo "멈춤: $OUT/front.png 이미 있음(덮어쓰지 않음)"; exit 1; fi
mkdir -p "$OUT"
COMMON="Character turnaround sheet for a 3D model, single figure, orthographic (no perspective), centered, same scale and same vertical position in every view, plain flat light-grey background (#d9d9d9), no floor, no shadow. \
GRAPHIC NOVEL FLAT COLOR STYLE: every area is ONE flat color with no shading, no gradients, no highlights, no rim light, no muscle lines, no anatomy lines, no wrinkles, no outlines or ink lines at all, no texture. Only flat color shapes. \
Subject: adult man, slim athletic climber build, completely bald (no hair, no eyebrows drawn as lines), barefoot, wearing only plain charcoal-grey boxer briefs with no logo and no waistband stripe. Skin is one warm light peach color (#f6cfab). \
Pose: strict T-pose, arms straight out horizontally at shoulder height, palms facing down, fingers together and straight (no fists), legs straight with a clear gap between the thighs, feet pointing forward, shoulder-width stance. \
Proportions (height = sole to top of head): 7 heads tall; arm span (fingertip to fingertip) 1.12 x height; shoulder joint at 81% of height; elbow is 0.20 x height from the shoulder joint; crotch at 49% of height; knees at 29% of height; hands slightly large (hand length 0.11 x height) and feet slightly large (foot length 0.16 x height) for readability at small size. \
The whole body including fingertips and feet must fit inside the image with margin."
python3 tools/openai_image.py "$COMMON View: FRONT view, facing the camera. Use the reference only for the body identity; follow the style, pose and proportions written here." "$OUT/front.png" --ref art_source/character/base3/references/front.png
python3 tools/openai_image.py "$COMMON View: BACK view, exactly 180 degrees from the reference front view, same man, same colors, same pose and size." "$OUT/back.png" --ref "$OUT/front.png"
python3 tools/openai_image.py "$COMMON View: SIDE view, the man faces the LEFT side of the image (90 degrees), the near arm points straight at the camera so only its fingertips/shoulder are visible, same man, same colors, same size and height." "$OUT/left.png" --ref "$OUT/front.png" --ref "$OUT/back.png"
python3 -c "from PIL import Image,ImageOps;ImageOps.mirror(Image.open('$OUT/left.png')).save('$OUT/right.png')" 2>/dev/null \
  || sips -f horizontal "$OUT/left.png" --out "$OUT/right.png" >/dev/null
echo "완료: $OUT (front back left right). 다음: 그림 확인 → Tripo(30크레딧, 사용자 확인 후) tools/tripo_multiview.py"
