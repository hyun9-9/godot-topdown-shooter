extends RefCounted
## 백운시 20km 도로망 길찾기. BW01 그래프를 읽어 AStar2D로 최단 경로를 구한다.
## 좌표는 미터 단위이며 x는 동쪽, y는 남쪽으로 커진다.

const MAGIC: int = 0x31305742  # "BW01"을 리틀 엔디언 u32로 읽은 값
const HEADER_SIZE: int = 12  # 매직 + 정점 수 + 간선 수
const RECORD_SIZE: int = 8  # 정점(f32 2개)과 간선(u32 2개) 모두 8바이트
const COORD_LIMIT: float = 20000.0
const MAX_START_DISTANCE: float = 750.0

var _graph: AStar2D = AStar2D.new()


## 검증하며 그래프를 읽는다. 손상된 데이터면 false를 반환하고 기존 그래프를 유지한다.
func load_graph(bytes: PackedByteArray) -> bool:
	if bytes.size() < HEADER_SIZE or bytes.decode_u32(0) != MAGIC:
		return false
	var vertex_count: int = bytes.decode_u32(4)
	var edge_count: int = bytes.decode_u32(8)
	# int는 64비트라 개수가 손상되어 있어도 곱셈이 넘치지 않는다.
	var edge_start: int = HEADER_SIZE + vertex_count * RECORD_SIZE
	var expected_size: int = edge_start + edge_count * RECORD_SIZE
	if vertex_count == 0 or edge_count == 0 or bytes.size() != expected_size:
		return false

	var graph: AStar2D = AStar2D.new()
	graph.reserve_space(vertex_count)
	for i: int in vertex_count:
		var offset: int = HEADER_SIZE + i * RECORD_SIZE
		var point: Vector2 = Vector2(bytes.decode_float(offset), bytes.decode_float(offset + 4))
		if not point.is_finite() or minf(point.x,point.y) < 0 or maxf(point.x,point.y) > COORD_LIMIT:
			return false
		graph.add_point(i, point)

	for i: int in edge_count:
		var offset: int = edge_start + i * RECORD_SIZE
		var a: int = bytes.decode_u32(offset)
		var b: int = bytes.decode_u32(offset + 4)
		if a >= vertex_count or b >= vertex_count:
			return false
		# 자기 자신을 잇는 간선은 경로에 영향이 없고 AStar2D가 오류를 내므로 건너뛴다.
		if a != b:
			graph.connect_points(a, b)

	_graph = graph
	return true


## 출발지와 목적지의 최근접 정점 사이 최단 경로를 도로 정점 좌표로 순서대로 반환한다.
## 도로가 출발지에서 750m 넘게 떨어졌거나 경로가 없으면 빈 배열이다.
## 두 최근접 정점이 같으면 점 1개만 반환한다. 목적지와 도로 사이 거리는 제한하지 않는다.
func path(start: Vector2, finish: Vector2) -> PackedVector2Array:
	if _graph.get_point_count() == 0 or not start.is_finite() or not finish.is_finite():
		return PackedVector2Array()
	# 정점이 아닌 도로 선분까지 재야 긴 직선 구간 한가운데서도 길을 찾는다.
	var road_point: Vector2 = _graph.get_closest_position_in_segment(start)
	if road_point.distance_to(start) > MAX_START_DISTANCE:
		return PackedVector2Array()
	# AStar2D의 기본 비용과 추정치가 모두 유클리드 거리라 그대로 사용한다.
	var from_id: int = _graph.get_closest_point(start)
	var to_id: int = _graph.get_closest_point(finish)
	return _graph.get_point_path(from_id, to_id)
