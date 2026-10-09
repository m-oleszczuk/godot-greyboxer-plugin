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
var selected_vertex_index: int = -1
var selected_edge: Vector2i = Vector2i(-1, -1)

# Child collision nodes
var _static_body: StaticBody3D = null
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
func rebuild_mesh() -> void:
	if mesh_data == null:
		return
	
	if material_palette.is_empty():
		material_palette = GreyboxMaterials.get_default_palette(use_world_grid, grid_scale)
	
	var arr_mesh: ArrayMesh = mesh_data.to_array_mesh(material_palette)
	self.mesh = arr_mesh
	update_collision()
	mesh_updated.emit()

func _update_material_settings() -> void:
	for mat in material_palette:
		if mat is ShaderMaterial:
			mat.set_shader_parameter("world_triplanar", use_world_grid)
			mat.set_shader_parameter("grid_scale", grid_scale)

## Updates the attached StaticBody3D and CollisionShape3D
func update_collision() -> void:
	if not is_inside_tree():
		return
	
	var body_name: String = "CollisionBody"
	_static_body = get_node_or_null(body_name) as StaticBody3D
	
	if not generate_collision:
		if _static_body != null:
			_static_body.queue_free()
			_static_body = null
			_collision_shape = null
		return
	
	if _static_body == null:
		_static_body = StaticBody3D.new()
		_static_body.name = body_name
		add_child(_static_body)
		_static_body.owner = self.owner if self.owner != null else self
	
	if _collision_shape == null:
		_collision_shape = _static_body.get_node_or_null("CollisionShape3D") as CollisionShape3D
		if _collision_shape == null:
			_collision_shape = CollisionShape3D.new()
			_collision_shape.name = "CollisionShape3D"
			_static_body.add_child(_collision_shape)
			_collision_shape.owner = self.owner if self.owner != null else self
	
	if mesh == null:
		return
	
	if collision_type == CollisionType.TRIMESH:
		var shape: ConcavePolygonShape3D = ConcavePolygonShape3D.new()
		var faces: PackedVector3Array = mesh.get_faces()
		if not faces.is_empty():
			shape.set_faces(faces)
			_collision_shape.shape = shape
	else:
		var shape: ConvexPolygonShape3D = ConvexPolygonShape3D.new()
		if not mesh_data.vertices.is_empty():
			shape.points = mesh_data.vertices
			_collision_shape.shape = shape

# ----------------- Editing Operations -----------------

## Extrudes the selected face by a given distance
func extrude_selected_face(distance: float = 1.0) -> int:
	if selected_face_index < 0 or selected_face_index >= mesh_data.get_face_count():
		return -1
	
	var new_cap: int = GreyboxMeshOperations.extrude_face(mesh_data, selected_face_index, distance)
	sync_mesh_data_dict()
	rebuild_mesh()
	selected_face_index = new_cap
	return new_cap

## Insets the selected face by a given thickness
func inset_selected_face(inset_amount: float = 0.2) -> int:
	if selected_face_index < 0 or selected_face_index >= mesh_data.get_face_count():
		return -1
	
	var inner: int = GreyboxMeshOperations.inset_face(mesh_data, selected_face_index, inset_amount)
	sync_mesh_data_dict()
	rebuild_mesh()
	selected_face_index = inner
	return inner

## Bevels the selected face
func bevel_selected_face(bevel_amount: float = 0.1) -> int:
	if selected_face_index < 0 or selected_face_index >= mesh_data.get_face_count():
		return -1
	
	var res: int = GreyboxMeshOperations.bevel_face(mesh_data, selected_face_index, bevel_amount)
	sync_mesh_data_dict()
	rebuild_mesh()
	return res

## Subdivides the selected face into quads/triangles
func subdivide_selected_face() -> Array[int]:
	if selected_face_index < 0 or selected_face_index >= mesh_data.get_face_count():
		return []
	
	var new_faces: Array[int] = GreyboxMeshOperations.subdivide_face(mesh_data, selected_face_index)
	sync_mesh_data_dict()
	rebuild_mesh()
	return new_faces

## Deletes the selected face
func delete_selected_face() -> void:
	if selected_face_index < 0 or selected_face_index >= mesh_data.get_face_count():
		return
	
	GreyboxMeshOperations.delete_face(mesh_data, selected_face_index)
	selected_face_index = -1
	sync_mesh_data_dict()
	rebuild_mesh()

## Inverts the normal of the selected face
func flip_selected_face_normal() -> void:
	if selected_face_index < 0 or selected_face_index >= mesh_data.get_face_count():
		return
	
	GreyboxMeshOperations.flip_face_normal(mesh_data, selected_face_index)
	sync_mesh_data_dict()
	rebuild_mesh()

## Inverts all normals in the mesh (converts exterior building into interior room)
func flip_all_normals() -> void:
	GreyboxMeshOperations.flip_all_normals(mesh_data)
	sync_mesh_data_dict()
	rebuild_mesh()

## Assigns a material index to the selected face
func set_selected_face_material(material_id: int) -> void:
	if selected_face_index >= 0 and selected_face_index < mesh_data.get_face_count():
		mesh_data.set_face_material(selected_face_index, material_id)
		sync_mesh_data_dict()
		rebuild_mesh()

## Assigns a material index to the entire mesh
func set_mesh_material_all(material_id: int) -> void:
	for i in range(mesh_data.get_face_count()):
		mesh_data.set_face_material(i, material_id)
	sync_mesh_data_dict()
	rebuild_mesh()

# ----------------- Baking & Export -----------------

## Converts this GreyboxMesh3D into a permanent static MeshInstance3D node
func bake_to_static_mesh() -> MeshInstance3D:
	var static_mesh: MeshInstance3D = MeshInstance3D.new()
	static_mesh.name = self.name + "_Baked"
	static_mesh.transform = self.transform
	static_mesh.mesh = self.mesh.duplicate() if self.mesh != null else null
	
	if generate_collision:
		var body: StaticBody3D = StaticBody3D.new()
		body.name = "CollisionBody"
		var col_shape: CollisionShape3D = CollisionShape3D.new()
		col_shape.name = "CollisionShape3D"
		
		if collision_type == CollisionType.TRIMESH:
			var shape: ConcavePolygonShape3D = ConcavePolygonShape3D.new()
			shape.set_faces(static_mesh.mesh.get_faces())
			col_shape.shape = shape
		else:
			var shape: ConvexPolygonShape3D = ConvexPolygonShape3D.new()
			shape.points = mesh_data.vertices
			col_shape.shape = shape
		
		body.add_child(col_shape)
		static_mesh.add_child(body)
	
	if get_parent() != null:
		get_parent().add_child(static_mesh)
		static_mesh.owner = self.owner
	
	return static_mesh

## Exports this mesh directly to Wavefront .OBJ
func export_to_obj(file_path: String) -> bool:
	return GreyboxOBJExporter.export_mesh_data(mesh_data, file_path, self.name)
