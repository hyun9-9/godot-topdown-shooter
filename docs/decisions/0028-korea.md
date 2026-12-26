# 대한민국 도로와 건물 탐방

2026-12-25 · [전국 지도](../art/korea-national.jpg) · [서울시청 주변](../art/korea-city-hall.jpg) · [종로 보행](../art/korea-walk.jpg)

기존 동부 생존 세계와 세이브는 유지한다. **P**로 대한민국 탐방에 들어가면 기존 게임은 멈추고 별도 3D 물리 공간에서 서울 종로 골목을 걷는다. **P**로 돌아오면 기존 인물과 세계가 계속된다. LAN 접속 중에는 진입할 수 없다. 게임 시작과 동시에 열 때는 저장소 루트에서 다음처럼 실행한다.

```sh
godot --path game -- --korea
godot --path game -- --korea --city=부산
```

| 조작 | 동작 |
|---|---|
| M | 전국 지도. 105개 출발지, 지도 클릭, 위도와 경도 입력 중 선택 |
| Tab | 동네 상세도. 드래그로 이동하고 휠로 확대한다. 길을 눌러 그 근처에서 출발한다. |
| WASD · Shift · 왼쪽 Alt | 걷기 · 달리기 · 전력 질주 |
| Q · E · 휠 · Space | 시점 회전, 확대와 축소, 보행과 상공 시점 전환 |
| Esc | 상세도나 전국 지도를 닫는다. 탐방 중이면 게임으로 돌아간다. |

![서울 종로의 실제 도로선과 건물 외곽](../art/korea-jongno.jpg)

## 확인할 장소

1. 처음 열린 종로에서 Tab을 누른다. 종로타워와 인사동길, 탑골공원 근처의 큰길과 골목을 따라간다. 주황색 점은 보행자다.
2. M에서 서울을 선택한다. 서울시청, 서울도서관, 서울광장, 덕수궁 방향을 대조한다. 위경도 입력 예시는 `37.5629,126.9851`이다. 입력한 점이 건물 안이면 가까운 길로 옮긴다. 고속도로와 터널은 출발 후보에서 뺀다. 가까운 길을 찾지 못하면 현재 위치를 유지한다.
3. 부산과 제주로 이동하고 Space로 내려와 걷는다. 건물에 부딪히면 멈추고 카메라를 가리는 건물만 화면에서 낮아진다. 물 위는 도로가 표시된 지점으로 건넌다.

![게임에서 본 종로 블록](../art/korea-block.jpg)

## 수록 범위와 한계

[Geofabrik 대한민국 추출본](https://download.geofabrik.de/asia/south-korea.html)의 2026년 12월 24일 데이터다. © OpenStreetMap contributors, [ODbL 1.0](https://www.openstreetmap.org/copyright). [출처와 이용 조건](../../game/data/korea/NOTICE.txt) 및 [집계와 파일별 해시](../../game/data/korea/dataset.json)를 함께 보관한다.

| 항목 | 반영 범위 |
|---|---|
| 도로 | 1,850,759개 선형 객체, 약 491,109 km. 보도·자전거도로·농로·계단, 분리 차도의 양방향을 포함한 중심선 합계다. |
| 건물 | 원본 객체 1,404,731개에서 외곽 1,406,617개와 안뜰 1,505개를 생성했다. |
| 높이 | 외곽 83,439개는 높이 태그, 147,817개는 층수 × 3.1m, 1,175,361개는 용도별 기본값을 쓴다. |
| 도로 폭 | 12,404개는 폭 태그, 나머지는 차선 수와 도로 등급 기준이다. |
| 지명 | 이름이 붙은 도로와 건물 626,155건. 지도에서 글자가 겹치면 도로와 규모가 큰 건물을 먼저 표시한다. |
| 지표 | 해안, 물, 공원, 숲, 농경지, 시가지, 모래, 주차장을 2m 간격으로 분류했다. |

전국 추출본 안에서도 미기록 건물과 길이 남는다. 보행 광장처럼 면으로만 표시된 길, 계획·공사 중인 길, 잘못된 도형 등은 집계에서 제외했다. 높이 태그도 정확한 실측을 보증하지 않는다. 건물의 옥상, 유리, 벽돌과 외장재는 게임에서 만든 표현이다. 탐방 지면은 평탄하며 다리와 터널에 독립적인 높이와 이동 층은 없다. 실제 건물 내부, 출입구, 파밍, AI, 세력, 저장 및 LAN 플레이는 이 전국 지형에 연결하지 않았다. 기존 [동부 생존 구역](0027-southern-towns.md)에 그대로 남아 있다.

## 데이터 갱신과 검사

Python 3.12에 osmium, numpy, pyproj, mapbox-earcut, shapely, Pillow를 설치한다. [원본 파일](https://download.geofabrik.de/asia/south-korea/south-korea-261224.osm.pbf)의 SHA-256은 `f2a168dd42625e6ebe5ebe320945611d9b13e096165c490965c3cd5e50cc6b1e`다. 고정 날짜 파일이 사라지면 [최신본](https://download.geofabrik.de/asia/south-korea-latest.osm.pbf)을 쓸 수 있다. 결과 집계와 해시는 달라진다. 내려받은 파일을 kr.osm.pbf로 두고 같은 추출본으로 세 변환을 실행한다. 다음 명령은 새 디렉터리에서 먼저 검증한다.

```sh
python3 tools/korea/import_osm.py kr.osm.pbf korea-build
python3 tools/korea/names.py kr.osm.pbf korea-build
python3 tools/korea/land.py kr.osm.pbf korea-build
python3 tools/korea/verify.py korea-build
```

검증 후 game/data/korea의 같은 종류 파일들을 교체한다. 전국 배경 overview.png와 cities.json은 출발지 선택용으로 따로 유지한다. 시점과 출처가 바뀌면 NOTICE.txt도 갱신한다.

EPSG:5179의 동쪽 700,000m, 북쪽 2,100,000m를 원점으로 잡고 동쪽을 X, 남쪽을 Z로 둔다. 게임 1단위가 1m다. 도로와 건물의 셀 내부 좌표는 0.1m 단위로 반올림한다. 전국의 256m 구역 852,663개를 키 순서로 저장한다. 인접 구역에 크게 걸친 외곽은 links.json으로 원래 구역까지 읽는다. 3D 메시와 충돌은 주변만 갱신하고, 장거리 보행 시 로컬 원점을 옮긴다. 동네 지도는 같은 도로점과 지붕 삼각형을 다시 쓴다.

```sh
godot --headless --path game --import
godot --headless --path game --fixed-fps 60 --script res://tests/korea_test.gd
godot --headless --path game --script res://tests/startup_test.gd
```
