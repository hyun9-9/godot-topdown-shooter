# 저장소 작업 안내

## 범위와 역할

- Codex가 설계, 검토, 통합과 검증을 맡고 Claude Code가 구현을 맡는다. 사용자가 허용한 범위에서 Codex도 직접 다듬을 수 있다.
- 리소스 실험과 기존 프로토타입은 `lab/`, 실제 게임 구현은 `game/`, 합의한 기획과 설계는 `docs/`에 둔다. 실험실 작업은 [실험실 지침](lab/CLAUDE.md)도 확인한다.
- 작업할 프로젝트의 `개발일지.md`에서 현재 상태와 미해결 사항을 읽고, 변경 후 결과와 미검증 항목을 한국어로 기록한다. 프로젝트 간 결정은 `docs/decisions/`에도 남긴다.
- 두 프로젝트 사이에는 [리소스 이관 절차](tools/resource_export/README.md)를 따른다. 장면과 스크립트가 다른 프로젝트의 파일 경로에 의존하지 않도록 한다. Godot이 만든 `.godot/` 캐시는 커밋에서 제외한다.

## 실행과 검사

저장소 루트에서 Godot 4.7.2를 사용한다. `--path`에 대상 프로젝트 폴더를 지정한다. `res://`는 지정한 프로젝트의 루트다.

- 첫 실행 전에는 `godot --headless --path lab --import` 또는 `godot --headless --path game --import`로 해당 프로젝트의 리소스를 가져온다.
- 게임 시작 검사는 `godot --headless --path game --script res://tests/startup_test.gd`로 실행한다.
- 실험실 검사는 [개발일지](lab/개발일지.md)의 해당 스크립트를 선택한다. 창이나 셰이더가 필요한 검사는 실제 또는 가상 화면에서 `godot --path lab --fixed-fps 60 --script res://tests/effects_test.gd`처럼 실행한다.
- 공통 실행 도구와 경로를 바꾸면 프로젝트 두 개를 각각 실행해 확인한다. 자동 검사와 실제 PC에서 확인한 결과를 구분한다.
