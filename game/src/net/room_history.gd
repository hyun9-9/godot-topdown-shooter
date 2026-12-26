extends RefCounted
## 방장만 읽는 최근 기록. 네트워크 주소, 접속 표식, 가족 관계는 저장하지 않는다.
const LIMIT:=120
var rows:Array[String]=[]
var due:=false
var since:=0.0
var failures:=0
var previous:=[]
var active:=false

func log_event(d,owner:int,what:String,important:=false)->void:
	if not active:return
	if rows.size()>=LIMIT:rows.pop_front()
	rows.append("%02d:%02d   #%d   %s"%[int(d.clock)/60,int(d.clock)%60,owner,what.left(104)])
	if important:due=true

func opened(d)->void:
	active=true
	since=0.0
	due=false
	previous=[]
	log_event(d,1,"방 개설")

func closed(d)->void:
	log_event(d,1,"방 닫기")
	active=false

func step(net,delta:float)->void:
	if not active:return
	var h=net.game.building
	var d=h.district
	since+=delta
	var current:=[d.attacks,d.life.id,d.campaign.players[0].org,d.campaign.veterans,d.campaign.deserters]
	if previous!=current:
		if not previous.is_empty():due=true
		previous=current
	if since<60.0 and (not due or since<2.0):return
	# 운전 중에는 인물을 강제로 내리지 않는다. 계단에 있는 방장도 평지에 도달한 뒤 기록한다.
	if not h.resident.health.is_alive() or h.resident.driving or not net.field.fleet.drivers.is_empty():return
	if h.inside and (h._on_stairs() or absf(h._local().y)>.1):return
	if not h.inside and h.resident.position.x>=281 and not d.Region.valid(h.resident.position):return
	var path:String=h.save_path
	h.save_path=path+".lan"
	h.quiet_save=true
	h._save()
	h.quiet_save=false
	h.save_path=path
	if not h.save_ok:
		failures+=1
		if failures==1:net.field.say("방 자동 저장 실패")
	else:failures=0
	since=0.0
	due=false

func restore(data:Variant)->bool:
	if not data is Array or data.size()>LIMIT:return false
	for entry in data:
		if not entry is String or entry.length()>160:return false
	rows.assign(data)
	return true
