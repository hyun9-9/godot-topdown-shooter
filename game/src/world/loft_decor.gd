extends RefCounted
const WOOD:=["765339","796545","415853","644846"]
const LINEN:=["859d9a","ca8b56","647c99","958475"]

static func furnish(h:Node3D,kind:int,v:int)->void:
	var medical:=kind in [2,3]
	var workshop:=kind in [4,5,9]
	for side:int in [-1,1]:
		var x:=side*4.7
		var paint:String="c1d7d2" if medical else ("485c70" if kind==6 else WOOD[v])
		h._box(x,.62,-2,3.2,1.24,1.1,paint)
		h._box(x,1.25,-2,3.2,.08,1.1,"e9e4d9" if medical else "998979")
		for i in 4:
			var dx:=x+i*.76-1.14
			h._box(dx,.66,-1.44,.71,1.05,.045,"e4e2d3" if medical else "998a70")
			h._box(dx,.99,-1.41,.29,.055,.055,"353937")
			if medical:
				if i==1:
					h._box(dx,.66,-1.401,.42,.12,.03,"226a71")
					h._box(dx,.66,-1.40,.12,.42,.03,"226a71")
				else:
					for j in 3:
						h._box(dx,.45+j*.09,-1.41,.34,.033,.033,"849997")
				h._box(dx,1.39,-2,.48,.21,.59,["f1e7d0","5b8589","a5b8b4","e1955f"][i])
				h._box(dx,1.50,-2,.35,.02,.15,"f5f6e8")
			elif workshop: h._box(dx,1.36,-2,.56,.15,.65,"5b5e59" if i%2 else "af6339")
			else: h._box(dx,1.34,-1.96,.47,.1,.51,LINEN[(v+i)%4])
		x=side*4.5
		if workshop:
			for i in 5: h._box(x,.10,2.77+i*.34,3.22,.2,.24,"877151")
			for i in 3:
				var pos:=x-1.04+1.04*i
				h._box(pos,.57,3.45,.97,.74,1.56,"b28d59" if i!=1 else "917253")
				h._box(pos,.58,3.45,.12,.76,1.57,"d1b784")
				h._box(pos+.19,.96,3.24,.18,.024,.41,"ece5d0")
		elif kind==6 or (side>0 and not medical):
			for s in [-1,1]: h._box(x+s*1.35,.4,3.45,.35,.8,1.6,paint)
			h._box(x,.82,3.45,3.27,.12,1.75,paint)
			h._box(x,.95,3.89,.59,.14,.35,"363e43")
			h._box(x,1.13,3.89,.13,.41,.09,"565e5b")
			h._box(x,1.34,3.89,1.04,.59,.1,"262e31")
			h._box(x,1.34,3.83,.96,.48,.035,"739c99")
			h._box(x,.94,3.18,.84,.12,.26,"333736")
			h._box(x+.93,.91,3.45,.47,.055,.77,"ebe5cb")
			h._box(x-1,.99,3.33,.58,.22,.44,"47484a")
			h._box(x-1.22,1.27,3.48,.04,.44,.04,"2b2a29")
		else:
			h._box(x,.35,3.45,3.21,.66,1.63,paint)
			h._box(x,.70,3.45,3.18,.18,1.58,"e7e0cd")
			h._box(x+side*.98,.87,3.45,.72,.16,1.28,"faf3ea")
			h._box(x-side*.53,.80,3.45,2.06,.22,1.63,"78a7a4" if medical else LINEN[v])
			h._box(x+side*.36,.93,3.45,.15,.04,1.63,"ede6dd")
			if medical:
				h._box(x+side*1.49,.94,3,.05,1.88,.05,"a0adae")
				h._box(x+side*1.31,1.88,3,.41,.055,.055,"879393")
				h._box(x+side*1.16,1.66,3,.21,.38,.18,"def0e5")
