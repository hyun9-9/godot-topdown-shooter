extends RefCounted
## 실측 외곽선과 분리된 가상 시설. 각 부대의 세 건물도 같은 현관·실내·서랍 규칙을 쓴다.
const Below:=preload("res://src/baegun/below_plan.gd")
const BASES := [
	["솔내 경비대",9776,9024,"검문 · 보급","army",9775.9,9060.7],
	["북원 주둔지",13440,1488,"병영 · 의무","army",13439.0,1528.7],
	["동천 보급기지",14800,16240,"정비 · 보급","army",14797.6,16275.0]]
const POSTS := [[-16,-12,15,10,"barracks","생활관"],[14,-12,15,10,"arms","보급고"],[17,8,11,8,"med","의무실"]]
const TYPES := ["home","store","home","tools","office"]
const NAMES := {"home":"주택","store":"상가","office":"업무실","tools":"작업장","food":"식료품점","med":"의료시설","parts":"창고","industrial":"자재실","police":"치안센터","station":"대합실","rescue":"구조대","arms":"보급고","barracks":"생활관"}
const RECORD := 32
var raw := FileAccess.get_file_as_bytes("res://data/baegun/entries.bwi")
var opened := {}
var alterations := {}
var occupied := ""
var info: Dictionary


func setup(plan: Dictionary) -> void:
	assert(raw.size()>=8 and raw.slice(0,4).get_string_from_ascii()=="BWE2" and raw.size()==8+raw.decode_u32(4)*RECORD)
	info = plan
	for row in BASES:
		plan.sites.append(row.slice(0,5))
		plan.access.append([row[5],row[6]])


static func center(i: int) -> Vector2:
	return Vector2(BASES[i][1],BASES[i][2])


static func plot(p: Vector2) -> int:
	for i in BASES.size():
		var gap := (center(i)-p).abs()
		if (gap.x<=31 and gap.y<=26) or (gap.x<6 and p.y>=center(i).y and p.y<BASES[i][6]):
			return i
	return -1


func augment(data: Dictionary, offset: Vector2) -> Dictionary:
	var extra := []
	for i in BASES.size():
		for j in POSTS.size():
			var row: Array = POSTS[j]
			var at := center(i)+Vector2(row[0],row[1])-offset
			if not Rect2(0,0,256,256).has_point(at):
				continue
			var half := Vector2(row[2],row[3])*.5
			var ring := PackedVector2Array([at-half,at+Vector2(half.x,-half.y),at+half,at+Vector2(-half.x,half.y)])
			extra.append({"osm":-10-i*3-j,"type":19,"size_m":4.4,"flags":0,"pts":ring,
				"rings":[ring],"roof":Geometry2D.triangulate_polygon(ring),"label":row[5],"post":j})
	if extra.is_empty():
		return data
	return {"roads":data.roads,"buildings":data.buildings+extra}


func match_entry(b: Dictionary, offset: Vector2) -> Dictionary:
	var edge := 3
	var frac := .5
	var id: int = b.osm
	var slot := id
	if not b.has("post"):
		var low := 0
		var count := raw.decode_u32(4)
		var high := count
		while low<high:
			var mid := (low+high)>>1
			if raw.decode_s64(8+mid*RECORD)<id: low=mid+1
			else: high=mid
		# 같은 관계 ID 안에서 첫 꼭짓점을 공유하는 동도 각각 구분한다.
		var p:=Vector2i(((offset+b.pts[0])*10).round())
		var q:=Vector2i(((offset+b.pts[1])*10).round())
		var found := false
		while low<count:
			var k := 8+low*RECORD
			if raw.decode_s64(k)!=id: break
			if Vector2i(raw.decode_s32(k+8),raw.decode_s32(k+12))==p and Vector2i(raw.decode_s32(k+16),raw.decode_s32(k+20))==q:
				edge=raw.decode_u32(k+24)
				frac=raw.decode_float(k+28)
				slot=low
				found=true
				break
			low+=1
		if not found:return {}
	var ring: PackedVector2Array = b.rings[0]
	if edge>=ring.size() or not (frac>0 and frac<1):return {}
	var a := ring[edge-1]
	var c := ring[edge]
	var middle := a.lerp(c,frac)
	var normal := a.direction_to(c).orthogonal()
	if Geometry2D.is_point_in_polygon(middle+normal*.25,ring):
		normal = -normal
	var site := int(info.signs.get(str(id),-1))
	var role: String = TYPES[b.type-16]
	if b.has("post"):
		role=POSTS[b.post][4]
	elif site>=0:
		role=info.sites[site][4]
	else:
		var title := str(b.label)
		if "약국" in title or "병원" in title or "의원" in title: role="med"
		elif "마트" in title or "편의점" in title or "식당" in title: role="food"
		elif "경찰" in title or "파출소" in title: role="police"
		elif "창고" in title or "공장" in title: role="tools"
		elif b.type==16 and absi(hash(id))%9==0: role="store"
	var address := "%d_%d"%[id,slot]
	if address==preload("res://src/baegun/below_plan.gd").SHOP:
		role="food"
		b.label="청솔식당"
	elif Below.is_branch(str(b.label)):role="office"
	var width := minf(1.9,2.0*minf(a.distance_to(middle),c.distance_to(middle))-.05)
	return {"id":address,"site":site,"at":middle,"out":normal,"edge":edge,"width":width,"role":role,
		"title":info.sites[site][0] if site>=0 else (b.label if b.has("post") else (b.label if (Below.is_branch(str(b.label)) or "식당" in str(b.label)) else NAMES[role]))}
