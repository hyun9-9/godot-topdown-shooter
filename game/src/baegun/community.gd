extends RefCounted
## 백운시의 세력과 가족. 규칙과 비용은 campaign.gd와 kin.gd를 그대로 쓰고, 여기서는 기존 권역을 전도의 거점에 잇는다.
## 방장만 진행한다. 위치는 모두 전도와 같은 백운시 로컬 m다. setup()을 가장 먼저 부른다.

const Campaign := preload("res://src/neighborhood/campaign.gd")
const Kin := preload("res://src/neighborhood/kin.gd")
const SAVE_VERSION := 1
const PERIOD := 180.0
const BOUNDS := Rect2(0, 0, 20000, 20000)
## 거점 순서로 적은 권역 번호. 권역 효과와 첫 세력의 본거지가 거점의 용도에 맞도록 짝지었다.
## 군부대 셋 중 솔내 경비대는 103동(1.3 km), 북원 주둔지는 북원역(0.5 km)에 묶고, 외딴 동천 보급기지만 따로 한 권역을 맡는다.
const AREAS: Array[int] = [
	0,  # 청솔아파트 103동 · 동원
	4,  # 백운시청 · 구청의 본거지
	11,  # 중앙치안센터 · 치안
	7,  # 북부도매시장 · 시장 수입
	16,  # 서부물류단지 · 물류 수입
	9,  # 백운대 의료원 · 응급 치료
	8,  # 자원회수시설 · 철물 보강
	6,  # 북원역 · 구역과 외부 방어
	15,  # 하진선 정비창 · 기동력
	12,  # 나루리 회관 · 주택단지 동원
	13,  # 강남종합병원 · 약재
	14,  # 동부소방서 · 피복
	2,  # 들녘 자재센터 · 식량
	1,  # 강변버스터미널 · 상인회의 본거지
	5,  # 백운종합운동장 · 불만 진정
	10,  # 남부농수산시장 · 식당가 수입
	0,  # 솔내 경비대
	6,  # 북원 주둔지
	3,  # 동천 보급기지 · 방위대의 본거지
]
var campaign := Campaign.new()
var kin := Kin.new()
## 전도의 거점 행 [이름, x, z, 설명, 용도]. 고정 자료라 저장하지 않는다.
var sites: Array = []
## 세계가 진행된 시간(초).
var clock: float = 0.0
## 새 가족의 생사와 첫 상태를 정한다.
@warning_ignore("shadowed_global_identifier")
var seed: int = 0


func setup(rows: Array, world_seed: int) -> void:
	assert(rows.size() == AREAS.size())
	sites = rows
	seed = world_seed


## 새 인물의 가족은 선택한 출발 권역에 생긴다. 이미 가족이 있으면 그대로 두므로 재접속 때 불러도 된다.
func arrive(owner: int, origin: int, entry:=0) -> void:
	campaign.register(owner, origin)
	kin.arrive(owner, AREAS[clampi(entry,0,15)], seed)


## 조직은 남은 주민이 잇고, 가족은 NPC로 남는다. 다음 arrive()가 같은 번호에 새 가족을 만든다.
func death(owner: int) -> void:
	kin.orphan(owner)
	campaign.death(owner)


## 시계가 180초의 배수를 넘을 때마다 세력과 가족이 한 번씩 스스로 움직인다.
func tick(delta: float) -> void:
	kin.tick(delta)
	var turn := floori(clock / PERIOD)
	clock += delta
	while turn < floori(clock / PERIOD):
		turn += 1
		campaign.wave()
		kin.advance(campaign.waves, campaign.zones, campaign.players)


## 가장 가까운 거점의 권역. 백운시 밖이면 -1이다.
func zone(pos: Vector2) -> int:
	var spot := _nearest(pos)
	return AREAS[spot] if spot >= 0 else -1


## 권역을 대표하는 거점. 군부대를 묶은 권역은 원래 거점을 돌려준다. 없는 권역이면 -1이다.
func site(zone_id: int) -> int:
	return AREAS.find(zone_id)


func flags() -> Array:
	var owners := campaign.flags()
	var markers := []
	for area in AREAS:
		markers.append(owners[area])
	return markers


func report(owner: int, pos: Vector2) -> String:
	var spot := _nearest(pos)
	var area := zone(pos)
	var text := _localize(campaign.report(owner, area))
	if text.is_empty() or spot == site(area):
		return text
	return "%s · 관할 %s" % [sites[spot][0], text]


## campaign.choices()는 번호를 검사하지 않으므로 여기서 거른다.
func choices(owner: int, pos: Vector2) -> Dictionary:
	var area := zone(pos)
	if owner < 1 or owner > Campaign.PLAYERS or area < 0:
		return {}
	return campaign.choices(owner, area)


## 비용은 성공했을 때만 life에서 빠진다. 권한과 조건은 campaign.gd가 판정한다.
func act(owner: int, pos: Vector2, op: String, life: Dictionary) -> String:
	return _localize(campaign.command(owner, op, zone(pos), life))


func snapshot() -> Dictionary:
	return {
		"version": SAVE_VERSION, "seed": seed, "clock": clock,
		"campaign": campaign.snapshot(), "kin": kin.records.duplicate(true),
	}


## 잘못된 값이면 false를 돌려주고 아무것도 바꾸지 않는다. campaign과 kin 객체는 바꾸지 않고 내용만 채운다.
## 빈 사전도 거부한다. 이 기록이 없던 저장본은 setup()과 arrive()로 시작한다.
func restore(data: Dictionary) -> bool:
	if not data.get("version") is int or data.version != SAVE_VERSION or not data.get("seed") is int:
		return false
	# NaN과 무한대도 범위 비교에서 걸러진다.
	if not data.get("clock") is float or not (data.clock >= 0.0 and data.clock <= Campaign.LIMIT):
		return false
	# campaign.restore({})는 새 판을 만들므로 빈 사전은 손상된 기록으로 본다.
	var war: Variant = data.get("campaign")
	if not war is Dictionary or war.is_empty():
		return false
	if not Campaign.new().restore(war) or not Kin.new().restore(data.get("kin")):
		return false
	campaign.restore(war)
	kin.restore(data.kin)
	clock = data.clock
	seed = data.seed
	return true


func _nearest(pos: Vector2) -> int:
	var best := -1
	var reach := INF
	if BOUNDS.has_point(pos):
		for index in sites.size():
			var gap := pos.distance_squared_to(Vector2(sites[index][1], sites[index][2]))
			if gap < reach:
				reach = gap
				best = index
	return best


## campaign.gd의 권역 이름을 거점 이름으로 바꾼다. 새 이름에 든 "103동"이 다시 바뀌지 않게 번호 칸을 거친다.
func _localize(text: String) -> String:
	var names := []
	for area in Campaign.ZONES.size():
		text = text.replace(Campaign.ZONES[area].name, "{%d}" % area)
		names.append(sites[site(area)][0])
	return text.format(names)
