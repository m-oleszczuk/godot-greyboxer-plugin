@tool
class_name GreyboxMesh3D
extends MeshInstance3D

## Interactive 3D Greybox Mesh node for Godot 4.
## Supports in-engine editing, live collision generation, prototype materials, and baking.

signal mesh_updated()

enum CollisionType {
	TRIMESH = 0,
	CONVEX = 1
}

enum SelectionMode {
	OBJECT = 0,
	FACE = 1,
	EDGE = 2,
	VERTEX = 3
}

@export_group("Greyboxer")
## Serialized geometry data saved into the scene.
@export var mesh_data_dict: Dictionary = {}:
	set(value):
		mesh_data_dict = value
		if mesh_data == null:
			mesh_data = GreyboxMeshData.new()
		if not mesh_data_dict.is_empty():
			mesh_data.from_dict(mesh_data_dict)
		if is_inside_tree():
			rebuild_mesh()

@export var generate_collision: bool = true:
	set(value):
		generate_collision = value
		update_collision()

@export var collision_type: CollisionType = CollisionType.TRIMESH:
	set(value):
		collision_type = value
		update_collision()

@export_flags_3d_physics var collision_layer: int = 1:
	set(value):
		collision_layer = value
		if _static_body != null:
			_static_body.collision_layer = value
		elif _trigger_area != null:
			_trigger_area.collision_layer = value

@export_flags_3d_physics var collision_mask: int = 1:
	set(value):
		collision_mask = value
		if _static_body != null:
			_static_body.collision_mask = value
		elif _trigger_area != null:
			_trigger_area.collision_mask = value

## When enabled, generates an Area3D trigger volume instead of solid StaticBody3D
@export var is_trigger_volume: bool = false:
	set(value):
		is_trigger_volume = value
		update_collision()

@export var use_world_grid: bool = true:
	set(value):
		use_world_grid = value
		_update_material_settings()

@export var grid_scale: float = 1.0:
	set(value):
		grid_scale = maxf(0.1, value)
		_update_material_settings()

@export var material_palette: Array[Material] = []:
	set(value):
		material_palette = value
		rebuild_mesh()

# In-memory mesh representation
var mesh_data: GreyboxMeshData = GreyboxMeshData.new()

# Selection state in editor
var current_mode: SelectionMode = SelectionMode.FACE
var selected_face_index: int = -1
var selected_face_indices: Array[int] = []
var hovered_face_index: int = -1
var selected_vertex_index: int = -1
var selected_vertex_indices: Array[int] = []
var hovered_vertex_index: int = -1
var selected_edge: Vector2i = Vector2i(-1, -1)
var hovered_edge: Vector2i = Vector2i(-1, -1)

# Child collision nodes
var _static_body: StaticBody3D = null
var _trigger_area: Area3D = null
var _collision_shape: CollisionShape3D = null

func _enter_tree() -> void:
	if material_palette.is_empty():
		material_palette = GreyboxMaterials.get_default_palette(use_world_grid, grid_scale)
	
	if mesh_data_dict.is_empty() and mesh_data.get_vertex_count() == 0:
		# Initial default box shape
		set_mesh_data(GreyboxShapeGenerator.create_box(Vector3(2, 2, 2), true))
	else:
		rebuild_mesh()

func _ready() -> void:
	if not Engine.is_editor_hint() and mesh != null:
		_static_body = get_node_or_null("CollisionBody") as StaticBody3D
		_trigger_area = get_node_or_null("TriggerVolume") as Area3D
		var active_body: CollisionObject3D = _trigger_area if is_trigger_volume else _static_body
		_collision_shape = active_body.get_node_or_null("CollisionShape3D") as CollisionShape3D if active_body != null else null
		if generate_collision and (active_body == null or _collision_shape == null or _collision_shape.shape == null):
			update_collision()
		return
	rebuild_mesh()
	update_collision()

## Replaces the mesh data and updates visuals and collision
func set_mesh_data(new_data: GreyboxMeshData) -> void:
	mesh_data = new_data
	mesh_data_dict = mesh_data.to_dict()
	rebuild_mesh()

## Synchronizes mesh_data_dict from mesh_data
func sync_mesh_data_dict() -> void:
	mesh_data_dict = mesh_data.to_dict()

## Rebuilds the ArrayMesh from the polygon mesh_data
func rebuild_mesh(update_col: bool = true) -> void:
	if mesh_data == null:
		return
	
	if material_palette.is_empty():
		material_palette = GreyboxMaterials.get_default_palette(use_world_grid, grid_scale)
	
	var arr_mesh: ArrayMesh = mesh_data.to_array_mesh(material_palette)
	self.mesh = arr_mesh
	if update_col:
		update_collision()
	mesh_updated.emit()

func _update_material_settings() -> void:
	for mat in material_palette:
		if mat is ShaderMaterial:
			mat.set_shader_parameter("world_triplanar", use_world_grid)
			mat.set_shader_parameter("grid_scale", grid_scale)

## Updates the attached StaticBody3D and CollisionShape3D
## Updates the attached StaticBody3D or Area3D trigger and CollisionShape3D
func update_collision() -> void:
	if not is_inside_tree():
		return
	
	var static_name: String = "CollisionBody"
	var trigger_name: String = "TriggerVolume"
	
	_static_body = get_node_or_null(static_name) as StaticBody3D
	_trigger_area = get_node_or_null(trigger_name) as Area3D
	
	if not generate_collision:
		if _static_body != null:
			_static_body.queue_free()
			_static_body = null
		if _trigger_area != null:
			_trigger_area.queue_free()
			_trigger_area = null
		_collision_shape = null
		return
	
	var parent_body: CollisionObject3D = null
	
	if is_trigger_volume:
		if _static_body != null:
			_static_body.queue_free()
			_static_body = null
		if _trigger_area == null:
			_trigger_area = Area3D.new()
			_trigger_area.name = trigger_name
			add_child(_trigger_area)
			_trigger_area.owner = self.owner if self.owner != null else self
		parent_body = _trigger_area
	else:
		if _trigger_area != null:
			_trigger_area.queue_free()
			_trigger_area = null
		if _static_body == null:
			_static_body = StaticBody3D.new()
			_static_body.name = static_name
			add_child(_static_body)
			_static_body.owner = self.owner if self.owner != null else self
		parent_body = _static_body
	
	parent_body.collision_layer = collision_layer
	parent_body.collision_mask = collision_mask
	
	_collision_shape = parent_body.get_node_or_null("CollisionShape3D") as CollisionShape3D
	if _collision_shape == null:
		_collision_shape = CollisionShape3D.new()
		_collision_shape.name = "CollisionShape3D"
		parent_body.add_child(_collision_shape)
		_collision_shape.owner = self.owner if self.owner != null else self
	
	if mesh == null:
		return
	
	_collision_shape.shape = _build_collision_shape_resource(mesh)

## Builds a trimesh or convex Shape3D from the given Mesh / mesh_data
func _build_collision_shape_resource(target_mesh: Mesh) -> Shape3D:
	if collision_type == CollisionType.TRIMESH:
		if target_mesh == null:
			return null
		var faces: PackedVector3Array = target_mesh.get_faces()
		if faces.is_empty():
			return null
		var shape: ConcavePolygonShape3D = ConcavePolygonShape3D.new()
		shape.set_faces(faces)
		return shape
	else:
		if mesh_data == null or mesh_data.vertices.is_empty():
			return null
		var shape: ConvexPolygonShape3D = ConvexPolygonShape3D.new()
		shape.points = mesh_data.vertices
		return shape

# ----------------- Editing Operations -----------------

func _get_target_faces() -> Array[int]:
	if mesh_data == null:
		return []
	var face_count: int = mesh_data.get_face_count()
	var raw: Array[int] = []
	if not selected_face_indices.is_empty():
		raw = selected_face_indices
	elif selected_face_index >= 0:
		raw = [selected_face_index]
	var targets: Array[int] = []
	for f_idx in raw:
		if f_idx >= 0 and f_idx < face_count and not targets.has(f_idx):
			targets.append(f_idx)
	return targets

## Extrudes the selected face(s) by a given distance
func extrude_selected_face(distance: float = 1.0) -> int:
	var targets: Array[int] = _get_target_faces()
	if targets.is_empty():
		return -1
	
	var new_caps: Array[int] = GreyboxMeshOperations.extrude_faces(mesh_data, targets, distance)
	if new_caps.is_empty():
		return -1
	
	if not selected_face_indices.is_empty():
		selected_face_indices = new_caps.duplicate()
	selected_face_index = new_caps[-1]
	sync_mesh_data_dict()
	rebuild_mesh()
	return selected_face_index

## Insets the selected face(s) by a given thickness
func inset_selected_face(inset_amount: float = 0.2) -> int:
	var targets: Array[int] = _get_target_faces()
	if targets.is_empty():
		return -1
	
	var last_inner: int = -1
	var new_sel: Array[int] = []
	for f_idx in targets:
		var inner: int = GreyboxMeshOperations.inset_face(mesh_data, f_idx, inset_amount)
		if inner >= 0:
			last_inner = inner
			new_sel.append(inner)
	if new_sel.is_empty():
		return -1
	
	if not selected_face_indices.is_empty():
		selected_face_indices = new_sel
	selected_face_index = last_inner
	sync_mesh_data_dict()
	rebuild_mesh()
	return last_inner

## Bevels the selected face(s) cleanly inward with optional multi-segment rounding
func bevel_selected_face(bevel_amount: float = 0.1, segments: int = 1) -> int:
	var targets: Array[int] = _get_target_faces()
	if targets.is_empty():
		return -1
	
	var new_sel: Array[int] = GreyboxMeshOperations.bevel_faces(mesh_data, targets, bevel_amount, segments)
	if new_sel.is_empty():
		return -1
	
	if not selected_face_indices.is_empty():
		selected_face_indices = new_sel
	selected_face_index = new_sel[-1]
	sync_mesh_data_dict()
	rebuild_mesh()
	return selected_face_index

## Subdivides the selected face(s) into quads/triangles
func subdivide_selected_face() -> Array[int]:
	var targets: Array[int] = _get_target_faces()
	if targets.is_empty():
		return []
	
	var all_new_faces: Array[int] = []
	for f_idx in targets:
		var new_faces: Array[int] = GreyboxMeshOperations.subdivide_face(mesh_data, f_idx)
		all_new_faces.append_array(new_faces)
	sync_mesh_data_dict()
	rebuild_mesh()
	return all_new_faces

## Deletes the selected face(s)
func delete_selected_face() -> void:
	var targets: Array[int] = _get_target_faces()
	if targets.is_empty():
		return
	
	GreyboxMeshOperations.delete_faces(mesh_data, targets)
	selected_face_index = -1
	selected_face_indices.clear()
	sync_mesh_data_dict()
	rebuild_mesh()

## Inverts the normal of the selected face(s)
func flip_selected_face_normal() -> void:
	var targets: Array[int] = _get_target_faces()
	if targets.is_empty():
		return
	
	for f_idx in targets:
		GreyboxMeshOperations.flip_face_normal(mesh_data, f_idx)
	sync_mesh_data_dict()
	rebuild_mesh()

## Inverts all normals in the mesh (converts exterior building into interior room)
func flip_all_normals() -> void:
	GreyboxMeshOperations.flip_all_normals(mesh_data)
	sync_mesh_data_dict()
	rebuild_mesh()

## Assigns a material index to the selected face(s)
func set_selected_face_material(material_id: int) -> void:
	var targets: Array[int] = _get_target_faces()
	if targets.is_empty():
		return
	
	for f_idx in targets:
		mesh_data.set_face_material(f_idx, material_id)
	sync_mesh_data_dict()
	rebuild_mesh()

## Assigns a material index to the entire mesh
func set_mesh_material_all(material_id: int) -> void:
	for i in range(mesh_data.get_face_count()):
		mesh_data.set_face_material(i, material_id)
	sync_mesh_data_dict()
	rebuild_mesh()

## Rotates the mesh geometry directly around its pivot point
func rotate_geometry(axis: Vector3, angle_degrees: float) -> void:
	GreyboxMeshOperations.rotate_mesh(mesh_data, axis, angle_degrees, Vector3.ZERO)
	sync_mesh_data_dict()
	rebuild_mesh()

## Rotates the Node3D transform around a given axis in degrees
func rotate_object(axis: Vector3, angle_degrees: float) -> void:
	rotate(axis.normalized(), deg_to_rad(angle_degrees))

## Moves selected face(s) along their normal (Push / Pull)
func push_pull_selected_face(distance: float = 1.0) -> void:
	var targets: Array[int] = _get_target_faces()
	if targets.is_empty():
		return
	GreyboxMeshOperations.push_pull_faces(mesh_data, targets, distance)
	sync_mesh_data_dict()
	rebuild_mesh()

## Bridges two selected faces (when selected_face_indices has size 2)
func bridge_selected_faces() -> bool:
	if mesh_data == null or selected_face_indices.size() != 2:
		return false
	var new_faces: Array[int] = GreyboxMeshOperations.bridge_faces(
		mesh_data,
		selected_face_indices[0],
		selected_face_indices[1]
	)
	if new_faces.is_empty():
		return false
	selected_face_indices = new_faces
	selected_face_index = new_faces[-1]
	sync_mesh_data_dict()
	rebuild_mesh()
	return true

## Chamfers or bevels the currently selected edge by amount and segments (1..6). Returns the first new bevel face index, or -1 if invalid.
func bevel_selected_edge(amount: float = 0.15, segments: int = 1) -> int:
	if mesh_data == null or selected_edge.x < 0 or selected_edge.y < 0:
		return -1
	var chamfer_face: int = GreyboxMeshOperations.bevel_edge(mesh_data, selected_edge, amount, segments)
	if chamfer_face < 0:
		return -1
	selected_edge = Vector2i(-1, -1)
	selected_face_index = chamfer_face
	selected_face_indices = [chamfer_face]
	sync_mesh_data_dict()
	rebuild_mesh()
	return chamfer_face

## Extracts selected face(s) into a new GreyboxMeshData and removes them from this mesh
func detach_selected_faces() -> GreyboxMeshData:
	var targets: Array[int] = _get_target_faces()
	if targets.is_empty():
		return GreyboxMeshData.new()
	var detached: GreyboxMeshData = GreyboxMeshOperations.detach_faces(mesh_data, targets)
	if detached.get_face_count() == 0:
		return detached
	selected_face_index = -1
	selected_face_indices.clear()
	sync_mesh_data_dict()
	rebuild_mesh()
	return detached

## Snaps all vertices to the specified grid increment (e.g. 0.25m, 0.5m, 1.0m)
func snap_to_grid(grid_size: float = 0.5) -> int:
	if mesh_data == null:
		return 0
	var count: int = GreyboxMeshOperations.snap_to_grid(mesh_data, grid_size)
	if count > 0:
		sync_mesh_data_dict()
		rebuild_mesh()
		update_gizmos()
	return count

## Repositions pivot without moving the mesh in world space
## 0: Bottom-Center, 1: Center, 2: Top-Center
func set_pivot(pivot_mode: int) -> void:
	if mesh_data == null or mesh_data.vertices.is_empty():
		return
	var aabb: AABB = mesh_data.get_bounds()
	var center: Vector3 = aabb.get_center()
	var offset: Vector3 = Vector3.ZERO
	match pivot_mode:
		0: # Bottom-Center
			offset = Vector3(center.x, aabb.position.y, center.z)
		1: # Geometric Center
			offset = center
		2: # Top-Center
			offset = Vector3(center.x, aabb.position.y + aabb.size.y, center.z)
	
	if offset.length_squared() < 0.000001:
		return
	
	for i in range(mesh_data.vertices.size()):
		mesh_data.vertices[i] -= offset
	
	if is_inside_tree():
		global_position += global_transform.basis * offset
	else:
		position += transform.basis * offset
	
	sync_mesh_data_dict()
	rebuild_mesh()
	if is_inside_tree():
		update_gizmos()

## Selects all faces in this mesh
func select_all_faces() -> void:
	if mesh_data == null:
		return
	selected_face_indices.clear()
	for i in range(mesh_data.get_face_count()):
		selected_face_indices.append(i)
	selected_face_index = 0 if not selected_face_indices.is_empty() else -1

## Inverts the current face selection
func invert_face_selection() -> void:
	if mesh_data == null:
		return
	var new_sel: Array[int] = []
	for i in range(mesh_data.get_face_count()):
		if not selected_face_indices.has(i) and i != selected_face_index:
			new_sel.append(i)
	selected_face_indices = new_sel
	selected_face_index = selected_face_indices[-1] if not selected_face_indices.is_empty() else -1

## Selects all faces that share the given material id
func select_faces_by_material(mat_id: int) -> void:
	if mesh_data == null:
		return
	selected_face_indices.clear()
	for i in range(mesh_data.get_face_count()):
		if mesh_data.get_face_material(i) == mat_id:
			selected_face_indices.append(i)
	selected_face_index = selected_face_indices[-1] if not selected_face_indices.is_empty() else -1

## Clears all current selection state
func clear_selection() -> void:
	selected_face_index = -1
	selected_face_indices.clear()
	selected_vertex_index = -1
	selected_vertex_indices.clear()
	selected_edge = Vector2i(-1, -1)

## Returns detailed metric and geometric information about a face
func get_face_info(face_idx: int) -> Dictionary:
	if mesh_data == null or face_idx < 0 or face_idx >= mesh_data.get_face_count():
		return {}
	var normal: Vector3 = mesh_data.get_face_normal(face_idx)
	var center: Vector3 = mesh_data.get_face_center(face_idx)
	var area: float = GreyboxMeshOperations.get_face_area(mesh_data, face_idx)
	var dims: Vector2 = GreyboxMeshOperations.get_face_dimensions(mesh_data, face_idx)
	var mat_id: int = mesh_data.get_face_material(face_idx)
	var mat_name: String = "Material %d" % mat_id
	if mat_id >= 0 and mat_id < GreyboxMaterials.PRESET_COLORS.size():
		mat_name = GreyboxMaterials.PRESET_COLORS[mat_id]["name"]
	return {
		"face_idx": face_idx,
		"normal": normal,
		"center": center,
		"area": area,
		"dimensions": dims,
		"material_id": mat_id,
		"material_name": mat_name,
		"vertex_count": mesh_data.get_face_indices(face_idx).size()
	}

# ----------------- Baking & Export -----------------

## Converts this GreyboxMesh3D into a permanent static MeshInstance3D node
func bake_to_static_mesh() -> MeshInstance3D:
	var static_mesh: MeshInstance3D = MeshInstance3D.new()
	static_mesh.name = self.name + "_Baked"
	static_mesh.transform = self.transform
	static_mesh.mesh = self.mesh.duplicate() if self.mesh != null else null
	
	var body: CollisionObject3D = null
	var col_shape: CollisionShape3D = null
	
	if generate_collision and static_mesh.mesh != null:
		var built_shape: Shape3D = _build_collision_shape_resource(static_mesh.mesh)
		if built_shape != null:
			if is_trigger_volume:
				body = Area3D.new()
				body.name = "TriggerVolume"
			else:
				body = StaticBody3D.new()
				body.name = "CollisionBody"
			body.collision_layer = collision_layer
			body.collision_mask = collision_mask
			
			col_shape = CollisionShape3D.new()
			col_shape.name = "CollisionShape3D"
			col_shape.shape = built_shape
			
			body.add_child(col_shape)
			static_mesh.add_child(body)
	
	if get_parent() != null:
		get_parent().add_child(static_mesh)
		static_mesh.owner = self.owner
		if body != null:
			body.owner = self.owner
		if col_shape != null:
			col_shape.owner = self.owner
	
	return static_mesh

## Exports this mesh directly to Wavefront .OBJ
func export_to_obj(file_path: String) -> bool:
	return GreyboxOBJExporter.export_mesh_data(mesh_data, file_path, self.name)
