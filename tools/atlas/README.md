# 동부 지도

저장소 루트에서 Godot 4.7.2로 게임 리소스를 가져온 뒤 실행한다.

```bash
godot --headless --path game --script ../tools/atlas/export.gd
node tools/atlas/check.mjs
python3 tools/atlas/render.py /tmp/103-atlas
```

1. 내보내기는 게임의 도로, 지번과 가구 데이터를 [검색 지도](../../docs/art/atlas.html)에 반영한다. 화면을 바꿀 때는 원본 `map.html.in`을 고친다.
2. Node.js 18 이상으로 검사한다. `godot`을 찾지 못하면 `check.mjs` 뒤에 실행 파일 경로를 붙인다. 모든 지번의 표시 업종·현관 좌표·방향·2층과 시설별 필터 출력을 대조한다. 실제 키보드와 마우스, 각 현관의 물리 충돌은 별도 검사한다.
3. 인쇄용 지도는 Linux에서 Pillow와 Noto Sans CJK 글꼴로 만든다. [전체 지도](../../docs/art/ten-cities.png)를 갱신하고 지정한 폴더에 지역별 PNG와 검색용 HTML을 묶은 `cities.zip`을 쓴다.
