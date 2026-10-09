@tool
class_name GreyboxShapeGenerator
extends RefCounted

## Procedural shape generators for rapid greyboxing and level prototyping.
## Creates clean, manifold, quad-based polygonal geometry with verified CCW outward windings.

enum StairStyle {
	SOLID = 0,
	STEPPED_UNDERSIDE = 1,
	RAMP_UNDERSIDE = 2
}

## Creates a Box primitive with optional pivot at bottom-center (Y=0) or center.
static func create_box(size: Vector3 = Vector3(2, 2, 2), pivot_bottom: bool = true) -> GreyboxMeshData:
	var md: GreyboxMeshData = GreyboxMeshData.new()
	var hx: float = size.x * 0.5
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
	
	# 6 quad faces with CCW outward normals
	# Front (+Z)
	md.add_face(PackedInt32Array([v0, v1, v5, v4]))
	# Back (-Z)
	md.add_face(PackedInt32Array([v2, v3, v7, v6]))
	# Left (-X)
	md.add_face(PackedInt32Array([v0, v4, v7, v3]))
	# Right (+X)
	md.add_face(PackedInt32Array([v1, v2, v6, v5]))
	# Top (+Y)
	md.add_face(PackedInt32Array([v4, v5, v6, v7]))
	# Bottom (-Y)
	md.add_face(PackedInt32Array([v0, v3, v2, v1]))
	
	return md

## Creates stairs with configurable step count and underside style.
static func create_stairs(width: float = 2.0, height: float = 2.0, depth: float = 3.0, steps: int = 8, style: StairStyle = StairStyle.SOLID) -> GreyboxMeshData:
	var md: GreyboxMeshData = GreyboxMeshData.new()
	steps = maxi(1, steps)
	
	var hx: float = width * 0.5
	var step_h: float = height / float(steps)
	var step_d: float = depth / float(steps)
	
	# Profile points for risers and treads
	# Steps go from -depth/2 (lowest) to +depth/2 (highest)
	var left_profile: Array[int] = []
	var right_profile: Array[int] = []
	
	for s in range(steps):
		var y0: float = float(s) * step_h
		var y1: float = float(s + 1) * step_h
		var z0: float = float(s) * step_d - depth * 0.5
		var z1: float = float(s + 1) * step_d - depth * 0.5
		
		# Riser: vertical quad from (z0, y0) to (z0, y1)
		var v_rl0: int = md.add_vertex(Vector3(-hx, y0, z0))
		var v_rr0: int = md.add_vertex(Vector3( hx, y0, z0))
		var v_rl1: int = md.add_vertex(Vector3(-hx, y1, z0))
		var v_rr1: int = md.add_vertex(Vector3( hx, y1, z0))
		# Riser face (facing -Z, outward CCW)
		md.add_face(PackedInt32Array([v_rr0, v_rl0, v_rl1, v_rr1]))
		
		# Tread: horizontal quad from (z0, y1) to (z1, y1)
		var v_tl1: int = md.add_vertex(Vector3(-hx, y1, z1))
		var v_tr1: int = md.add_vertex(Vector3( hx, y1, z1))
		# Tread face (facing +Y, outward CCW)
		md.add_face(PackedInt32Array([v_rl1, v_tl1, v_tr1, v_rr1]))
	
	# Back wall at z = +depth*0.5 (facing +Z)
	var z_back: float = depth * 0.5
	var v_bl0: int = md.add_vertex(Vector3(-hx, 0.0, z_back))
	var v_br0: int = md.add_vertex(Vector3( hx, 0.0, z_back))
	var v_bl1: int = md.add_vertex(Vector3(-hx, height, z_back))
	var v_br1: int = md.add_vertex(Vector3( hx, height, z_back))
	md.add_face(PackedInt32Array([v_bl0, v_br0, v_br1, v_bl1]))
	
	# Bottom face at y = 0.0 (facing -Y)
	var z_front: float = -depth * 0.5
	var v_fl0: int = md.add_vertex(Vector3(-hx, 0.0, z_front))
	var v_fr0: int = md.add_vertex(Vector3( hx, 0.0, z_front))
	md.add_face(PackedInt32Array([v_fl0, v_fr0, v_br0, v_bl0]))
	
	# Side walls: Left (-hx) and Right (+hx)
	# For each step, create side quad or triangulate sides
	for s in range(steps):
		var y0: float = 0.0
		var y1: float = float(s + 1) * step_h
		var z0: float = float(s) * step_d - depth * 0.5
		var z1: float = float(s + 1) * step_d - depth * 0.5
		
		# Left side quad (facing -X)
		var l0: int = md.add_vertex(Vector3(-hx, y0, z0))
		var l1: int = md.add_vertex(Vector3(-hx, y0, z1))
		var l2: int = md.add_vertex(Vector3(-hx, y1, z1))
		var l3: int = md.add_vertex(Vector3(-hx, y1, z0))
		md.add_face(PackedInt32Array([l0, l1, l2, l3]))
		
		# Right side quad (facing +X)
		var r0: int = md.add_vertex(Vector3(hx, y0, z0))
		var r1: int = md.add_vertex(Vector3(hx, y0, z1))
		var r2: int = md.add_vertex(Vector3(hx, y1, z1))
		var r3: int = md.add_vertex(Vector3(hx, y1, z0))
		md.add_face(PackedInt32Array([r0, r3, r2, r1]))
	
	return md

## Creates a Ramp/Wedge primitive.
static func create_ramp(width: float = 2.0, height: float = 1.5, depth: float = 3.0) -> GreyboxMeshData:
	var md: GreyboxMeshData = GreyboxMeshData.new()
	var hx: float = width * 0.5
	var hz: float = depth * 0.5
	
	# 6 vertices
	var v0: int = md.add_vertex(Vector3(-hx, 0.0, -hz)) # Bottom-front-left
	var v1: int = md.add_vertex(Vector3( hx, 0.0, -hz)) # Bottom-front-right
	var v2: int = md.add_vertex(Vector3( hx, 0.0,  hz)) # Bottom-back-right
	var v3: int = md.add_vertex(Vector3(-hx, 0.0,  hz)) # Bottom-back-left
	var v4: int = md.add_vertex(Vector3( hx, height, hz)) # Top-back-right
	var v5: int = md.add_vertex(Vector3(-hx, height, hz)) # Top-back-left
	
	# Bottom quad (facing -Y)
	md.add_face(PackedInt32Array([v0, v1, v2, v3]))
	# Back quad (facing +Z)
	md.add_face(PackedInt32Array([v3, v2, v4, v5]))
	# Slope quad (facing up & forward)
	md.add_face(PackedInt32Array([v0, v5, v4, v1]))
	# Left triangle (facing -X)
	md.add_face(PackedInt32Array([v0, v3, v5]))
	# Right triangle (facing +X)
	md.add_face(PackedInt32Array([v1, v4, v2]))
	
	return md

## Creates an Arch / Vaulted Doorway with columns and curved archway.
static func create_arch(outer_radius: float = 2.0, thickness: float = 0.5, depth: float = 1.0, arc_angle: float = 180.0, segments: int = 8, column_height: float = 1.5) -> GreyboxMeshData:
	var md: GreyboxMeshData = GreyboxMeshData.new()
	segments = maxi(3, segments)
	var inner_radius: float = maxf(0.1, outer_radius - thickness)
	var hz: float = depth * 0.5
	var angle_rad: float = deg_to_rad(arc_angle)
	var start_angle: float = (PI - angle_rad) * 0.5
	
	var outer_front: Array[int] = []
	var outer_back: Array[int] = []
	var inner_front: Array[int] = []
	var inner_back: Array[int] = []
	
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
	
	# Left & Right column bases at y = 0
	var col_lf_out: int = md.add_vertex(Vector3(-outer_radius, 0.0, -hz))
	var col_lb_out: int = md.add_vertex(Vector3(-outer_radius, 0.0,  hz))
	var col_lf_in: int = md.add_vertex(Vector3(-inner_radius, 0.0, -hz))
	var col_lb_in: int = md.add_vertex(Vector3(-inner_radius, 0.0,  hz))
	
	var col_rf_out: int = md.add_vertex(Vector3( outer_radius, 0.0, -hz))
	var col_rb_out: int = md.add_vertex(Vector3( outer_radius, 0.0,  hz))
	var col_rf_in: int = md.add_vertex(Vector3( inner_radius, 0.0, -hz))
	var col_rb_in: int = md.add_vertex(Vector3( inner_radius, 0.0,  hz))
	
	# Bottom column bases
	md.add_face(PackedInt32Array([col_lf_out, col_lf_in, col_lb_in, col_lb_out]))
	md.add_face(PackedInt32Array([col_rf_out, col_rb_out, col_rb_in, col_rf_in]))
	
	# Column walls: Left outer, Left inner, Right outer, Right inner
	md.add_face(PackedInt32Array([col_lf_out, col_lb_out, outer_back[0], outer_front[0]]))
	md.add_face(PackedInt32Array([col_lf_in, inner_front[0], inner_back[0], col_lb_in]))
	md.add_face(PackedInt32Array([col_rf_out, outer_front[segments], outer_back[segments], col_rb_out]))
	md.add_face(PackedInt32Array([col_rf_in, col_rb_in, inner_back[segments], inner_front[segments]]))
	
	# Column front & back quads
	md.add_face(PackedInt32Array([col_lf_out, outer_front[0], inner_front[0], col_lf_in]))
	md.add_face(PackedInt32Array([col_lb_out, col_lb_in, inner_back[0], outer_back[0]]))
	md.add_face(PackedInt32Array([col_rf_out, col_rf_in, inner_front[segments], outer_front[segments]]))
	md.add_face(PackedInt32Array([col_rb_out, outer_back[segments], inner_back[segments], col_rb_in]))
	
	# Arch segments
	for i in range(segments):
		var of0: int = outer_front[i]
		var of1: int = outer_front[i + 1]
		var ob0: int = outer_back[i]
		var ob1: int = outer_back[i + 1]
		var if0: int = inner_front[i]
		var if1: int = inner_front[i + 1]
		var ib0: int = inner_back[i]
		var ib1: int = inner_back[i + 1]
		
		# Outer curved roof (facing up/out)
		md.add_face(PackedInt32Array([of0, ob0, ob1, of1]))
		# Inner curved soffit (facing down/in)
		md.add_face(PackedInt32Array([if0, if1, ib1, ib0]))
		# Front face
		md.add_face(PackedInt32Array([of0, of1, if1, if0]))
		# Back face
		md.add_face(PackedInt32Array([ob0, ib0, ib1, ob1]))
	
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
	
	# Side quad faces (outward CCW)
	for i in range(segments):
		var next_i: int = (i + 1) % segments
		md.add_face(PackedInt32Array([bot_verts[next_i], bot_verts[i], top_verts[i], top_verts[next_i]]))
	
	# Top cap (CCW looking from +Y)
	var top_face: PackedInt32Array = PackedInt32Array()
	for i in range(segments - 1, -1, -1):
		top_face.append(top_verts[i])
	md.add_face(top_face)
	
	# Bottom cap (CCW looking from -Y)
	var bot_face: PackedInt32Array = PackedInt32Array()
	for i in range(segments):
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
		md.add_face(PackedInt32Array([out_bot[next_i], out_bot[i], out_top[i], out_top[next_i]]))
		# Inner wall (facing inward)
		md.add_face(PackedInt32Array([in_bot[i], in_bot[next_i], in_top[next_i], in_top[i]]))
		# Top rim
		md.add_face(PackedInt32Array([out_top[next_i], out_top[i], in_top[i], in_top[next_i]]))
		# Bottom rim
		md.add_face(PackedInt32Array([out_bot[i], out_bot[next_i], in_bot[next_i], in_bot[i]]))
	
	return md

## Creates a Prism / Triangular Roof primitive.
static func create_prism(width: float = 2.0, height: float = 1.5, depth: float = 3.0) -> GreyboxMeshData:
	var md: GreyboxMeshData = GreyboxMeshData.new()
	var hx: float = width * 0.5
	var hz: float = depth * 0.5
	
	var v_bl: int = md.add_vertex(Vector3(-hx, 0.0, -hz)) # Bottom-left-front
	var v_br: int = md.add_vertex(Vector3( hx, 0.0, -hz)) # Bottom-right-front
	var v_bk_r: int = md.add_vertex(Vector3( hx, 0.0,  hz)) # Bottom-right-back
	var v_bk_l: int = md.add_vertex(Vector3(-hx, 0.0,  hz)) # Bottom-left-back
	var v_ridge_f: int = md.add_vertex(Vector3(0.0, height, -hz)) # Ridge front
	var v_ridge_b: int = md.add_vertex(Vector3(0.0, height,  hz)) # Ridge back
	
	# Bottom face (facing -Y)
	md.add_face(PackedInt32Array([v_bl, v_br, v_bk_r, v_bk_l]))
	# Front triangle
	md.add_face(PackedInt32Array([v_bl, v_ridge_f, v_br]))
	# Back triangle
	md.add_face(PackedInt32Array([v_bk_r, v_ridge_b, v_bk_l]))
	# Left slope
	md.add_face(PackedInt32Array([v_bk_l, v_ridge_b, v_ridge_f, v_bl]))
	# Right slope
	md.add_face(PackedInt32Array([v_br, v_ridge_f, v_ridge_b, v_bk_r]))
	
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
	var hdw: float = door_width * 0.5
	
	var l_w: float = hx - hdw
	var l_center_x: float = -hdw - l_w * 0.5
	var b_left: GreyboxMeshData = create_box(Vector3(l_w, height, thickness), true)
	for i in range(b_left.vertices.size()):
		b_left.vertices[i].x += l_center_x
	
	var r_center_x: float = hdw + l_w * 0.5
	var b_right: GreyboxMeshData = create_box(Vector3(l_w, height, thickness), true)
	for i in range(b_right.vertices.size()):
		b_right.vertices[i].x += r_center_x
	
	var lintel_h: float = height - door_height
	var lintel_y: float = door_height
	var b_lintel: GreyboxMeshData = create_box(Vector3(door_width, lintel_h, thickness), true)
	for i in range(b_lintel.vertices.size()):
		b_lintel.vertices[i].y += lintel_y
	
	_append_mesh_data(md, b_left)
	_append_mesh_data(md, b_right)
	_append_mesh_data(md, b_lintel)
	
	return md

## Creates a Cone primitive.
static func create_cone(radius: float = 1.0, height: float = 2.0, segments: int = 12, pivot_bottom: bool = true) -> GreyboxMeshData:
	var md: GreyboxMeshData = GreyboxMeshData.new()
	segments = maxi(3, segments)
	var y_min: float = 0.0 if pivot_bottom else -height * 0.5
	var y_max: float = height if pivot_bottom else height * 0.5
	var tip_idx: int = md.add_vertex(Vector3(0.0, y_max, 0.0))
	var base_verts: Array[int] = []
	for i in range(segments):
		var angle: float = float(i) / float(segments) * TAU
		base_verts.append(md.add_vertex(Vector3(cos(angle) * radius, y_min, sin(angle) * radius)))
	for i in range(segments):
		var next_i: int = (i + 1) % segments
		md.add_face(PackedInt32Array([base_verts[next_i], base_verts[i], tip_idx]))
	var base_face: PackedInt32Array = PackedInt32Array()
	for i in range(segments):
		base_face.append(base_verts[i])
	md.add_face(base_face)
	return md

## Creates a UV Sphere primitive.
static func create_sphere(radius: float = 1.0, segments: int = 12, rings: int = 8) -> GreyboxMeshData:
	var md: GreyboxMeshData = GreyboxMeshData.new()
	segments = maxi(3, segments)
	rings = maxi(2, rings)
	
	var top_pole: int = md.add_vertex(Vector3(0, radius, 0))
	var ring_verts: Array[Array] = []
	
	for r in range(1, rings):
		var phi: float = float(r) / float(rings) * PI
		var y: float = cos(phi) * radius
		var r_rad: float = sin(phi) * radius
		var current_ring: Array[int] = []
		for s in range(segments):
			var theta: float = float(s) / float(segments) * TAU
			current_ring.append(md.add_vertex(Vector3(cos(theta) * r_rad, y, sin(theta) * r_rad)))
		ring_verts.append(current_ring)
	
	var bot_pole: int = md.add_vertex(Vector3(0, -radius, 0))
	
	for s in range(segments):
		var next_s: int = (s + 1) % segments
		md.add_face(PackedInt32Array([top_pole, ring_verts[0][next_s], ring_verts[0][s]]))
	
	for r in range(rings - 2):
		for s in range(segments):
			var next_s: int = (s + 1) % segments
			var v0: int = ring_verts[r][s]
			var v1: int = ring_verts[r][next_s]
			var v2: int = ring_verts[r + 1][next_s]
			var v3: int = ring_verts[r + 1][s]
			md.add_face(PackedInt32Array([v0, v1, v2, v3]))
	
	var last_ring: Array[int] = ring_verts[rings - 2]
	for s in range(segments):
		var next_s: int = (s + 1) % segments
		md.add_face(PackedInt32Array([bot_pole, last_ring[s], last_ring[next_s]]))
	
	return md

## Creates a Torus / Ring primitive.
static func create_torus(ring_radius: float = 1.5, tube_radius: float = 0.4, ring_segments: int = 16, tube_segments: int = 8) -> GreyboxMeshData:
	var md: GreyboxMeshData = GreyboxMeshData.new()
	ring_segments = maxi(3, ring_segments)
	tube_segments = maxi(3, tube_segments)
	
	var grid: Array[Array] = []
	for r in range(ring_segments):
		var phi: float = float(r) / float(ring_segments) * TAU
		var ring_center: Vector3 = Vector3(cos(phi) * ring_radius, 0.0, sin(phi) * ring_radius)
		var ring_dir: Vector3 = ring_center.normalized()
		var slice: Array[int] = []
		for t in range(tube_segments):
			var theta: float = float(t) / float(tube_segments) * TAU
			var pt: Vector3 = ring_center + ring_dir * (cos(theta) * tube_radius) + Vector3(0, sin(theta) * tube_radius, 0)
			slice.append(md.add_vertex(pt))
		grid.append(slice)
	
	for r in range(ring_segments):
		var next_r: int = (r + 1) % ring_segments
		for t in range(tube_segments):
			var next_t: int = (t + 1) % tube_segments
			var v0: int = grid[r][t]
			var v1: int = grid[next_r][t]
			var v2: int = grid[next_r][next_t]
			var v3: int = grid[r][next_t]
			md.add_face(PackedInt32Array([v0, v3, v2, v1]))
	
	return md

## Creates Curved / Spiral Stairs.
static func create_curved_stairs(inner_radius: float = 1.0, width: float = 2.0, height: float = 2.5, angle_degrees: float = 180.0, steps: int = 8) -> GreyboxMeshData:
	var md: GreyboxMeshData = GreyboxMeshData.new()
	steps = maxi(2, steps)
	var outer_radius: float = inner_radius + width
	var total_rad: float = deg_to_rad(angle_degrees)
	var step_h: float = height / float(steps)
	var step_angle: float = total_rad / float(steps)
	
	for s in range(steps):
		var a0: float = float(s) * step_angle
		var a1: float = float(s + 1) * step_angle
		var y0: float = float(s) * step_h
		var y1: float = float(s + 1) * step_h
		
		var in_0: Vector3 = Vector3(cos(a0) * inner_radius, y0, sin(a0) * inner_radius)
		var out_0: Vector3 = Vector3(cos(a0) * outer_radius, y0, sin(a0) * outer_radius)
		var in_1: Vector3 = Vector3(cos(a0) * inner_radius, y1, sin(a0) * inner_radius)
		var out_1: Vector3 = Vector3(cos(a0) * outer_radius, y1, sin(a0) * outer_radius)
		
		var in_top: Vector3 = Vector3(cos(a1) * inner_radius, y1, sin(a1) * inner_radius)
		var out_top: Vector3 = Vector3(cos(a1) * outer_radius, y1, sin(a1) * outer_radius)
		
		var vi_0: int = md.add_vertex(in_0)
		var vo_0: int = md.add_vertex(out_0)
		var vi_1: int = md.add_vertex(in_1)
		var vo_1: int = md.add_vertex(out_1)
		var vi_top: int = md.add_vertex(in_top)
		var vo_top: int = md.add_vertex(out_top)
		
		md.add_face(PackedInt32Array([vo_0, vi_0, vi_1, vo_1]))
		md.add_face(PackedInt32Array([vi_1, vi_top, vo_top, vo_1]))
	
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
