@tool
class_name GreyboxShapeGenerator
extends RefCounted

## Procedural shape generators for rapid greyboxing and level prototyping.
## Creates clean, manifold, quad-based polygonal geometry.

enum StairStyle {
	SOLID = 0,
	STEPPED_UNDERSIDE = 1,
	RAMP_UNDERSIDE = 2
}

## Creates a Box primitive with optional pivot at bottom-center (Y=0) or center.
static func create_box(size: Vector3 = Vector3(2, 2, 2), pivot_bottom: bool = true) -> GreyboxMeshData:
	var md: GreyboxMeshData = GreyboxMeshData.new()
	var hx: float = size.x * 0.5
	var hy: float = size.y
	var y_min: float = 0.0 if pivot_bottom else -size.y * 0.5
	var y_max: float = size.y if pivot_bottom else size.y * 0.5
	var hz: float = size.z * 0.5
	
	# 8 vertices
	# Bottom 4
	var v0: int = md.add_vertex(Vector3(-hx, y_min,  hz)) # Front-left
	var v1: int = md.add_vertex(Vector3( hx, y_min,  hz)) # Front-right
	var v2: int = md.add_vertex(Vector3( hx, y_min, -hz)) # Back-right
	var v3: int = md.add_vertex(Vector3(-hx, y_min, -hz)) # Back-left
	# Top 4
	var v4: int = md.add_vertex(Vector3(-hx, y_max,  hz)) # Front-left
	var v5: int = md.add_vertex(Vector3( hx, y_max,  hz)) # Front-right
	var v6: int = md.add_vertex(Vector3( hx, y_max, -hz)) # Back-right
	var v7: int = md.add_vertex(Vector3(-hx, y_max, -hz)) # Back-left
	
	# 6 quad faces with CCW winding (outward facing normals)
	# Front (+Z)
	md.add_face(PackedInt32Array([v0, v1, v5, v4]))
	# Back (-Z)
	md.add_face(PackedInt32Array([v2, v3, v7, v6]))
	# Left (-X)
	md.add_face(PackedInt32Array([v3, v0, v4, v7]))
	# Right (+X)
	md.add_face(PackedInt32Array([v1, v2, v6, v5]))
	# Top (+Y)
	md.add_face(PackedInt32Array([v4, v5, v6, v7]))
	# Bottom (-Y)
	md.add_face(PackedInt32Array([v3, v2, v1, v0]))
	
	return md

## Creates stairs with configurable step count and underside style.
static func create_stairs(width: float = 2.0, height: float = 2.0, depth: float = 3.0, steps: int = 8, style: StairStyle = StairStyle.SOLID) -> GreyboxMeshData:
	var md: GreyboxMeshData = GreyboxMeshData.new()
	steps = maxi(1, steps)
	
	var hx: float = width * 0.5
	var step_h: float = height / float(steps)
	var step_d: float = depth / float(steps)
	
	# Generate profile points on left (-hx) and right (+hx)
	# Profile consists of risers (vertical) and treads (horizontal)
	var left_front: Array[int] = []
	var right_front: Array[int] = []
	var left_top: Array[int] = []
	var right_top: Array[int] = []
	
	for s in range(steps):
		var y0: float = float(s) * step_h
		var y1: float = float(s + 1) * step_h
		var z0: float = float(s) * step_d - depth * 0.5
		var z1: float = float(s + 1) * step_d - depth * 0.5
		
		# Riser: quad from (z0, y0) to (z0, y1)
		var v_rl0: int = md.add_vertex(Vector3(-hx, y0, z0))
		var v_rr0: int = md.add_vertex(Vector3( hx, y0, z0))
		var v_rl1: int = md.add_vertex(Vector3(-hx, y1, z0))
		var v_rr1: int = md.add_vertex(Vector3( hx, y1, z0))
		# Riser face (facing -Z)
		md.add_face(PackedInt32Array([v_rl0, v_rl1, v_rr1, v_rr0]))
		
		# Tread: quad from (z0, y1) to (z1, y1)
		var v_tl1: int = md.add_vertex(Vector3(-hx, y1, z1))
		var v_tr1: int = md.add_vertex(Vector3( hx, y1, z1))
		# Tread face (facing +Y)
		md.add_face(PackedInt32Array([v_rl1, v_tl1, v_tr1, v_rr1]))
	
	# Back wall at z = +depth*0.5
	var z_back: float = depth * 0.5
	var v_bl0: int = md.add_vertex(Vector3(-hx, 0.0, z_back))
	var v_br0: int = md.add_vertex(Vector3( hx, 0.0, z_back))
	var v_bl1: int = md.add_vertex(Vector3(-hx, height, z_back))
	var v_br1: int = md.add_vertex(Vector3( hx, height, z_back))
	# Back face (facing +Z)
	md.add_face(PackedInt32Array([v_br0, v_br1, v_bl1, v_bl0]))
	
	# Bottom face at y = 0.0
	var z_front: float = -depth * 0.5
	var v_fl0: int = md.add_vertex(Vector3(-hx, 0.0, z_front))
	var v_fr0: int = md.add_vertex(Vector3( hx, 0.0, z_front))
	# Bottom face (facing -Y)
	md.add_face(PackedInt32Array([v_bl0, v_fl0, v_fr0, v_br0]))
	
	# Side walls (Left at -hx, Right at +hx)
	# Build left side polygon and right side polygon
	var left_poly: PackedInt32Array = PackedInt32Array()
	var right_poly: PackedInt32Array = PackedInt32Array()
	
	# Bottom vertices for sides
	left_poly.append(v_fl0)
	left_poly.append(v_bl0)
	left_poly.append(v_bl1)
	
	right_poly.append(v_fr0)
	right_poly.append(v_br1)
	right_poly.append(v_br0)
	
	# Trace stairs top-to-bottom for left profile
	for s in range(steps - 1, -1, -1):
		var y1: float = float(s + 1) * step_h
		var y0: float = float(s) * step_h
		var z0: float = float(s) * step_d - depth * 0.5
		var z1: float = float(s + 1) * step_d - depth * 0.5
		
		var vl_tread: int = md.add_vertex(Vector3(-hx, y1, z0))
		var vl_riser: int = md.add_vertex(Vector3(-hx, y0, z0))
		left_poly.append(vl_tread)
		left_poly.append(vl_riser)
		
		var vr_tread: int = md.add_vertex(Vector3(hx, y1, z0))
		var vr_riser: int = md.add_vertex(Vector3(hx, y0, z0))
		right_poly.insert(1, vr_tread)
		right_poly.insert(1, vr_riser)
	
	# Add left side face (facing -X)
	md.add_face(left_poly)
	# Add right side face (facing +X)
	md.add_face(right_poly)
	
	return md

## Creates a Ramp/Wedge primitive.
static func create_ramp(width: float = 2.0, height: float = 1.5, depth: float = 3.0) -> GreyboxMeshData:
	var md: GreyboxMeshData = GreyboxMeshData.new()
	var hx: float = width * 0.5
	var hz: float = depth * 0.5
	
	# 6 vertices
	# Bottom front
	var v0: int = md.add_vertex(Vector3(-hx, 0.0, -hz)) # Bottom-front-left
	var v1: int = md.add_vertex(Vector3( hx, 0.0, -hz)) # Bottom-front-right
	# Bottom back
	var v2: int = md.add_vertex(Vector3( hx, 0.0,  hz)) # Bottom-back-right
	var v3: int = md.add_vertex(Vector3(-hx, 0.0,  hz)) # Bottom-back-left
	# Top back
	var v4: int = md.add_vertex(Vector3( hx, height, hz)) # Top-back-right
	var v5: int = md.add_vertex(Vector3(-hx, height, hz)) # Top-back-left
	
	# Bottom quad (facing -Y)
	md.add_face(PackedInt32Array([v3, v2, v1, v0]))
	# Back quad (facing +Z)
	md.add_face(PackedInt32Array([v2, v4, v5, v3]))
	# Slope quad (facing up & forward)
	md.add_face(PackedInt32Array([v0, v1, v4, v5]))
	# Left triangle (facing -X)
	md.add_face(PackedInt32Array([v3, v0, v5]))
	# Right triangle (facing +X)
	md.add_face(PackedInt32Array([v1, v2, v4]))
	
	return md

## Creates an Arch / Vaulted Doorway with columns and curved archway.
static func create_arch(outer_radius: float = 2.0, thickness: float = 0.5, depth: float = 1.0, arc_angle: float = 180.0, segments: int = 8, column_height: float = 1.5) -> GreyboxMeshData:
	var md: GreyboxMeshData = GreyboxMeshData.new()
	segments = maxi(3, segments)
	var inner_radius: float = maxf(0.1, outer_radius - thickness)
	var hz: float = depth * 0.5
	var angle_rad: float = deg_to_rad(arc_angle)
	var start_angle: float = (PI - angle_rad) * 0.5
	
	# Outer and inner profile vertices at front (-hz) and back (+hz)
	var outer_front: Array[int] = []
	var outer_back: Array[int] = []
	var inner_front: Array[int] = []
	var inner_back: Array[int] = []
	
	# Left column base
	var left_outer_x: float = -outer_radius
	var left_inner_x: float = -inner_radius
	
	# We sample points along the arc from 0 to segments
	for i in range(segments + 1):
		var t: float = float(i) / float(segments)
		var theta: float = start_angle + t * angle_rad
		var cos_t: float = cos(theta)
		var sin_t: float = sin(theta)
		
		var ox: float = -cos_t * outer_radius
		var oy: float = column_height + sin_t * outer_radius
		var ix: float = -cos_t * inner_radius
		var iy: float = column_height + sin_t * inner_radius
		
		outer_front.append(md.add_vertex(Vector3(ox, oy, -hz)))
		outer_back.append(md.add_vertex(Vector3(ox, oy,  hz)))
		inner_front.append(md.add_vertex(Vector3(ix, iy, -hz)))
		inner_back.append(md.add_vertex(Vector3(ix, iy,  hz)))
	
	# Add column base vertices at y = 0
	var col_lf_out: int = md.add_vertex(Vector3(-outer_radius, 0.0, -hz))
	var col_lb_out: int = md.add_vertex(Vector3(-outer_radius, 0.0,  hz))
	var col_lf_in: int = md.add_vertex(Vector3(-inner_radius, 0.0, -hz))
	var col_lb_in: int = md.add_vertex(Vector3(-inner_radius, 0.0,  hz))
	
	var col_rf_out: int = md.add_vertex(Vector3( outer_radius, 0.0, -hz))
	var col_rb_out: int = md.add_vertex(Vector3( outer_radius, 0.0,  hz))
	var col_rf_in: int = md.add_vertex(Vector3( inner_radius, 0.0, -hz))
	var col_rb_in: int = md.add_vertex(Vector3( inner_radius, 0.0,  hz))
	
	# Bottom faces (under the columns)
	md.add_face(PackedInt32Array([col_lf_out, col_lb_out, col_lb_in, col_lf_in]))
	md.add_face(PackedInt32Array([col_rf_in, col_rb_in, col_rb_out, col_rf_out]))
	
	# Outer straight column walls (facing -X and +X)
	md.add_face(PackedInt32Array([col_lf_out, col_lf_in, outer_front[0], outer_back[0]])) # wait, column outer face:
	md.add_face(PackedInt32Array([col_lb_out, col_lf_out, outer_front[0], outer_back[0]])) # left outer
	md.add_face(PackedInt32Array([col_rf_out, col_rb_out, outer_back[segments], outer_front[segments]])) # right outer
	
	# Inner straight column walls (facing +X and -X)
	md.add_face(PackedInt32Array([col_lf_in, col_lb_in, inner_back[0], inner_front[0]])) # left inner
	md.add_face(PackedInt32Array([col_rb_in, col_rf_in, inner_front[segments], inner_back[segments]])) # right inner
	
	# Column front & back faces
	md.add_face(PackedInt32Array([col_lf_out, col_lf_in, inner_front[0], outer_front[0]]))
	md.add_face(PackedInt32Array([col_lb_in, col_lb_out, outer_back[0], inner_back[0]]))
	md.add_face(PackedInt32Array([col_rf_in, col_rf_out, outer_front[segments], inner_front[segments]]))
	md.add_face(PackedInt32Array([col_rb_out, col_rb_in, inner_back[segments], outer_back[segments]]))
	
	# Arch segments (quads connecting profile slices)
	for i in range(segments):
		var of0: int = outer_front[i]
		var of1: int = outer_front[i + 1]
		var ob0: int = outer_back[i]
		var ob1: int = outer_back[i + 1]
		
		var if0: int = inner_front[i]
		var if1: int = inner_front[i + 1]
		var ib0: int = inner_back[i]
		var ib1: int = inner_back[i + 1]
		
		# Outer curved roof (facing outward)
		md.add_face(PackedInt32Array([of0, of1, ob1, ob0]))
		# Inner curved soffit (facing inward / downward)
		md.add_face(PackedInt32Array([if1, if0, ib0, ib1]))
		# Front arch face
		md.add_face(PackedInt32Array([of0, ob0, ib0, if0]))
		# Back arch face
		md.add_face(PackedInt32Array([if1, ib1, ob1, of1]))
	
	return md

## Creates a Cylinder / Column primitive.
static func create_cylinder(radius: float = 1.0, height: float = 2.0, segments: int = 12, pivot_bottom: bool = true) -> GreyboxMeshData:
	var md: GreyboxMeshData = GreyboxMeshData.new()
	segments = maxi(3, segments)
	var y_min: float = 0.0 if pivot_bottom else -height * 0.5
	var y_max: float = height if pivot_bottom else height * 0.5
	
	var bot_verts: Array[int] = []
	var top_verts: Array[int] = []
	
	for i in range(segments):
		var angle: float = float(i) / float(segments) * TAU
		var x: float = cos(angle) * radius
		var z: float = sin(angle) * radius
		
		bot_verts.append(md.add_vertex(Vector3(x, y_min, z)))
		top_verts.append(md.add_vertex(Vector3(x, y_max, z)))
	
	# Side quad faces
	for i in range(segments):
		var next_i: int = (i + 1) % segments
		var b0: int = bot_verts[i]
		var b1: int = bot_verts[next_i]
		var t0: int = top_verts[i]
		var t1: int = top_verts[next_i]
		md.add_face(PackedInt32Array([b0, b1, t1, t0]))
	
	# Top cap (CCW looking from +Y)
	var top_face: PackedInt32Array = PackedInt32Array()
	for i in range(segments):
		top_face.append(top_verts[i])
	md.add_face(top_face)
	
	# Bottom cap (CCW looking from -Y)
	var bot_face: PackedInt32Array = PackedInt32Array()
	for i in range(segments - 1, -1, -1):
		bot_face.append(bot_verts[i])
	md.add_face(bot_face)
	
	return md

## Creates a Hollow Pipe primitive.
static func create_pipe(outer_radius: float = 1.2, inner_radius: float = 0.8, height: float = 2.0, segments: int = 12, pivot_bottom: bool = true) -> GreyboxMeshData:
	var md: GreyboxMeshData = GreyboxMeshData.new()
	segments = maxi(3, segments)
	var y_min: float = 0.0 if pivot_bottom else -height * 0.5
	var y_max: float = height if pivot_bottom else height * 0.5
	
	var out_bot: Array[int] = []
	var out_top: Array[int] = []
	var in_bot: Array[int] = []
	var in_top: Array[int] = []
	
	for i in range(segments):
		var angle: float = float(i) / float(segments) * TAU
		var cos_a: float = cos(angle)
		var sin_a: float = sin(angle)
		
		out_bot.append(md.add_vertex(Vector3(cos_a * outer_radius, y_min, sin_a * outer_radius)))
		out_top.append(md.add_vertex(Vector3(cos_a * outer_radius, y_max, sin_a * outer_radius)))
		in_bot.append(md.add_vertex(Vector3(cos_a * inner_radius, y_min, sin_a * inner_radius)))
		in_top.append(md.add_vertex(Vector3(cos_a * inner_radius, y_max, sin_a * inner_radius)))
	
	for i in range(segments):
		var next_i: int = (i + 1) % segments
		# Outer wall
		md.add_face(PackedInt32Array([out_bot[i], out_bot[next_i], out_top[next_i], out_top[i]]))
		# Inner wall (facing inward)
		md.add_face(PackedInt32Array([in_bot[next_i], in_bot[i], in_top[i], in_top[next_i]]))
		# Top rim
		md.add_face(PackedInt32Array([out_top[i], out_top[next_i], in_top[next_i], in_top[i]]))
		# Bottom rim
		md.add_face(PackedInt32Array([out_bot[next_i], out_bot[i], in_bot[i], in_bot[next_i]]))
	
	return md

## Creates a Prism / Triangular Roof primitive.
static func create_prism(width: float = 2.0, height: float = 1.5, depth: float = 3.0) -> GreyboxMeshData:
	var md: GreyboxMeshData = GreyboxMeshData.new()
	var hx: float = width * 0.5
	var hz: float = depth * 0.5
	
	# 6 vertices
	var v_bl: int = md.add_vertex(Vector3(-hx, 0.0, -hz)) # Bottom-left-front
	var v_br: int = md.add_vertex(Vector3( hx, 0.0, -hz)) # Bottom-right-front
	var v_bk_r: int = md.add_vertex(Vector3( hx, 0.0,  hz)) # Bottom-right-back
	var v_bk_l: int = md.add_vertex(Vector3(-hx, 0.0,  hz)) # Bottom-left-back
	var v_ridge_f: int = md.add_vertex(Vector3(0.0, height, -hz)) # Ridge front
	var v_ridge_b: int = md.add_vertex(Vector3(0.0, height,  hz)) # Ridge back
	
	# Bottom face (facing -Y)
	md.add_face(PackedInt32Array([v_bk_l, v_bk_r, v_br, v_bl]))
	# Front triangle
	md.add_face(PackedInt32Array([v_bl, v_br, v_ridge_f]))
	# Back triangle
	md.add_face(PackedInt32Array([v_bk_r, v_bk_l, v_ridge_b]))
	# Left slope
	md.add_face(PackedInt32Array([v_bk_l, v_bl, v_ridge_f, v_ridge_b]))
	# Right slope
	md.add_face(PackedInt32Array([v_br, v_bk_r, v_ridge_b, v_ridge_f]))
	
	return md

## Creates a Plane / Floor Tile.
static func create_plane(width: float = 4.0, depth: float = 4.0) -> GreyboxMeshData:
	var md: GreyboxMeshData = GreyboxMeshData.new()
	var hx: float = width * 0.5
	var hz: float = depth * 0.5
	
	var v0: int = md.add_vertex(Vector3(-hx, 0.0,  hz))
	var v1: int = md.add_vertex(Vector3( hx, 0.0,  hz))
	var v2: int = md.add_vertex(Vector3( hx, 0.0, -hz))
	var v3: int = md.add_vertex(Vector3(-hx, 0.0, -hz))
	
	# Single quad face facing +Y
	md.add_face(PackedInt32Array([v0, v1, v2, v3]))
	return md

## Creates a Wall with a pre-cut Doorway opening.
static func create_doorway_wall(width: float = 4.0, height: float = 3.0, thickness: float = 0.4, door_width: float = 1.2, door_height: float = 2.2) -> GreyboxMeshData:
	var md: GreyboxMeshData = GreyboxMeshData.new()
	var hx: float = width * 0.5
	var hz: float = thickness * 0.5
	var hdw: float = door_width * 0.5
	
	# Left wall segment, right wall segment, top lintel segment
	# We assemble as a clean solid block with doorway opening
	# Left block: -hx to -hdw
	var l_w: float = hx - hdw
	var l_center_x: float = -hdw - l_w * 0.5
	var b_left: GreyboxMeshData = create_box(Vector3(l_w, height, thickness), true)
	for i in range(b_left.vertices.size()):
		b_left.vertices[i].x += l_center_x
	
	# Right block: +hdw to +hx
	var r_center_x: float = hdw + l_w * 0.5
	var b_right: GreyboxMeshData = create_box(Vector3(l_w, height, thickness), true)
	for i in range(b_right.vertices.size()):
		b_right.vertices[i].x += r_center_x
	
	# Top lintel block: -hdw to +hdw, from door_height to height
	var lintel_h: float = height - door_height
	var lintel_y: float = door_height
	var b_lintel: GreyboxMeshData = create_box(Vector3(door_width, lintel_h, thickness), true)
	for i in range(b_lintel.vertices.size()):
		b_lintel.vertices[i].y += lintel_y
	
	# Merge the three parts into one clean mesh
	_append_mesh_data(md, b_left)
	_append_mesh_data(md, b_right)
	_append_mesh_data(md, b_lintel)
	
	return md

static func _append_mesh_data(target: GreyboxMeshData, source: GreyboxMeshData) -> void:
	var v_offset: int = target.vertices.size()
	for v in source.vertices:
		target.add_vertex(v)
	for f in source.faces:
		var old_indices: PackedInt32Array = f.get("indices", PackedInt32Array())
		var new_indices: PackedInt32Array = PackedInt32Array()
		for idx in old_indices:
			new_indices.append(idx + v_offset)
		target.add_face(new_indices, f.get("material_id", 0), f.get("color", Color.WHITE), f.get("smooth", false))
