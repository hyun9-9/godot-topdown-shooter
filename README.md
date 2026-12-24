# Godot 탑다운 프로젝트

이 저장소에는 Godot 4.7.2 프로젝트 두 개가 있다. Godot 프로젝트 관리자에서 작업할 폴더의 `project.godot`을 연다.

| 목적 | 프로젝트 파일 | Windows에서 실행 | 에디터 열기 |
|---|---|---|---|
| 기존 리소스 실험실 | [lab/project.godot](lab/project.godot) | `lab\run_game.bat` | `lab\open_editor.bat` |
| 실제 게임 | [game/project.godot](game/project.godot) | `game\run_game.bat` | `game\open_editor.bat` |

실험실에서는 **Claude Trooper**가 기본이며 열 번째 카드에서 **Claude Trooper Light**를 고를 수 있다. 워크숍은 `lab\run_workshop.bat`, 소리 비교는 `lab\run_sound_test.bat`로 연다.

**실험실에서 체형 확인** · Base Male/Female 또는 Trooper Male/Female로 시작해 **F2**를 누른다. 상단에서 체형을 고르고 하단에서 **Civilian**(기본복), **Armored**(경계복), **Trooper**(전술복)를 고른다. 기존 **Basic**은 기본 장갑까지 포함하는 실험실용 세트다. 실험실은 캐릭터별로 체형과 착장을 기억한다.

## 처음 실행할 때

**[동부 지도와 일곱 권역](docs/decisions/0025-east.md)** · M에서 목적지를 표시한다. F5는 주민 조직, M은 현재 지역의 세력 활동, F11은 근거리 방이다. 방장이 저장을 이어갈 때는 L로 먼저 불러온다.

**[주차장부터 산길까지](docs/decisions/0024-expedition.md)** · 오른쪽 아래 노란 띠 공구함에 한 걸음 다가가 **E**, **I**로 가방을 열고 파이프와 장갑을 선택한다. 남쪽 차단기 너머 첫 도로 오른쪽 상자에서 권총과 탄약을 얻는다. 기존 저장본은 새로 저장하기 전에 **L**로 불러온다. [로드맵과 구현 범위](docs/roadmap/README.md) · [타격감과 동작 검수](docs/design/impact-motion.md)

[103동 생존 안내](docs/decisions/0017-neighborhood.md)에서 첫 귀가와 외출, 가족 대피와 계단 추격을 확인한다. Windows와 Linux용 [내보내기 설정](game/export_presets.cfg)을 포함한다. 배포본은 압축을 풀어 실행 파일과 ZZZ.pck를 같은 폴더에 둔다. 에디터로 작업할 때는 Godot 4.7.2에서 game/project.godot을 연다.

**재질별 발소리를 들으려면** `godot --path game -- --surfaces`로 시작해 D로 화단을 따라간다. 자갈·모래·잔디를 지나며 걷거나 Shift로 달린다. [현관 금속판과 세대 마루, 녹화 검수 경로](docs/decisions/0020-material-audio.md)도 확인할 수 있다.

**문부터 시험하려면** `godot --path game -- --walk`로 시작한다. [연속 보행 안내](docs/decisions/0018-walk.md)에서 전체 동선과 검수 방법을 확인한다.

**301호부터 시험하려면** `godot --path game -- --family`로 시작한다. 문을 열고 좌우로 움직여 [실내 시야](docs/decisions/0019-indoor-sight.md)를 확인한다. 복도 오른쪽에 있는 가족과 E로 대화하고 오른쪽 계단부터 따라간다.

**첫 주차장의 F8**로 계단 추격 연습을 연다. 오른쪽 계단으로 바로 내려갈 때와 발각된 뒤 내려갈 때를 비교한다. 두 명을 피하려면 한 층 더 내려가거나 방문을 닫아 본다. **Space**로 서 있는 상태에서 정면의 근접 공격자를 밀친다. 연습에서 F8은 다시 시작, Esc는 첫 주차장으로 복귀다.

## 103동 주차장 · 순찰병과 검문

`game/project.godot`을 열고 **F5**를 누르면 민간인 한 명으로 주차장 차단기 앞에서 시작한다. 순찰병 두 명에게 들키지 않고 **103동 현관**까지 가 본다. 중앙 차로로 달려 본 뒤 R을 눌러 서쪽 상가나 동쪽 담장 쪽으로 돌아가면 차이를 알 수 있다.

도로에 그려진 **103과 화살표**를 따라 현관 앞 청록색 점선 안으로 들어간다. 화면 위 마름모는 현관 방향을 가리킨다. 왼쪽 집 표시는 현관에 가까워질 때, 오른쪽 눈 표시는 보이는 순찰병의 경계가 높아질 때 차오른다. F1을 누르면 남은 거리도 볼 수 있다. 순찰병이 이쪽으로 돌아서서 총을 겨누면 옆으로 달려 차 뒤에 숨는다. 발사된 탄은 직진하다가 차량이나 담장에 맞으면 멈춘다. 낮은 담장 뒤에서는 **Ctrl**로 머리까지 가린다. 순찰병이 마지막으로 본 곳까지 쫓아오므로 엄폐한 채로 자리를 옮겨야 한다.

**[정지 명령과 검문](docs/decisions/0012-checkpoint.md)**을 보려면 시작하자마자 **Shift + W + D**로 달린다. 주황색 손바닥이 보이면 이동 키를 놓는다. 인물이 두 손을 들고 병사가 다가온다. 돋보기 둘레의 고리가 차고 청록색 체크가 뜨면 현관으로 이동한다. 이 순찰대는 같은 시도에서 다시 검문하지 않는다. R을 누르고 이번에는 검문 중 이동해서 추격을 비교해 본다.

**발소리와 불빛**을 확인하려면 서쪽 흰 승합차 뒤에서 잠깐 달린 뒤 **Ctrl**로 웅크려 자리를 옮겨 본다. 발소리를 들은 병사는 걸음을 멈추고 그쪽을 살핀다. 손전등이 비추는 바닥보다 병사의 시야가 더 넓다. 빛을 피했어도 차 모서리 밖으로 몸을 내밀면 들킬 수 있다.

[순찰병과 카메라의 움직임](docs/design/parking-movement-camera.md)을 확인하려면 차 옆에서 **Ctrl**로 웅크리고 조금씩 좌우로 움직여 본다. 화면은 작은 움직임에 고정되고, **Shift**로 달리면 앞쪽을 더 보여 준다. 순찰병은 작업자가 길을 막으면 빈 쪽으로 비켜 가거나 길이 열릴 때까지 기다린다.

[2-5 전투 보완](docs/decisions/0013-combat-feedback.md)에서 머리·몸통·다리의 피격 동작을 구분했다. 다리에 맞으면 잠시 절뚝이고, 탄이 스치면 흰 물결이 보인다. **G**로 순찰병의 사격 난이도를 바꿔 같은 길에서 도주와 엄폐를 비교할 수 있다.

[엄폐 비교](docs/decisions/0014-survival.md)에서는 차 모서리에 멈춘 경우와 승합차 뒤까지 돌아간 경우를 비교했다. 주황색 호가 닫히면 발사 직전이고, 두 짧은 호로 나뉘면 점사가 끝난 직후다.

시작할 때는 무기가 없는 민간인이다. 정지 요구 때 장비가 움직이는 소리가 나고, 도주 후 병사가 총을 겨누면 인물 옆의 주황색 표시가 좁혀 온다. 맞으면 공격 방향이 잠깐 붉게 보이고 화면 아래 가운데에 남은 체력이 나타난다. 방금 잃은 구간은 주황색으로 잠시 남는다. 주차장 연습 중에는 5초 동안 피해를 입지 않으면 초당 8씩 회복한다. 비상 공구함 수색, 첫 귀가, 남쪽 진출, 세력 회의나 첫 저장으로 본편이 시작되면 부상과 출혈을 관리한다. 현관 앞에서도 총탄을 맞을 수 있다. [저녁 조명과 사격 효과 전후 비교](docs/decisions/0010-parking-lighting.md) · [경고와 피격 화면, 총소리 비교 방법](docs/decisions/0009-parking-feedback.md) · [판정과 초기 수치](docs/decisions/0008-combat.md)

주황색 작업복을 입은 [폐공단 회수반 여섯 명](docs/art/salvage.md)도 이곳에서 일한다. 수색원은 차와 상가를 살피고, 회수원은 흰 차와 분리수거함을 뒤지며, 운반원은 상자를 옮긴다. 현재는 중립 NPC로, 플레이어를 봐도 군인에게 알리지 않는다. 회수반 뒤에 서도 군인의 시야는 차단되지 않는다.

**총성이 나면** 주변 작업자가 몸을 낮추거나 가까운 엄폐물로 피한다. 마지막 총성 후 4초가 지나면 하던 자리로 돌아간다. **두 병사에게 쫓기면** 동쪽 병사는 잠깐 앞질러 오기도 한다. 차 뒤에서 방향을 바꾸면 병사들은 각자 마지막으로 본 곳을 살핀다. [회수반과 순찰병의 판단 기준](docs/design/parking-movement-camera.md)

[순찰과 엄폐 화면](docs/art/patrol-02.md) · [주차장 전체 배치](docs/art/parking-01.md) · [Unity 비교용 좌표](tools/resource_export/parking/layout.json)

기본 외형은 남성 보통 체형이다. 첫 귀가 전 주차장과 연습장에서는 이동 중에도 [남녀 다섯 체형](docs/art/civilian-01.md)을 비교할 수 있다. 외형을 바꿔도 위치, 이동 속도와 충돌 판정은 유지된다. 다시 실행하면 기본 외형으로 돌아온다.

| 조작 | 동작 |
|---|---|
| W · A · S · D | 화면 기준으로 움직이며 가는 쪽을 본다. 멈추면 마지막 방향을 유지한다. |
| 마우스 왼쪽 버튼 | [맨손 공격](docs/decisions/0023-unarmed.md), 장착한 무기 휘두르기 또는 단발 사격 |
| I | 현장 가방 열기·닫기. 클릭으로 사용·장착·해제. 장비 우클릭으로 한 개 내려놓기, E로 줍기 |
| H | 수류탄 투척 |
| F5 · F11 | 실행 중 세력 회의 · 근거리 멀티플레이 |
| J · F12 | 접촉 입자 · 순간 자세 유지 켜기와 끄기 |
| K · L | 안전한 곳에서 저장 · 불러오기 |
| 마우스 오른쪽 버튼 유지 | 커서를 향해 경계하며 옆이나 뒤로 걸을 수 있다. 놓으면 이동 중에는 진행 방향을 보고, 정지 중에는 보던 방향을 유지한다. |
| Shift 유지 | 달리기 |
| 왼쪽 Alt 유지 | [전력질주](docs/decisions/0021-stamina.md). 건강할 때 약 5초간 뛴다. 통증과 출혈이 있으면 더 빨리 지친다. 탈진하면 달리기 키를 놓고 황색 눈금까지 회복한 후 다시 누른다. |
| Ctrl 유지 | 웅크리기. 달리기와 전력질주보다 우선하며 우클릭 중에도 가능하다. |
| F1 | 도움말과 주차장 목적지 이름·거리 열기·닫기. 처음에는 닫혀 있다. |
| F2 | 체형을 유지한 채 남성·여성 전환 |
| F3 | 보통 → 근육질 → 통통 → 비만 → 마름 순으로 체형 전환 |
| F4 | 기본복 → 경계복 → 전술복 순으로 전환 |
| E | 가까운 문 열고 닫기, 물자 수색, 대화 등 상호작용. 문과 계단은 WASD로 통과 |
| 3 | [지혈](docs/decisions/0022-injury.md). 서쪽 약국 진열대를 E로 수색해 붕대를 챙긴다. 체력선 옆 핏방울이 십자로 돌아오면 출혈이 멎은 상태다. |
| Space | 쓰러진 상대 바로 앞에서 밟기. 서 있는 공격자는 밀치기 |
| F8 | 첫 주차장에서 발각 전 계단 추격 연습 |
| R | 총기 장전. 첫 주차장 연습 중 다시 시작. 본편 사망 시 R·2·5로 1·2·5층 선택 |
| F6 | 주차장과 이동 연습장 사이를 전환하고 외형과 장비 유지 |
| F7 | 검사용 시야 범위와 조준선 켜기·끄기 |
| G | 순찰병 사격 난이도 변경. 보통 → 어려움 → 쉬움 순환 |
| F9 | 피격과 스침 때 화면 흔들림 켜기·끄기 |
| F10 | 배경음악 켜기·끄기. 시작할 때는 꺼짐 |
| Tab | 착장 선택 열기·닫기. 각 부위를 누르면 해당 장비만 교체한다. Esc로도 닫을 수 있다. |

게임과 실험실은 [팔다리를 다듬은 남녀 인체](docs/art/civilian-limbs.png)를 보통 체형으로 공유한다. F2·F3으로 전환해도 현재 입은 옷과 방어구가 유지된다. [착장 비교](docs/art/civilian-01.md)에서 같은 인물의 기본복과 전술복을 볼 수 있다. 방어와 운반 수치는 I 가방에서 얻어 착용한 물건을 기준으로 한다. 103동 안에서는 식량과 식수, 붕대와 수리 부품을 수량으로 관리한다.

**연습장**은 플레이 중 **F6**으로 연다. 시작 위치에서 **D**를 눌러 오른쪽의 철제 통로로 간다. 높이 표시가 **1.35 m**인 통로 앞에서 **Ctrl**을 누른 채 진입해 본다. 안에서 Ctrl을 떼도 낮은 자세가 유지되고 통로를 빠져나오면 다시 일어선다. 바닥 줄눈 간격은 2m다.

## 103동 안에서 살아남기 · 3~7단계 1인 시제품

**실내 교전부터 보려면** Godot 에디터에서 [침투 연습](game/tests/indoor_preview.tscn)을 열고 F6을 누른다. Windows에서는 [연습 실행기](game/run_indoor_preview.bat)도 쓸 수 있다. 101호에서 5초 후 방어선이 뚫린다. E로 문을 닫거나 열린 문에서 비켜 본다. 총상을 입으면 3으로 지혈한다. 본편과 연습은 별도로 저장한다. F5는 본편 시작이다.

방어선이 뚫리면 [수색병 두 명](docs/decisions/0017-neighborhood.md)이 1층부터 층마다 15초씩 수색한다. 계단으로 도망치는 모습을 보면 뒤따라온다. 실내에서는 공격이 시작돼도 맞지 않으면 다치지 않는다.

**공동현관에서 E로 문을 열고 WASD로 걸어 들어간다.** 현재는 한 층에 한 집씩 5층과 옥상을 오갈 수 있다. 자세한 조건과 검증 범위는 [103동 생존과 세력](docs/decisions/0015-block.md)에 정리했다.

1. 복도 왼쪽 계단을 올라 계단참에서 오른쪽으로 돌아 계속 걷는다. 내려올 때는 반대 순서다. **301호** 문에서 한 걸음 떨어져 E로 연 뒤 식탁의 쪽지를 읽는다. 가족이 살아 있다면 복도에서 만날 수 있다.
2. 찬장에서 물자를 챙겨 **101호** 식탁에서 주민들과 자치회를 만든다. 1은 통조림, 2는 식수, 3은 붕대다. 침대에서 E로 최대 1분을 쉰다. 경보가 울리면 깬다.
3. **옥상** 무전기에서 방위대와 구청을 복속하거나 흡수한다. 3분마다 외부군이 공격하므로 경보가 뜨면 실내로 대피한다. F1로 상태와 세력 정보를 본다.
4. 실내 사망 뒤에는 R로 1층, 2로 2층, 5로 5층에서 새 주민으로 시작한다. 이전 가족과 세력, 시신에 남은 소지품은 세계에 남는다.

**실내 K로 수동 저장하고 L로 불러온다.** 게임을 다시 열었으면 주차장에서 발각되기 전에 L을 누른다. 1층 출구로 걸어 나가면 주차장이다. 가게 앞 진열대에서 E로 수색한다. 점포 문을 열고 안쪽 계산대에서 수리 부품을 찾는다. 101호에서 B로 보수하고, 옥상에서 8·9로 흡수한 조직을 재건한다. 외출 후에는 103동 안에서 다시 저장한다. 종료 시 자동 저장은 없다.

## 저장소 루트에서 실행하기

터미널에서 `godot`으로 Godot 4.7.2를 실행할 수 있을 때 다음 명령을 쓴다. 처음에는 프로젝트별로 리소스를 가져온다.

```sh
godot --headless --path lab --import
godot --headless --path game --import
```

- 실험실을 실행할 때는 `godot --path lab`을 쓴다.
- 실험실에서 `godot --path lab res://scenes/parking_preview.tscn`을 실행하면 1~5로 맵 시점을 고르고 6으로 순찰병의 네 자세를 비교한다. 6에서 Space를 누르면 세 번째 병사가 한 발 쏜다. 회수반은 7로 경량형, 8로 기존형을 본다. Q와 E로 45°씩 돌려 보고 WASD와 휠로 이동·확대한다.
- 실제 게임을 실행할 때는 `godot --path game`을 쓴다.
- 편집할 때는 명령 끝에 `--editor`를 붙인다.
- Windows 배치 파일은 [공통 실행기](tools/build/launch.bat)를 사용한다. Godot을 다른 위치에 설치했다면 `GODOT_DIR` 환경 변수에 실행 파일과 콘솔 실행 파일이 들어 있는 폴더를 지정한다.

## 기존 PC에서 처음 전환할 때

- 기존 저장소 폴더가 `zzz`라면 실험실 경로는 `zzz\lab`, 실제 게임 경로는 `zzz\game`이다. 기존 Godot 프로젝트 목록에 저장소 루트가 남아 있으면 두 프로젝트를 각각 등록한다.
- 실험실의 Godot 프로젝트 이름을 유지했으므로 같은 계정의 기존 워크숍 저장 경로도 그대로다. 새 게임은 별도의 저장 경로를 사용한다.
- Hunyuan3D를 설치했다면 아래 [로컬 설치 안내](docs/architecture/README.md#기존-hunyuan3d-설치)를 확인한다. Git이 추적하지 않는 대용량 모델과 가상환경은 PC의 원래 위치에 남는다.
- 이전 구조는 Git 태그 `pre-monorepo`에서 확인할 수 있다. 예를 들어 `git ls-tree --name-only pre-monorepo`로 이전 루트 파일 목록을 볼 수 있다.

## 빠른 검사

```sh
godot --headless --path game --script res://tests/startup_test.gd
godot --headless --path game --fixed-fps 60 --script res://tests/parking_test.gd
godot --headless --path game --fixed-fps 60 --script res://tests/parking_input_test.gd
godot --headless --path game --fixed-fps 60 --script res://tests/patrol_test.gd
godot --headless --path game --fixed-fps 60 --script res://tests/hearing_test.gd
godot --headless --path game --fixed-fps 60 --script res://tests/checkpoint_test.gd
godot --headless --path game --fixed-fps 60 --script res://tests/patrol_spacing_test.gd
godot --headless --path game --fixed-fps 60 --script res://tests/parking_camera_test.gd
godot --headless --path game --fixed-fps 60 --script res://tests/patrol_cover_test.gd
godot --headless --path game --fixed-fps 60 --script res://tests/shot_alignment_test.gd
godot --headless --path game --fixed-fps 60 --script res://tests/shot_sound_test.gd
godot --headless --path game --fixed-fps 60 --script res://tests/hud_test.gd
godot --headless --path game --fixed-fps 60 --script res://tests/gunfire_test.gd
godot --headless --path game --fixed-fps 60 --script res://tests/combat_polish_test.gd
godot --headless --path game --fixed-fps 60 --script res://tests/survival_routes_test.gd
godot --headless --path game --fixed-fps 60 --script res://tests/neighborhood_test.gd
godot --headless --path game --fixed-fps 60 --script res://tests/indoor_sweep_test.gd
godot --headless --path game --fixed-fps 60 --script res://tests/outing_test.gd
godot --headless --path game --fixed-fps 60 --script res://tests/stairs_test.gd
godot --headless --path game --fixed-fps 60 --script res://tests/shove_test.gd
godot --headless --path game --fixed-fps 60 --script res://tests/pursuit_test.gd
godot --headless --path game --fixed-fps 60 --script res://tests/intercept_test.gd
godot --headless --path lab --fixed-fps 60 --script res://tests/rifle_aim_test.gd
godot --headless --path lab --fixed-fps 60 --script res://tests/shot_fx_test.gd
godot --headless --path lab --script "$PWD/tools/resource_export/export_combat.gd" -- --check
godot --headless --path game --fixed-fps 60 --script res://tests/salvage_crew_test.gd
godot --headless --path game --fixed-fps 60 --script res://tests/evacuation_test.gd
godot --headless --path lab --fixed-fps 60 --script res://tests/salvage_light_test.gd
godot --headless --path lab --script "$PWD/tools/resource_export/export_salvage.gd" -- --check
godot --headless --path lab --fixed-fps 60 --script res://tests/patrol_assets_test.gd
godot --headless --path lab --script "$PWD/tools/resource_export/export_patrol.gd" -- --check
godot --headless --path lab --fixed-fps 60 --script res://tests/parking_assets_test.gd
python3 tools/resource_export/parking/build.py --check
godot --headless --path game --fixed-fps 60 --script res://tests/movement_test.gd
godot --headless --path game --fixed-fps 60 --script res://tests/gait_test.gd
godot --headless --path game --fixed-fps 60 --script res://tests/stamina_test.gd
godot --headless --path game --fixed-fps 60 --script res://tests/injury_test.gd
godot --headless --path game --fixed-fps 60 --script res://tests/appearance_test.gd
godot --headless --path game --fixed-fps 60 --script res://tests/wardrobe_test.gd
godot --headless --path lab --fixed-fps 60 --script res://tests/body_fit_test.gd
godot --headless --path lab --script "$PWD/tools/resource_export/export_civilians.gd" -- --check
godot --headless --path lab --fixed-fps 60 --script res://tests/charkit_test.gd -- --light
```

화면 좌표와 셰이더를 쓰는 실험실 검사는 창이 있는 환경에서 실행한다. 예를 들어 `godot --path lab --fixed-fps 60 --script res://tests/effects_test.gd`를 쓴다.

## 문서

- [게임플레이 설계·검수 원칙](docs/design/gameplay-rules.md) · [UI 10종](docs/design/parking-references.md) · [적 움직임 12종과 카메라 6종](docs/design/parking-movement-camera.md)
- [기획](docs/design/README.md) · [프로젝트 구조](docs/architecture/README.md) · [분리 결정](docs/decisions/0001-projects.md) · [로드맵](docs/roadmap/README.md)
- [실험실 개발일지](lab/개발일지.md) · [실제 게임 개발일지](game/개발일지.md) · [리소스 이관 절차](tools/resource_export/README.md)
