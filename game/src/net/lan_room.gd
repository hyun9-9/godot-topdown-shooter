extends Node
## 같은 공유기 안에서 최대 네 명이 함께하는 방. 이동, 충돌, 체력은 방장의 컴퓨터에서만 판정한다.
##
## 참가자는 의도만 보내고 자기 인물은 먼저 움직여 본 뒤 방장의 판정에 맞춘다. 남의 인물은 조금 늦춰 부드럽게 잇는다.
## 모든 컴퓨터에서 노드 경로가 같아야 한다. 인물의 좌표가 곧 세계 좌표이므로 이 노드는 Node로 둔다.

const Character := preload("res://src/character/character.gd")
const CharacterScene := preload("res://src/character/character.tscn")

signal closing ## 방장이 방을 닫기 직전. 아직 모두 연결되어 있으므로 여기서 저장한다
signal notice(message: String)
signal session_ended ## 연결이 끝나 혼자 하는 상태로 돌아왔다
signal avatar_added(peer_id: int, character: Character, faction: int)
signal avatar_removed(peer_id: int)
signal action_requested(peer_id: int, action: String) ## 방장에게만 온다. 거리와 대상은 받는 쪽이 판정한다
signal world_received(state: Dictionary) ## 참가자에게만 온다

const PROTOCOL := 8
var protocol_id := PROTOCOL ## 세계마다 다르게 정해 다른 세계의 방에 들어가지 못하게 한다
## 이 컴퓨터의 원점이 놓인 공통 좌표. 보낼 때 더하고 받을 때 뺀다. 원점을 옮기지 않는 세계에서는 0이다.
## 좌표는 float32로 오가므로 전국 좌표처럼 큰 값 대신 도시 모서리를 기준으로 잡는다
var wire_origin := Vector3.ZERO
var admission: Callable
var ticket := ""
const MAX_PLAYERS := 4
const ACTIONS: Array[String] = ["melee", "shove", "interact", "reload", "throw", "respawn","respawn_0","respawn_1","respawn_2",
	"use_food","use_water","use_bandage","use_fist","use_pipe","use_knife","use_rifle","use_pistol",
	"use_basic_gloves","use_gloves","use_boots","use_belt","use_pouches","use_helmet","use_pack",
	"use_cargo_trousers","use_uniform_jacket","use_carrier_vest",
	"use_drop_pipe","use_drop_knife","use_drop_pistol","use_drop_rifle","use_drop_9mm","use_drop_556",
	"use_drop_grenade","use_drop_basic_gloves","use_drop_gloves","use_drop_boots","use_drop_belt","use_drop_pouches",
	"use_drop_helmet","use_drop_pack","use_drop_cargo_trousers","use_drop_uniform_jacket","use_drop_carrier_vest",
	"use_basic_shirt","use_basic_pants","use_basic_boots","use_drop_basic_shirt","use_drop_basic_pants","use_drop_basic_boots"]
const REFUSALS: Array[String] = ["게임 버전이 다르다.", "고를 수 없는 출신이다.", "방이 가득 찼다.", "입장 시간이 지났다.", "접속 중인 인물이거나 방의 기록이 가득 찼다."]
const SNAPSHOT_HZ := 15.0
const DELAY := 0.13 ## 남의 인물을 늦춰 보여 주는 시간 (초)
const SNAP := 1.5 ## 이보다 크게 어긋나면 (m) 순간이동으로 본다
const TIMEOUT := 6000 ## 접속과 입장을 기다리는 시간 (ms)
const STALE := 500 ## 의도가 이만큼 끊기면 (ms) 멈춰 세운다
const RPC_LIMIT := 120 ## 참가자 한 명에게서 초당 받는 요청 수
const HEAD := 3
const BODY := 16
const FAST_BYTES := 4096
const FULL_BYTES := 65536
const PLAIN: Array[int] = [TYPE_NIL, TYPE_BOOL, TYPE_INT, TYPE_FLOAT, TYPE_STRING, TYPE_STRING_NAME, TYPE_VECTOR2,
	TYPE_VECTOR3, TYPE_COLOR, TYPE_PACKED_BYTE_ARRAY, TYPE_PACKED_INT32_ARRAY, TYPE_PACKED_FLOAT32_ARRAY]

var health_property := &"current" ## health.gd에서 지금 체력을 담는 변수의 이름
var faction_count := 8 ## 고를 수 있는 출신의 수. 0부터 센다
var spawn_points: Array[Vector3] = [] ## 비어 있으면 방장 곁의 빈자리에 세운다
var avatars: Dictionary = {} ## 참가자 ID → 인물. 이 컴퓨터의 주인공도 들어 있고, 혼자일 때 ID는 1이다
var factions: Dictionary = {}

var _hero: Character
var _peer: ENetMultiplayerPeer
# 방 개설 시에만 설정하고 참가자의 입력으로 바꾸지 않는다.
var pvp := true
var family_damage := true
var _host := false
var _joined := false
var _ending := false
var _faction := 0
var _deadline := 0
var _ticks := 0
var _serial := 0
## 참가자가 마지막으로 받은 방장 판정. 시간 초과는 연결 종료에서 처리한다.
var _reported_fighter := 0
var _combat := {} # ID → 전투가 끝나는 시각 (ms)
var _waiting := {} # 방장: 아직 입장하지 않은 연결 → 기한 (ms)
var _stranded:={}
var _guests := {} # 방장: ID → 마지막 의도의 번호, 그때의 공통 좌표, 받은 시각
var _alive := {}
var _blow := {}
var _spent := {}
var _sent: Array[Dictionary] = [] # 참가자: 보낸 의도의 번호와 그때의 공통 좌표
var _seq := 0
var sync_jump := false
var _pending_jump := false
var _jump_seq := 0
var _tracks := {} # 참가자: 남의 인물이 지나온 공통 좌표
var _clock := 0.0


var actions: Array[String] = ACTIONS.duplicate()

func _ready() -> void:
	for choice:String in preload("res://src/neighborhood/campaign.gd").ACTIONS:
		actions.append("region_"+choice)
	actions.append_array(["rest","assist","carry","family","use_cook","use_serve"])
	actions.append("stow")
	for item in preload("res://src/neighborhood/medicine.gd").ITEMS:
		actions.append("use_"+item)
		actions.append("use_drop_"+item)
	actions.append("shelf_all")
	for item:String in preload("res://src/neighborhood/inventory.gd").GRAMS:
		actions.append("shelf_"+item)
		actions.append("shelf_put_"+item)
	for item:String in preload("res://src/world/region.gd").DISPLAY:
		actions.append("shelf_"+item)
		actions.append("shelf_put_"+item)
	process_physics_priority = 9 # 이동과 도착 판정(8)을 마친 결과를 보낸다
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_drop)
	multiplayer.connected_to_server.connect(_on_connected)
	multiplayer.connection_failed.connect(func() -> void: _end.call_deferred("방에 연결하지 못했다."))
	multiplayer.server_disconnected.connect(func() -> void: _end.call_deferred("방장과 연결이 끊겼다."))


func _exit_tree() -> void:
	_end()


func setup(hero: Character) -> void:
	_hero = hero
	avatars = {1: hero}


func host(port: int, faction: int, allow_pvp := true, allow_family := true) -> Error:
	var error := _check(port, faction)
	if error != OK:
		return error
	var peer := ENetMultiplayerPeer.new()
	if OS.get_cmdline_user_args().has("--loopback"):
		peer.set_bind_ip("127.0.0.1")
	error = peer.create_server(port, MAX_PLAYERS - 1)
	if error != OK:
		return error
	_open(peer, faction)
	_host = true
	pvp = allow_pvp
	family_damage = allow_family
	_joined = true
	factions = {1: faction}
	_watch(1, _hero)
	avatar_added.emit(1, _hero, faction)
	return OK


## 연결을 시작하기만 한다. 입장이 끝나면 내 ID로 avatar_added가 온다
func join(address: String, port: int, faction: int) -> Error:
	var error := _check(port, faction)
	if error != OK:
		return error
	if not is_private(address.strip_edges()):
		return ERR_INVALID_PARAMETER
	var peer := ENetMultiplayerPeer.new()
	error = peer.create_client(address.strip_edges(), port)
	if error == OK:
		_open(peer, faction)
	return error


func leave() -> bool:
	if _peer != null and _joined and in_combat(multiplayer.get_unique_id()):
		notice.emit("전투 중에는 나갈 수 없다.")
		return false
	_end("방에서 나왔다.")
	return true


func online() -> bool:
	return _peer != null and _joined


func hosting() -> bool:
	return online() and _host


func mark_combat(seconds: float = 8.0) -> void:
	mark_peer_combat(multiplayer.get_unique_id(), seconds)


## 방장이 다른 참가자의 전투를 알린다. 맞은 사람은 저절로 표시되므로 때린 사람에게만 부르면 된다
func mark_peer_combat(peer_id: int, seconds: float = 8.0) -> void:
	_combat[peer_id] = maxi(_combat.get(peer_id, 0), Time.get_ticks_msec() + int(seconds * 1000.0))


func in_combat(peer_id: int) -> bool:
	return (peer_id > 0 and peer_id == _reported_fighter) or _combat.get(peer_id, 0) > Time.get_ticks_msec()


func action(what: String) -> void:
	var index := actions.find(what)
	if index < 0 or not online():
		return
	if _host:
		action_requested.emit(1, what)
	else:
		_ask.rpc_id(1, index)


## 방장이 세계의 상태를 보낸다. 자주 바뀌는 작은 상태는 full 없이, 입장 직후의 전체 상태는 full로 보낸다
func send_world(state: Dictionary, full := false, peer_id := 0) -> Error:
	if not hosting():
		return ERR_UNAVAILABLE
	if not _is_plain(state):
		return ERR_INVALID_DATA
	var bytes := var_to_bytes(state)
	if bytes.size() > (FULL_BYTES if full else FAST_BYTES):
		return ERR_PARAMETER_RANGE_ERROR
	# 같은 틱의 실내·차량 패킷이 앞선 순찰·검문 패킷을 추월해도 서로 폐기하지 않는다.
	var channel:=&"_world_full" if full else &"_world_fast"
	if not full:
		if state.has("indoor"): channel=&"_room_fast"
		if state.has("cars"): channel=&"_car_fast"
	for id: int in _guests:
		if peer_id == 0 or peer_id == id:
			rpc_id(id, channel, bytes)
	return OK


## 인터넷 주소와 도메인은 받지 않는다. 사설 IPv4와 자기 자신만 된다
static func is_private(address: String) -> bool:
	if address.contains(":") or not address.is_valid_ip_address():
		return false
	var part := address.split(".")
	var a := part[0].to_int()
	var b := part[1].to_int()
	return a in [10, 127] or (a == 192 and b == 168) or (a == 172 and b >= 16 and b <= 31) or (a == 169 and b == 254)


## 방장 본인의 화면에서만 접속할 수 있는 사설 주소를 알려 준다.
func local_addresses() -> String:
	if not hosting(): return ""
	if OS.get_cmdline_user_args().has("--loopback"): return "127.0.0.1"
	var choices := PackedStringArray()
	for address in IP.get_local_addresses():
		if is_private(address) and not address.begins_with("127.") and not choices.has(address):
			choices.append(address)
	return "  ·  ".join(choices) if not choices.is_empty() else "이 PC에서만 접속 가능"


func _check(port: int, faction: int) -> Error:
	if _peer != null:
		return ERR_ALREADY_IN_USE
	if _hero == null or not health_property in _hero.health:
		push_error("LanRoom: setup()을 먼저 부르고 health_property를 health.gd의 체력 변수 이름으로 맞춘다.")
		return ERR_UNCONFIGURED
	return OK if port >= 1024 and port <= 65535 and faction >= 0 and faction < faction_count else ERR_INVALID_PARAMETER


func _open(peer: ENetMultiplayerPeer, faction: int) -> void:
	var api := multiplayer as SceneMultiplayer
	api.server_relay = false # 참가자끼리는 서로에게 직접 요청하지 못한다
	api.allow_object_decoding = false
	_peer = peer
	_faction = faction
	_deadline = Time.get_ticks_msec() + TIMEOUT
	multiplayer.multiplayer_peer = peer


func _end(message := "") -> void:
	if _peer == null or _ending:
		return
	_ending = true
	if _host:
		closing.emit()
	if _hero.health.hurt.is_connected(_on_hurt.bind(1)):
		_hero.health.hurt.disconnect(_on_hurt.bind(1))
	for id: int in avatars.keys():
		_remove(id)
	_peer.close()
	_peer = null
	_reported_fighter = 0
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	for table: Dictionary in [_combat, _waiting, _stranded, _guests, _alive, _blow, _spent, _tracks, factions]:
		table.clear()
	_sent.clear()
	_host = false
	pvp = true
	family_damage = true
	_joined = false
	_ticks = 0
	_serial = 0
	_seq = 0
	_pending_jump = false
	_jump_seq = 0
	_clock = 0.0
	avatars = {1: _hero}
	_ending = false
	# 이유가 없으면 노드가 트리에서 나가는 중이라 되돌릴 세계도 없다
	if not message.is_empty():
		notice.emit(message)
		session_ended.emit()


func _spawn(id: int, at: Vector3, yaw: float) -> Character:
	var character: Character = CharacterScene.instantiate()
	character.name = "Avatar%d" % id
	character.character_id = StringName("peer_%d" % id)
	character.position = at
	character.rotation.y = yaw
	add_child(character)
	character.reset_physics_interpolation()
	avatars[id] = character
	return character


func _remove(id: int) -> void:
	var character: Character = avatars.get(id)
	if character != null and character != _hero:
		avatar_removed.emit(id)
		character.queue_free()
	avatars.erase(id)


func _physics_process(delta: float) -> void:
	if _peer == null:
		return
	_ticks += 1
	if _host:
		_host_tick()
	else:
		_guest_tick(delta)


# ── 방장 ──


func _watch(id: int, character: Character) -> void:
	_alive[id] = character.health.is_alive()
	character.health.hurt.connect(_on_hurt.bind(id))


func _on_peer_connected(id: int) -> void:
	if not _host:
		return
	var link := _peer.get_peer(id)
	link.set_timeout(32, 3000, 8000)
	if is_private(link.get_remote_address()):
		_waiting[id] = Time.get_ticks_msec() + TIMEOUT
	else:
		link.peer_disconnect_later()


func _kick(id: int, reason: int) -> void:
	_waiting.erase(id)
	_refuse.rpc_id(id, reason)
	_peer.get_peer(id).peer_disconnect_later() # 이유가 전해진 다음 끊는다


## 전투 중 강제로 끊어진 경우 피해를 계속 받고 잠금이 풀릴 때 퇴장한다.
func _drop(id: int) -> void:
	_waiting.erase(id)
	if not _host or not _guests.erase(id):return
	if avatars.has(id) and in_combat(id) and avatars[id].health.is_alive():
		avatars[id].move_direction=Vector3.ZERO
		_stranded[id]=true
		return
	_depart(id)

func _depart(id:int)->void:
	_stranded.erase(id)
	_remove(id)
	for table: Dictionary in [_combat, _alive, _blow, _spent, factions]:
		table.erase(id)
	_tell(&"_vanish", [id])
	notice.emit("참가자가 나갔다.")


func _tell(method: StringName, args: Array) -> void:
	for id: int in _guests:
		callv(&"rpc_id", [id, method] + args)


func _host_tick() -> void:
	for id:int in _stranded.keys():
		if not in_combat(id) or not avatars[id].health.is_alive():_depart(id)
	var now := Time.get_ticks_msec()
	if _ticks % Engine.physics_ticks_per_second == 0:
		_spent.clear()
	for id: int in _waiting.keys():
		if now > _waiting[id]:
			_kick(id, 3)
	for id: int in _guests:
		if now - _guests[id].heard > STALE:
			avatars[id].move_direction = Vector3.ZERO
	for id: int in avatars:
		var alive: bool = avatars[id].health.is_alive()
		if alive != _alive[id]:
			_alive[id] = alive
			_tell(&"_life", [id, alive, _blow.get(id, Vector3.ZERO)])
	if _ticks % maxi(1, roundi(Engine.physics_ticks_per_second / SNAPSHOT_HZ)) == 0 and not _guests.is_empty():
		_send_snapshot()


func _send_snapshot() -> void:
	_serial += 1
	var heads := PackedInt32Array()
	var bodies := PackedFloat32Array()
	for id: int in avatars:
		var c: Character = avatars[id]
		var at := c.global_position + wire_origin
		var guest: Dictionary = _guests.get(id, {"seq": 0, "base": at})
		var base: Vector3 = guest.base
		var flags := int(c.state) | int(c.sprinting) << 3 | int(c.crouched) << 4 | int(c.wants_aim) << 5
		flags |= int(c.exhausted) << 6 | int(in_combat(id)) << 7 | int(c.bleeding) << 8
		if sync_jump:
			# 착지와 예약 도약이 같은 틱이면 공중 여부가 바뀌지 않는다. 착지 횟수를 별도로 싣는다.
			flags |= int(c.jumping) << 9 | c.landing_number << 10 | int(c.landed_fast) << 18
		heads.append_array(PackedInt32Array([id, flags, guest.seq]))
		bodies.append_array(PackedFloat32Array([at.x, at.y, at.z, base.x, base.y, base.z,
			c.velocity.x, c.velocity.y, c.velocity.z, c.rotation.y, c.height, c.health.get(health_property),
			c.stamina, c.limp, c.limp_side, c.pain]))
	_tell(&"_snapshot", [_serial, heads, bodies])


func _on_hurt(amount: float, direction: Vector3, id: int) -> void:
	_blow[id] = direction
	mark_peer_combat(id)
	_tell(&"_flinch", [id, amount, direction])


## 벽을 뚫지 않고 방장 곁에서 갈 수 있는 자리를 찾는다
func _entry_point() -> Vector3:
	var choices := spawn_points.duplicate()
	if choices.is_empty():
		for turn in 8:
			var offset := Vector3.FORWARD.rotated(Vector3.UP, turn * TAU / 8.0) * 1.2
			if not _hero.test_move(_hero.global_transform, offset):
				choices.append(_hero.global_position + offset)
	for at: Vector3 in choices:
		if avatars.values().all(func(c: Character) -> bool: return c.global_position.distance_to(at) > 0.8):
			return at
	return choices[0] if not choices.is_empty() else _hero.global_position


## 참가자의 요청을 받을지 정한다. 입장하지 않았거나 너무 자주 보내면 버린다
func _accept(id: int) -> bool:
	_spent[id] = _spent.get(id, 0) + 1
	return _host and _guests.has(id) and _spent[id] <= RPC_LIMIT


@rpc("any_peer", "call_remote", "reliable")
func _enter(protocol: int, faction: int, pass_id: String) -> void:
	var id := multiplayer.get_remote_sender_id()
	if not _host or not _waiting.erase(id):
		return
	var problem := 0 if protocol != protocol_id else 1 if faction < 0 or faction >= faction_count else 2
	if problem < 2 or avatars.size() >= MAX_PLAYERS:
		_kick(id, problem)
		return
	var spawn := _entry_point()
	var yaw := _hero.rotation.y
	if admission.is_valid():
		if pass_id != "" and (pass_id.length()!=48 or not pass_id.is_valid_hex_number(false)):
			_kick(id,4)
			return
		var slot: Dictionary = admission.call(id,pass_id.sha256_text() if pass_id else "",faction)
		if slot.get("deny",false):
			_kick(id,4)
			return
		faction = slot.get("origin",faction)
		spawn = slot.get("at",spawn)
		yaw = slot.get("yaw",yaw)
	var character := _spawn(id,spawn,yaw)
	factions[id] = faction
	_guests[id] = {"seq": 0, "base": character.global_position + wire_origin, "heard": Time.get_ticks_msec()}
	_watch(id, character)
	_tell(&"_appear", [id, faction, character.global_position + wire_origin, character.rotation.y, true])
	for other: int in avatars:
		if other != id:
			var c: Character = avatars[other]
			_appear.rpc_id(id, other, factions[other], c.global_position + wire_origin, c.rotation.y, c.health.is_alive())
	avatar_added.emit(id, character, faction)
	notice.emit("참가자가 들어왔다.")


## 위치는 받지 않는다. 방향과 자세의 의도만 받아 방장의 인물에 넣는다
@rpc("any_peer", "call_remote", "unreliable_ordered", 1)
func _intent(seq: int, move: Vector2, look: Vector2, flags: int) -> void:
	var id := multiplayer.get_remote_sender_id()
	if not _accept(id) or seq <= _guests[id].seq or seq > 0x7fffffff or not move.is_finite() or not look.is_finite():
		return
	var c: Character = avatars[id]
	var last_jump: int = _guests[id].get("jump",0)
	_guests[id] = {"seq": seq, "base": c.global_position + wire_origin, "heard": Time.get_ticks_msec(), "jump":last_jump}
	c.move_direction = Vector3(move.x, 0.0, move.y).limit_length()
	c.look_direction = Vector3(look.x, 0.0, look.y).normalized()
	c.wants_run = flags & 1 != 0
	c.wants_sprint = flags & 2 != 0
	c.wants_crouch = flags & 4 != 0
	c.wants_aim = flags & 8 != 0
	# 자세와 도약 순서를 하나로 묶는다. 유실에 대비해 반복한 번호는 한 번만 받는다.
	var jump := flags >> 4
	if sync_jump and jump > last_jump and jump <= seq and seq - jump < 3:
		_guests[id].jump = jump
		if not c.wants_crouch:
			action_requested.emit(id, "jump")


@rpc("any_peer", "call_remote", "reliable")
func _ask(index: int) -> void:
	var id := multiplayer.get_remote_sender_id()
	if not _accept(id) or index < 0 or index >= actions.size():
		return
	# 쓰러진 사람은 다시 시작만, 서 있는 사람은 나머지만 청할 수 있다
	if avatars[id].health.is_alive() != (actions[index].begins_with("respawn")):
		action_requested.emit(id, actions[index])


# ── 참가자 ──


func _on_connected() -> void:
	_peer.get_peer(1).set_timeout(32, 3000, 8000)
	_enter.rpc_id(1, protocol_id, _faction, ticket)


func queue_jump() -> void:
	if sync_jump and online() and not _host:
		_pending_jump = true


func _guest_tick(delta: float) -> void:
	if not _joined:
		if Time.get_ticks_msec() > _deadline:
			_end("방에서 응답이 없다.")
		return
	if _ticks % 2 == 0 or _pending_jump:
		_seq += 1
		if _pending_jump:
			_jump_seq = _seq
			_pending_jump = false
		_sent.append({"seq": _seq, "at": _hero.global_position + wire_origin})
		if _sent.size() > 90:
			_sent.pop_front()
		var move := Vector2(_hero.move_direction.x, _hero.move_direction.z).limit_length()
		var look := Vector2(_hero.look_direction.x, _hero.look_direction.z).normalized()
		var flags := int(_hero.wants_run) | int(_hero.wants_sprint) << 1
		flags |= int(_hero.wants_crouch) << 2 | int(_hero.wants_aim) << 3
		if _jump_seq > 0 and _seq - _jump_seq < 3:
			flags |= _jump_seq << 4
		_intent.rpc_id(1, _seq, move, look, flags)
	# 스냅숏이 들쭉날쭉 와도 재생 시계는 고르게 흐른다
	var target := _serial / SNAPSHOT_HZ - DELAY
	_clock = target if absf(target - _clock) > 0.5 else lerpf(_clock + delta, target, 0.05)
	for id: int in _tracks:
		if not _tracks[id].is_empty():
			_replay(avatars[id], _tracks[id], delta)


## 두 스냅숏 사이를 잇고, 물리 판정 없이 걸음과 자세만 움직인다
func _replay(c: Character, track: Array, delta: float) -> void:
	while track.size() > 2 and track[1].time <= _clock:
		track.pop_front()
	var a: Dictionary = track[0]
	var b: Dictionary = track[mini(1, track.size() - 1)]
	var weight := clampf((_clock - a.time) / maxf(b.time - a.time, 0.001), 0.0, 1.0)
	if a.at.distance_to(b.at) > SNAP:
		weight = 1.0
	var from := c.global_position
	c.global_position = (a.at - wire_origin).lerp(b.at - wire_origin, weight)
	c.rotation.y = lerp_angle(a.yaw, b.yaw, weight)
	c.velocity = a.velocity.lerp(b.velocity, weight) if _clock <= b.time + 0.1 else Vector3.ZERO
	c._set_height(clampf(lerpf(a.height, b.height, weight), c.crouch_height, c.stand_height))
	var alive := c.health.is_alive()
	var flags: int = b.flags
	c.sprinting = alive and flags & 8 != 0
	c.crouched = flags & 16 != 0
	c.wants_aim = flags & 32 != 0
	var was_airborne := c.jumping
	c.jumping = alive and flags & 512 != 0
	var landing_number := (flags >> 10) & 255
	var landed := sync_jump and c.landing_number != landing_number
	c.landing_number = landing_number
	c.landed_fast = flags & (1 << 18) != 0
	if alive:
		c.state = clampi(flags & 7, 0, Character.State.CROUCH) as Character.State
	var step := Vector2(c.global_position.x - from.x, c.global_position.z - from.z).length()
	if step > SNAP:
		c.reset_physics_interpolation()
	elif alive:
		c._count_steps(step, not c.jumping and not was_airborne and not landed, delta)
	var model := c.get_node("Model")
	model.airborne = c.jumping
	if alive and landed and step <= SNAP:
		model.landing = 1.0
		c.footstep.emit(c.global_position, c.landing_radius())
	model.sprinting = c.sprinting
	model.guarding = alive and c.wants_aim
	model.pain = c.pain
	var crouch := inverse_lerp(c.stand_height, c.crouch_height, c.height)
	model.animate(c.global_basis.inverse() * c.velocity, c.state == Character.State.RUN, crouch, delta)


## 의도를 보낼 때의 내 위치와 방장이 그 의도를 받을 때의 위치를 견준다. 작은 차이는 조금씩 메운다.
## 둘 다 공통 좌표라서 그사이 어느 쪽의 원점이 옮겨져도 어긋나지 않는다
func _reconcile(seq: int, base: Vector3) -> void:
	while not _sent.is_empty() and _sent[0].seq < seq:
		_sent.pop_front()
	if _sent.is_empty() or _sent[0].seq != seq:
		return
	var miss: Vector3 = base - _sent[0].at
	var far := miss.length() > SNAP
	if not far:
		if miss.length() < (0.02 if _hero.velocity.length() < 0.1 else 0.15):
			return
		miss *= 0.25
	_hero.global_position += miss
	for entry in _sent:
		entry.at += miss
	if far:
		_hero.reset_physics_interpolation()


@rpc("authority", "call_remote", "reliable")
func _refuse(reason: int) -> void:
	_end.call_deferred(REFUSALS[clampi(reason, 0, REFUSALS.size() - 1)])


## 내 인물이 가장 먼저 온다. 그 전에 온 소식은 버린다
@rpc("authority", "call_remote", "reliable")
func _appear(id: int, faction: int, at: Vector3, yaw: float, alive: bool) -> void:
	var mine := id == multiplayer.get_unique_id()
	if _peer == null or mine == _joined or avatars.size() >= MAX_PLAYERS or not at.is_finite():
		return
	if mine:
		_joined = true
		avatars = {id: _hero}
		_hero.revive()
		_hero.global_position = at - wire_origin
		_hero.rotation.y = yaw
		_hero.reset_physics_interpolation()
	elif not avatars.has(id):
		_spawn(id, at - wire_origin, yaw).set_physics_process(false)
		_tracks[id] = []
	factions[id] = faction
	if not alive:
		_life(id, false, Vector3.ZERO)
	avatar_added.emit(id, avatars[id], faction)


@rpc("authority", "call_remote", "reliable")
func _vanish(id: int) -> void:
	_tracks.erase(id)
	factions.erase(id)
	if avatars.get(id) != _hero:
		_remove(id)


## 쓰러짐과 일어섬은 여기서만 바꾼다. 늦게 온 스냅숏이 생사를 뒤집지 않는다
@rpc("authority", "call_remote", "reliable")
func _life(id: int, alive: bool, blow: Vector3) -> void:
	var c: Character = avatars.get(id)
	if c == null or c.health.is_alive() == alive:
		return
	if alive:
		c.revive()
		return
	var safe: bool = c.health.safe
	c.health.safe = false
	c.health.apply(100000.0, blow)
	c.health.safe = safe


## 움찔과 화면 반응만 낸다. 여기서 쓰러지지 않게 체력을 채워 두고 다음 스냅숏이 바로잡는다
@rpc("authority", "call_remote", "reliable")
func _flinch(id: int, amount: float, direction: Vector3) -> void:
	var c: Character = avatars.get(id)
	if c != null and c.health.is_alive() and amount > 0.0:
		c.health.set(health_property, maxf(c.health.get(health_property), amount + 1.0))
		c.health.apply(amount, direction)


@rpc("authority", "call_remote", "unreliable_ordered", 1)
func _snapshot(serial: int, heads: PackedInt32Array, bodies: PackedFloat32Array) -> void:
	var count := floori(heads.size() / float(HEAD))
	if not _joined or serial <= _serial or count > MAX_PLAYERS or bodies.size() != count * BODY:
		return
	for value in bodies:
		if not is_finite(value):
			return
	_serial = serial
	for row in count:
		var c: Character = avatars.get(heads[row * HEAD])
		if c == null:
			continue
		var flags := heads[row * HEAD + 1]
		var f := bodies.slice(row * BODY, (row + 1) * BODY)
		if c.health.is_alive() and f[11] > 0.0:
			c.health.set(health_property, f[11])
		c.stamina = f[12]
		c.exhausted = flags & 64 != 0
		c.bleeding = flags & 256 != 0
		c.limp = f[13]
		c.limp_side = f[14]
		c.pain = f[15]
		c._show_limp()
		if c == _hero:
			# 다음 스냅숏이 늦더라도 로컬 타이머가 먼저 풀리지 않아야 한다.
			# 별도로 요청한 로컬 전투 시간은 이 플래그로 지우지 않는다.
			_reported_fighter = heads[row * HEAD] if flags & 128 != 0 else 0
			_reconcile(heads[row * HEAD + 2], Vector3(f[3], f[4], f[5]))
		elif _tracks.has(heads[row * HEAD]):
			if _tracks[heads[row * HEAD]].is_empty():
				c.landing_number = (flags >> 10) & 255
			_tracks[heads[row * HEAD]].append({"time": serial / SNAPSHOT_HZ, "at": Vector3(f[0], f[1], f[2]),
				"velocity": Vector3(f[6], f[7], f[8]), "yaw": f[9], "height": f[10], "flags": flags})


@rpc("authority", "call_remote", "unreliable_ordered", 2)
func _world_fast(bytes: PackedByteArray) -> void:
	_read_world(bytes, FAST_BYTES)


@rpc("authority", "call_remote", "unreliable_ordered", 4)
func _room_fast(bytes: PackedByteArray) -> void:
	_read_world(bytes, FAST_BYTES)


@rpc("authority", "call_remote", "unreliable_ordered", 5)
func _car_fast(bytes: PackedByteArray) -> void:
	_read_world(bytes, FAST_BYTES)


@rpc("authority", "call_remote", "reliable", 3)
func _world_full(bytes: PackedByteArray) -> void:
	_read_world(bytes, FULL_BYTES)


func _read_world(bytes: PackedByteArray, limit: int) -> void:
	if not _joined or bytes.size() > limit:
		return
	var state: Variant = bytes_to_var(bytes) # 객체는 풀지 않는다
	if state is Dictionary and _is_plain(state):
		world_received.emit(state)


## 숫자, 글자, 좌표와 그 묶음만 통과시킨다. 객체, 노드 경로, 함수는 보내지도 받지도 않는다
static func _is_plain(value: Variant, depth := 0) -> bool:
	if depth > 12: # 사전 한 겹이 두 단계를 쓴다
		return false
	if value is Array:
		return value.all(func(item: Variant) -> bool: return _is_plain(item, depth + 1))
	if value is Dictionary:
		return _is_plain(value.keys(), depth + 1) and _is_plain(value.values(), depth + 1)
	return typeof(value) in PLAIN
