extends "res://src/neighborhood/shop_fixtures.gd"

# 한결청과: 정전 뒤 문만 열린 채 남겨진 청과점의 진열물.
# _box, _disc, _fruit에 넘기는 위치는 도형의 중심이고, 아래 도우미의 base_at은 상자 바닥의 한가운데다.
# 충돌은 묶음마다 맨 아래 받침 하나(solid)만 맡고, 나머지는 모두 장식이다.
# 메시 예산 90개 중 88개 사용: 뒷벽 43 + 왼쪽 매대 32 + 옆 저울 13.

const PRODUCE_SHADE := "2a1d15"
const PRODUCE_WOOD_DARK := "553a27"
const PRODUCE_WOOD_STEP := "664529"
const PRODUCE_WOOD_MID := "9a6b3f"
const PRODUCE_WOOD_WARM := "b98750"
const PRODUCE_WOOD_PALE := "e0b97f"
const PRODUCE_CITRUS: Array[String] = ["f58a1f", "ffa63a", "e0701a"]
const PRODUCE_APPLES: Array[String] = ["cf3a2e", "a92a26"]


func furnish() -> void:
	_produce_rear_run()
	_produce_island()
	_produce_floor_scale()


## 뒷벽 진열대 x[-4.1, 1.3] z[-3.50, -2.35].
## 왼쪽은 높은 단, 가운데는 낮은 단, 오른쪽 끝은 상자 더미라 윤곽이 들쭉날쭉하다.
func _produce_rear_run() -> void:
	# 받침, 앞으로 조금 내민 상판, 높은 단, 낮은 단.
	_box(Vector3(-1.40, 0.20, -2.94), Vector3(5.26, 0.40, 1.06), PRODUCE_WOOD_DARK, true)
	_box(Vector3(-1.40, 0.42, -2.925), Vector3(5.34, 0.05, 1.12), "7a5635")
	_box(Vector3(-2.87, 0.635, -3.22), Vector3(2.30, 0.41, 0.50), PRODUCE_WOOD_STEP)
	_box(Vector3(-0.83, 0.545, -3.24), Vector3(1.78, 0.23, 0.46), PRODUCE_WOOD_STEP)

	# 빛바랜 청록 등판이 주황 과일을 띄워 주고, 윗살에는 양파망 두 개가 걸려 있다.
	_box(Vector3(-2.87, 1.26, -3.46), Vector3(2.28, 0.86, 0.05), "46635f")
	_box(Vector3(-2.87, 1.70, -3.45), Vector3(2.36, 0.05, 0.08), PRODUCE_WOOD_PALE)
	_box(Vector3(-2.98, 1.61, -3.37), Vector3(0.05, 0.15, 0.10), "8e2f22")
	_fruit(Vector3(-2.98, 1.44, -3.30), 0.12, "c64a30")
	_box(Vector3(-2.70, 1.58, -3.37), Vector3(0.05, 0.21, 0.10), "7a2c3c")
	_fruit(Vector3(-2.70, 1.385, -3.31), 0.10, "a9415a")

	# 높은 단: 수북한 감귤 상자와 두 통만 남은 양배추 상자.
	var citrus_at := Vector3(-3.44, 0.84, -3.17)
	var citrus_lean := Vector3(0.0, -3.0, 0.0)
	_produce_crate(citrus_at, Vector3(0.90, 0.24, 0.46), PRODUCE_WOOD_WARM, citrus_lean)
	_produce_pile(
		citrus_at,
		citrus_lean,
		[
			Vector3(-0.26, 0.27, 0.05),
			Vector3(0.0, 0.26, 0.08),
			Vector3(0.27, 0.27, 0.04),
			Vector3(-0.12, 0.30, -0.11),
			Vector3(0.15, 0.31, -0.10),
		],
		0.125,
		PRODUCE_CITRUS
	)
	_produce_crate(Vector3(-2.33, 0.84, -3.17), Vector3(0.96, 0.22, 0.46), PRODUCE_WOOD_MID, Vector3(0.0, 2.5, 0.0))
	_produce_cabbage(Vector3(-2.57, 1.11, -3.16), 0.175)
	_produce_cabbage(Vector3(-2.19, 1.10, -3.18), 0.16)

	# 낮은 단: 텅 빈 선반에 홀로 켜진 작은 건전지 등.
	_box(Vector3(-1.28, 0.755, -3.22), Vector3(0.12, 0.19, 0.12), "ffc766", false, true)
	_disc(Vector3(-1.28, 0.87, -3.22), 0.095, 0.05, "39423f", false)

	# 오른쪽 끝: 엎은 상자 둘을 어긋나게 쌓고, 빈 상자 하나를 벽 쪽으로 기대 세웠다.
	_produce_crate(
		Vector3(0.70, 0.445, -3.06),
		Vector3(1.00, 0.34, 0.66),
		PRODUCE_WOOD_MID,
		Vector3(0.0, -3.0, 0.0),
		PRODUCE_WOOD_PALE,
		false
	)
	_produce_crate(
		Vector3(0.77, 0.785, -3.10),
		Vector3(0.88, 0.30, 0.56),
		PRODUCE_WOOD_WARM,
		Vector3(0.0, 6.0, 0.0),
		PRODUCE_WOOD_PALE,
		false
	)
	_produce_crate(
		Vector3(0.70, 1.28, -3.30), Vector3(0.76, 0.20, 0.42), PRODUCE_WOOD_MID, Vector3(68.0, 9.0, 0.0), ""
	)

	# 앞줄: 사과 두 알만 남은 상자, 포개 둔 대파 두 단, 텅 빈 상자.
	# 앞으로 숙인 상자는 앞모서리가 상판(y 0.445)에 닿도록 base_at을 그만큼 들어 올렸다.
	var apple_at := Vector3(-3.22, 0.505, -2.70)
	var apple_lean := Vector3(15.0, 5.0, 0.0)
	_produce_crate(apple_at, Vector3(0.98, 0.22, 0.46), PRODUCE_WOOD_WARM, apple_lean, "")
	_produce_pile(
		apple_at,
		apple_lean,
		[
			Vector3(-0.29, 0.26, 0.07),
			Vector3(0.13, 0.25, -0.05),
		],
		0.105,
		PRODUCE_APPLES
	)

	var lower_leek := Vector3(-2.04, 0.50, -2.60)
	var lower_lean := Vector3(0.0, 5.0, 0.0)
	_produce_part(lower_leek, Vector3(-0.36, 0.0, 0.0), Vector3(0.30, 0.11, 0.16), "eef0dc", lower_lean)
	_produce_part(lower_leek, Vector3(0.10, 0.0, 0.0), Vector3(0.64, 0.10, 0.22), "3f8240", lower_lean)
	var upper_leek := Vector3(-1.98, 0.605, -2.70)
	var upper_lean := Vector3(0.0, -9.0, 0.0)
	_produce_part(upper_leek, Vector3(-0.34, 0.0, 0.0), Vector3(0.28, 0.10, 0.15), "e3e7cb", upper_lean)
	_produce_part(upper_leek, Vector3(0.10, 0.0, 0.0), Vector3(0.62, 0.09, 0.20), "5c9f48", upper_lean)

	_produce_crate(Vector3(-0.60, 0.493, -2.725), Vector3(0.90, 0.24, 0.46), "a89878", Vector3(12.0, -7.0, 0.0), "")


## 왼쪽 매대 x[-3.85, -1.25] z[-1.12, 0.36].
## 뒤쪽 시야를 가리지 않도록 모든 물건을 높이 1.03 아래에 둔다.
func _produce_island() -> void:
	# 인조잔디를 깐 낮은 평상. 앞턱의 밝은 살이 깎아 낸 모서리처럼 보인다.
	_box(Vector3(-2.55, 0.23, -0.38), Vector3(2.46, 0.46, 1.34), PRODUCE_WOOD_DARK, true)
	_box(Vector3(-2.55, 0.485, -0.38), Vector3(2.56, 0.05, 1.44), "3f6b49")
	_box(Vector3(-2.55, 0.435, 0.325), Vector3(2.57, 0.08, 0.05), PRODUCE_WOOD_PALE)

	# 뒷줄: 감귤 상자와 한쪽이 빈 양배추 상자를 서로 다른 각도로 틀어 놓았다.
	var citrus_at := Vector3(-3.33, 0.51, -0.72)
	var citrus_lean := Vector3(0.0, 6.0, 0.0)
	_produce_crate(citrus_at, Vector3(0.80, 0.22, 0.50), PRODUCE_WOOD_WARM, citrus_lean)
	_produce_pile(
		citrus_at,
		citrus_lean,
		[
			Vector3(-0.24, 0.26, 0.08),
			Vector3(0.02, 0.25, 0.10),
			Vector3(0.26, 0.26, 0.05),
			Vector3(-0.10, 0.29, -0.11),
			Vector3(0.16, 0.28, -0.10),
		],
		0.12,
		PRODUCE_CITRUS
	)
	_produce_crate(
		Vector3(-2.00, 0.51, -0.70), Vector3(0.90, 0.20, 0.54), PRODUCE_WOOD_MID, Vector3(0.0, -5.0, 0.0)
	)
	_produce_cabbage(Vector3(-2.25, 0.78, -0.71), 0.19)
	_produce_cabbage(Vector3(-1.90, 0.77, -0.73), 0.175)

	# 앞줄 왼쪽: 파란 소쿠리에 작은 감귤을 탑처럼 쌓았다.
	_disc(Vector3(-3.28, 0.545, 0.03), 0.23, 0.07, "3a78a8", false)
	_produce_pile(
		Vector3(-3.28, 0.58, 0.03),
		Vector3.ZERO,
		[
			Vector3(-0.09, 0.06, -0.05),
			Vector3(0.09, 0.06, -0.05),
			Vector3(0.0, 0.06, 0.10),
			Vector3(0.0, 0.18, 0.0),
		],
		0.088,
		PRODUCE_CITRUS
	)

	# 앞줄 오른쪽: 오른쪽 모서리 밑에 사과가 끼어 기운 상자. 남은 사과는 낮은 구석으로 몰렸다.
	var spill_at := Vector3(-1.78, 0.625, 0.0)
	var spill_lean := Vector3(8.0, -10.0, 13.0)
	_produce_open_crate(spill_at, Vector3(0.74, 0.22, 0.46), spill_lean)
	_produce_pile(
		spill_at,
		spill_lean,
		[
			Vector3(-0.23, 0.13, 0.09),
			Vector3(-0.03, 0.125, 0.06),
		],
		0.10,
		PRODUCE_APPLES
	)
	_fruit(Vector3(-1.43, 0.60, 0.19), 0.09, "cf3a2e")
	# 매대 한가운데로 굴러 나온 한 알.
	_fruit(Vector3(-2.62, 0.605, 0.10), 0.095, "a92a26")


## 옆자리 x[3.52, 4.12] z[-1.4, 0.28]. 양배추를 올려 둔 채 멈춰 버린 녹슨 바닥 저울.
func _produce_floor_scale() -> void:
	# 무쇠 받침, 녹이 번진 발판 테두리, 닳아서 드러난 철판, 기둥.
	_box(Vector3(3.82, 0.11, -0.53), Vector3(0.56, 0.22, 1.54), "5f3524", true)
	_box(Vector3(3.82, 0.24, -0.28), Vector3(0.52, 0.06, 0.98), "b0623a")
	_box(Vector3(3.82, 0.273, -0.28), Vector3(0.42, 0.02, 0.86), "7d6f62")
	_box(Vector3(3.82, 0.44, -1.12), Vector3(0.15, 0.50, 0.13), "7a4329")

	# 눈금판을 뒤로 젖혀, 내려다보는 카메라에도 둥근 판과 붉은 바늘이 또렷이 보이게 한다.
	var hub := Vector3(3.82, 0.80, -1.07)
	var dial_tilt := -32.0
	var face_at := hub + _produce_turn(Vector3(dial_tilt, 0.0, 0.0)) * Vector3(0.0, 0.0, 0.065)
	_disc(hub, 0.23, 0.12, "9b5431").rotate_x(deg_to_rad(dial_tilt))
	_disc(face_at, 0.19, 0.025, "eadfc4").rotate_x(deg_to_rad(dial_tilt))
	_produce_part(
		hub, Vector3(0.0, 0.07, 0.085), Vector3(0.03, 0.16, 0.015), "c7362a", Vector3(dial_tilt, 0.0, -39.0)
	)

	# 보조 전지로 버티는 작은 경고등.
	_box(Vector3(3.82, 0.37, -1.045), Vector3(0.06, 0.04, 0.03), "ff7a3c", false, true)

	# 무게를 재다 만 상자와 양배추 한 통.
	_produce_crate(
		Vector3(3.80, 0.283, -0.33), Vector3(0.42, 0.22, 0.48), PRODUCE_WOOD_WARM, Vector3(0.0, 7.0, 0.0)
	)
	_produce_cabbage(Vector3(3.81, 0.553, -0.33), 0.17)


## 나무 상자 하나(최대 3조각): 몸통, 어두운 속, 밝은 앞살.
## 앞면이 거의 안 보이게 기운 상자는 trim을 비우고, 엎은 상자는 hollow를 꺼서 조각을 아낀다.
func _produce_crate(
	base_at: Vector3, span: Vector3, wood: String, lean: Vector3, trim := PRODUCE_WOOD_PALE, hollow := true
) -> void:
	_produce_part(base_at, Vector3(0.0, span.y * 0.5, 0.0), span, wood, lean)
	if hollow:
		# 윗면보다 살짝 뜬 그늘판이 테두리만 남겨, 속이 파인 상자처럼 보이게 한다.
		_produce_part(
			base_at, Vector3(0.0, span.y, 0.0), Vector3(span.x - 0.10, 0.016, span.z - 0.10), PRODUCE_SHADE, lean
		)
	if not trim.is_empty():
		_produce_part(
			base_at,
			Vector3(0.0, span.y * 0.64, span.z * 0.5),
			Vector3(span.x + 0.02, span.y * 0.36, 0.03),
			trim,
			lean
		)


## 속이 실제로 파인 상자(5조각). 앞판을 낮춰 안에 남은 과일이 보이게 한다.
func _produce_open_crate(base_at: Vector3, span: Vector3, lean: Vector3) -> void:
	var board := 0.035
	var side_x := (span.x - board) * 0.5
	var edge_z := (span.z - board) * 0.5
	var front_height := span.y * 0.7
	_produce_part(
		base_at, Vector3(0.0, 0.015, 0.0), Vector3(span.x - 0.04, 0.03, span.z - 0.04), PRODUCE_WOOD_DARK, lean
	)
	_produce_part(
		base_at, Vector3(0.0, span.y * 0.5, -edge_z), Vector3(span.x, span.y, board), PRODUCE_WOOD_MID, lean
	)
	_produce_part(
		base_at,
		Vector3(0.0, front_height * 0.5, edge_z),
		Vector3(span.x, front_height, board),
		PRODUCE_WOOD_PALE,
		lean
	)
	# 옆판은 앞뒤 판 사이에 끼워 모서리 면이 겹쳐 깜빡이지 않게 한다.
	for side: float in [-side_x, side_x]:
		_produce_part(
			base_at,
			Vector3(side, span.y * 0.5, 0.0),
			Vector3(board, span.y, span.z - board * 2.0),
			PRODUCE_WOOD_WARM,
			lean
		)


## 과일 더미. spots는 base_at 기준 좌표이며 상자와 같은 기울기를 따른다.
## 크기와 색을 조금씩 돌려 같은 공이 반복돼 보이지 않게 한다.
func _produce_pile(
	base_at: Vector3, lean: Vector3, spots: Array[Vector3], girth: float, tones: Array[String]
) -> void:
	var turn := _produce_turn(lean)
	for i: int in spots.size():
		var radius := girth * (1.0 - 0.07 * float(i % 3))
		_fruit(base_at + turn * spots[i], radius, tones[i % tones.size()])


## 양배추 한 통(2조각). 밝은 속잎을 카메라 쪽으로 밀어 짙은 겉잎이 테두리로 남게 한다.
func _produce_cabbage(at: Vector3, girth: float) -> void:
	_fruit(at, girth, "4c8a3a")
	_fruit(at + Vector3(0.0, girth * 0.29, girth * 0.24), girth * 0.82, "a6d46c")


## 기울어진 묶음의 조각 하나. base_at과 lean이 같은 조각끼리는 한 덩어리로 기운다.
## lean은 도 단위다: X는 앞으로 숙임, Y는 좌우로 틀어짐, Z는 옆으로 기욺.
func _produce_part(base_at: Vector3, shift: Vector3, span: Vector3, hex: String, lean: Vector3) -> void:
	var part := _box(base_at + _produce_turn(lean) * shift, span, hex)
	part.rotation_degrees = lean


## Node3D의 기본 회전 순서(YXZ)와 같은 기준으로 도 단위 기울기를 Basis로 바꾼다.
func _produce_turn(lean: Vector3) -> Basis:
	return Basis.from_euler(lean * (PI / 180.0))
