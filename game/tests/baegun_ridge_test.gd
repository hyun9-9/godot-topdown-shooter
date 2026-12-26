extends SceneTree
## 실측 능선 512m × 512m를 Terrain3D에 옮겨 높이와 좌표계를 대조한다.
## 시각 확인은 -- --view, 별도의 지형 월드를 쓰므로 실제 저장 파일에는 접근하지 않는다.
const Relief:=preload("res://src/baegun/relief.gd")
const CORNER:=Vector2(6912,10240)
const SIDE:=512
var land:=Relief.new()


func _initialize()->void:
	call_deferred("run")


func run()->void:
	if not ClassDB.class_exists("Terrain3D"):
		printerr("Terrain3D 런타임이 필요합니다.")
		quit(1)
		return
	var t=ClassDB.instantiate("Terrain3D")
	t.region_size=256
	t.vertex_spacing=1.
	t.collision_mode=0
	t.free_editor_textures=false
	t.mesh_lods=5
	t.mesh_size=32
	var mat=ClassDB.instantiate("Terrain3DMaterial")
	mat.world_background=0
	mat.show_checkered=false
	t.material=mat
	t.assets=ClassDB.instantiate("Terrain3DAssets")
	var layer=ClassDB.instantiate("Terrain3DTextureAsset")
	var tex:=Image.create(128,128,false,Image.FORMAT_RGBA8)
	var grain:=FastNoiseLite.new()
	grain.frequency=.085
	for j in 128:
		for i in 128:
			var n:=grain.get_noise_2d(i,j)
			tex.set_pixel(i,j,Color(.68+n*.25,.7+n*.23,.64+n*.3,1.))
	tex.generate_mipmaps()
	layer.albedo_texture=ImageTexture.create_from_image(tex)
	t.assets.set_texture_asset(0,layer)
	var cam:=Camera3D.new()
	root.add_child(cam)
	cam.position=Vector3(248,land.altitude(Relief.START+CORNER+Vector2(248,375))+73.,375)
	cam.look_at(Vector3(239,land.altitude(Relief.START+CORNER+Vector2(239,187)),187))
	cam.current=true
	root.add_child(t)
	t.set_camera(cam)
	var sun:=DirectionalLight3D.new()
	root.add_child(sun)
	sun.rotation_degrees=Vector3(-45,-55,0)
	sun.light_energy=1.4
	sun.shadow_enabled=true
	var env:=Environment.new()
	env.background_mode=Environment.BG_COLOR
	env.background_color=Color("bcd8de")
	env.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color=Color(.76,.82,.94)
	env.ambient_light_energy=.76
	env.fog_enabled=true
	env.fog_density=.0011
	cam.environment=env
	var height:=Image.create(SIDE,SIDE,false,Image.FORMAT_RF)
	var color:=Image.create(SIDE,SIDE,false,Image.FORMAT_RGBA8)
	var start:=Relief.START+CORNER
	var minimum:=INF
	var maximum:=-INF
	for y in SIDE:
		for x in SIDE:
			var p:=Vector2(x,y)+start
			var h:=land.altitude(p)
			minimum=minf(minimum,h)
			maximum=maxf(maximum,h)
			height.set_pixel(x,y,Color(h,0,0))
			var n:=grain.get_noise_2d(x*.23,y*.23)
			var grade:=Vector2(land.altitude(p+Vector2.RIGHT)-h,land.altitude(p+Vector2.DOWN)-h).length()
			color.set_pixel(x,y,Color("657641").lerp(Color("a4ae63"),.5+n*.5).lerp(Color("b29f81"),smoothstep(.24,.53,grade+n*.11)))
	t.data.import_images([height,null,color],Vector3.ZERO,0.,1.)
	for dy in 2:
		for dx in 2:
			var ward:=Node3D.new()
			root.add_child(ward)
			ward.position=Vector3(dx*256,0,dy*256)
			land.groves.populate(ward,CORNER/256.+Vector2(dx,dy),land,ShaderMaterial.new())
	await process_frame
	var worst:=0.
	var count:=0
	for y in range(0,SIDE-1,2):
		for x in range(0,SIDE-1,2):
			var got:float=t.data.get_height(Vector3(x,0,y))
			if not is_finite(got):continue
			worst=maxf(worst,absf(got-land.altitude(start+Vector2(x,y))))
			count+=1
	print("Terrain3D ",t.version," · samples ",count," range ",minimum,"..",maximum," m · max error ",worst," m")
	if "--view" in OS.get_cmdline_user_args():
		root.size=Vector2i(1280,720)
		for i in 6:await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_jpg("user://ridge.jpg",.96)
	var ok:=count==65536 and worst<.005
	print("baegun_ridge_test: ","PASS" if ok else "FAIL")
	quit(0 if ok else 1)
