extends SceneTree
## 빈 데이터 디렉터리에서만 실행. 실제 기록이나 사용자 설정을 바꾸지 않는다.
const Survivor := preload("res://src/baegun/survivor.gd")
var failures := 0


func check(value: bool, why: String) -> void:
	if not value:
		printerr("FAIL ", why)
		failures += 1


func _initialize() -> void:
	var slot: String = Survivor.SLOTS[1]
	for path in [slot,slot+".bak","user://baegun-options.cfg",Survivor.SLOTS[0],Survivor.SLOTS[2],Survivor.SLOTS[0]+".bak",Survivor.SLOTS[2]+".bak"]:
		if FileAccess.file_exists(path):
			printerr("빈 XDG_DATA_HOME을 지정해 주세요.")
			quit(2)
			return
	change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	await scene_changed
	var shell = current_scene
	var menu = shell.menu
	menu.first.pressed.emit()
	check(menu.state=="new","새 생존자 선택")
	menu.first.pressed.emit()
	check(menu.state=="create" and menu.slot==0,"빈 기록 선택")
	menu.create(1)
	menu.profile = {"sex":"female","build":"slim","name":"서윤"}
	menu._dress()
	menu.origin = 1
	menu._confirm()
	while shell.busy:await process_frame
	var s = shell.world.survival
	check(s.save_path == slot and s.community.campaign.players[0].origin == 1,"기록과 출신")
	check(s.hero.get_node("Model").current_sex == "female","실제 외형")
	check(FileAccess.file_exists(slot),"초기 저장")
	s.storage.life.parts = 13
	s.field.threat = 0.0
	check(s.save_game(),"교전 직전 저장")
	s.field.threat = 0.1
	s.storage.life.parts = 9
	check(not s.save_game() and not s.load_game(),"교전 중 저장과 불러오기 차단")
	shell.notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	check(shell.world!=null and menu.state=="pause","교전 중 창 닫기 보류")
	shell.back()
	s.field.threat = 0.0
	check(s.load_game() and s.storage.life.parts == 13,"정상 복원")
	shell.pause()
	var before: float = s.community.clock
	for i in 6:await physics_frame
	check(before == s.community.clock and menu.state=="pause","메뉴에서 시계 정지")
	shell.set_shake(false)
	shell.set_impact(false)
	check(not s.field.response.enabled, "명중 정지와 섬광 끄기")
	shell.set_enhanced(false)
	check(not s.citylife.raid.optics.enhanced, "설정에서 고급 조명 끄기")
	shell.back()
	for i in 6:await physics_frame
	check(s.community.clock > before, "재개")
	shell.pause()
	shell.leave()
	check(shell.world == null and menu._latest()==1, "시작 화면 복귀")
	menu.create(1)
	menu._confirm()
	check(menu.state == "replace" and shell.world == null,"교체 확인 전 보존")
	var file := FileAccess.open(slot,FileAccess.WRITE)
	file.store_8(2)
	file.close()
	await shell.begin(1,true)
	s = shell.world.survival
	check(s.profile.name=="서윤" and s.storage.life.parts==13 and not shell.shake(),"백업에서 이름과 물자 복구")
	check(s.hero.get_node("Model").current_build=="slim","복구된 체형")
	check(not s.citylife.raid.optics.enhanced, "조명 설정 유지")
	check(not s.field.response.enabled, "섬광 설정 유지")
	shell.set_impact(true)
	shell.set_enhanced(true)
	shell.leave()
	await process_frame
	await shell.begin(2,false,{"sex":"male","build":"heavy","name":"태호"},2,1)
	s = shell.world.survival
	check(s.community.campaign.players[0].origin==2 and s.profile.name=="태호","별도 슬롯 새 인물")
	check(s.walk.at().distance_to(shell.world.access(1)+shell.world.ORIGIN)<3.,"시작 거점 선택")
	shell.leave()
	await process_frame
	await shell.begin(1,true)
	check(shell.world.survival.profile.name=="서윤","기록 격리")
	shell.leave()
	for bad_path in [slot,slot+".bak"]:
		var broken:=FileAccess.open(bad_path,FileAccess.WRITE)
		broken.store_8(1)
		broken.close()
	await shell.begin(1,true)
	check(shell.world==null and menu.state=="home" and FileAccess.get_file_as_bytes(slot).size()==1,"주 기록과 백업이 모두 손상되면 원본 보존")
	await process_frame
	print("baegun_campaign_test: ", "PASS" if not failures else "FAIL")
	quit(int(failures>0))
