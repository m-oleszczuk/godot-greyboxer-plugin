@tool
class_name GreyboxMaterials
extends RefCounted

## Manages preset prototype materials and shader instances for Greyboxer.

const SHADER_PATH: String = "res://addons/greyboxer/materials/prototype_grid.gdshader"

# Standard industry palette for level blockout
const PRESET_COLORS: Array[Dictionary] = [
	{ "name": "Orange (Main/Blockout)", "color": Color(0.88, 0.45, 0.15), "id": 0 },
	{ "name": "Dark Slate (Walls)",     "color": Color(0.20, 0.22, 0.26), "id": 1 },
	{ "name": "Concrete (Floors)",      "color": Color(0.72, 0.74, 0.76), "id": 2 },
	{ "name": "Teal (Interactive)",    "color": Color(0.12, 0.65, 0.75), "id": 3 },
	{ "name": "Red (Hazard/Danger)",    "color": Color(0.85, 0.20, 0.20), "id": 4 },
	{ "name": "Yellow (Objective)",     "color": Color(0.92, 0.75, 0.12), "id": 5 },
	{ "name": "Green (Spawn/Safe)",     "color": Color(0.22, 0.75, 0.35), "id": 6 },
	{ "name": "Blue (Water/Jump)",      "color": Color(0.18, 0.40, 0.85), "id": 7 }
]

static var _cached_shader: Shader = null

static func get_shader() -> Shader:
	if _cached_shader == null:
		if ResourceLoader.exists(SHADER_PATH):
			_cached_shader = load(SHADER_PATH) as Shader
	return _cached_shader

static func create_material(color: Color, world_triplanar: bool = true, grid_scale: float = 1.0) -> ShaderMaterial:
	var mat: ShaderMaterial = ShaderMaterial.new()
	var sh: Shader = get_shader()
	if sh != null:
		mat.shader = sh
		mat.set_shader_parameter("base_color", color)
		mat.set_shader_parameter("world_triplanar", world_triplanar)
		mat.set_shader_parameter("grid_scale", grid_scale)
		mat.set_shader_parameter("sub_divisions", 4.0)
		mat.set_shader_parameter("grid_color", Color(1.0, 1.0, 1.0, 0.85))
		mat.set_shader_parameter("sub_grid_color", Color(1.0, 1.0, 1.0, 0.25))
		mat.set_shader_parameter("line_thickness", 0.02)
		mat.set_shader_parameter("sub_line_thickness", 0.01)
		mat.set_shader_parameter("checker_contrast", 0.06)
		mat.set_shader_parameter("roughness", 0.65)
		mat.set_shader_parameter("metallic", 0.0)
	else:
		# Fallback standard material if shader not loaded
		var std_mat: StandardMaterial3D = StandardMaterial3D.new()
		std_mat.albedo_color = color
		std_mat.roughness = 0.7
		return std_mat as Variant
	return mat

static func get_default_palette(world_triplanar: bool = true, grid_scale: float = 1.0) -> Array[Material]:
	var palette: Array[Material] = []
	for p in PRESET_COLORS:
		palette.append(create_material(p["color"], world_triplanar, grid_scale))
	return palette
