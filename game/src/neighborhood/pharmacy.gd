extends "res://src/neighborhood/shop_fixtures.gd"

# 보람약국: 문은 열려 있지만 정전 뒤 모두 떠난 동네 약국.
# 아이보리 바탕에 녹슨 빨강과 민트를 얹고, 발광색(GLOW)은 아주 작은 조각에만 쓴다.
const PHARM_IVORY := "e8dec6"
const PHARM_IVORY_LIGHT := "f7f1e1"
const PHARM_IVORY_SHADE := "c7b998"
const PHARM_RED := "c63d2b"
const PHARM_RUST := "a9432e"
const PHARM_RUST_LIGHT := "d27a5c"
const PHARM_RUST_DARK := "5c271f"
const PHARM_MINT := "8cc7b0"
const PHARM_MINT_LIGHT := "c3e8d8"
const PHARM_MINT_DEEP := "4d8a78"
const PHARM_AMBER := "a9672c"
const PHARM_INK := "2c3231"
const PHARM_GLOW_RED := "ff7a5c"
const PHARM_GLOW_MINT := "9dffd8"


# 충돌 상자는 구역마다 하나뿐이고, 전체 메시는 예산 90개 안에서 유지한다.
func furnish() -> void:
	_pharm_back_counter()
	_pharm_medicine_cabinet()
	_pharm_plus_sign()
	_pharm_worktop_tools()
	_pharm_register_island()
	_pharm_desk_details()
	_pharm_side_display()


# 뒷벽 조제대(x -4.1~1.3, z -3.50~-2.35). 긴 몸체 하나가 뒷줄 전체의 충돌을 맡는다.
func _pharm_back_counter() -> void:
	_box(Vector3(-1.40, 0.42, -2.97), Vector3(5.32, 0.84, 1.02), PHARM_RUST_DARK, true)
	_pharm_put(Vector3(-1.40, 0.84, -2.93), Vector3(5.36, 0.08, 1.10), PHARM_MINT)
	# 한 단 낮은 밝은 띠를 앞에 덧대 모서리를 깎은 상판처럼 보이게 한다.
	_pharm_put(Vector3(-1.40, 0.85, -2.385), Vector3(5.38, 0.05, 0.05), PHARM_MINT_LIGHT)

	# 왼쪽은 마주 여는 문 한 쌍, 오른쪽은 넓은 서랍. 판 사이로 비치는 몸체가 틈새가 된다.
	for door_x: float in [-3.365, -2.055, 0.565]:
		_pharm_put(Vector3(door_x, 0.12, -2.45), Vector3(1.24, 0.64, 0.06), PHARM_IVORY)
	_pharm_put(Vector3(-2.86, 0.34, -2.41), Vector3(0.06, 0.28, 0.05), PHARM_RUST)
	_pharm_put(Vector3(-2.56, 0.34, -2.41), Vector3(0.06, 0.28, 0.05), PHARM_RUST)
	_pharm_put(Vector3(0.565, 0.54, -2.41), Vector3(0.44, 0.06, 0.05), PHARM_RUST)

	# 문 없는 가운데 칸에는 재고 상자를 밀어 넣었다.
	_pharm_put(Vector3(-1.06, 0.0, -2.435), Vector3(0.52, 0.38, 0.07), PHARM_IVORY_SHADE)
	_pharm_put(Vector3(-0.50, 0.0, -2.43), Vector3(0.40, 0.26, 0.08), PHARM_MINT_DEEP)


# 약장. 위 선반일수록 뒤로 물려, 내려다보는 시점에서도 상자 앞면과 윗면이 함께 보인다.
func _pharm_medicine_cabinet() -> void:
	_pharm_put(Vector3(-2.89, 0.92, -3.455), Vector3(2.24, 1.16, 0.05), PHARM_RUST_DARK)
	for side_x: float in [-4.005, -1.775]:
		_pharm_put(Vector3(side_x, 0.92, -3.235), Vector3(0.07, 1.20, 0.50), PHARM_IVORY)
	_pharm_put(Vector3(-2.89, 1.26, -3.22), Vector3(2.20, 0.05, 0.44), PHARM_RUST)
	_pharm_put(Vector3(-2.89, 1.65, -3.26), Vector3(2.20, 0.05, 0.36), PHARM_RUST)
	_pharm_put(Vector3(-2.89, 2.04, -3.30), Vector3(2.20, 0.06, 0.28), PHARM_RUST)

	# 맨 위: 큰 보관 상자 둘.
	_pharm_put(Vector3(-3.40, 2.10, -3.30), Vector3(0.64, 0.19, 0.24), PHARM_IVORY_SHADE)
	_pharm_put(Vector3(-2.26, 2.10, -3.30), Vector3(0.44, 0.13, 0.22), PHARM_MINT, -7.0)

	# 둘째 단: 같은 약 두 갑은 띠 하나로 묶고, 빠져나간 자리는 비워 둔다.
	_pharm_put(Vector3(-3.83, 1.70, -3.21), Vector3(0.22, 0.26, 0.22), PHARM_MINT)
	_pharm_put(Vector3(-3.59, 1.70, -3.21), Vector3(0.22, 0.26, 0.22), PHARM_MINT)
	_pharm_put(Vector3(-3.71, 1.78, -3.095), Vector3(0.46, 0.07, 0.02), PHARM_IVORY_LIGHT)
	_pharm_put(Vector3(-3.25, 1.70, -3.22), Vector3(0.34, 0.17, 0.24), PHARM_IVORY_LIGHT)
	_pharm_put(Vector3(-2.58, 1.70, -3.21), Vector3(0.26, 0.28, 0.22), PHARM_RUST_LIGHT)
	_pharm_put(Vector3(-2.30, 1.70, -3.21), Vector3(0.26, 0.28, 0.22), PHARM_IVORY)

	# 첫째 단: 키가 다른 갑과 납작한 상자를 섞는다.
	_pharm_put(Vector3(-3.78, 1.31, -3.13), Vector3(0.28, 0.22, 0.22), PHARM_RUST_LIGHT)
	_pharm_put(Vector3(-3.42, 1.31, -3.13), Vector3(0.30, 0.27, 0.22), PHARM_IVORY_LIGHT)
	_pharm_put(Vector3(-3.10, 1.31, -3.13), Vector3(0.30, 0.27, 0.22), PHARM_IVORY_LIGHT)
	_pharm_put(Vector3(-3.26, 1.39, -3.015), Vector3(0.62, 0.08, 0.02), PHARM_MINT_DEEP)
	_pharm_put(Vector3(-2.22, 1.31, -3.15), Vector3(0.48, 0.16, 0.26), PHARM_MINT_LIGHT)

	# 상판 높이: 거의 비어 상자 둘만 남았고, 한 갑은 앞으로 떨어져 있다.
	_pharm_put(Vector3(-3.55, 0.92, -3.13), Vector3(0.52, 0.22, 0.34), PHARM_IVORY_SHADE)
	_pharm_put(Vector3(-2.16, 0.92, -3.09), Vector3(0.34, 0.26, 0.26), PHARM_RUST, -6.0)
	_pharm_put(Vector3(-2.92, 0.92, -2.66), Vector3(0.30, 0.10, 0.20), PHARM_RUST_LIGHT, 28.0)


# 약국임을 한눈에 알리는 붉은 십자 판. 상판 위에 세워 허공에 뜬 느낌을 없앤다.
func _pharm_plus_sign() -> void:
	_pharm_put(Vector3(-1.02, 0.92, -3.455), Vector3(1.20, 1.26, 0.06), PHARM_RUST)
	_pharm_put(Vector3(-1.02, 1.00, -3.415), Vector3(1.06, 1.12, 0.05), PHARM_IVORY_LIGHT)
	_pharm_plus(Vector3(-1.02, 1.56, -3.345), 0.80, 0.28, 0.10, PHARM_RED)
	# 비상 전지로 버티는 가느다란 심지만 빛난다.
	_pharm_plus(Vector3(-1.02, 1.56, -3.285), 0.48, 0.05, 0.02, PHARM_GLOW_RED, true)


# 조제대 위 도구(상판 윗면 y 0.92).
func _pharm_worktop_tools() -> void:
	# 구급함은 뚜껑에 십자를 얹어 위에서 내려다볼 때 가장 또렷하다.
	var kit := Vector3(-1.02, 0.92, -2.76)
	_pharm_put(kit, Vector3(0.58, 0.20, 0.40), PHARM_RED, -7.0)
	_pharm_put(kit + Vector3(0.0, 0.12, 0.0), Vector3(0.60, 0.035, 0.42), PHARM_IVORY_LIGHT, -7.0)
	_pharm_put(kit + Vector3(0.0, 0.20, 0.0), Vector3(0.30, 0.025, 0.10), PHARM_IVORY_LIGHT, -7.0)
	_pharm_put(kit + Vector3(0.0, 0.20, 0.0), Vector3(0.10, 0.03, 0.30), PHARM_IVORY_LIGHT, -7.0)

	# 사기 약절구와 비스듬히 꽂힌 나무 공이.
	_disc(Vector3(-0.12, 1.005, -2.70), 0.15, 0.17, PHARM_IVORY_LIGHT, false)
	_disc(Vector3(-0.12, 1.09, -2.70), 0.115, 0.02, PHARM_RUST_DARK, false)
	var pestle := _box(Vector3(-0.05, 1.16, -2.70), Vector3(0.05, 0.32, 0.05), PHARM_AMBER)
	pestle.rotate_z(deg_to_rad(-38.0))

	# 작은 약 서랍장. 가운데 칸은 열린 채라 어두운 속이 보인다.
	_pharm_put(Vector3(0.50, 0.92, -3.27), Vector3(1.44, 0.32, 0.42), PHARM_IVORY)
	for drawer_x: float in [0.04, 0.96]:
		_pharm_put(Vector3(drawer_x, 0.97, -3.05), Vector3(0.42, 0.22, 0.04), PHARM_MINT_DEEP)
	_pharm_put(Vector3(0.50, 0.97, -2.98), Vector3(0.42, 0.22, 0.18), PHARM_MINT_DEEP)
	_pharm_put(Vector3(0.50, 1.18, -2.985), Vector3(0.34, 0.02, 0.11), PHARM_RUST_DARK)
	_pharm_bottle(Vector3(0.10, 1.24, -3.27), 0.13, 0.27, PHARM_AMBER)
	_pharm_bottle(Vector3(0.42, 1.24, -3.24), 0.10, 0.19, PHARM_MINT_DEEP)


# 계산대 섬(x -3.85~-1.25, z -1.12~0.36). 가장 높은 모니터도 y 1.03을 넘지 않는다.
func _pharm_register_island() -> void:
	_box(Vector3(-2.55, 0.30, -0.39), Vector3(2.38, 0.60, 1.30), PHARM_RUST_DARK, true)
	_pharm_put(Vector3(-2.55, 0.60, -0.39), Vector3(2.54, 0.06, 1.42), PHARM_IVORY)
	_pharm_put(Vector3(-2.55, 0.605, 0.32), Vector3(2.56, 0.04, 0.05), PHARM_IVORY_LIGHT)
	for panel_x: float in [-3.31, -1.79]:
		_pharm_put(Vector3(panel_x, 0.10, 0.27), Vector3(0.78, 0.44, 0.05), PHARM_MINT)
	_pharm_put(Vector3(-2.55, 0.10, 0.27), Vector3(0.66, 0.44, 0.05), PHARM_IVORY_LIGHT)
	_pharm_plus(Vector3(-2.55, 0.33, 0.305), 0.28, 0.10, 0.03, PHARM_RED)

	# 금전 등록기: 어두운 받침, 밝은 자판, 뒤로 눕힌 모니터. 화면에는 대기 줄만 남았다.
	_pharm_put(Vector3(-1.98, 0.66, -0.53), Vector3(0.66, 0.07, 0.46), PHARM_INK)
	_pharm_put(Vector3(-1.98, 0.73, -0.395), Vector3(0.52, 0.03, 0.15), PHARM_IVORY_LIGHT)
	_pharm_put(Vector3(-1.79, 0.76, -0.395), Vector3(0.09, 0.02, 0.11), PHARM_RED)
	_pharm_screen(Vector3.ZERO, Vector3(0.60, 0.30, 0.05), PHARM_INK)
	_pharm_screen(Vector3(0.0, 0.0, 0.03), Vector3(0.52, 0.22, 0.02), PHARM_MINT_DEEP)
	_pharm_screen(Vector3(-0.10, -0.06, 0.04), Vector3(0.22, 0.035, 0.02), PHARM_GLOW_MINT, true)


# 계산대 위에 남은 흔적(상판 윗면 y 0.66).
func _pharm_desk_details() -> void:
	# 카드 단말기는 표시등 하나만 살아 있다.
	_pharm_put(Vector3(-1.47, 0.66, -0.20), Vector3(0.15, 0.07, 0.24), PHARM_MINT_DEEP, -16.0)
	_box(Vector3(-1.455, 0.735, -0.255), Vector3(0.06, 0.02, 0.04), PHARM_GLOW_RED, false, true)

	# 건네지 못한 약 봉투와 조제약 병.
	_pharm_put(Vector3(-3.40, 0.66, -0.80), Vector3(0.30, 0.28, 0.14), PHARM_IVORY_LIGHT, 9.0)
	_pharm_put(Vector3(-3.40, 0.72, -0.80), Vector3(0.31, 0.09, 0.15), PHARM_MINT, 9.0)
	_pharm_bottle(Vector3(-2.98, 0.66, -0.80), 0.10, 0.20, PHARM_AMBER)

	# 처방전이 끼워진 서류판.
	_pharm_put(Vector3(-2.66, 0.66, -0.28), Vector3(0.32, 0.025, 0.44), PHARM_RUST, 14.0)
	_pharm_put(Vector3(-2.66, 0.685, -0.28), Vector3(0.25, 0.015, 0.34), PHARM_IVORY_LIGHT, 14.0)

	# 쓰러진 약병 앞으로 알약이 흩어져 있다.
	_disc(Vector3(-3.42, 0.75, -0.36), 0.09, 0.24, PHARM_AMBER).rotate_y(deg_to_rad(24.0))
	_disc(Vector3(-3.30, 0.673, -0.10), 0.04, 0.026, PHARM_RED, false)
	_disc(Vector3(-3.14, 0.673, -0.18), 0.04, 0.026, PHARM_MINT_DEEP, false)
	_disc(Vector3(-3.22, 0.673, 0.06), 0.04, 0.026, PHARM_RED, false)


# 오른쪽 벽 낮은 진열대(x 3.52~4.12, z -1.4~0.28): 한 병 빠진 드링크 상자와 남은 약 상자.
func _pharm_side_display() -> void:
	_box(Vector3(3.82, 0.24, -0.56), Vector3(0.52, 0.48, 1.60), PHARM_MINT_DEEP, true)
	_pharm_put(Vector3(3.82, 0.48, -0.56), Vector3(0.58, 0.05, 1.66), PHARM_IVORY)
	_pharm_put(Vector3(3.82, 0.53, -0.96), Vector3(0.46, 0.16, 0.56), PHARM_MINT)
	_disc(Vector3(3.71, 0.70, -1.09), 0.075, 0.18, PHARM_AMBER, false)
	_disc(Vector3(3.93, 0.70, -1.09), 0.075, 0.18, PHARM_AMBER, false)
	_disc(Vector3(3.71, 0.70, -0.83), 0.075, 0.18, PHARM_AMBER, false)
	_pharm_put(Vector3(3.80, 0.53, -0.24), Vector3(0.36, 0.24, 0.34), PHARM_RUST, -10.0)


# 밑면 중심(foot)을 기준으로 상자를 놓는다. _box의 at은 상자 중심으로 보고 높이 절반을 올린다.
func _pharm_put(foot: Vector3, size: Vector3, hex: String, yaw := 0.0) -> void:
	_box(foot + Vector3.UP * size.y * 0.5, size, hex).rotate_y(deg_to_rad(yaw))


# 정면 십자. 내려다보면 세로가 눌려 보이므로 세로 막대를 더 길게 잡는다.
func _pharm_plus(center: Vector3, span: float, bar: float, depth: float, hex: String, lit := false) -> void:
	_box(center, Vector3(span, bar, depth), hex, false, lit)
	_box(center, Vector3(bar, span * 1.25, depth + 0.01), hex, false, lit)


# 모니터 조각을 같은 각도로 눕힌다. shift는 화면 기준 (오른쪽, 위, 앞) 거리다.
func _pharm_screen(shift: Vector3, size: Vector3, hex: String, lit := false) -> void:
	var tilt := deg_to_rad(-35.0)
	var at := Vector3(-1.98, 0.87, -0.60) + shift.rotated(Vector3.RIGHT, tilt)
	_box(at, size, hex, false, lit).rotate_x(tilt)


# 세워 둔 약병: 몸통과 조금 좁은 밝은 마개.
func _pharm_bottle(foot: Vector3, radius: float, height: float, hex: String) -> void:
	_disc(foot + Vector3.UP * height * 0.5, radius, height, hex, false)
	_disc(foot + Vector3.UP * (height + 0.03), radius * 0.8, 0.06, PHARM_IVORY_LIGHT, false)
