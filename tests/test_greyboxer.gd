@tool
extends SceneTree

func _init() -> void:
	print("\n==========================================")
	print(" RUNNING GREYBOXER TEST SUITE (GODOT 4.7) ")
	print("==========================================\n")
	
	var passed: int = 0
	var failed: int = 0
	
	# Test 1: Shape Generator - Box
	var box: GreyboxMeshData = GreyboxShapeGenerator.create_box(Vector3(2, 3, 4), true)
	if box.get_vertex_count() == 8 and box.get_face_count() == 6:
		print("  [PASS] create_box: 8 vertices, 6 faces")
		passed += 1
	else:
		push_error("  [FAIL] create_box counts unexpected: verts=%d, faces=%d" % [box.get_vertex_count(), box.get_face_count()])
		failed += 1
	
	# Test 2: Shape Generator - Stairs
	var stairs: GreyboxMeshData = GreyboxShapeGenerator.create_stairs(2.0, 2.0, 3.0, 6)
	if stairs.get_vertex_count() > 0 and stairs.get_face_count() > 6:
		print("  [PASS] create_stairs: %d vertices, %d faces" % [stairs.get_vertex_count(), stairs.get_face_count()])
		passed += 1
	else:
		push_error("  [FAIL] create_stairs failed")
		failed += 1
	
	# Test 3: Shape Generator - Ramp
	var ramp: GreyboxMeshData = GreyboxShapeGenerator.create_ramp(2.0, 1.5, 3.0)
	if ramp.get_vertex_count() == 6 and ramp.get_face_count() == 5:
		print("  [PASS] create_ramp: 6 vertices, 5 faces")
		passed += 1
	else:
		push_error("  [FAIL] create_ramp failed")
		failed += 1
	
	# Test 4: Shape Generator - Arch
	var arch: GreyboxMeshData = GreyboxShapeGenerator.create_arch(2.0, 0.5, 1.0, 180.0, 8, 1.0)
	if arch.get_vertex_count() > 0 and arch.get_face_count() > 10:
		print("  [PASS] create_arch: %d vertices, %d faces" % [arch.get_vertex_count(), arch.get_face_count()])
		passed += 1
	else:
		push_error("  [FAIL] create_arch failed")
		failed += 1
	
	# Test 5: Shape Generator - Cylinder
	var cyl: GreyboxMeshData = GreyboxShapeGenerator.create_cylinder(1.0, 2.0, 12, true)
	if cyl.get_vertex_count() == 24 and cyl.get_face_count() == 14: # 12 side quads + 2 caps
		print("  [PASS] create_cylinder: 24 vertices, 14 faces")
		passed += 1
	else:
		push_error("  [FAIL] create_cylinder counts: verts=%d, faces=%d" % [cyl.get_vertex_count(), cyl.get_face_count()])
		failed += 1
	
	# Test 6: Shape Generator - Pipe
	var pipe: GreyboxMeshData = GreyboxShapeGenerator.create_pipe(1.2, 0.8, 2.0, 8, true)
	if pipe.get_vertex_count() == 32 and pipe.get_face_count() == 32: # 4 quads per segment * 8 = 32
		print("  [PASS] create_pipe: 32 vertices, 32 faces")
		passed += 1
	else:
		push_error("  [FAIL] create_pipe failed: verts=%d, faces=%d" % [pipe.get_vertex_count(), pipe.get_face_count()])
		failed += 1
	
	# Test 7: Shape Generator - Doorway
	var door: GreyboxMeshData = GreyboxShapeGenerator.create_doorway_wall(4.0, 3.0, 0.4, 1.2, 2.2)
	if door.get_vertex_count() == 24 and door.get_face_count() == 18:
		print("  [PASS] create_doorway_wall: 24 vertices, 18 faces")
		passed += 1
	else:
		push_error("  [FAIL] create_doorway_wall failed: verts=%d, faces=%d" % [door.get_vertex_count(), door.get_face_count()])
		failed += 1
	
	# Test 8: Extrude Face
	var box_extrude: GreyboxMeshData = GreyboxShapeGenerator.create_box(Vector3(2, 2, 2), false)
	var initial_faces: int = box_extrude.get_face_count()
	var initial_verts: int = box_extrude.get_vertex_count()
	# Extrude top face (face 4)
	var new_cap: int = GreyboxMeshOperations.extrude_face(box_extrude, 4, 1.5)
	if box_extrude.get_face_count() == initial_faces + 4 and box_extrude.get_vertex_count() == initial_verts + 4:
		print("  [PASS] extrude_face: added 4 side quads, cap at %d" % new_cap)
		passed += 1
	else:
		push_error("  [FAIL] extrude_face counts: faces=%d, verts=%d" % [box_extrude.get_face_count(), box_extrude.get_vertex_count()])
		failed += 1
	
	# Test 9: Inset Face
	var box_inset: GreyboxMeshData = GreyboxShapeGenerator.create_box(Vector3(2, 2, 2), false)
	var inset_face: int = GreyboxMeshOperations.inset_face(box_inset, 0, 0.3)
	if box_inset.get_face_count() == 6 + 4 and box_inset.get_vertex_count() == 8 + 4:
		print("  [PASS] inset_face: added 4 border quads, inner face at %d" % inset_face)
		passed += 1
	else:
		push_error("  [FAIL] inset_face counts: faces=%d, verts=%d" % [box_inset.get_face_count(), box_inset.get_vertex_count()])
		failed += 1
	
	# Test 10: Subdivide Face
	var box_subdiv: GreyboxMeshData = GreyboxShapeGenerator.create_box(Vector3(2, 2, 2), false)
	var sub_faces: Array[int] = GreyboxMeshOperations.subdivide_face(box_subdiv, 0)
	if sub_faces.size() == 4 and box_subdiv.get_face_count() == 6 + 3:
		print("  [PASS] subdivide_face: quad split into 4 quads")
		passed += 1
	else:
		push_error("  [FAIL] subdivide_face failed: count=%d" % box_subdiv.get_face_count())
		failed += 1
	
	# Test 11: Flip Normal
	var box_flip: GreyboxMeshData = GreyboxShapeGenerator.create_box(Vector3(2, 2, 2), false)
	var norm_before: Vector3 = box_flip.get_face_normal(0)
	GreyboxMeshOperations.flip_face_normal(box_flip, 0)
	var norm_after: Vector3 = box_flip.get_face_normal(0)
	if norm_before.is_equal_approx(-norm_after):
		print("  [PASS] flip_face_normal: successfully inverted normal")
		passed += 1
	else:
		push_error("  [FAIL] flip_face_normal failed: before=%s, after=%s" % [norm_before, norm_after])
		failed += 1
	
	# Test 12: Delete Face
	var box_del: GreyboxMeshData = GreyboxShapeGenerator.create_box(Vector3(2, 2, 2), false)
	GreyboxMeshOperations.delete_face(box_del, 0)
	if box_del.get_face_count() == 5:
		print("  [PASS] delete_face: 6 faces -> 5 faces")
		passed += 1
	else:
		push_error("  [FAIL] delete_face failed: faces=%d" % box_del.get_face_count())
		failed += 1
	
	# Test 13: Raycast
	var box_ray: GreyboxMeshData = GreyboxShapeGenerator.create_box(Vector3(2, 2, 2), false)
	# Ray from (0, 0, 5) aiming towards -Z
	var hit: Dictionary = box_ray.raycast(Vector3(0, 0, 5), Vector3(0, 0, -1))
	if hit.get("hit", false) and hit.get("face_idx") == 0: # Front face is +Z (z=1)
		print("  [PASS] raycast: hit face %d at point %s" % [hit.get("face_idx"), hit.get("point")])
		passed += 1
	else:
		push_error("  [FAIL] raycast failed: hit=%s" % str(hit))
		failed += 1
	
	# Test 14: ArrayMesh Generation
	var arr_mesh: ArrayMesh = box.to_array_mesh()
	if arr_mesh != null and arr_mesh.get_surface_count() > 0:
		print("  [PASS] to_array_mesh: generated %d surfaces" % arr_mesh.get_surface_count())
		passed += 1
	else:
		push_error("  [FAIL] to_array_mesh failed")
		failed += 1
	
	# Test 15: Serialization roundtrip
	var dict_data: Dictionary = box.to_dict()
	var restored: GreyboxMeshData = GreyboxMeshData.new()
	restored.from_dict(dict_data)
	if restored.get_vertex_count() == box.get_vertex_count() and restored.get_face_count() == box.get_face_count():
		print("  [PASS] Serialization roundtrip: to_dict/from_dict intact")
		passed += 1
	else:
		push_error("  [FAIL] Serialization roundtrip failed")
		failed += 1
	
	# Test 16: OBJ Export
	var export_path: String = "res://tests/test_output.obj"
	var exported: bool = GreyboxOBJExporter.export_mesh_data(box, ProjectSettings.globalize_path(export_path), "TestBox")
	if exported and FileAccess.file_exists(export_path):
		print("  [PASS] export_to_obj: successfully exported to OBJ/MTL")
		passed += 1
	else:
		push_error("  [FAIL] export_to_obj failed")
		failed += 1
	
	print("\n==========================================")
	print(" RESULTS: %d PASSED, %d FAILED" % [passed, failed])
	print("==========================================\n")
	
	quit(0 if failed == 0 else 1)
