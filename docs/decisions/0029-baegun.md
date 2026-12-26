# 백운시 20 km × 20 km

2026-12-25 · [지도 원본 3684 × 2880](../art/baegun-20km.png) · [103동](../art/baegun-car.jpg) · [교량 주행](../art/baegun-crossing.jpg) · [산길](../art/baegun-ridge.jpg)

![백운시와 19개 거점](../art/baegun-overview.jpg)

## 범위와 플레이

서울 동부, 구리, 남양주, 하남 일대에서 산과 하천, 곡선 도로와 아파트 단지가 만나는 연속된 400 km²를 골랐다. 실측 지리의 배치와 축척 위에 백운시, 솔내강, 청솔동과 같은 게임 지명을 붙였다. 지도에서 하진 방면은 확장 방향이다. 지도 경계에서 다른 도시로 넘어가지는 않는다.

1인 게임에서 **O**를 누르면 기존 세계를 멈추고 청솔아파트 103동 앞에서 시작한다. **O**로 돌아가면 기존 캐릭터와 세계가 이어진다. **P**는 기존 [전국 탐방](0028-korea.md)이다. 바로 진입하려면 저장소 루트에서 실행한다. 번호는 전도에 표시한 01부터 19까지다.

```sh
godot --path game -- --baegun --site=1
```

| 조작 | 동작 |
|---|---|
| M | 전도와 거점 목록. 클릭해 길찾기, 우클릭으로 해제. 다시 M을 눌러 직접 이동 |
| Tab | [동네 상세도](../art/baegun-local.jpg)에서 주변 길과 건물 윤곽, 경로 확인 |
| 지도에서 휠, 왼쪽 드래그 | 확대와 이동. 장소를 클릭하면 근처 연결 도로에 목적지 지정 |
| 전도에서 Enter | 선택한 길로 출발지 변경. 도보 상태로 시작 |
| WASD, Shift | 도보 이동과 달리기 |
| V | 차도에서 탐방용 차량으로 전환. 속도를 낮추고 다시 누르면 도보 |
| 운전 중 W와 S, A와 D, Shift | 가속과 후진, 좌우 조향, 제동 |
| Q와 C, 휠, Space | 카메라 회전, 거리 조절, 근접과 조감 전환 |

103동에서 M으로 11번 강남종합병원을 고르면 [도보 10.53 km](../art/baegun-route.jpg)와 [차량 6.99 km](../art/baegun-drive-route.jpg)를 비교할 수 있다. V로 이동 수단을 바꾸면 선택한 목적지까지의 경로를 다시 구한다. 멀리 이탈했을 때는 M으로 지도를 다시 열어 갱신한다. 103동과 백운시청 사이의 도보 길은 약 1.25 km다.

[실내와 파밍, 군부대](0030-baegun-survival.md)가 1인 백운시에 추가됐다. 건물 문은 E로 조작한다. [가족 NPC, 세력과 4인 LAN](0031-baegun-community.md)은 백운시 안에서 열린다. 동부 세계의 방에서는 먼저 나와야 한다. 백운시 차량은 소유·연료를 저장하지 않는다.

## 좌표와 제작 기준

- EPSG:5179의 동쪽 958,560 m, 북쪽 1,962,784 m를 북서 모서리로 삼는다. 게임에서는 전국 기준점에서 동쪽 258,560 m, 남쪽 137,216 m다. 백운시의 x는 동쪽, z는 남쪽으로 증가한다. 1 Godot 단위가 1 m다.
- [전국 자료](../../game/data/korea/NOTICE.txt)에서 경계와 겹치는 도로·보행로 OSM ID 64,748개와 건물 ID 74,053개를 읽는다. 경계에 걸친 객체는 외접 사각형을 기준으로 센다. 건물 높이, 외벽과 출입구는 추정이 포함된다. 건물 유형과 게임용 간판은 설정에 따라 달라진다.
- Mapzen Terrarium의 표고 자료를 16 m 간격으로 다시 표본화하고 평활화한다. 지도 음영은 원본 고도에 기초하고, 보행 표면과 충돌은 같은 삼각형을 쓴다. 고도는 약 -0.4~643.2 m다. 256 m 셀 79 × 79개 중 동쪽과 남쪽 끝은 일부만 사용한다. 512 m 이상 이동하면 화면 근처로 로컬 원점을 옮긴다.
- 활성 셀에서만 나무를 불러온다. 산림, 녹지, 가로수는 토지 분류와 도로·건물 여백을 참고한 경관용 배치다. 개별 나무 위치와 수종은 실측치가 아니다. 나무 충돌은 없다.
- 보행은 계단·보도·산길을 포함하고 고속도로와 터널을 제외한다. 차량은 폭 2.1 m 이상의 차도에서 터널을 뺀다. 벽을 가로지르는 선분을 걸러낸 뒤 가장 큰 연결망에 A*를 적용한다. 내비게이션 거리는 평면 선분의 합이다. 방향 규제, 차선별 진행 방향, 입체교차로와 교량의 실제 상판 높이는 재현하지 않는다. 도로와 교량은 지표에 맞춰 표시한다.
- [지도와 고도 출처 및 이용 조건](../../game/data/baegun/NOTICE.txt). OSM 및 파생 데이터는 ODbL 1.0에 따른다. 게임 실행에 지도 서버 접속이 필요하지 않다.

## 재생성과 검증

전국 데이터가 있는 저장소 루트에서 실행한다. Python 3에 NumPy, SciPy, Shapely 2, Pillow, requests, GDAL, pyproj, pycairo와 Noto Sans CJK KR 글꼴을 준비한다. B 환경 변수로 로컬 중간 작업 폴더를 선택할 수 있다. 직접 만든 중간 파일만 사용한다. terrain.py의 첫 실행은 공개 고도 타일을 받는다.

```sh
python3 tools/baegun/terrain.py
python3 tools/baegun/prepare.py
python3 tools/baegun/groves.py
python3 tools/baegun/entries.py
python3 tools/baegun/map_art.py base
python3 tools/baegun/map_art.py sheet
python3 tools/baegun/verify.py
godot --headless --path game --import
godot --headless --path game --fixed-fps 60 --script res://tests/baegun_test.gd
godot --headless --path game --fixed-fps 60 --script res://tests/baegun_traverse_test.gd
godot --headless --path game --fixed-fps 60 --script res://tests/korea_test.gd
godot --headless --path game --fixed-fps 60 --script res://tests/startup_test.gd
godot --headless --path game --fixed-fps 60 --script res://tests/intercity_test.gd
```

자료 검사에서는 6,241개 지표 셀을 풀고 나무 좌표, 높이, 거점, 양쪽 경로망의 모든 정점과 간선, 연결성과 두 대각선 경로를 확인한다. 도보 정점 280,411개와 간선 320,280개, 차량 정점 167,665개와 간선 186,989개다. 보행로 가장자리 기준 북서에서 남동은 35.88 km, 남서에서 북동은 32.98 km다. 이는 그래프 계산 결과다. `baegun_traverse_test.gd`는 북서~남동 보행로를 96 m 간격으로 374곳, 103동~병원 차량 경로를 48 m 간격으로 146곳 표본 검사한다. 강 위 26곳이 포함된다. 전 구간을 연속 이동하는 검사는 아니다.
