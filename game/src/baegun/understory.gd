extends Node3D
## 숲 바닥의 바위·고사리·풀·삭정이. 64m 조각마다 그리기 한 번이고 그림자와 충돌은 없다.
## 카메라가 다가온 조각만 프레임당 하나씩 만들고, 멀어지면 숨긴다. 먼 숲의 그림자도 여기서 끈다.
##
## 도로와 집은 groves.bwf로 피한다. 제작할 때 도로 폭에 여백을 더해 칠했으므로 음영이 0인 칸은 그 바깥이다.
## 나무도 같은 여백 밖에 심었다. 줄기 둘레에는 반지름 1.4m 안에 드는 작은 군락만 둔다.
const COUNT := 16
const CHUNK := 64.0
const FAR := 84.0 # understory.gdshader의 fade_end
const ROW := 130
const FOREST := 2
## 바위, 고사리, 풀, 삭정이가 나올 확률. 가까운 군락끼리 같은 구성을 쓴다.
const COLONIES := [Color(.22,1.0,.45,.06),Color(1.0,.35,.5,.05),Color(.16,.3,1.0,.04),Color(.25,.65,.35,.7)]
## 토지 분류별 빈 칸의 밀도: 바다, 맨땅, 숲, 농지, 시가지, 주차장, 공원, 모래, 물
const DENSITY := [0.0,.17,.4,.05,0.0,0.0,.07,.04,0.0]

var _groves: RefCounted
var _relief: RefCounted
var _cell := Vector2.ZERO
var _corner := Vector2.ZERO
var _slab := PackedByteArray()
var _roots: Array[Array] = [] # 조각별 나무. x, bwf 종류, z
var _crowns: Array[MultiMeshInstance3D] = []
var _beds: Array[MultiMeshInstance3D] = []
var _grown := PackedByteArray()
var _level := PackedFloat32Array()
var _rise := PackedFloat32Array()
var _tick := 0
var _busy := true


func setup(groves: RefCounted, relief: RefCounted, cell: Vector2, slab: PackedByteArray,
		roots: Array[Array], crowns: Array[MultiMeshInstance3D]) -> void:
	_groves = groves
	_relief = relief
	_cell = cell
	_corner = relief.START+cell*256
	_slab = slab
	_roots = roots
	_crowns = crowns
	_tick = int(cell.x)+int(cell.y)*2 # 이웃 네 구역이 서로 다른 프레임에 검사한다
	_grown.resize(COUNT)
	for i in COUNT:
		_beds.append(null)


# 조각 중심의 표고와 고저차. 카메라가 처음 다가온 구역에서만 한 번 잰다.
func _survey() -> void:
	for i in COUNT:
		var middle := _corner+Vector2((i&3)+.5,(i>>2)+.5)*CHUNK
		var level: float = _relief.altitude(middle)
		var rise := 0.0
		for x: float in [-32.0,32.0]:
			for z: float in [-32.0,32.0]:
				var height: float = _relief.altitude(middle+Vector2(x,z))
				rise = maxf(rise,absf(height-level))
		_level.append(level)
		_rise.append(rise)


func _process(_delta: float) -> void:
	var focus: Vector3 = _groves.canopy.get_shader_parameter("focus")
	var paint: ShaderMaterial = _groves.undergrowth
	if paint.get_shader_parameter("focus")!=focus:
		paint.set_shader_parameter("focus",focus)
	_tick += 1
	if not _busy and _tick%4!=0:
		return
	var camera := get_viewport().get_camera_3d()
	if camera==null:
		return
	var eye := to_local(camera.global_position)
	var cell_gap := _gap(eye,Vector2.ZERO,256.0)
	# 화면에 그림자가 닿을 거리의 숲만 그림자를 만든다. 조감에서는 함께 넓어진다.
	var reach := clampf(camera.global_position.distance_to(focus)*1.6+30.0,70.0,260.0)
	var casting := GeometryInstance3D.SHADOW_CASTING_SETTING_ON if cell_gap<reach else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for crown in _crowns:
		if crown.cast_shadow!=casting:
			crown.cast_shadow = casting
	if cell_gap<FAR and _level.is_empty():
		_survey()
	var nearest := FAR
	var next := -1
	_busy = false
	for i in COUNT:
		var gap := FAR
		if cell_gap<FAR:
			var flat := _gap(eye,Vector2(i&3,i>>2)*CHUNK,CHUNK)
			gap = Vector2(flat,maxf(absf(eye.y-_level[i])-_rise[i],0.0)).length()
		var bed := _beds[i]
		if bed!=null:
			bed.visible = gap<FAR
		elif _grown[i]==0 and gap<FAR:
			_busy = true
			if gap<nearest or next<0:
				nearest = gap
				next = i
	if next>=0:
		_grow(next)


# 카메라에서 정사각형 구역까지의 수평 거리
func _gap(eye: Vector3, start: Vector2, side: float) -> float:
	return Vector2(maxf(maxf(start.x-eye.x,eye.x-start.x-side),0.0),
		maxf(maxf(start.y-eye.z,eye.z-start.y-side),0.0)).length()


func _grow(index: int) -> void:
	_grown[index] = 1
	var rng := RandomNumberGenerator.new()
	rng.seed = 260000+(int(_cell.y)*79+int(_cell.x))*COUNT+index
	var start := Vector2(index&3,index>>2)*CHUNK
	var colonies: Array[Vector3] = []
	for i in 6:
		colonies.append(Vector3(start.x+rng.randf()*CHUNK,float(i&3),start.y+rng.randf()*CHUNK))
	var poses: Array[Transform3D] = []
	var parts: Array[Color] = []
	for root: Vector3 in _roots[index]:
		var wild := root.y<2.0
		if rng.randf()>(.62 if wild else .3):
			continue
		var p := Vector2(root.x,root.z)+Vector2.from_angle(rng.randf()*TAU)*rng.randf_range(.3,.6)
		_plant(rng,p,FOREST if wild else 6,.78,colonies,poses,parts)
	# 구역은 Walk 바로 아래에 놓인다. 토지 분류를 읽을 수 없는 검사 장면에서는 나무 밑만 채운다.
	var walk := get_parent().get_parent()
	if walk!=null and walk.has_method("land_at"):
		for z in 16:
			for x in 16:
				var p := (start+Vector2(x+rng.randf(),z+rng.randf())*4.0).clampf(0.0,255.9)
				var texel := (int(p.y*.5)+1)*ROW+int(p.x*.5)+1
				if (_slab[texel]&127)!=0:
					continue
				var land: int = walk.land_at(_corner+p)
				var density: float = DENSITY[clampi(land,0,8)]
				if rng.randf()>=density:
					continue
				# 큰 바위는 이웃 칸까지 비어 있을 때만 놓는다.
				var around := _slab[texel-1]|_slab[texel+1]|_slab[texel-ROW]|_slab[texel+ROW]
				_plant(rng,p,land,1.8 if (around&127)==0 else 1.05,colonies,poses,parts)
	if poses.is_empty():
		return
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.use_colors = true
	batch.use_custom_data = true
	batch.mesh = _groves.clump
	batch.instance_count = poses.size()
	for i in poses.size():
		var light := rng.randf_range(.8,1.12)
		batch.set_instance_transform(i,poses[i])
		batch.set_instance_color(i,Color(light*rng.randf_range(.95,1.07),light,light*rng.randf_range(.9,1.02)))
		batch.set_instance_custom_data(i,parts[i])
	var bed := MultiMeshInstance3D.new()
	bed.multimesh = batch
	bed.material_override = _groves.undergrowth
	bed.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(bed)
	_beds[index] = bed


# room은 도로와 벽을 건드리지 않고 쓸 수 있는 반지름(m)이다.
func _plant(rng: RandomNumberGenerator, p: Vector2, land: int, room: float, colonies: Array[Vector3],
		poses: Array[Transform3D], parts: Array[Color]) -> void:
	if _relief.addresses.plot(_cell*256+p)>=0:
		return
	var at := _corner+p
	var height: float = _relief.altitude(at)
	var east: float = _relief.altitude(at+Vector2(.5,0))
	var south: float = _relief.altitude(at+Vector2(0,.5))
	var slope := Vector2(east-height,south-height)*2.0
	var steep := slope.length()
	var part := Color(0,0,0,0)
	if land==FOREST:
		var best := INF
		var kind := 0
		for colony in colonies:
			var gap := Vector2(colony.x,colony.z).distance_squared_to(p)
			if gap<best:
				best = gap
				kind = int(colony.y)
		var chance: Color = COLONIES[kind]
		for i in 4:
			if rng.randf()<chance[i]:
				part[i] = rng.randf_range(.62,1.1)
	else:
		part.b = rng.randf_range(.65,1.1)
		if rng.randf()<(.34 if land==1 or land==7 else .1):
			part.r = rng.randf_range(.35,.7)
	var size := rng.randf_range(.72,1.05)
	if land==FOREST or land==1:
		# 비탈이 급할수록 바위가 드러나고 커진다.
		var bare := smoothstep(.36,.7,steep)
		if bare>0.0:
			part.r = maxf(part.r,bare*rng.randf_range(.7,1.15))
		size *= 1.0+.7*smoothstep(.42,.8,steep)
	size = minf(size,room)
	if part.r+part.g+part.b+part.a<=0.0:
		return
	# 식물은 곧게 서고 뿌리만 지형 삼각형의 기울기를 따른다.
	var lean := Basis(Vector3(1,slope.x,0),Vector3.UP,Vector3(0,slope.y,1))
	var turn := Basis(Vector3.UP,rng.randf()*TAU).scaled(Vector3.ONE*size)
	poses.append(Transform3D(lean*turn,Vector3(p.x,height,p.y)))
	parts.append(part)


## 반지름 1m 안에 모은 군락 메시. 모든 구역이 이 메시와 재질 하나를 함께 쓴다.
static func clump() -> Mesh:
	var s := SurfaceTool.new()
	s.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rng := RandomNumberGenerator.new()
	rng.seed = 2626
	_stone(s,rng,Vector2(-.36,.14),.46)
	_stone(s,rng,Vector2(.34,-.46),.27)
	_fern(s,rng,Vector2(.4,.24),.5)
	_fern(s,rng,Vector2(-.3,-.46),.4)
	for at: Vector2 in [Vector2(.05,.68),Vector2(.68,-.12),Vector2(-.72,-.2)]:
		_tuft(s,rng,at)
	_branch(s,Vector3(-.66,.045,.42),Vector3(.52,.075,.62),.062)
	return s.commit()


static func _tri(s: SurfaceTool, part: float, pivot: Vector2, points: Array[Vector3], tones: Array[Color], sway: Vector3) -> void:
	var normal := (points[2]-points[0]).cross(points[1]-points[0]).normalized()
	for i in 3:
		s.set_normal(normal)
		s.set_color(tones[i])
		s.set_uv(Vector2(part,sway[i]))
		s.set_uv2(pivot)
		s.add_vertex(points[i])


static func _stone(s: SurfaceTool, rng: RandomNumberGenerator, at: Vector2, r: float) -> void:
	var low: Array[Vector3] = []
	var high: Array[Vector3] = []
	for i in 5:
		var angle := (i+rng.randf_range(-.22,.22))*TAU/5.0
		var out := Vector3(cos(angle),0,sin(angle))*r
		low.append(Vector3(at.x,-.16*r,at.y)+out*rng.randf_range(.88,1.08))
		high.append(Vector3(at.x,r*rng.randf_range(.34,.52),at.y)+out*rng.randf_range(.56,.78))
	var top := Vector3(at.x+r*.08,r*.66,at.y-r*.06)
	for i in 5:
		var light := rng.randf_range(.84,1.1)
		var foot := Color(.125,.12,.1)*light
		var face := Color(.27,.265,.24)*light
		var moss := Color(.2,.225,.135)*light
		_tri(s,1.0,at,[low[i-1],low[i],high[i-1]],[foot,foot,face],Vector3.ZERO)
		_tri(s,1.0,at,[high[i-1],low[i],high[i]],[face,foot,face],Vector3.ZERO)
		_tri(s,1.0,at,[high[i-1],high[i],top],[face,face,moss],Vector3.ZERO)


static func _fern(s: SurfaceTool, rng: RandomNumberGenerator, at: Vector2, length: float) -> void:
	var root := Vector3(at.x,.02,at.y)
	for i in 7:
		var angle := (i+rng.randf_range(-.25,.25))*TAU/7.0
		var out := Vector3(cos(angle),0,sin(angle))
		var side := Vector3(-out.z,0,out.x)*length*.17
		var span := length*rng.randf_range(.82,1.1)
		var middle := root+out*span*.52+Vector3.UP*length*rng.randf_range(.5,.68)
		var tip := root+out*span+Vector3.UP*length*rng.randf_range(.22,.4)
		var light := rng.randf_range(.86,1.12)
		var dark := Color(.045,.075,.026)*light
		var leaf := Color(.115,.195,.058)*light
		var pale := Color(.17,.245,.08)*light
		_tri(s,2.0,at,[root,middle-side,middle+side],[dark,leaf,leaf],Vector3(0,.6,.6))
		_tri(s,2.0,at,[middle+side,middle-side,tip],[leaf,leaf,pale],Vector3(.6,.6,1))


static func _tuft(s: SurfaceTool, rng: RandomNumberGenerator, at: Vector2) -> void:
	for i in 6:
		var angle := (i+rng.randf_range(-.3,.3))*TAU/6.0
		var out := Vector3(cos(angle),0,sin(angle))
		var side := Vector3(-out.z,0,out.x)*.026
		var foot := Vector3(at.x,0,at.y)+out*.045
		var tip := foot+out*rng.randf_range(.07,.17)+Vector3.UP*rng.randf_range(.22,.38)
		var light := rng.randf_range(.85,1.15)
		var dark := Color(.075,.088,.034)*light
		var pale := Color(.255,.275,.115)*light
		_tri(s,3.0,at,[foot-side,foot+side,tip],[dark,dark,pale],Vector3(0,0,1))


static func _branch(s: SurfaceTool, a: Vector3, b: Vector3, r: float) -> void:
	var pivot := Vector2(a.x+b.x,a.z+b.z)*.5
	var side := Vector3.UP.cross(b-a).normalized()*r
	var up := Vector3.UP*r
	var bark := Color(.15,.105,.068)
	var lit := Color(.235,.175,.115)
	var corners: Array[Vector3] = [side,up,-side,-up]
	for i in 4:
		var c := corners[i-1]
		var d := corners[i]
		var tone_c := lit if i==2 else bark
		var tone_d := lit if i==1 else bark
		_tri(s,4.0,pivot,[a+c,a+d,b+c*.7],[tone_c,tone_d,tone_c],Vector3.ZERO)
		_tri(s,4.0,pivot,[b+c*.7,a+d,b+d*.7],[tone_c,tone_d,tone_d],Vector3.ZERO)
	_tri(s,4.0,pivot,[a+side,a+up,a-side],[lit,lit,lit],Vector3.ZERO)
	_tri(s,4.0,pivot,[b+side*.7,b+up*.7,b-side*.7],[lit,lit,lit],Vector3.ZERO)
