# 실험실 리소스를 게임으로 가져오기

채택한 리소스만 이관한다. 도구는 두 프로젝트 밖에 두고 게임에는 실행에 필요한 결과물만 넣는다.

1. 실험실에서 원본과 후보를 비교하고 채택할 리소스, 원본 커밋, 사용 권한을 확인한다.
2. 장면이 참조하는 메시, 텍스처, 재질, 스크립트, 뼈대와 애니메이션 의존성을 확인한다. 예를 들어 실험실의 Trooper 장면은 공통 맵을 상속하므로 캐릭터 모델만 필요할 때는 해당 메시에서 출발한다.
3. 채택한 파일과 필요한 의존 파일을 게임에 복사하고 게임의 `res://` 기준으로 참조를 연결한다. `.godot/` 캐시와 워크숍 사용자 데이터는 제외한다.
4. 게임만 있는 새 복사본에서 가져오기, 시작 검사, 실제 적용 장면을 확인한다. 출처, 버전과 확인한 결과를 [게임 개발일지](../../game/개발일지.md)에 기록한다.

## 백운시 Polyfork 모델

[입력 목록](polyfork/catalog.json)의 파일과 [원본 폴더](polyfork/source/)를 함께 관리한다. 정류장은 한국어로 교체한 GLB를 입력으로 쓴다. 원본이나 변환기를 수정했을 때 첫 줄로 다시 만들고, 사본만 확인할 때는 두 번째 줄부터 실행한다. Godot 4.7.2에서 저장소 루트를 기준으로 실행한다.

```sh
godot --headless --path lab --script "$PWD/tools/resource_export/polyfork/build.gd"
godot --headless --path lab --script "$PWD/tools/resource_export/polyfork/build.gd" -- --check
godot --headless --path lab --script "$PWD/tools/resource_export/polyfork/test.gd"
godot --headless --path game --script "$PWD/tools/resource_export/polyfork/test.gd"
godot --path lab res://scenes/polyfork_preview.tscn
```

변환본과 `NOTICE.txt`는 두 프로젝트의 `assets/polyfork/`에 둔다. 변환기는 원본 해시, 양쪽 사본과 저작자 표시를 비교한다. 검사는 세부 부품을 포함한 삼각형 수, 재질, 정류장 텍스처와 바퀴를 확인한다. 미리보기에서는 **← →**로 선택하고 스페이스로 회전한다. 새 품목을 넣으면 목록과 검사, 미리보기를 함께 갱신한다. [본편 적용과 검수](../../docs/decisions/0034-baegun-polyfork.md)

## 103동 주차장

[주차장 제작 파일](parking/)과 감귤 포스터를 수정한 다음 저장소 루트에서 아래 명령을 실행한다. Python 3 표준 라이브러리와 Godot 4.7.2가 필요하다. 첫 명령은 실험실의 `assets/parking/courtyard.scn`과 비교용 `layout.json`을 다시 만들고 게임으로 장면을 복사한다. 기존 실험실 장면을 복사만 하려면 `--sync`를 붙인다. `--check`는 두 장면의 바이트가 같은지 읽기만 한다.

```sh
python3 tools/resource_export/parking/build.py
python3 tools/resource_export/parking/build.py --check
godot --headless --path lab --fixed-fps 60 --script res://tests/parking_assets_test.gd
godot --headless --path game --fixed-fps 60 --script res://tests/parking_test.gd
godot --headless --path game --fixed-fps 60 --script res://tests/parking_input_test.gd
```

게임 실행 시 Python은 필요 없다. [배치와 충돌 규칙](../../docs/decisions/0005-parking.md)을 바꿀 때는 실험실 미리보기와 양쪽 자동 검사도 확인한다.

## 순찰병

실험실의 기존 Claude Trooper와 소총을 주차장에서도 사용한다. `lab/assets/patrol/trooper.tscn`과 `trooper.gd`가 표시 원본이다. [이관 도구](export_patrol.gd)는 실험실에서 원래 비율에 맞춘 모션에 양손 보정을 적용하고 스킨·소총·모션을 저장한다. 게임에는 기본 Trooper 메시와 공통 뼈대, 완성된 표시 장면과 의존 파일을 복사한다. 게임의 시야·순찰 코드는 실험실에 들어가지 않는다.

저장소 루트에서 실험실을 먼저 가져온 뒤 필요할 때 첫 명령으로 재생성한다. 두 번째 명령은 원본과 생성 파일의 해시, 두 프로젝트의 파일 일치를 확인한다. 실제 게임과 실험실 모두 상대 프로젝트 없이 실행된다.

```sh
godot --headless --path lab --script "$PWD/tools/resource_export/export_patrol.gd"
godot --headless --path lab --script "$PWD/tools/resource_export/export_patrol.gd" -- --check
godot --headless --path lab --fixed-fps 60 --script res://tests/patrol_assets_test.gd
godot --path lab res://scenes/parking_preview.tscn
```

미리보기에서 **6**을 눌러 정지와 보행, 소총을 내렸을 때와 들어 올렸을 때의 자세를 살핀다. 세 번째 병사에게 붙인 손전등은 `lab/assets/patrol/search_light.tscn`에서 이관한다. 게임에서는 차에 가려진 병사의 모델을 숨겨도 빛이 닿은 바닥은 보여야 하므로 손전등을 모델과 같은 부모 아래 둔다.

## 소총 발사와 피격 효과

본편에서 만든 손 장비와 폭발·접촉 효과는 이관 방향이 다르다. 아래 전투 이관 명령이 `game/src/character/held.gd`, `game/src/combat/blast.gd`, `game/src/combat/contacts.gd`와 각 UID를 `lab/assets/combat/`에 복사한다. 검사 모드에서는 양쪽 파일의 SHA-256을 비교한다. 장비 착용과 실제 피해 판정은 본편에서 검사한다.

기존 순찰병의 총열 끝과 양손 보정은 위의 순찰병 절차로 이관한다. 아래 명령은 실험실 `scenes/player.tscn`의 총구, 탄피·탄창·탄착 장면을 `assets/combat/` 아래 독립 장면 4개로 굽는다. 게임에는 이 장면과 공용 효과 스크립트, 셰이더, `assets/audio/pack/`에서 고른 전투음 42개와 콘크리트 걷기·달리기 각 5개, 해당 WAV의 가져오기 설정을 복사한다.

실험실에서 `run_sound_test.bat`를 열면 COMBAT 항목에서 주차장에 쓰는 `shot`(기존 총성), `raise`(장비), `pass`(근접 통과), `brass`(탄피)를 들을 수 있다. `report`(잔향을 더한 총성)와 `casing`(기존 탄피)도 비교할 수 있다. 새 음원을 추가할 때는 먼저 실험실에서 가져오기를 실행해 WAV의 UID를 만든다.

```sh
godot --headless --path lab --import
godot --headless --path lab --script "$PWD/tools/resource_export/export_combat.gd"
godot --headless --path game --import
godot --headless --path lab --script "$PWD/tools/resource_export/export_combat.gd" -- --check
godot --headless --path lab --fixed-fps 60 --script res://tests/rifle_aim_test.gd
godot --headless --path lab --fixed-fps 60 --script res://tests/shot_fx_test.gd
godot --headless --path game --fixed-fps 60 --script res://tests/shot_alignment_test.gd
godot --headless --path game --fixed-fps 60 --script res://tests/shot_sound_test.gd
```

`-- --check`는 실험실의 `assets/combat/source.json`에 기록한 원본과 생성 장면의 해시, 두 프로젝트의 이관 대상 파일을 검사한다. 실험실에서 `res://scenes/parking_preview.tscn`을 열고 6을 누른 뒤 Space로 세 번째 병사의 총구와 반동을 확인한다. 실제 차량 차폐와 피해는 게임에서 검사한다.

## 폐공단 회수반과 운반 상자

[기존 고정 착장](../../lab/assets/character/salvage/) 6종이 원본이다. [이관 도구](export_salvage.gd)가 실험실 `assets/character/salvage_light/`에 경량형 장면을 만든다. 같은 폴더에 있는 운반 상자와 생성된 장면, 실험실 `scripts/salvage_motion.gd`와 UID를 게임의 `assets/character/salvage_light/`로 복사한다. 게임에서는 동작 파일 이름이 `motion.gd`다. 두 프로젝트의 피부 텍스처가 서로 다르면 아래 민간인 이관 절차부터 확인한다.

```sh
godot --headless --path lab --script "$PWD/tools/resource_export/export_salvage.gd"
godot --headless --path lab --script "$PWD/tools/resource_export/export_salvage.gd" -- --check
godot --headless --path lab --fixed-fps 60 --script res://tests/salvage_light_test.gd
godot --headless --path lab --fixed-fps 60 --script res://tests/salvage_test.gd
godot --headless --path game --fixed-fps 60 --script res://tests/salvage_crew_test.gd
```

두 번째 명령은 실험실에 기록된 생성 전후 해시와 양쪽 파일의 일치를 읽기만 한다. 미리보기에서 **7**은 경량형, **8**은 기존형, **Q/E**는 회전이다. 두 착장을 바꿔도 같은 각도와 확대율이 유지된다.

## 남녀 인체와 옷, 장비 동기화

[기준과 역할](../../docs/decisions/0004-shared-body-fit.md)에 맞춰 다음 원본을 고친다. 동기화 도구는 표에 적힌 방향으로 복사하므로 복사본을 직접 편집하면 다음 실행 때 덮어쓰인다. 게임과 실험실은 각자 받은 결과물만으로 실행할 수 있다.

| 원본 위치 | 대상 |
|---|---|
| 실험실 `assets/character/body/`, `clothing/` | 게임의 남녀 인체와 피부, 13개 옷·장비의 메시, 마스크, 색상과 아이콘 |
| 실험실 `tools/soldier_pose.gd`, `shaders/character_layer.gdshader` | 게임의 설계 자세와 피부 재질 |
| 게임 `src/character/body_fit.gd`, `civilian_style.gd`, `garment.gdshader` | 실험실의 체형 계산, 세트와 색상, 머리카락, 옷 재질 |
| 실험실 뼈대·부위 및 장비 정의와 공통 체형 계산 | 양쪽의 `skeleton.scn`, `catalog.tres`, `fits.res` |

Godot 4.7.2로 저장소 루트에서 실행한다. 처음에는 `godot --headless --path lab --import`를 실행한다. 팔다리 단면이나 시보리, 제작용 입력 파일을 바꾼 경우 먼저 아래 두 빌더로 기준 메시를 다시 만든다. 빌더는 `lab/tools/bodykit/out/`에 들어 있는 원본을 읽는다.

```sh
godot --headless --path lab --script res://tools/bodykit/build_body.gd
godot --headless --path lab --script res://tools/bodykit/build_clothing.gd
```

기본 부츠 밑창의 경계를 바꿀 때는 먼저 `python3 lab/tools/bodykit/make_clothing.py`로 제작용 기본복 파일을 다시 만들고 위의 옷 빌더를 실행한다. 이 과정은 기존 남녀 인체 자료와 `sheet_body.py`의 Python 의존성을 사용한다. 만들어 둔 파일로 게임을 실행하거나 동기화할 때는 Python이 필요하지 않다.

공용 리소스를 변경한 뒤에는 동기화하고 양쪽을 검사한다.

```sh
godot --headless --path lab --script "$PWD/tools/resource_export/export_civilians.gd"
godot --headless --path game --import
godot --headless --path lab --script "$PWD/tools/resource_export/export_civilians.gd" -- --check
godot --headless --path lab --fixed-fps 60 --script res://tests/body_fit_test.gd
godot --headless --path game --fixed-fps 60 --script res://tests/appearance_test.gd
godot --headless --path game --fixed-fps 60 --script res://tests/wardrobe_test.gd
godot --headless --path game --fixed-fps 60 --script res://tests/posture_test.gd -- --motion
godot --headless --path game --fixed-fps 60 --script res://tests/gait_test.gd
```

- [자세 검사](../../game/tests/posture_test.gd)는 남녀 10개 체형에서 어깨와 무릎, 손가락, 양발 고정, 첫걸음과 인체·기본복·군복·조끼 조합의 겨드랑이 단면을 확인한다. `-- --motion`을 붙이면 기본 셔츠의 동작 310개 표본도 측정한다. [측정 기준과 비교 화면](../../docs/decisions/0035-civilian-posture.md)
- `-- --check`는 파일을 쓰지 않는다. 복사 대상이 다르거나, 뼈대와 장비 정의 또는 미리 계산한 72세트가 원본과 어긋나면 실패한다. 개발 중에 실행하는 검사이며 실시간 파일 감시는 하지 않는다.
- 새 옷은 실험실의 `clothing/<아이템>/item.json`과 남녀별 메시·마스크, 색상 텍스처와 아이콘을 준비한다. 게임의 착장 선택기 이름과 검사 수량을 갱신한다. 실험실에 등록하지 않은 게임 장비 폴더는 누락을 막기 위해 검사에서 알린다.
- 실험실에서는 Base·Trooper 남녀의 F2, 게임에서는 F2·F3·F4와 Tab으로 확인한다. 소매와 장갑, 허리와 벨트, 무릎과 부츠를 확인한다.

## 아이템 아이콘

[그림 목록](../../docs/art/baegun-item-icons.png)과 [검사 범위](../../docs/decisions/0036-civilian-profile-and-icons.md)를 참고한다. 원화 코드는 `tools/item_icons/` 아래에 있다. 기존 의류 `thumb.res`와 별개로 [아이콘 순서](../../game/assets/items/icons.gd)의 각 칸에 같은 ID를 가진 그림을 배치한다. 한 칸의 원화 좌표는 128단위이며 PNG는 256px다. 새 아이템은 목록, 그림, 배치를 함께 추가한다.

저장소 루트에서 실행한다. 원화 변경 시에는 Node.js, Inkscape와 Noto Sans CJK KR 글꼴을 사용한다. 일반 플레이에는 제작 도구가 필요 없다.

```sh
node tools/item_icons/build.mjs
godot --headless --path game --import
godot --headless --path lab --import
node tools/item_icons/build.mjs --check
godot --headless --path game --fixed-fps 60 --script res://tests/item_icons_test.gd
godot --headless --path lab --fixed-fps 60 --script res://tests/outfit_test.gd
```

첫 명령은 본편과 실험실의 `assets/items/sheet.png`를 갱신하고 본편의 `icons.gd`를 실험실에 복사한다. `--check`는 Inkscape 없이 원화와 PNG 해시, 등록 ID, 양쪽 사본을 대조한다. 가져오기 설정은 두 프로젝트 모두 밉맵을 켜고 프로젝트별 UID를 유지한다.

## 바닥 물품

본편의 물품 아이콘 목록과 손에 드는 무기 모양을 기준으로 [생성기](ground/build.gd)가 양쪽 `assets/items/ground.res`를 갱신한다. 첫 줄은 다시 제작할 때만 사용한다. 양쪽의 아이콘부터 동기화하고 저장소 루트에서 실행한다.

```sh
godot --headless --path game --script "$PWD/tools/resource_export/ground/build.gd"
godot --headless --path game --script "$PWD/tools/resource_export/ground/test.gd"
godot --headless --path lab --script "$PWD/tools/resource_export/ground/test.gd"
cmp game/assets/items/ground.res lab/assets/items/ground.res
godot --headless --path game --fixed-fps 60 --script res://tests/ground_items_test.gd
godot --path lab --rendering-method gl_compatibility --script "$PWD/tools/resource_export/ground/preview.gd" -- --save="$PWD/docs/art/baegun-ground-items.jpg"
```

마지막 줄은 화면과 한글 글꼴이 있는 환경에서 [모델 목록](../../docs/art/baegun-ground-items.jpg)을 다시 찍는다. 물품 추가 시에는 모델 수 검사와 [표시 규칙](../../docs/decisions/0038-ground-items.md)도 함께 검토한다.

## 소리

주먹과 밟기 각 4종, 휘두름·파이프·칼 각 3종은 `lab/assets/audio/pack/melee/`, 폭발은 `lab/assets/audio/pack/combat/blast/`에 있다. 현재 동기화 대상은 WAV 271개, 오디오 관리자와 버스다. [명중과 헛치기 비교](../../docs/design/impact-motion.md)를 함께 확인한다.

비와 처마, 천둥, 문 걸쇠와 가방·옷감·공구, 파이프와 칼의 음원 18개는 `python3 lab/tools/make_field_sounds.py`로 다시 만들 수 있다. NumPy와 SciPy를 사용한다. 실험실 가져오기 후 `python3 tools/resource_export/audio_sync.py`, 본편 가져오기, 같은 명령에 `--check`를 붙인 검사 순으로 진행한다.

원본은 `lab/assets/audio/` 아래의 WAV, `lab/scripts/audio/audio_manager.gd`, `lab/default_bus_layout.tres`다. [사운드 이관 기록](../../docs/decisions/0020-material-audio.md)에서 재질별 파일과 검수 경로를 확인한다. 아래 명령은 저장소 루트에서 실행한다.

```sh
python3 tools/resource_export/audio_sync.py
python3 tools/resource_export/audio_sync.py --check
godot --headless --path game --import
godot --headless --path game --fixed-fps 60 --script res://tests/district_audio_test.gd
```

`--check`는 원본마다 본편에 똑같은 파일이 있는지 검사한다. 동기화는 바뀐 파일만 복사하며 본편 고유 파일은 지우지 않는다. 콘크리트·금속·나무·자갈의 걷기와 달리기는 편집한 WAV를 보존한다. 발사 연출의 공용 파일은 기존 `export_combat.gd` 검사도 함께 돌린다.
