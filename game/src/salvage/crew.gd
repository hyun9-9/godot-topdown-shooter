extends Node3D
## 103동 주차장의 폐공단 회수반 여섯 명. 한 명의 행동은 worker.gd에 있고, 여기서는 외형과 배치, 동선을 정한다.

const Character := preload("res://src/character/character.gd")
const Walkways := preload("res://src/patrol/walkways.gd")
const Worker := preload("res://src/salvage/worker.gd")
const WorkerScene := preload("res://src/salvage/worker.tscn")

## 동선끼리, 그리고 순찰 경로와 0.9m 이상 떨어져 있어 서로 기다리거나 피하지 않아도 겹치지 않는다.
const MEMBERS := {
	# A 수색원: 출발점 오른쪽 차와 빈 바닥을 살핀다. 시작 화면에 바로 보인다
	"ScoutMale": {"outfit": preload("res://assets/character/salvage_light/cap_male.scn"), "speed": 0.95, "head_start": 0.4, "route": [
		{"at": Vector2(4.6, 9.1), "face": 0.0, "task": Worker.Task.LOOK, "time": 3.2},
		{"at": Vector2(7.4, 9.1), "face": 0.0, "task": Worker.Task.LOOK, "time": 2.6},
		{"at": Vector2(8.4, 11.0), "face": -90.0, "task": Worker.Task.LOOK, "time": 2.2},
		{"at": Vector2(5.0, 11.2), "face": 180.0, "task": Worker.Task.LOOK, "time": 2.4},
	]},
	# A 수색원: 약국과 세탁소 앞을 훑고 실외기를 들여다본다
	"ScoutFemale": {"outfit": preload("res://assets/character/salvage_light/cap_female.scn"), "speed": 0.88, "head_start": 1.5, "route": [
		{"at": Vector2(-13.2, 3.6), "face": 90.0, "task": Worker.Task.LOOK, "time": 3.0},
		{"at": Vector2(-13.0, -0.6), "face": 90.0, "task": Worker.Task.LOOK, "time": 2.4},
		{"at": Vector2(-13.6, -5.1), "face": 90.0, "task": Worker.Task.LOOK, "time": 3.4},
		{"at": Vector2(-12.4, -1.8), "face": -90.0, "task": Worker.Task.LOOK, "time": 2.0},
	]},
	# B 회수원: 출발점 왼쪽 흰 차에서 부품을 떼어 낸다
	"RetrieverMale": {"outfit": preload("res://assets/character/salvage_light/hood_male.scn"), "speed": 0.8, "head_start": 0.9, "route": [
		{"at": Vector2(-7.2, 9.15), "face": 0.0, "task": Worker.Task.WORK, "time": 4.4},
		{"at": Vector2(-4.9, 9.15), "face": 0.0, "task": Worker.Task.WORK, "time": 3.6},
		{"at": Vector2(-6.4, 11.3), "face": 90.0, "task": Worker.Task.LOOK, "time": 2.0},
	]},
	# B 회수원: 분리수거함의 플라스틱과 캔을 골라낸다
	"RetrieverFemale": {"outfit": preload("res://assets/character/salvage_light/hood_female.scn"), "speed": 0.74, "head_start": 2.2, "route": [
		{"at": Vector2(15.4, -7.95), "face": 0.0, "task": Worker.Task.WORK, "time": 4.8},
		{"at": Vector2(16.7, -7.95), "face": 0.0, "task": Worker.Task.WORK, "time": 3.8},
		{"at": Vector2(17.0, -6.6), "face": 180.0, "task": Worker.Task.LOOK, "time": 2.2},
	]},
	# C 운반원: 종이 수거함에서 상자를 꺼내 옆 차의 뒷자리에 싣는다
	"CarrierMale": {"outfit": preload("res://assets/character/salvage_light/shell_male.scn"), "speed": 0.7, "head_start": 0.2, "route": [
		{"at": Vector2(13.9, -7.95), "face": 0.0, "task": Worker.Task.LOAD, "time": 2.8},
		{"at": Vector2(16.5, -5.25), "face": 180.0, "task": Worker.Task.UNLOAD, "time": 2.6},
	]},
	# 청과점 앞 바닥에 쏟아진 감귤의 북쪽을 지나 흰 차 트렁크로 나른다.
	"CarrierFemale": {"outfit": preload("res://assets/character/salvage_light/shell_female.scn"), "speed": 0.66, "head_start": 1.1, "route": [
		{"at": Vector2(-13.6, 8.95), "face": 90.0, "task": Worker.Task.LOAD, "time": 3.0},
		{"at": Vector2(-8.75, 7.5), "face": -90.0, "task": Worker.Task.UNLOAD, "time": 2.4},
	]},
}

## 총성이 들리는 수평 거리 (m). 소리 재생이나 듣는 인물과는 상관없다
const HEARING_DISTANCE := 16.0
## 웅크린 몸을 가릴 만한 장애물의 높이와 폭, 떠 있는 차양을 거르는 밑면 높이 (m)
const SHELTER_HEIGHT := 0.9
const SHELTER_WIDTH := 0.6
const SHELTER_BOTTOM := 0.5
## 엄폐물의 면에서 띄워 서는 거리와 자리 사이의 간격 (m)
const SHELTER_GAP := 0.5
const SHELTER_SPACING := 0.6

var workers: Array[Worker] = []
## 장애물 곁의 엄폐 자리 {at: 설 곳, face: 엄폐물 쪽 방향}. 갈 수 있는지는 고를 때 확인한다
var spots: Array[Dictionary] = []


func _ready() -> void:
	for id: String in MEMBERS:
		var worker: Worker = WorkerScene.instantiate()
		worker.name = id
		worker.outfit = MEMBERS[id].outfit
		worker.walk_speed = MEMBERS[id].speed
		worker.head_start = MEMBERS[id].head_start
		worker.route = MEMBERS[id].route
		worker.order = workers.size()
		worker.peers = workers
		workers.append(worker)
		add_child(worker)


## 숨을 때 쓸 길과 엄폐 자리를 정한다. bounds는 걸을 수 있는 땅(X, Z), boxes는 장애물이다
func setup(walkways: Walkways, bounds: Rect2, boxes: Array[CollisionShape3D]) -> void:
	spots.clear()
	for shape in boxes:
		_add_spots(shape, bounds)
	for worker in workers:
		worker.walkways = walkways
		worker.spots = spots


## 상자의 네 옆면을 따라 설 자리를 늘어놓는다
func _add_spots(shape: CollisionShape3D, bounds: Rect2) -> void:
	var half: Vector3 = (shape.shape as BoxShape3D).size * 0.5
	var box := shape.global_transform * AABB(-half, half * 2.0)
	if box.end.y < SHELTER_HEIGHT or box.position.y > SHELTER_BOTTOM:
		return
	for out: Vector3 in [Vector3.RIGHT, Vector3.LEFT, Vector3.BACK, Vector3.FORWARD]:
		var along := Vector3(absf(out.z), 0.0, absf(out.x))
		var width := 2.0 * half.dot(along)
		if width < SHELTER_WIDTH:
			continue
		var count := floori(width / SHELTER_SPACING)
		var face := (shape.global_basis * -out * Vector3(1, 0, 1)).normalized()
		for i in count:
			var offset := (i - (count - 1) * 0.5) * SHELTER_SPACING
			var at := shape.global_transform * (out * (half.dot(out.abs()) + SHELTER_GAP) + along * offset)
			if bounds.has_point(Vector2(at.x, at.z)):
				spots.append({"at": Vector3(at.x, 0.0, at.z), "face": face})


## bullets.fired에 잇는다. 실제로 발사된 총알만 듣고, 쏜 사람을 봤는지는 각자 판단한다
func hear_shot(origin: Vector3, _direction: Vector3, shooter: Node3D) -> void:
	for worker in workers:
		var offset := (origin - worker.global_position) * Vector3(1, 0, 1)
		if offset.length() <= HEARING_DISTANCE:
			worker.hear_shot(shooter)


## 이 인물의 눈에 보이는 사람만 화면에 띄운다
func watch(character: Character) -> void:
	for worker in workers:
		worker.target = character


func reset() -> void:
	for worker in workers:
		worker.reset()
