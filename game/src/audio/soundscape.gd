extends Node

const INDOOR: AudioStreamWAV = preload("res://assets/audio/pack/ambience/indoor.wav")
const OUTDOOR: AudioStreamWAV = preload("res://assets/audio/pack/ambience/outdoor.wav")
const WIND: AudioStreamWAV = preload("res://assets/audio/pack/ambience/wind.wav")

const BUS := &"Ambience"
const FADE_SEC := 1.0
# 로딩 직후의 긴 프레임에서 페이드가 한 번에 끝나지 않도록 delta를 제한한다.
const MAX_STEP := 0.05

# 존별 선형 게인 (x: 실내 룸톤, y: 실외 베드, z: 바람). 버스 게인은 별도로 곱해진다.
const MIX: Dictionary[StringName, Vector3] = {
	&"indoor": Vector3(1.0, 0.0, 0.0),
	&"outdoor": Vector3(0.0, 0.7, 0.15),
	&"roof": Vector3(0.0, 0.4, 1.0),
}
# 열린 문 근처의 실내로 새어 들어오는 바깥소리 비율.
const DOOR_HINT := 0.25

# "indoor", "outdoor", "roof". 정지 상태면 빈 값.
var zone := &""

var _players: Array[AudioStreamPlayer] = []
var _gains := Vector3.ZERO
var _from := Vector3.ZERO
var _target := Vector3.ZERO
var _progress := 1.0


func _ready() -> void:
	# MIX의 x, y, z 순서와 같아야 한다.
	for source: AudioStreamWAV in [INDOOR, OUTDOOR, WIND]:
		var player := AudioStreamPlayer.new()
		player.stream = _looped(source)
		player.bus = BUS
		player.volume_linear = 0.0
		add_child(player)
		_players.append(player)


func _exit_tree() -> void:
	stop()


# 매 프레임 호출한다. 목표가 바뀌면 현재 게인에서 이어서 페이드한다.
func update_zone(indoors: bool, roof: bool, open_nearby: bool, delta: float) -> void:
	if _players.is_empty() or not is_inside_tree():
		return
	if zone == &"":
		# 세 레이어를 무음으로 함께 시작하고, 이후에는 재시작 없이 게인만 바꾼다.
		for player in _players:
			player.play()

	var outside := &"roof" if roof else &"outdoor"
	zone = &"indoor" if indoors else outside
	var target: Vector3 = MIX[zone]
	if indoors and open_nearby:
		target += MIX[outside] * DOOR_HINT
	if target != _target:
		_from = _gains
		_target = target
		_progress = 0.0
	if _progress >= 1.0:
		return

	_progress = minf(_progress + clampf(delta, 0.0, MAX_STEP) / FADE_SEC, 1.0)
	# 파워 기준으로 보간해 크로스페이드 중간에 음량이 꺼지지 않게 한다.
	var weight := smoothstep(0.0, 1.0, _progress)
	var power := (_from * _from).lerp(_target * _target, weight)
	for i in _players.size():
		_gains[i] = sqrt(power[i])
		_players[i].volume_linear = _gains[i] * 0.38


# 즉시 정지한다. 이후 update_zone()을 부르면 무음에서 다시 페이드 인한다.
func stop() -> void:
	for player in _players:
		player.stop()
		player.volume_linear = 0.0
	zone = &""
	_gains = Vector3.ZERO
	_target = Vector3.ZERO
	_progress = 1.0


# 유효한 루프가 없을 때만 복제해서 켠다. 공유 리소스는 수정하지 않는다.
func _looped(source: AudioStreamWAV) -> AudioStreamWAV:
	if source.loop_mode != AudioStreamWAV.LOOP_DISABLED and source.loop_end > source.loop_begin:
		return source
	var copy: AudioStreamWAV = source.duplicate()
	copy.loop_mode = AudioStreamWAV.LOOP_FORWARD
	copy.loop_begin = 0
	# 끝 프레임 보간이 데이터 밖을 읽지 않도록 한 프레임 앞에서 되돌린다.
	copy.loop_end = roundi(source.get_length() * source.mix_rate) - 1
	return copy
