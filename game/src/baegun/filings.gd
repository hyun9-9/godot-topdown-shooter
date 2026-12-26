extends Node3D
## 고속 파편은 최대 네 묶음까지. 전용 SubViewport 안에서만 재생한다.
const PATH:="res://art/filings.res"
var effect:Resource
var _cooldown:=0.
var _live:={}
var played:=0


func _ready()->void:
	if ClassDB.class_exists("EffekseerEmitter3D") and DisplayServer.get_name()!="headless":
		effect=load(PATH)
	set_process(false)


func spark(at:Vector3,n:Vector3,kind:StringName)->void:
	if kind!=&"metal" or not effect or _cooldown>0. or _live.size()>=4:return
	var camera:=get_viewport().get_camera_3d()
	if not camera or camera.global_position.distance_squared_to(at)>55.*55.:return
	var flash=ClassDB.instantiate("EffekseerEmitter3D")
	flash.effect=effect
	flash.autoplay=false
	flash.autofree=false
	flash.speed=3.2
	flash.color=Color(1.,.79,.49,.83)
	add_child(flash)
	flash.global_position=at+n*.05
	flash.global_basis=Basis(Quaternion(Vector3.UP,n.normalized()))
	flash.play()
	_live[flash]=.19
	played+=1
	_cooldown=.055
	set_process(true)


func _process(delta:float)->void:
	_cooldown=maxf(0.,_cooldown-delta)
	for f in _live.keys():
		_live[f]-=delta
		if _live[f]<=0.:
			f.stop()
			f.queue_free()
			_live.erase(f)
	set_process(not _live.is_empty() or _cooldown>0.)


func shift(offset:Vector3)->void:
	for f in _live:f.position-=offset


func clear()->void:
	for f in _live:
		f.stop()
		f.queue_free()
	_live.clear()
	_cooldown=0.
	set_process(false)
