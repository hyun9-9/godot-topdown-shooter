extends RefCounted
## 수납장 중심에서 +Z가 정면이다. 각 가구는 1.6 m × .78 m 안에 둔다.
## look은 habitat.gd의 방 색이다. 야외 작업장처럼 비워 두면 기본색을 쓴다.
const STEEL := "424c4e"
const CHROME := "9aa3a2"
const BONE := "d3d1bd"
const OLIVE := "535e44"
const TONES: Array[String] = ["c98239","748453","bea061","795947","b34e35","668287"]


static func furnish(kind: String, d: Callable, look: Dictionary = {}) -> void:
	var wood: String=look.get("wood","875b39")
	var grain: String=look.get("grain","a8764c")
	var story: String=look.get("story","")
	var roll: int=look.get("seed",0)
	match kind:
		"desk":_desk(d,wood,grain,story,roll)
		"pantry":_sink(d,wood,grain,story,roll)
		"locker":_locker(d,story)
		"wardrobe":_wardrobe(d,wood,grain,story,roll)
		"arms":_arms(d)
		"tools":_bench(d)
		"medicine":_medicine(d)
		_:_grocery(d,wood,story)


# 상판은 얇은 테두리를 두르고 서랍마다 틈과 손잡이를 넣는다.
static func _desk(d: Callable, wood: String, grain: String, story: String, roll: int) -> void:
	d.call(0,.755,0,1.56,.05,.73,wood)
	d.call(0,.782,0,1.5,.008,.67,grain)
	for z: float in [-.37,.37]:d.call(0,.755,z,1.58,.055,.014,grain)
	d.call(-.74,.37,0,.04,.73,.66,wood)
	d.call(0,.5,-.33,1.42,.4,.02,wood)
	d.call(.52,.38,-.01,.46,.68,.62,wood)
	for i in 3:
		var open := .1 if story=="looted" and i==1 else 0.
		d.call(.52,.16+i*.215,.31+open*.5,.42,.195,.02+open,grain)
		d.call(.52,.19+i*.215,.33+open,.15,.018,.018,CHROME)
	d.call(0,.03,0,1.5,.03,.6,STEEL)
	if story=="looted":
		d.call(-.25,.8,.05,.5,.012,.36,"e7dec3")
		d.call(-.3,.845,-.2,.62,.07,.4,"21282a")
		d.call(-.3,.882,-.2,.56,.008,.35,"4b5e69")
		return
	d.call(-.19,.795,-.18,.27,.016,.2,"262930")
	d.call(-.19,.87,-.22,.05,.16,.035,"262930")
	d.call(-.19,1.08,-.19,.64,.39,.03,"1b2022")
	d.call(-.19,1.085,-.173,.6,.345,.006,"3e5765")
	for i in 4:d.call(-.3+.05*(i%2),1.18-i*.055,-.168,.26-.05*(i%3),.012,.003,"7fa0ad")
	d.call(-.19,.795,.12,.46,.018,.16,"2e3032")
	for i in 3:d.call(-.19,.807,.075+i*.045,.42,.006,.03,"4a4e51")
	d.call(.13,.798,.13,.065,.026,.1,"dcdcd4")
	d.call(.5,.805,.1,.32,.03,.42,"e7dec3")
	for i in 5:d.call(.5,.822,-.04+i*.055,.24,.004,.01,"88867c")
	d.call(.46,.826,.21,.15,.012,.014,"b34e35")
	d.call(-.62,.85,-.18,.085,.13,.085,TONES[roll%6])
	for i in 3:d.call(-.64+i*.02,.95,-.18+(i%2)*.02,.01,.13,.01,TONES[(roll+i+1)%6])
	d.call(.62,.8,-.24,.17,.02,.17,STEEL)
	d.call(.62,.95,-.24,.02,.3,.02,STEEL)
	d.call(.55,1.1,-.2,.2,.03,.14,TONES[(roll+2)%6])


# 싱크볼과 수전, 가스레인지. 윗장이 없으므로 조리 도구는 뒤쪽 턱에 건다.
static func _sink(d: Callable, wood: String, grain: String, story: String, roll: int) -> void:
	var doors: String=["cdbb91","dcd9cd","9fb0a4","b98a68"][roll%4]
	d.call(0,.05,-.02,1.5,.1,.6,STEEL)
	d.call(0,.46,-.02,1.55,.74,.65,wood)
	for i in 3:
		var ajar := .09 if story=="looted" and i!=1 else 0.
		if i==1:
			for k in 3:
				d.call(0,.23+k*.225,.33,.495,.205,.024,doors)
				d.call(0,.295+k*.225,.35,.2,.016,.02,CHROME)
		else:
			d.call(i*.515-.515,.455,.33+ajar,.495,.655,.024,doors)
			d.call(i*.515-.515,.455,.344+ajar,.4,.55,.006,grain)
			d.call(i*.515-.515+(.18 if i==0 else -.18),.66,.352+ajar,.018,.16,.02,CHROME)
	d.call(0,.855,0,1.59,.05,.76,BONE)
	d.call(0,.882,.375,1.59,.012,.016,CHROME)
	d.call(0,.95,-.365,1.59,.15,.022,"dfe4df")
	for i in 7:d.call(-.66+i*.22,.95,-.352,.008,.14,.003,"aeb8b2")
	# 사각 볼의 안쪽 네 벽과 바닥
	d.call(-.4,.884,.02,.62,.012,.46,CHROME)
	d.call(-.4,.888,.02,.54,.008,.38,"4d5a5e")
	d.call(-.4,.892,.02,.44,.004,.28,"657378")
	d.call(-.4,.896,.02,.07,.004,.07,STEEL)
	d.call(-.4,1.0,-.29,.032,.23,.032,CHROME)
	d.call(-.4,1.115,-.2,.03,.03,.21,CHROME)
	d.call(-.4,1.085,-.1,.026,.05,.026,CHROME)
	d.call(-.29,.925,-.29,.09,.03,.03,CHROME)
	d.call(-.7,.94,-.27,.07,.12,.07,TONES[(roll+3)%6])
	d.call(.42,.888,0,.58,.018,.5,"1f2425")
	for x: float in [.28,.56]:
		d.call(x,.9,-.02,.2,.01,.2,STEEL)
		d.call(x,.908,-.02,.22,.012,.022,"0f1213")
		d.call(x,.908,-.02,.022,.012,.22,"0f1213")
		d.call(x,.895,.31,.045,.045,.03,CHROME)
	if story=="looted":
		d.call(-.1,.9,.2,.16,.02,.1,"e9e6da")
		return
	d.call(.28,1.0,-.02,.24,.17,.24,TONES[roll%6])
	d.call(.28,1.09,-.02,.26,.016,.26,"c9cec6")
	d.call(.28,1.115,-.02,.06,.035,.04,"29201d")
	for x: float in [.14,.42]:d.call(x,1.03,-.02,.05,.024,.08,"29201d")
	if roll%2==0:
		d.call(.56,.935,-.02,.23,.04,.23,"2b3031")
		d.call(.56,.94,.2,.035,.02,.22,"3b2b20")
	d.call(.0,.93,-.22,.08,.1,.08,BONE)
	for i in 3:d.call(-.02+i*.02,1.03,-.22+(i%2)*.02,.012,.16,.012,[wood,CHROME,"b34e35"][i])
	d.call(-.02,.89,.2,.2,.016,.28,"c79b63")
	for i in 3:d.call(.66+(i%2)*.06,.95,-.27+i*.05,.05,.13+.03*(i%2),.05,TONES[(roll+i)%6])


static func _locker(d: Callable, _story: String) -> void:
	d.call(0,.77,-.01,1.55,1.5,.64,"343a34")
	d.call(0,.04,0,1.5,.08,.6,"23282a")
	for i in 4:
		var x := -.576+i*.384
		d.call(x,.79,.325,.37,1.4,.022,OLIVE)
		for z: float in [-.172,.172]:d.call(x+z,.79,.339,.012,1.38,.008,"667153")
		for j in 4:d.call(x,1.36-.05*j,.34,.24,.016,.01,"292d2c")
		d.call(x,1.1,.34,.17,.07,.008,"e3dfc8")
		d.call(x,1.105,.346,.11,.014,.003,"5a5f55")
		d.call(x+.13,.8,.348,.022,.13,.026,CHROME)
		d.call(x+.13,.7,.35,.045,.05,.03,"c2a24a" if i%2 else STEEL)
	d.call(0,1.53,0,1.59,.03,.72,"69734f")
	d.call(-.42,1.62,0,.5,.15,.36,"4c573d")
	d.call(.28,1.6,.02,.3,.12,.3,"3f4a35")
	d.call(.28,1.55,.04,.36,.02,.36,"3f4a35")


static func _wardrobe(d: Callable, wood: String, grain: String, story: String, roll: int) -> void:
	d.call(0,.77,-.02,1.56,1.5,.64,wood)
	d.call(0,.04,0,1.52,.08,.62,STEEL)
	for i in 3:
		var x := -.515+i*.515
		if story=="looted" and i==1:
			d.call(x,.79,.302,.49,1.38,.006,"241d18")
			d.call(x,1.36,.31,.46,.022,.02,CHROME)
			for k in 3:d.call(x-.13+k*.12,1.05,.308,.08,.5,.012,TONES[(roll+k)%6])
			d.call(x+.24,.79,.36,.022,1.38,.1,grain)
			continue
		d.call(x,.79,.315,.5,1.4,.026,wood)
		for s: float in [-1.,1.]:
			d.call(x+s*.218,.79,.332,.05,1.36,.012,grain)
			d.call(x,.79+s*.655,.332,.39,.05,.012,grain)
		if i==1 and roll%2==0:d.call(x,.79,.331,.38,1.24,.006,"9db4ba")
		else:d.call(x,.79,.33,.36,.02,.008,grain)
		d.call(x+(.2 if i==0 else -.2),.8,.35,.016,.2,.022,CHROME)
	d.call(0,1.535,0,1.59,.03,.74,grain)
	if story=="prepper":
		for i in 3:d.call(-.48+i*.48,1.66,0,.42,.22,.42,"b28a58" if i%2==0 else "55603f")
	elif roll%3!=0:
		d.call(-.35,1.64,0,.62,.17,.4,TONES[roll%6])
		d.call(-.35,1.64,.205,.12,.03,.016,CHROME)
		d.call(.38,1.61,0,.42,.12,.36,"d9cfb8")


static func _arms(d: Callable) -> void:
	for i in 2:
		d.call(0,.215+i*.42,0,1.47,.36,.69,OLIVE)
		d.call(0,.4+i*.42,0,1.55,.045,.75,"69734f")
		for s: float in [-1.,1.]:d.call(s*.745,.215+i*.42,0,.025,.3,.2,"30372c")
		for x: float in [-.35,.35]:
			d.call(x,.36+i*.42,.365,.08,.11,.022,CHROME)
			d.call(x,.33+i*.42,.378,.05,.025,.014,STEEL)
		d.call(0,.23+i*.42,.35,.38,.12,.008,"d1c37b")
		for k in 2:d.call(-.02*k,.255+i*.42-k*.045,.356,.3-.08*k,.018,.004,"3c4232")
	for x: float in [-.56,.56]:d.call(x,.45,0,.06,.88,.77,"30372c")
	d.call(0,.846,0,1.4,.012,.62,"3f4735")
	# 소총 두 정: 총열, 총열 덮개, 몸통, 탄창, 개머리판, 가늠쇠
	for k in 2:
		var z := .13-k*.27
		var s := 1. if k==0 else -1.
		d.call(s*.47,.9,z,.36,.028,.028,"16191a")
		d.call(s*.22,.905,z,.3,.06,.06,"2b2f2d")
		d.call(-s*.06,.905,z,.28,.085,.06,"1c2022")
		d.call(-s*.02,.9,z+.085,.075,.04,.15,"24292a")
		d.call(-s*.15,.9,z+.06,.05,.04,.1,"24292a")
		d.call(-s*.33,.905,z,.28,.075,.045,"2b2f2d")
		d.call(s*.58,.935,z,.016,.05,.016,"16191a")
		d.call(-s*.06,.96,z,.2,.022,.022,"3a4042")
	for i in 4:d.call(.36+i*.055,.875,.0,.04,.05,.09,"a88b45")


static func _bench(d: Callable) -> void:
	d.call(0,.8,0,1.58,.05,.75,"8a6f4d")
	d.call(0,.828,.37,1.58,.012,.016,CHROME)
	for x: float in [-.73,.73]:
		for z: float in [-.31,.31]:d.call(x,.39,z,.06,.78,.06,STEEL)
	d.call(0,.16,0,1.44,.03,.64,"6c736b")
	d.call(.4,.55,.02,.6,.4,.6,"a63b2b")
	for i in 3:
		d.call(.4,.42+i*.13,.325,.56,.115,.014,"c04a35")
		d.call(.4,.45+i*.13,.338,.3,.016,.016,CHROME)
	for i in 3:d.call(-.5+i*.24,.26,0,.2,.17,.3,TONES[i*2])
	d.call(0,1.16,-.34,1.54,.66,.024,"6c736b")
	for y: float in [.86,1.16,1.46]:d.call(0,y,-.325,1.54,.012,.008,"545b55")
	for i in 7:
		var x := -.66+i*.18
		var h := .34-.03*(i%3)
		d.call(x,1.28,-.31,.022,h,.022,CHROME)
		d.call(x,1.28-h*.5,-.31,.045,.13,.04,TONES[i%6])
		d.call(x,1.28+h*.5,-.31,.07 if i%2 else .035,.05,.024,STEEL)
	d.call(.62,1.2,-.31,.2,.2,.03,"d5a93d")
	d.call(-.36,.94,.08,.6,.2,.3,"9f3823")
	d.call(-.36,1.05,.08,.62,.03,.32,"cc5834")
	d.call(-.36,1.09,.08,.28,.022,.03,STEEL)
	for x: float in [-.49,-.23]:d.call(x,1.0,.238,.05,.05,.014,CHROME)
	# 바이스
	d.call(.42,.88,.18,.16,.1,.2,"3f5c6b")
	for z: float in [.1,.28]:d.call(.42,.95,z,.2,.08,.035,"54727f")
	d.call(.42,.89,.35,.026,.026,.06,CHROME)
	d.call(.1,.84,-.1,.26,.022,.05,CHROME)


static func _medicine(d: Callable) -> void:
	_shelves(d,"d5d4c4","eeeee6")
	for j in 3:
		for i in 6:
			var h := .23-.035*((i+j)%3)
			d.call(-.585+i*.23,.108+j*.38+h*.5,.12,.17,h,.26,BONE)
			d.call(-.585+i*.23,.108+j*.38+h*.5,.253,.15,.06,.006,["648189","c0564a","7d9a6c"][(i+j)%3])
	for x: float in [-.38,.38]:
		d.call(x,.62,.352,.73,1.12,.008,"c9dadb" if x<0. else "bccfd1")
		for s: float in [-1.,1.]:d.call(x+s*.355,.62,.36,.026,1.16,.016,CHROME)
		d.call(x-signf(x)*.29,.64,.37,.018,.18,.022,CHROME)
	d.call(0,1.225,0,1.58,.05,.76,BONE)
	d.call(0,.98,.372,.05,.17,.006,"a22c27")
	d.call(0,.98,.373,.17,.05,.006,"a22c27")
	bottles(d)


static func _grocery(d: Callable, wood: String, story: String) -> void:
	_shelves(d,wood if not story.is_empty() else "76573e","c9b48c")
	for j in 3:
		d.call(0,.112+j*.38,.372,1.5,.05,.008,"f0ede2")
		for i in 7:
			d.call(-.6+i*.2,.112+j*.38,.378,.07,.032,.004,"c4473a" if (i+j)%3==0 else "5d6a6c")
			var h := .25-.035*((i+j)%3)
			var tint: String=TONES[(i+j*2)%6]
			for k in 2:d.call(-.6+i*.2,.11+j*.38+h*.5,.2-k*.24,.15,h,.18,tint)
			d.call(-.6+i*.2,.11+j*.38+h*.5,.292,.12,h*.42,.006,BONE)
	for i in 5:
		d.call(-.58+i*.29,1.33,0,.22,.16,.4,"b28a58" if i%2 else TONES[i])
		d.call(-.58+i*.29,1.33,.203,.15,.07,.006,BONE)


static func _shelves(d: Callable, paint: String, edge: String) -> void:
	d.call(0,.62,-.36,1.56,1.22,.024,paint)
	for x: float in [-.765,.765]:
		d.call(x,.62,0,.034,1.24,.74,paint)
		d.call(x,.62,.373,.04,1.24,.012,edge)
	for j in 4:
		d.call(0,.078+j*.38,0,1.5,.036,.72,paint)
		d.call(0,.078+j*.38,.364,1.5,.042,.012,edge)


static func bottles(draw: Callable) -> void:
	var colors: Array[String] = ["e76f51", "f4a261", "e9c46a", "2a9d8f", "4d96d9", "9b72cf"]
	for i in 5:
		var x := -0.56 + i * 0.28
		var h := 0.27 if i % 2 == 0 else 0.22
		draw.call(x, 1.25 + h * 0.5, -0.2, 0.2, h, 0.16, "f7f7f2")
		draw.call(x, 1.25 + h * 0.25, -0.2, 0.21, h * 0.3, 0.17, colors[(i + 3) % 6])
		draw.call(x, 1.25 + h * 0.72, -0.116, 0.08, 0.026, 0.012, "3aa76d")
		draw.call(x, 1.25 + h * 0.72, -0.116, 0.026, 0.08, 0.012, "3aa76d")
	for i in 6:
		var x := -0.6 + i * 0.24
		var h := 0.13 if i % 2 == 0 else 0.17
		draw.call(x, 1.25 + h * 0.5, 0.17, 0.13, h, 0.13, colors[i])
		draw.call(x, 1.25 + h * 0.5, 0.17, 0.14, h * 0.45, 0.14, "fffdf5")
		draw.call(x, 1.27 + h, 0.17, 0.08, 0.04, 0.08, "f1f3f5")


## 공동현관의 수납장. 거실용 가구와 높이·폭·기능을 공유하므로 조사와 바리케이드도 그대로 동작한다.
static func lobby(kind:String,d:Callable,floor_id:int)->void:
	var blue:="385657"
	var rim:="87a19d"
	var cardboard:="ac8153"
	if kind=="wardrobe":
		# 주민들이 외투와 소포를 맡긴 무인 보관함. 안팎 양쪽에서 번호표가 보인다.
		d.call(0,.65,0,1.55,1.30,.69,blue)
		d.call(0,1.312,0,1.57,.035,.74,rim)
		for x in [-.57,-.19,.19,.57]:
			for i in 3:
				var y:float=.264+i*.4
				d.call(x,y,.352,.363,.378,.024,"b9cbc1" if i==1 else "799999")
				d.call(x+.122,y+.025,.375,.052,.082,.025,STEEL)
				d.call(x-.074,y+.092,.37,.134,.06,.014,BONE)
		for side in [-1,1]:
			d.call(.0,1.06,side*.37,.32,.126,.03,blue)
			d.call(.0,1.06,side*.392,.187,.029,.022,"edbe57")
		d.call(.0,.694,-.352,.86,.55,.021,"bdad86")
		for i in 3:
			d.call(-.27+i*.27,.715,-.37,.22,.32-.04*i,.024,["e1e3d0","ceceaa","e4c180"][i])
			d.call(-.27+i*.27,.79,-.388,.14,.023,.01,STEEL)
		return
	# 공동 식품 나눔대. 금속 선반, 물병 묶음, 적재 상자와 포장 테이프.
	for x in [-.73,.73]:
		for z in [-.324,.324]:d.call(x,.409,z,.05,.808,.05,blue)
	for y in [.10,.473,.79]:d.call(0,y,0,1.53,.06,.72,blue)
	for i in 3:
		var x:float=(i-1)*.48
		d.call(x,.28,.01,.45,.3,.55,cardboard)
		d.call(x,.29,.01,.065,.3,.56,"ddbe89")
		d.call(x+.11,.33,-.271,.106,.078,.008,BONE)
		for j in 3:
			var c:String=TONES[(floor_id+3*i+j)%TONES.size()]
			d.call(x+(j-1)*.13,.604,.0,.113,.19,.36,c)
			d.call(x+(j-1)*.13,.61,.0,.116,.061,.366,"e6d4a8")
	d.call(-.405,.988,0,.542,.336,.46,cardboard)
	d.call(-.405,1.,0,.078,.34,.469,"e5c792")
	for x in 4:
		for z in 2:
			d.call(.106+x*.14,.963,z*.15-.125,.12,.29,.12,"88adb3")
			d.call(.106+x*.14,.981,z*.15-.125,.123,.086,.123,"448694")
			d.call(.106+x*.14,1.13,z*.15-.125,.066,.063,.066,"e4eee6")
