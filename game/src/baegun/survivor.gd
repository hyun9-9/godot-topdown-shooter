extends RefCounted
## 프로필은 본인 저장에 속한다. 출신과 가족은 세계 기록에서 복구한다.
const SEX := ["male","female"]
const BUILD := ["slim","normal","muscular","chubby","heavy"]
const DEFAULT := {"name":"생존자","sex":"male","build":"normal"}
const SLOTS := ["user://baegun-v1.dat","user://baegun-2.dat","user://baegun-3.dat"]


static func valid(p: Variant) -> bool:
	return p is Dictionary and p.get("sex") in SEX and p.get("build") in BUILD \
			and p.get("name") is String and p.name.length() in range(1,13) \
			and p.name.strip_edges() == p.name and not "\n" in p.name and not "\r" in p.name


## 외형만 고정된 번호로 전달한다. 이름과 저장 경로는 개인 기록에 남긴다.
static func style(p: Dictionary) -> int:
	return SEX.find(p.sex) * BUILD.size() + BUILD.find(p.build)


static func appearance(index: int) -> Dictionary:
	return {"sex":SEX[index / BUILD.size()],"build":BUILD[index % BUILD.size()]}


static func skin(actor, profile: Dictionary) -> void:
	var body := actor.get_node("Model") as Node3D
	if body.current_sex != profile.sex or body.current_build != profile.build:
		body.set_appearance(profile.sex,profile.build)
