extends RefCounted
## 셀마다 다시 굽지 않는다. RG는 접선 공간 법선, B는 거칠기, A는 틈의 차폐율 반전값.
const SIDE := 256
static var _map: ImageTexture


static func texture() -> ImageTexture:
	if _map:
		return _map
	var cells := FastNoiseLite.new()
	cells.seed = 103
	cells.noise_type = FastNoiseLite.TYPE_CELLULAR
	cells.cellular_return_type = FastNoiseLite.RETURN_DISTANCE2_SUB
	cells.fractal_type = FastNoiseLite.FRACTAL_NONE
	cells.frequency = .034
	cells.domain_warp_enabled = true
	cells.domain_warp_amplitude = 8.0
	cells.domain_warp_frequency = .056
	var grain := FastNoiseLite.new()
	grain.seed = 47
	grain.frequency = .085
	var joints := cells.get_seamless_image(SIDE,SIDE).get_data()
	var sand := grain.get_seamless_image(SIDE,SIDE).get_data()
	var height := PackedFloat32Array()
	height.resize(SIDE*SIDE)
	var pixels := PackedByteArray()
	pixels.resize(SIDE*SIDE*4)
	for i in height.size():
		var split := 1.0-smoothstep(.012,.16,joints[i]/255.)
		var grit := sand[i]/255.
		height[i] = 1.45*grit-2.3*split
		pixels[4*i+2] = roundi(255.*minf(.99,.48+.4*grit+.23*split))
		pixels[4*i+3] = roundi(255.*(1.-.51*split))
	# 가장자리 차분은 반대편에서 읽어 법선도 이음새 없이 잇는다.
	for z in SIDE:
		for x in SIDE:
			var i := z*SIDE+x
			var dx := height[z*SIDE+posmod(x-1,SIDE)]-height[z*SIDE+(x+1)%SIDE]
			var dz := height[posmod(i-SIDE,height.size())]-height[(i+SIDE)%height.size()]
			var normal := Vector3(dx,dz,2.).normalized()
			pixels[4*i] = roundi(127.5*(normal.x+1.))
			pixels[4*i+1] = roundi(127.5*(normal.y+1.))
	var image := Image.create_from_data(SIDE,SIDE,false,Image.FORMAT_RGBA8,pixels)
	image.generate_mipmaps()
	_map = ImageTexture.create_from_image(image)
	return _map
