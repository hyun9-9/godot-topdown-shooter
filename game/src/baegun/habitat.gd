extends RefCounted
## 세대의 사연과 색을 건물 번호, 층, 보관함 순번만으로 정한다.
## 저장하거나 전송하지 않아도 방장과 손님, 파밍이 같은 집을 본다.
## 주택은 보관함 네 개가 한 세대이고 순번대로 주방, 침실, 거실 겸 작업 공간, 욕실이 된다.
const PROFILES: Array[String] = ["single","family","prepper","looted","ordinary"]
const SPACES: Array[String] = ["kitchen","bedroom","living","bath"]
const START := "1068984842_" # 청솔아파트 103동의 건물 번호. 시작하는 첫 세대는 약탈하지 않는다.
# 벽지색, 포인트 벽지색, 벽지 무늬, 포인트 무늬
const PAPERS := [["e6ddc8","8a9c7c",0,0],["d3dac9","b0896a",2,3],["e3d0c0","8f5f58",1,0],["c9d0d3","50607a",0,1],
	["e8dcb6","9a7450",2,3],["cfc7b9","5f625f",1,0],["d8cfd8","77698a",2,1]]
# 바닥 무늬와 색. 번호는 finish.gdshader와 같다.
const FLOORS := [[1,"d0ab68"],[2,"a87e52"],[1,"c4aa84"],[2,"76543a"],[3,"cfc8b9"]]
const WOODS := [["875b39","b98a5c"],["b28d62","d9b98c"],["5b4030","8a6549"],["d6cdbc","f0eadb"],["96643c","c79a68"]]
const CLOTHS := [["5f7f9a","dbe2e2"],["b5614c","ecd9bf"],["6c8768","e3e2c6"],["c79a9b","f1e4dc"],["d3aa55","6b5a48"],["4b5566","b9bfc4"]]
# 용도별 벽 색과 무늬, 바닥 무늬와 색
const PLACES := {"store":["dcd8cb","c4793f",0,5,7,"c9c6b8"],"food":["e4e1d5","7fa08c",4,4,7,"d4cfbd"],
	"med":["d9e4dd","8fb3a8",4,5,7,"b9cbbf"],"office":["d5d3ca","6e7f8c",0,1,6,"6f7a80"],
	"police":["d3d6d4","4c6485",5,5,4,"a7a89f"],"rescue":["dcd6cc","b4573f",5,5,4,"aaa598"],
	"station":["d8d4c6","5d7f86",4,5,4,"b3ad9d"],"barracks":["d6d3bf","7c8b72",5,5,7,"8f9a86"],
	"arms":["b6b7ab","7a8467",6,6,5,"83867c"],"tools":["b9b5a9","8d7a5c",6,7,5,"8a8880"],
	"industrial":["b3b6b4","6d8290",7,6,5,"7f8583"],"parts":["b8b2a6","86654a",6,7,5,"86827a"]}


static func household(slot: int) -> int:
	return maxi(slot,0)>>2


static func space(slot: int) -> String:
	return SPACES[maxi(slot,0)&3]


static func number(floor_id: int, slot: int) -> int:
	return (floor_id+1)*100+household(slot)+1


# 이어진 층과 집의 해시가 비슷하면 사연도 겹치므로 비트를 섞는다.
static func scramble(text: String) -> int:
	var n: int=text.hash()
	n=((n^(n>>15))*2246822519)&0xffffffff
	n=((n^(n>>13))*3266489917)&0xffffffff
	return n^(n>>16)


# 다섯 층마다 사연 순서를 새로 섞는다. 옆집과 바로 위아래 집은 같은 묶음 안에서 겹치지 않는다.
static func profile(id: String, floor_id: int, slot: int) -> String:
	var deck: Array=PROFILES.duplicate()
	var roll: int=scramble("%s/%d"%[id,floori(floor_id/5.0)])
	for i in range(deck.size()-1,0,-1):
		var j: int=(roll&0xff)%(i+1)
		roll>>=8
		var kept: String=deck[i]
		deck[i]=deck[j]
		deck[j]=kept
	var home: int=household(slot)
	var story: String=deck[posmod(floor_id*2+home,deck.size())]
	if story=="looted" and floor_id==0 and home==0 and id.begins_with(START):return "ordinary"
	return story


# 방 하나의 색과 재질. 주택이 아니면 사연은 비워 두고 용도에 맞는 값을 쓴다.
static func look(id: String, floor_id: int, slot: int, role: String) -> Dictionary:
	var home: int=household(slot)
	var own: int=scramble("%s:%d:%d"%[id,floor_id,home])
	var turn: int=scramble(id)%9973
	var wood: Array=WOODS[own%WOODS.size()]
	var cloth: Array=CLOTHS[(own>>5)%CLOTHS.size()]
	var result := {"story":"","home":home,"number":number(floor_id,slot),"seed":own,"wear":0,
		"wood":wood[0],"grain":wood[1],"cloth":cloth[0],"cloth2":cloth[1]}
	if role!="home":
		var place: Array=PLACES.get(role,PLACES.store)
		result.merge({"paper":place[0],"accent":place[1],"print":place[2],"motif":place[3],"floor":place[4],"hue":place[5]})
		return result
	var paper: Array=PAPERS[(turn+floor_id*3+home*2)%PAPERS.size()]
	var ground: Array=FLOORS[(turn+floor_id*2+home)%FLOORS.size()]
	result.merge({"paper":paper[0],"accent":paper[1],"print":paper[2],"motif":paper[3],"floor":ground[0],"hue":ground[1]})
	var story: String=profile(id,floor_id,slot)
	result.story=story
	result.wear=3 if story=="looted" else (1 if story in ["single","prepper"] else 0)
	return result
