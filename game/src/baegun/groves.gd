extends RefCounted
## 지표와 같은 격자의 수목, 벽 주변 음영. 커다란 OSM 객체가 걸친 이웃 셀도 미리 반영해 둔다.
const FILE := "res://data/baegun/groves.bwf"
const SIDE := 79
const SHADE_BYTES := 130*130
const Understory := preload("res://src/baegun/understory.gd")
var _source := FileAccess.open(FILE,FileAccess.READ)
var _offsets := PackedByteArray()
var _trees: Array[Mesh] = []
var canopy := ShaderMaterial.new()
var undergrowth := ShaderMaterial.new()
var clump: Mesh = Understory.clump()


func _init() -> void:
	if _source and _source.get_buffer(4).get_string_from_ascii()=="BWG1":
		_offsets = _source.get_buffer((SIDE*SIDE+1)*4)
	canopy.shader = preload("res://src/baegun/leaves.gdshader")
	undergrowth.shader = preload("res://src/baegun/understory.gdshader")
	undergrowth.set_shader_parameter("stone",preload("res://src/baegun/stone.gd").texture())
	for paint: ShaderMaterial in [canopy,undergrowth]:
		paint.set_shader_parameter("focus",Vector3.ZERO)
	_trees.append(_broadleaf())
	_trees.append(_conifer())


# 줄기와 수관은 함께 쓰고 곁가지 덩어리만 두 벌이다. 셰이더가 나무마다 한 벌을 고른다.
func _broadleaf() -> Mesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rng := RandomNumberGenerator.new()
	rng.seed = 103
	var leaf := Color(.3,.385,.175)
	_tier(surface,rng,5,[Vector2(-.42,.23),Vector2(4.4,.11)],Color(.33,.245,.175),0.0)
	_tier(surface,rng,7,[Vector2(2.3,0),Vector2(3.1,1.95),Vector2(4.9,2.85),Vector2(6.7,1.95),Vector2(7.9,0)],leaf,.17)
	_tier(surface,rng,5,[Vector2(2.9,0),Vector2(4.0,1.45),Vector2(5.5,0)],leaf.darkened(.1),.15,1.0,Vector2(2.0,.7))
	_tier(surface,rng,5,[Vector2(4.0,0),Vector2(5.1,1.35),Vector2(6.6,0)],leaf.lightened(.05),.15,1.0,Vector2(-1.1,-1.8))
	_tier(surface,rng,5,[Vector2(2.7,0),Vector2(3.7,1.4),Vector2(5.1,0)],leaf.darkened(.08),.15,2.0,Vector2(-1.95,1.0))
	_tier(surface,rng,5,[Vector2(4.9,0),Vector2(6.1,1.5),Vector2(7.7,0)],leaf.lightened(.06),.15,2.0,Vector2(1.2,-1.3))
	return surface.commit()


func _conifer() -> Mesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rng := RandomNumberGenerator.new()
	rng.seed = 219
	# 수형 1 · 잣나무. 원뿔 세 단이다.
	_tier(surface,rng,5,[Vector2(-.42,.21),Vector2(4.6,.10)],Color(.3,.22,.16),0.0,1.0)
	for i in 3:
		var base := 1.9+1.95*i
		_tier(surface,rng,6,[Vector2(base-.5,0),Vector2(base,2.6-i*.54),Vector2(base+3.5,0)],
			Color(.16,.265,.165).lightened(.045*i),.15,1.0)
	# 수형 2 · 능선의 소나무. 붉은 줄기가 기울고 납작한 잎 뭉치가 층을 이룬다.
	_tier(surface,rng,5,[Vector2(-.42,.24),Vector2(6.6,.10)],Color(.42,.25,.165),0.0,2.0,Vector2.ZERO,Vector2(.11,.05))
	for pad: Vector4 in [Vector4(-.9,4.5,.9,1.55),Vector4(1.7,5.3,-.3,1.7),Vector4(.5,6.3,.4,2.15),Vector4(.3,7.3,-.9,1.3)]:
		_tier(surface,rng,7,[Vector2(pad.y-.45,0),Vector2(pad.y,pad.w),Vector2(pad.y+.95,0)],
			Color(.215,.295,.14),.16,2.0,Vector2(pad.x,pad.z))
	return surface.commit()


## profile은 (높이, 반지름). form은 leaves.gdshader의 수형 번호다.
func _tier(s: SurfaceTool, rng: RandomNumberGenerator, sides: int, profile: Array, tint: Color, rough: float,
		form := 0.0, center := Vector2.ZERO, lean := Vector2.ZERO) -> void:
	var last := PackedVector3Array()
	var steps := float(profile.size()-1)
	for i in profile.size():
		var ring := PackedVector3Array()
		var level: Vector2 = profile[i]
		var axis := center+lean*level.x
		for j in sides:
			var angle := (float(j)+.27*i)*TAU/sides
			var r := level.y*rng.randf_range(1.0-rough,1.0+rough)
			# 반지름이 0인 끝은 한 점으로 모아 수관 꼭대기에 구멍을 남기지 않는다.
			var lift := rng.randf_range(-rough,rough)*2.1 if level.y>0.0 else 0.0
			ring.append(Vector3(axis.x+r*cos(angle),level.x+lift,axis.y+r*sin(angle)))
		if i>0:
			var low := lerpf(.62,1.1,(i-1)/steps)
			var high := lerpf(.62,1.1,i/steps)
			for j in sides:
				var pts: Array[Vector3] = [last[j-1],last[j],ring[j-1],ring[j]]
				for tri: Array in [[0,1,2],[2,1,3]]:
					var a: Vector3 = pts[tri[0]]
					var b: Vector3 = pts[tri[1]]
					var c: Vector3 = pts[tri[2]]
					var normal := (c-a).cross(b-a)
					if normal.length_squared()<.000001:
						continue
					s.set_normal(normal.normalized())
					var v := rng.randf_range(.91,1.08)
					for k: int in tri:
						var tone := v*(low if k<2 else high)
						s.set_color(Color(tint.r*tone,tint.g*tone,tint.b*tone))
						s.set_uv(Vector2(form,clampf(pts[k].y/8.0,0.0,1.0)))
						s.add_vertex(pts[k])
		last = ring


# 32m 칸마다 48m 둘레보다 얼마나 높은지 잰다. 1은 능선, -1은 골짜기다.
func _crests(relief: RefCounted, corner: Vector2) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	for z in 8:
		for x in 8:
			var p := corner+Vector2(x*32+16,z*32+16)
			var height: float = relief.altitude(p)
			var around := 0.0
			for side: Vector2 in [Vector2(48,0),Vector2(-48,0),Vector2(0,48),Vector2(0,-48)]:
				var level: float = relief.altitude(p+side)
				around += level*.25
			out.append(clampf((height-around)/7.0,-1.0,1.0))
	return out


func populate(parent: Node3D, cell: Vector2, relief: RefCounted, ground: ShaderMaterial) -> ShaderMaterial:
	if _offsets.is_empty() or cell.x<0 or cell.y<0 or cell.x>=SIDE or cell.y>=SIDE:
		return ground
	var idx := int(cell.y)*SIDE+int(cell.x)
	var start := _offsets.decode_u32(idx*4)
	var end := _offsets.decode_u32(idx*4+4)
	_source.seek(start)
	var slab := _source.get_buffer(end-start).decompress_dynamic(SHADE_BYTES+3072,FileAccess.COMPRESSION_DEFLATE)
	if slab.size()<SHADE_BYTES or (slab.size()-SHADE_BYTES)%3!=0:
		push_error("백운시 지표 오류 %d"%idx)
		return ground
	var material := ground.duplicate() as ShaderMaterial
	var tex := Image.create_from_data(130,130,false,Image.FORMAT_R8,slab.slice(0,SHADE_BYTES))
	material.set_shader_parameter("detail",ImageTexture.create_from_image(tex))
	material.set_shader_parameter("has_detail",true)
	material.set_shader_parameter("stone",undergrowth.get_shader_parameter("stone"))
	var rng := RandomNumberGenerator.new()
	rng.seed = 103000+idx
	var corner: Vector2 = relief.START+cell*256
	var crests := PackedFloat32Array() # 숲이 있는 셀에서만 구한다
	var sets: Array[Array] = [[],[]]
	var roots: Array[Array] = []
	for i in Understory.COUNT:
		roots.append([])
	for i in range(SHADE_BYTES,slab.size(),3):
		var pos := Vector2(slab[i],slab[i+1])
		if relief.addresses.plot(cell*256+pos)>=0: continue
		var y: float = relief.altitude(corner+pos)
		var kind := slab[i+2]
		var wild := kind<2
		var pine := kind&1
		if wild and crests.is_empty():
			crests = _crests(relief,corner)
		# 자리는 bwf 그대로 쓰고, 숲에서만 능선에 소나무를, 골짜기에 활엽수를 더 섞는다.
		var ridge := crests[(int(pos.y)>>5)*8+(int(pos.x)>>5)] if wild else 0.0
		if absf(ridge)>.05 and rng.randf()<absf(ridge)*.5:
			pine = 1 if ridge>0.0 else 0
		var size := rng.randf_range(.66,1.31) if wild else rng.randf_range(.46,.87)
		size *= 1.0-.13*ridge
		var basis := Basis(Vector3.UP,rng.randf()*TAU).scaled(Vector3(size,size*rng.randf_range(.92,1.24),size))
		var light := rng.randf_range(.78,1.08)
		var warm := rng.randf()
		var form := rng.randf()
		var tint := Color(light*lerpf(.84,1.2,warm),light*lerpf(1.0,.97,warm),light*lerpf(.95,.72,warm))
		if pine==1:
			tint = Color(light*lerpf(.9,1.08,warm),light,light*lerpf(1.04,.86,warm))
			form = 1.0 if form<(.3+.55*maxf(ridge,0.0) if wild else .25) else 0.0
		elif wild and rng.randf()<.05:
			tint = Color(light*1.5,light*.88,light*.6)
		sets[pine].append([Transform3D(basis,Vector3(pos.x,y,pos.y)),tint,Color(form,rng.randf(),rng.randf(),0)])
		roots[(int(pos.y)>>6)*4+(int(pos.x)>>6)].append(Vector3(pos.x,kind,pos.y))
	var crowns: Array[MultiMeshInstance3D] = []
	for species in 2:
		if sets[species].is_empty():
			continue
		var batch := MultiMesh.new()
		batch.transform_format = MultiMesh.TRANSFORM_3D
		batch.use_colors = true
		batch.use_custom_data = true
		batch.mesh = _trees[species]
		batch.instance_count = sets[species].size()
		for i in batch.instance_count:
			var tree: Array = sets[species][i]
			batch.set_instance_transform(i,tree[0])
			batch.set_instance_color(i,tree[1])
			batch.set_instance_custom_data(i,tree[2])
		var grove := MultiMeshInstance3D.new()
		grove.multimesh = batch
		grove.material_override = canopy
		grove.set_layer_mask_value(19,true)
		parent.add_child(grove)
		crowns.append(grove)
	var bed := Understory.new()
	bed.setup(self,relief,cell,slab,roots,crowns)
	parent.add_child(bed)
	return material
