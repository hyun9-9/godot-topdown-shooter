extends "res://src/neighborhood/shop_fixtures.gd"

# 동네세탁: 정전으로 세탁이 도중에 멈춘 채 비워진 가게의 소품.
# 뒷벽 기계 열, 왼쪽 작업대, 오른쪽 다림질대 세 무리이고 충돌 상자는 무리마다 하나다.
# 메시 88개(뒷벽 53, 작업대 23, 다림질대 12) / 예산 90개.

# 법랑, 금속, 유리
const LAUNDRY_TEAL := "2E9C99"
const LAUNDRY_TEAL_LIGHT := "63C2BA"
const LAUNDRY_TEAL_DARK := "1C5559"
const LAUNDRY_CREAM := "EFE6D0"
const LAUNDRY_CHROME := "D6E0E2"
const LAUNDRY_STEEL := "8A9DA1"
const LAUNDRY_GLASS := "17333E"
const LAUNDRY_GLINT := "BDE8EE"
const LAUNDRY_CORAL := "E9765B"
const LAUNDRY_LAMP_OFF := "8A5148"
# 파스텔 수건
const LAUNDRY_PINK := "F3B6C2"
const LAUNDRY_MINT := "B8E4CF"
const LAUNDRY_BUTTER := "F8E3A4"
const LAUNDRY_SKY := "AFD4F0"
const LAUNDRY_LILAC := "CFC0EC"
const LAUNDRY_PEACH := "F8C7A6"
# 갠 수건 한 장의 두께
const LAUNDRY_FOLD := 0.07


func furnish() -> void:
	_laundry_washer_row()
	_laundry_dryer_tower()
	_laundry_folding_island()
	_laundry_ironing_station()


# 뒷벽: 청록 법랑 드럼세탁기 네 대.
func _laundry_washer_row() -> void:
	# 건조기 탑까지 아우르는 충돌용 몸통. 기계보다 조금 작아 틈새로만 검게 비친다.
	_laundry_block(Vector3(-1.40, 0.0, -3.045), Vector3(5.28, 1.08, 0.85), "13252A", true)
	# 앞으로 살짝 나온 콘크리트 받침턱
	_laundry_block(Vector3(-1.40, 0.0, -2.99), Vector3(5.34, 0.11, 0.98), "7F8886")

	# 같은 기종이라도 법랑의 빛바램과 표시등 상태는 조금씩 다르다.
	_laundry_washer(-3.54, LAUNDRY_TEAL, LAUNDRY_LAMP_OFF, false)
	_laundry_washer(-2.425, "2A9190", "FFB74A", true)
	_laundry_washer(-1.31, "34A49F", "FF6A55", true, true)
	_laundry_washer(-0.195, "2C9695", LAUNDRY_LAMP_OFF, false)

	# 둘째 기계: 돌다 멈춰 유리 안쪽 아래로 가라앉은 빨래
	_laundry_block(Vector3(-2.405, 0.34, -2.515), Vector3(0.36, 0.13, 0.03), "D79AA8").rotation.z = 0.12
	# 셋째 기계: 꺼내다 만 빨래가 드럼 입구에서 바닥까지 흘러내린다.
	_laundry_block(Vector3(-1.34, 0.33, -2.475), Vector3(0.36, 0.14, 0.15), LAUNDRY_PINK).rotation.z = 0.12
	_laundry_block(Vector3(-1.27, 0.11, -2.435), Vector3(0.27, 0.25, 0.05), LAUNDRY_SKY)
	_laundry_block(Vector3(-1.41, 0.0, -2.435), Vector3(0.46, 0.07, 0.11), LAUNDRY_BUTTER).rotation.y = 0.06

	# 윗판에 남은 물건: 첫째 위에는 수건, 넷째 위에는 액체세제 통과 가루세제 상자
	_laundry_towels(Vector3(-3.62, 1.19, -3.12), Vector2(0.50, 0.38), [LAUNDRY_LILAC, LAUNDRY_CREAM], 0.10)
	_laundry_block(Vector3(-0.44, 1.19, -3.14), Vector3(0.18, 0.24, 0.13), LAUNDRY_CORAL)
	_disc(Vector3(-0.44, 1.46, -3.14), 0.05, 0.07, LAUNDRY_CREAM, false)
	_laundry_block(Vector3(-0.08, 1.19, -3.20), Vector3(0.25, 0.31, 0.16), "F2C14E").rotation.y = 0.22


# 뒷벽 오른쪽 끝: 둥근 문 두 개를 쌓은 크림색 건조기 탑. 충돌은 세탁기 열의 몸통이 함께 맡는다.
func _laundry_dryer_tower() -> void:
	_laundry_block(Vector3(0.83, 0.10, -3.03), Vector3(0.86, 1.92, 0.86), "E4DAC3")
	_laundry_block(Vector3(0.83, 2.01, -3.04), Vector3(0.78, 0.06, 0.76), LAUNDRY_TEAL_LIGHT)
	# 두 문 사이의 조작부. 비상 전지로 버티는 표시등 하나만 켜져 있다.
	_laundry_block(Vector3(0.83, 0.97, -2.5925), Vector3(0.78, 0.17, 0.075), LAUNDRY_TEAL)
	_disc(Vector3(1.07, 1.055, -2.535), 0.055, 0.06, LAUNDRY_CREAM)
	_laundry_block(Vector3(0.61, 1.025, -2.545), Vector3(0.10, 0.06, 0.04), "8DFFD0", false, true)
	for y: float in [0.60, 1.52]:
		_laundry_porthole(Vector3(0.83, y, -2.60), 0.32, LAUNDRY_TEAL)


# 왼쪽: 빨래 개는 작업대. 가장 높은 바구니 빨래가 1.015라 높이 제한 1.03 안에 든다.
func _laundry_folding_island() -> void:
	_laundry_block(Vector3(-2.55, 0.0, -0.40), Vector3(2.44, 0.70, 1.30), "DCD1B8", true)
	# 짙은 걸레받이, 나무 상판, 한 단 밝은 안쪽 판으로 모서리를 살린다.
	_laundry_block(Vector3(-2.55, 0.0, -0.40), Vector3(2.50, 0.08, 1.36), LAUNDRY_TEAL_DARK)
	_laundry_block(Vector3(-2.55, 0.70, -0.39), Vector3(2.56, 0.065, 1.40), "9C6B3C")
	_laundry_block(Vector3(-2.55, 0.755, -0.39), Vector3(2.44, 0.03, 1.28), "C4935A")

	# 앞면 왼쪽의 반쯤 빈 선반 칸과 돌돌 만 수건 세 개
	_laundry_block(Vector3(-2.96, 0.14, 0.2425), Vector3(1.20, 0.42, 0.045), "2B3637")
	_disc(Vector3(-3.41, 0.24, 0.265), 0.10, 0.07, LAUNDRY_PEACH)
	_disc(Vector3(-3.20, 0.24, 0.265), 0.10, 0.07, LAUNDRY_SKY)
	_disc(Vector3(-3.305, 0.41, 0.265), 0.10, 0.07, LAUNDRY_PINK)

	# 뒷줄은 바구니와 높은 더미, 앞줄은 낮은 더미와 걸친 수건. 앞줄 가운데는 개던 자리로 비워 둔다.
	_laundry_basket(
		Vector3(-3.30, 0.785, -0.66), Vector2(0.64, 0.48), "23797C", "5FC4BC", LAUNDRY_BUTTER, LAUNDRY_PINK, 0.08
	)
	_laundry_basket(
		Vector3(-1.74, 0.785, -0.64), Vector2(0.56, 0.44), "C95F4A", "F5A48E", LAUNDRY_CREAM, LAUNDRY_SKY, -0.14
	)
	_laundry_towels(
		Vector3(-2.50, 0.785, -0.68), Vector2(0.48, 0.36), [LAUNDRY_PINK, LAUNDRY_BUTTER, LAUNDRY_SKY], 0.02
	)
	_laundry_towels(Vector3(-3.20, 0.785, -0.05), Vector2(0.50, 0.36), [LAUNDRY_MINT, LAUNDRY_PEACH], -0.10)
	# 앞모서리에 걸친 수건: 윗면과 늘어진 자락
	_laundry_block(Vector3(-2.02, 0.785, 0.1275), Vector3(0.48, 0.03, 0.375), LAUNDRY_LILAC)
	_laundry_block(Vector3(-2.01, 0.55, 0.325), Vector3(0.46, 0.262, 0.04), LAUNDRY_LILAC)


# 오른쪽: 둥근 코가 앞을 향한 작은 다림질대.
func _laundry_ironing_station() -> void:
	_laundry_block(Vector3(3.82, 0.0, -0.61), Vector3(0.42, 0.68, 1.38), "2A7375", true)
	# 금속 테 위에 조금 작은 패드를 얹고, 앞끝은 눕힌 원판으로 둥글린다.
	_laundry_block(Vector3(3.82, 0.68, -0.69), Vector3(0.54, 0.045, 1.36), LAUNDRY_STEEL)
	_disc(Vector3(3.82, 0.70, -0.01), 0.27, 0.045, LAUNDRY_STEEL, false)
	_laundry_block(Vector3(3.82, 0.72, -0.69), Vector3(0.47, 0.05, 1.32), LAUNDRY_CREAM)
	_disc(Vector3(3.82, 0.7425, -0.03), 0.235, 0.05, LAUNDRY_CREAM, false)
	# 다리다 만 천과 뒤쪽에 개어 둔 빨래
	_laundry_block(Vector3(3.82, 0.765, -0.66), Vector3(0.55, 0.025, 0.44), LAUNDRY_SKY).rotation.y = 0.04
	_laundry_towels(Vector3(3.82, 0.77, -1.13), Vector2(0.36, 0.28), [LAUNDRY_PINK, LAUNDRY_MINT], 0.06)
	# 눕혀 둔 채 떠난 다리미: 열판, 45도 돌려 만든 뾰족한 앞코, 몸통, 손잡이
	var seat := Vector3(3.82, 0.77, -0.20)
	_laundry_turned(seat, Vector3(0.0, 0.0, 0.03), Vector3(0.17, 0.025, 0.22), LAUNDRY_STEEL, 0.45)
	_laundry_turned(seat, Vector3(0.0, 0.0, -0.08), Vector3(0.12, 0.024, 0.12), LAUNDRY_STEEL, 0.45, PI / 4.0)
	_laundry_turned(seat, Vector3(0.0, 0.025, 0.035), Vector3(0.13, 0.07, 0.19), LAUNDRY_CORAL, 0.45)
	_laundry_turned(seat, Vector3(0.0, 0.095, 0.035), Vector3(0.045, 0.045, 0.17), "2A3236", 0.45)


# 드럼세탁기 한 대. 작고 밝은 윗판과 앞모서리의 크림색 조작부로 모서리가 깎인 듯 보이게 한다.
func _laundry_washer(x: float, enamel: String, lamp: String, lamp_on: bool, door_open := false) -> void:
	_laundry_block(Vector3(x, 0.10, -3.03), Vector3(1.06, 1.04, 0.86), enamel)
	_laundry_block(Vector3(x, 1.13, -3.085), Vector3(0.98, 0.06, 0.69), LAUNDRY_TEAL_LIGHT)
	_laundry_block(Vector3(x, 0.93, -2.6425), Vector3(1.02, 0.25, 0.155), LAUNDRY_CREAM)
	_disc(Vector3(x + 0.33, 1.05, -2.545), 0.08, 0.07, LAUNDRY_TEAL_DARK)
	_laundry_block(Vector3(x + 0.11, 1.015, -2.555), Vector3(0.09, 0.07, 0.04), lamp, false, lamp_on)
	_laundry_porthole(Vector3(x, 0.52, -2.60), 0.365, LAUNDRY_CHROME, door_open)


# 둥근 문. face는 기계 앞면 위의 문 중심이며 테, 유리, 반사광을 한 겹씩 앞으로 겹친다.
# 열린 문은 반사광 없이 새까만 드럼 입구만 남긴다.
func _laundry_porthole(face: Vector3, radius: float, rim: String, door_open := false) -> void:
	_disc(face + Vector3(0.0, 0.0, 0.025), radius, 0.09, rim)
	_disc(face + Vector3(0.0, 0.0, 0.055), radius * 0.78, 0.07, "0B1519" if door_open else LAUNDRY_GLASS)
	if not door_open:
		_disc(face + Vector3(-radius * 0.28, radius * 0.28, 0.085), radius * 0.21, 0.04, LAUNDRY_GLINT)


# 빨래 바구니: 몸통, 두툼한 테, 넘칠 듯 담긴 빨래, 그 위에 비뚤게 던져 둔 한 장.
func _laundry_basket(
	foot: Vector3, plan: Vector2, shell: String, lip: String, wash: String, tossed: String, turn: float
) -> void:
	_laundry_turned(foot, Vector3.ZERO, Vector3(plan.x, 0.15, plan.y), shell, turn)
	_laundry_turned(foot, Vector3(0.0, 0.13, 0.0), Vector3(plan.x + 0.06, 0.04, plan.y + 0.06), lip, turn)
	_laundry_turned(foot, Vector3(0.0, 0.145, 0.0), Vector3(plan.x - 0.05, 0.055, plan.y - 0.05), wash, turn)
	_laundry_turned(foot, Vector3(0.09, 0.19, -0.04), Vector3(plan.x * 0.45, 0.04, plan.y * 0.5), tossed, turn, 0.4)


# 갠 수건 더미. 위로 갈수록 조금 작고, 장마다 번갈아 틀어져 손으로 쌓은 듯 보인다.
func _laundry_towels(foot: Vector3, plan: Vector2, hexes: Array[String], turn: float) -> void:
	for i: int in hexes.size():
		var trim := 0.025 * i
		var skew := 0.05 if i % 2 == 0 else -0.06
		_laundry_turned(
			foot,
			Vector3(0.0, LAUNDRY_FOLD * i, 0.0),
			Vector3(plan.x - trim, LAUNDRY_FOLD, plan.y - trim),
			hexes[i],
			turn,
			skew
		)


# pivot을 중심으로 묶음 전체가 turn만큼 돌아간 부품 하나. twist는 그 부품만 더 트는 각도다.
func _laundry_turned(
	pivot: Vector3, offset: Vector3, size: Vector3, hex: String, turn: float, twist := 0.0
) -> void:
	_laundry_block(pivot + offset.rotated(Vector3.UP, turn), size, hex).rotation.y = turn + twist


# 밑면 중심(foot)으로 놓는 상자. _box의 at을 상자 중심으로 보며, 기준이 다르면 이 한 줄만 고치면 된다.
func _laundry_block(foot: Vector3, size: Vector3, hex: String, solid := false, lit := false) -> Node3D:
	return _box(foot + Vector3.UP * (size.y * 0.5), size, hex, solid, lit)
