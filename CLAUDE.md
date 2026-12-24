# Claude Code 작업 안내

@AGENTS.md

@docs/design/gameplay-rules.md

위 공통 지침을 따른다. 작업을 시작할 때 대상 프로젝트와 수정할 파일 범위를 확인한다. `lab/`의 실험 결과를 실제 게임에 채택하는 결정은 [기획 문서](docs/design/README.md)와 사용자 지시에 맞춘다.

- 실험실 전용 지침과 기존 제작 순서는 [lab/CLAUDE.md](lab/CLAUDE.md)에 있다. 이 문서 안의 경로는 `lab/` 기준이다.
- 실제 게임의 시작 장면은 [game/src/main.tscn](game/src/main.tscn)이다. 구현한 기능의 코드와 장면은 `game/src/`에 함께 두고 검사는 `game/tests/`에 추가한다.
- 구현을 마치면 변경한 경로, 실행한 검사와 결과, 남은 제약을 알려 준다. Codex가 맡은 검사는 인계할 때 구분한다.
