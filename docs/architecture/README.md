# 두 Godot 프로젝트의 경계

| 구분 | 실험실 | 실제 게임 |
|---|---|---|
| 프로젝트 루트 | `lab/` | `game/` |
| 시작 장면 | `res://scenes/character_select.tscn` | `res://src/main.tscn` |
| 프로젝트 이름 | `zzz Topdown Shooter` | `ZZZ Game` (가칭) |
| 역할 | 모델 제작, 동작·효과·조작 실험 | 채택한 기획과 검증된 리소스의 게임 구현 |

각 프로젝트에는 고유한 `res://`와 `user://`가 있다. 게임 실행 중에 상대 프로젝트의 파일 시스템 경로를 참조하지 않는다. 두 프로젝트는 자체 리소스만으로 가져오기와 실행이 가능해야 한다.

- 실험실 전용 모델링 도구와 원본 데이터는 `lab/tools/`에 둔다. 과거 개발일지의 상대 경로와 제작 명령은 `lab/` 기준이다.
- 게임의 코드와 장면은 `game/src/`에서 기능별로 함께 관리한다. 리소스는 `game/assets/`, 밸런스 데이터는 `game/data/`, 자동 검사는 `game/tests/`에 둔다. 실제 기능을 구현할 때 하위 폴더를 추가한다.
- 두 프로젝트의 공통 실행 도구는 저장소 루트의 `tools/build/`에 둔다. 리소스 채택 절차는 [이관 안내](../../tools/resource_export/README.md)에 기록한다.

## 기존 Hunyuan3D 설치

Windows에서 실험실의 로컬 형상 생성 기능을 이미 사용하던 경우만 해당한다. 기존 `.hunyuan3d`는 Git에서 제외되어 있고, 이전 후 실험실은 `lab\.hunyuan3d`를 찾는다. 기존 가상환경의 절대 경로를 유지하려면 해당 PC의 저장소 루트에서 다음 PowerShell 명령으로 기존 설치를 연결할 수 있다. 대상이 이미 있으면 건너뛴다.

```powershell
if ((Test-Path -LiteralPath '.\.hunyuan3d' -PathType Container) -and
    !(Test-Path -LiteralPath '.\lab\.hunyuan3d')) {
    New-Item -ItemType Junction -Path '.\lab\.hunyuan3d' -Target (Resolve-Path '.\.hunyuan3d').Path
}
```

새로 설치할 경우 `lab/tools/hunyuan/setup.ps1`이 실험실 아래에 설치한다. 일반 플레이에는 이 설치가 필요하지 않다.
