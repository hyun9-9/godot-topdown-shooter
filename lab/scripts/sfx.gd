extends RefCounted
## 소리를 내는 창구. 실제 일은 오디오 관리자(scripts/audio/audio_manager.gd, 자동 로드 "AudioManager")가 한다.
## 전역 이름 대신 이 스크립트를 거치는 이유: 자동 로드가 없는 상태(도구 스크립트 등)에서도 관리자를 만들어 쓸 수 있게.
##
##   Sfx.play(self, &"combat/shot", 위치)        변형이 있는 이벤트 소리 (팩)
##   Sfx.play_surface(self, &"walk", 재질, 위치)  재질별 행동 소리 (발소리, 착지, 슬라이드, 총알 피격)
##   Sfx.play_at(self, "res://...wav", 위치)     낱개 파일
##   Sfx.pick_surface(self, &"slide", 재질)      소리를 직접 들고 다니며 낼 때 (슬라이드 마찰음). 변형만 골라 받는다
##   Sfx.manager(self).play_bgm("combat")        BGM, 환경음, 음량

const ManagerScript := preload("res://scripts/audio/audio_manager.gd")

## 지금까지 낸 소리 수 (테스트용)
static var played := 0


## 오디오 관리자. 자동 로드가 없으면 만들어서 루트에 붙인다
static func manager(host: Node) -> ManagerScript:
	var root := host.get_tree().root
	var found := root.get_node_or_null(^"AudioManager") as ManagerScript
	if found == null:
		found = ManagerScript.new()
		found.name = "AudioManager"
		root.add_child.call_deferred(found)
	return found


## 이벤트 소리를 낸다. position이 null이면 위치 없는 소리(UI). 낸 변형 번호를 돌려준다 (못 냈으면 0)
static func play(host: Node, event: StringName, position: Variant = null, volume_db := 0.0) -> int:
	if not host.is_inside_tree():
		return 0
	var mixer := manager(host)
	if not mixer.is_inside_tree():
		return 0
	var number := mixer.play(event, position, volume_db)
	if number > 0:
		played += 1
	return number


## 재질별 행동 소리를 낸다 (walk, run, land, slide, impact). 재질은 scripts/audio/surface.gd로 알아낸다
static func play_surface(host: Node, action: StringName, material: StringName, position: Variant = null, volume_db := 0.0) -> int:
	if not host.is_inside_tree():
		return 0
	var mixer := manager(host)
	if not mixer.is_inside_tree():
		return 0
	var number := mixer.play_surface(action, material, position, volume_db)
	if number > 0:
		played += 1
	return number


## 재질별 행동 소리의 변형 하나를 골라 받는다 ({stream, volume_db, pitch, number}. 못 고르면 빈 사전).
## 소리를 직접 들고 다니며 내는 쪽(scripts/audio/sustained_sound.gd)이 쓴다
static func pick_surface(host: Node, action: StringName, material: StringName, volume_db := 0.0) -> Dictionary:
	if not host.is_inside_tree():
		return {}
	var mixer := manager(host)
	if not mixer.is_inside_tree():
		return {}
	var voice := mixer.pick_surface(action, material, volume_db)
	if not voice.is_empty():
		played += 1
	return voice


## 낱개 파일을 월드의 한 지점에서 낸다. 파일이 아직 가져오기(import) 전이면 조용히 넘어간다
static func play_at(host: Node, path: String, position: Vector3, volume_db := 0.0) -> void:
	if path == "" or not host.is_inside_tree():
		return
	var mixer := manager(host)
	if mixer.is_inside_tree() and mixer.play_file(path, position, volume_db):
		played += 1
