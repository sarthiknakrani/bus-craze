extends RefCounted
## Imported skinned character animation, baked offline to a compact vertex
## animation texture. One MultiMesh per color; no per-passenger skeletons.
const CACHE_PATH := "res://assets/prebaked/busjam_passenger_vat.res"
const SHADER := preload("res://shaders/busjam_passenger_vat.gdshader")
# Visual cadence only. The track simulation retains its original velocity.
# Keep the two steps in each run cycle readable at normal and sprint speeds.
const STRIDE_CYCLE_DISTANCE: float = 2.35
const MAX_STRIDE_CYCLES_PER_SECOND: float = 1.65
const STRIDE_BLEND_IN: float = 0.15
const STRIDE_BLEND_OUT: float = 0.18

static func stride_phase_delta(distance:float, delta:float) -> float:
	return minf(maxf(0.0,distance)/STRIDE_CYCLE_DISTANCE,maxf(0.0,delta)*MAX_STRIDE_CYCLES_PER_SECOND)

static var _cache: Resource = null
static var _materials: Dictionary = {}
static func install_cache(c:Resource) -> bool:
	if c==null or not c.payload.has("mesh") or not c.payload.has("positions") or not c.payload.has("normals"):
		return false
	_cache=c
	return true

static func get_cache() -> Resource:
	if _cache == null and ResourceLoader.exists(CACHE_PATH):
		_cache=ResourceLoader.load(CACHE_PATH)
	return _cache
static func is_available() -> bool:
	var c:=get_cache()
	return c!=null and c.payload.has("mesh") and c.payload.has("positions") and c.payload.has("normals")
static func get_mesh() -> ArrayMesh:
	return get_cache().payload["mesh"] as ArrayMesh
static func get_material(cid:String) -> ShaderMaterial:
	if _materials.has(cid):return _materials[cid]
	var mat:=ShaderMaterial.new()
	mat.shader=SHADER
	var data:Dictionary=get_cache().payload
	mat.set_shader_parameter("pose_positions",data.positions)
	mat.set_shader_parameter("pose_normals",data.normals)
	mat.set_shader_parameter("pose_width",data.width)
	mat.set_shader_parameter("pose_frames",data.frames)
	mat.set_shader_parameter("albedo_color",BusVisual3D.busjam_color(cid))
	_materials[cid]=mat
	return mat
