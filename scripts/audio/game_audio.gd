extends Node
## 게임 화면의 배경 소리: 야외 환경음과 전투 BGM을 틀고, 싸움이 길어지면 긴박한 BGM으로 넘어간다.
## main.tscn의 "GameAudio" 노드. 사격과 폭발이 "열기"를 올리고, 가만히 있으면 식는다.

const Sfx := preload("res://scripts/sfx.gd")
const Explosion := preload("res://scripts/explosion.gd")

@export var ambience := "outdoor"
@export var calm_track := "combat"
@export var intense_track := "intense"
## 한 발이 올리는 열기와 폭발 한 번이 올리는 열기
@export var heat_per_shot := 1.0
@export var heat_per_blast := 14.0
## 초당 식는 양
@export var cooling := 5.0
## 이 열기를 넘으면 긴박한 BGM으로, 아래로 내려가면 다시 전투 BGM으로
@export var intense_above := 26.0
@export var calm_below := 4.0

var heat := 0.0

var _blasts := 0


func _ready() -> void:
	var mixer := Sfx.manager(self)
	mixer.play_ambience(ambience)
	mixer.play_bgm(calm_track)
	_blasts = Explosion.count
	var weapon := get_parent().get_node_or_null("Player/Weapon")
	if weapon:
		weapon.fired.connect(func() -> void: heat += heat_per_shot)


func _process(delta: float) -> void:
	if Explosion.count != _blasts:
		heat += heat_per_blast * maxi(Explosion.count - _blasts, 0)
		_blasts = Explosion.count
	heat = clampf(heat - cooling * delta, 0.0, intense_above * 2.0)
	var mixer := Sfx.manager(self)
	if heat > intense_above and mixer.current_bgm != intense_track:
		mixer.play_bgm(intense_track, 1.0)
	elif heat < calm_below and mixer.current_bgm == intense_track:
		mixer.play_bgm(calm_track, 2.5)
