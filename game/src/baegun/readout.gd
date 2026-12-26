extends Control
## 오른쪽 아래. 손에 든 총과 운전석은 같은 자리를 쓴다. 숫자가 바뀔 때만 다시 그린다.
const Icons := preload("res://assets/items/icons.gd")
const Kit := preload("res://src/neighborhood/inventory.gd")
const INK := Color("f2f1e7")
const AMBER := Color("ffbe62")
const RED := Color("ff7567")
const DARK := Color("101d24",.84)
const MUTE := Color("bac8ca")
var _values:=[]


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	mouse_filter=Control.MOUSE_FILTER_IGNORE
	size=Vector2(134,46)
	hide()


func update_readout(s, available:bool, display:Vector2) -> void:
	var gear=s.storage.gear
	var car=s.scene.drive
	var driver:bool=s.hero.driving
	visible=available and not s.storage.life.dead and (driver or gear.weapon in Kit.GUNS)
	if not visible:return
	position=display-size-Vector2(18,22)
	var values:Array
	if driver:
		values=["car",roundi(absf(car.speed)*3.6),ceili(car.fuel/car.FULL*100.),ceili(car.hp)]
	else:
		var gun:String=gear.weapon
		values=[gun,gear.loaded[gun],gear.bag.get(Kit.GUNS[gun].ammo,0),Kit.GUNS[gun].mag]
	if _values!=values:
		_values=values
		queue_redraw()


func _draw() -> void:
	if _values.is_empty():return
	var font:=get_theme_font("font")
	draw_rect(Rect2(Vector2.ZERO,size),DARK)
	var main:int=_values[1]
	var reserve:int=_values[2]
	var total:int=_values[3]
	if _values[0]=="car":
		draw_string(font,Vector2(9,24),str(main),HORIZONTAL_ALIGNMENT_RIGHT,43,22,INK)
		draw_string(font,Vector2(15,38),"km/h",HORIZONTAL_ALIGNMENT_CENTER,36,10,MUTE)
		_line(font,17,"연료",reserve)
		_line(font,34,"차체",total)
		return
	var color:=RED if main==0 else (AMBER if main*4<=total else INK)
	draw_texture_rect(Icons.picture(_values[0]), Rect2(8, 0, 33, 33), false)
	draw_string(font,Vector2(45,25),str(main),HORIZONTAL_ALIGNMENT_RIGHT,32,21,color)
	draw_string(font,Vector2(82,24),"/  "+str(reserve),HORIZONTAL_ALIGNMENT_LEFT,49,13,MUTE)
	var pitch:float=115./total
	for i in total:
		draw_rect(Rect2(roundf(10+i*pitch),33,roundf(10+(i+1)*pitch)-roundf(10+i*pitch)-1,6),color if i<main else Color(INK,.2))


func _line(font:Font,y:int,title:String,amount:int) -> void:
	draw_string(font,Vector2(60,y+1),title,HORIZONTAL_ALIGNMENT_LEFT,23,10,MUTE)
	draw_rect(Rect2(85,y-5,39,4),Color(INK,.21))
	draw_rect(Rect2(85,y-5,39.*amount/100.,4),RED if amount<15 else (AMBER if amount<35 else INK))
