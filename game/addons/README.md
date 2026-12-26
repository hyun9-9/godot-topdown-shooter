# 백운시 네이티브 모듈

공식 배포본의 Windows·Linux x86_64 실행 라이브러리와 MIT 고지만 사용한다. Godot 4.7.2에서 실행한다. 편집기 도구와 다른 플랫폼은 포함하지 않는다. 설치된 파일을 재현할 때는 저장소 루트에서 `python3 tools/baegun/native.py` 후 `godot --headless --path game --import`를 실행한다. 설치기는 다운로드의 SHA-256을 검증한다.

- [EffekseerForGodot4 1.80.5.1](https://github.com/effekseer/EffekseerForGodot4/releases/tag/1.80.5.1) · [MIT](effekseer/LICENSE.txt). 금속 파편에는 [파티클 예제](https://github.com/effekseer/EffekseerForGodot4/blob/1.80.5.1/Demo/effects/samples/Particles.efkefc)의 방출 데이터를 사용한다. 백운시용으로 발광 텍스처와 크기, 재생 시간과 위치를 조정했다.
- [Terrain3D 1.1.0](https://github.com/TokisanGames/Terrain3D/releases/tag/v1.1.0-stable) · [MIT](terrain_3d/LICENSE.txt). 외곽 지형 검증용이다.
