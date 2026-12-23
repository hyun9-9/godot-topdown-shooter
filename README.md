# Godot 탑다운 프로젝트

이 저장소에는 Godot 4.7.2 프로젝트 두 개가 있다. Godot 프로젝트 관리자에서 작업할 폴더의 `project.godot`을 연다.

| 목적 | 프로젝트 파일 | Windows에서 실행 | 에디터 열기 |
|---|---|---|---|
| 기존 리소스 실험실 | [lab/project.godot](lab/project.godot) | `lab\run_game.bat` | `lab\open_editor.bat` |
| 실제 게임 | [game/project.godot](game/project.godot) | `game\run_game.bat` | `game\open_editor.bat` |

실험실에서는 **Claude Trooper**가 기본이며 열 번째 카드에서 **Claude Trooper Light**를 고를 수 있다. 워크숍은 `lab\run_workshop.bat`, 소리 비교는 `lab\run_sound_test.bat`로 연다. 실제 게임은 독립 실행을 확인하는 임시 시작 화면까지 구현했다.

## 저장소 루트에서 실행하기

터미널에서 `godot`으로 Godot 4.7.2를 실행할 수 있을 때 다음 명령을 쓴다. 처음에는 프로젝트별로 리소스를 가져온다.

```sh
godot --headless --path lab --import
godot --headless --path game --import
```

- 실험실을 실행할 때는 `godot --path lab`을 쓴다.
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
godot --headless --path lab --fixed-fps 60 --script res://tests/charkit_test.gd -- --light
```

화면 좌표와 셰이더를 쓰는 실험실 검사는 창이 있는 환경에서 실행한다. 예를 들어 `godot --path lab --fixed-fps 60 --script res://tests/effects_test.gd`를 쓴다.

## 문서

- [기획](docs/design/README.md) · [프로젝트 구조](docs/architecture/README.md) · [분리 결정](docs/decisions/0001-projects.md) · [로드맵](docs/roadmap/README.md)
- [실험실 개발일지](lab/개발일지.md) · [실제 게임 개발일지](game/개발일지.md) · [리소스 이관 절차](tools/resource_export/README.md)
