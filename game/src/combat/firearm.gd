extends RefCounted
## 총 한 자루의 상태: 탄창, 발사 간격, 재장전, 탄퍼짐과 반동. 누가 무엇을 보고 쏘는지는 모른다.
##
## 순찰병과 플레이어, 나중의 호스트가 같은 코드를 쓴다. 난수는 seed로 재현된다.
## 쓰는 순서: tick() → is_ready() → scatter()로 이번 탄의 방향 → 총알 발사 → spend()

const MAGAZINE := 20
const RESERVE := 100
const RELOAD_TIME := 2.4
## 분당 600발. 60틱에서 정확히 6틱이다
const INTERVAL := 0.1
const EPSILON := 0.0001
const BULLET_SPEED := 110.0
const DAMAGE := 17.0

## 탄퍼짐의 표준편차 (도). 멈춰서 첫 발을 쏠 때가 가장 작다
const STILL_SPREAD := 0.5
const MOVING_SPREAD := 2.6
const SHOT_SPREAD := 0.4
const MAX_SPREAD := 4.0
## 한 발마다 총구가 들리는 각도와 좌우로 쏠리는 각도 (도)
const CLIMB := 0.4
const DRIFT := 0.3
const MAX_CLIMB := 1.6
## 쏘지 않을 때 퍼짐과 반동이 가라앉는 빠르기 (도/s)
const SPREAD_RECOVERY := 3.2
## 다음 탄까지 0.18도만 내려와서 점사 중에는 반동이 남고, 재조준하면 돌아온다.
const CLIMB_RECOVERY := 1.8

var ammo := MAGAZINE
var reserve := RESERVE
var reloading := false
## 지금까지 쌓인 퍼짐과 반동 (도). 반동은 x가 좌우, y가 위쪽이다
var bloom := 0.0
var kick := Vector2.ZERO

var _cooldown := 0.0
var _reload_left := 0.0
var _random := RandomNumberGenerator.new()


func reset(random_seed: int) -> void:
	ammo = MAGAZINE
	reserve = RESERVE
	reloading = false
	bloom = 0.0
	kick = Vector2.ZERO
	_cooldown = 0.0
	_reload_left = 0.0
	_random.seed = random_seed


## speed는 쏘는 사람이 움직이는 속도 (m/s)
func tick(delta: float, speed := 0.0) -> void:
	_cooldown = maxf(_cooldown - delta, 0.0)
	bloom = move_toward(bloom, 0.0, SPREAD_RECOVERY * delta)
	bloom = maxf(bloom, MOVING_SPREAD * clampf(speed / 3.0, 0.0, 1.0))
	kick = kick.move_toward(Vector2.ZERO, CLIMB_RECOVERY * delta)
	if reloading:
		_reload_left -= delta
		if _reload_left <= EPSILON:
			var loaded := mini(MAGAZINE - ammo, reserve)
			ammo += loaded
			reserve -= loaded
			reloading = false


func is_ready() -> bool:
	return ammo > 0 and not reloading and _cooldown <= EPSILON


## 새로 재장전을 시작했으면 true
func reload() -> bool:
	if reloading or ammo >= MAGAZINE or reserve <= 0:
		return false
	reloading = true
	_reload_left = RELOAD_TIME
	return true


## 겨눈 방향에 지금의 반동과 퍼짐을 더한 이번 탄의 방향
func scatter(direction: Vector3) -> Vector3:
	var right := direction.cross(Vector3.UP).normalized()
	var spread := minf(STILL_SPREAD + bloom, MAX_SPREAD)
	# 드물게 엉뚱한 곳으로 튀는 탄이 없도록 표준편차의 2.5배에서 자른다
	var error := Vector2(_random.randfn(), _random.randfn()).limit_length(2.5) * spread + kick
	return direction.rotated(right, deg_to_rad(error.y)).rotated(Vector3.UP, -deg_to_rad(error.x)).normalized()


## 한 발을 쓰고 다음 탄에 줄 퍼짐과 반동을 쌓는다
func spend() -> void:
	ammo -= 1
	_cooldown = INTERVAL
	bloom = minf(bloom + SHOT_SPREAD, MAX_SPREAD)
	kick.x = clampf(kick.x + _random.randf_range(-DRIFT, DRIFT), -MAX_CLIMB, MAX_CLIMB)
	kick.y = minf(kick.y + CLIMB, MAX_CLIMB)


## 쏘는 사람이 고르는 값(점사 길이, 겨냥 오차)도 같은 난수에서 뽑아 한 seed로 재현한다
func random() -> RandomNumberGenerator:
	return _random
