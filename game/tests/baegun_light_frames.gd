extends SceneTree
## 실제 렌더 루프에서 메뉴를 내린 직후 두 프레임을 비교한다.
## --fixed-fps 60, 빈 사용자 경로, 창이 필요하다. 검수 이미지는 user://에 저장한다.
var failed := false


func _initialize() -> void:
	if DisplayServer.get_name()=="headless" or FileAccess.file_exists("user://baegun-options.cfg"):
		printerr("그래픽 화면과 빈 사용자 경로가 필요합니다.")
		quit(2)
		return
	change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	await scene_changed
	for i in 3:
		await process_frame
	await current_scene.begin(1,false,{"name":"서윤","sex":"female","build":"normal"},1,0,true)
	var first := await capture("entry-1")
	var second := await capture("entry-2")
	var difference := compare(first,second)
	if difference > 6.:
		printerr("FAIL 첫 장면의 조명이나 배경이 튐")
		failed = true
	print("연속 화면 평균 RGB 차이 ",snappedf(difference,.001)," / 255")
	if not failed:
		print("PASS baegun light frames")
	quit(int(failed))


func capture(label: String) -> Image:
	await RenderingServer.frame_post_draw
	var frame := root.get_texture().get_image()
	var path := "user://"+label+".jpg"
	if frame.save_jpg(path,.96)!=OK:
		printerr("FAIL 캡처 저장 ",path)
		failed = true
	return frame


# 글자가 있는 가장자리를 제외한다. 작은 움직임은 허용하고 빈 화면과 큰 그림자 이동을 잡는다.
func compare(first: Image, second: Image) -> float:
	var size := first.get_size()
	if second.get_size()!=size or size.x<320 or size.y<180:
		return INF
	var error := 0.
	var samples := 0
	var low := 1.
	var high := 0.
	for y in range(size.y/8,7*size.y/8,3):
		for x in range(size.x/8,7*size.x/8,3):
			var color := first.get_pixel(x,y)
			var diff := second.get_pixel(x,y)-color
			low = minf(low,color.v)
			high = maxf(high,color.v)
			error += absf(diff.r)+absf(diff.g)+absf(diff.b)
			samples += 1
	if high-low<.14:
		printerr("FAIL 첫 월드 화면이 비어 있음")
		failed = true
	return 255.*error/(samples*3)
