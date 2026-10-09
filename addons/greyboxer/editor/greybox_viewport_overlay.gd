@tool
class_name GreyboxViewportOverlay
extends HBoxContainer

## In-viewport 3D spatial toolbar for instant greybox modeling shortcuts,
## material palette selection, direct Push/Pull, and geometric metrics.
## Compact and non-overflowing so it never displaces Godot 3D navigation gizmos.

signal mode_changed(new_mode: int)
signal tool_triggered(tool_name: String)
signal material_selected(mat_id: int)
signal material_applied_requested(mat_id: int)
signal eyedropper_toggled(active: bool)
signal active_tool_changed(tool_mode: String)
signal step_changed(new_step: float)
signal quick_action_requested(op_name: String, params: Dictionary)
signal wall_action_requested(action_name: String)
signal draw_shape_changed(shape_name: String)

const QUICK_STEPS: Array[float] = [0.25, 0.5, 1.0]
const DRAW_SNAP_OPTIONS: Array[Dictionary] = [
	{ "label": "Free", "value": 0.0 },
	{ "label": "0.1m", "value": 0.1 },
	{ "label": "0.25m", "value": 0.25 },
	{ "label": "0.5m", "value": 0.5 },
	{ "label": "1.0m", "value": 1.0 },
]
const DRAW_SHAPE_OPTIONS: Array[Dictionary] = [
	{ "label": "Box / Rect", "short": "Box", "value": "box" },
	{ "label": "Cylinder / Round", "short": "Cylinder", "value": "cylinder" },
	{ "label": "Archway", "short": "Arch", "value": "arch" },
	{ "label": "Polygon (Irregular)", "short": "Polygon", "value": "polygon" },
]

var _target_node: GreyboxMesh3D = null
var active_material_id: int = 0
var current_step: float = 1.0
var draw_snap: float = 0.25
var draw_shape: String = "box"
var active_tool: String = "select"

# UI Controls
var _draw_tool_buttons: Dictionary = {}
var btn_draw_box: Button
var btn_carve_box: Button
var btn_draw_walls: Button
var btn_draw_shape: MenuButton
var btn_draw_snap: MenuButton
var wall_actions_box: HBoxContainer
var btn_wall_finish: Button
var btn_wall_close: Button
var btn_wall_undo: Button
var btn_wall_cancel: Button

var mode_group: ButtonGroup = ButtonGroup.new()
var btn_object: Button
var btn_face: Button
var btn_edge: Button
var btn_vertex: Button

var btn_push_pull: Button
var btn_extrude: Button
var btn_inset: Button
var btn_bevel: Button
var btn_bridge: Button
var btn_chamfer: Button
var btn_flip: Button
var btn_delete: Button
var btn_snap_grid: Button

var btn_step_menu: MenuButton
var btn_tools_menu: Button
var spin_step: SpinBox
var _step_buttons: Dictionary = {}
var btn_mat_preview: MenuButton
var btn_apply_mat: Button
var btn_pick_mat: Button

var bottom_bar: HBoxContainer
var lbl_status: Label
var quick_menu: PopupMenu
var _quick_menu_actions: Array[Dictionary] = []

func _init() -> void:
	add_theme_constant_override("separation", 2)
	_build_ui()

func _exit_tree() -> void:
	if spin_step != null and spin_step.get_parent() == null:
		spin_step.queue_free()
	if bottom_bar != null and is_instance_valid(bottom_bar) and bottom_bar.get_parent() == null:
		bottom_bar.queue_free()

func _build_ui() -> void:
	# Subtle Brand Badge
	var title_lbl: Label = Label.new()
	title_lbl.text = "GB"
	title_lbl.tooltip_text = "Greyboxer Active"
	title_lbl.add_theme_color_override("font_color", Color(1.0, 0.65, 0.2))
	title_lbl.add_theme_font_size_override("font_size", 11)
	add_child(title_lbl)
	
	# Interactive Draw Tool Toggles (kept ultra-compact in top bar)
	btn_draw_box = _create_draw_tool_button("Draw", "draw_box", "Draw [Shift+B]: Click-drag (or click points for Polygon) to block out a Box, Cylinder, Arch, or Polygon")
	btn_carve_box = _create_draw_tool_button("Cut", "carve_box", "Carve Hole [Shift+C]: Click-drag (or click points for Polygon) on any face to punch a Box, Round, Arch, or Irregular cutout")
	btn_draw_walls = _create_draw_tool_button("Wall", "draw_walls", "Draw Walls [Shift+W]: Click points to draw walls (Finish Wall / Enter / Space / Click last pt)")
	add_child(btn_draw_box)
	add_child(btn_carve_box)
	add_child(btn_draw_walls)
	
	# Icon-only Selection Mode buttons (keeps top bar well under 450px!)
	btn_object = _create_mode_button("", 0, "res://addons/greyboxer/icons/mode_object.svg", "Object Mode [1]: Move, rotate, select node")
	btn_face = _create_mode_button("", 1, "res://addons/greyboxer/icons/mode_face.svg", "Face Mode [2]: Select, Push/Pull & Extrude faces")
	btn_edge = _create_mode_button("", 2, "res://addons/greyboxer/icons/mode_edge.svg", "Edge Mode [3]: Select edges & chamfer")
	btn_vertex = _create_mode_button("", 3, "res://addons/greyboxer/icons/mode_vertex.svg", "Vertex Mode [4]: Select & drag vertices")
	for mb: Button in [btn_object, btn_face, btn_edge, btn_vertex]:
		mb.flat = true
	btn_face.button_pressed = true
	
	add_child(btn_object)
	add_child(btn_face)
	add_child(btn_edge)
	add_child(btn_vertex)
	
	btn_tools_menu = Button.new()
	btn_tools_menu.text = "Ops"
	btn_tools_menu.tooltip_text = "All Modeling & CSG Actions [Alt+X]"
	btn_tools_menu.pressed.connect(func():
		var pos: Vector2 = btn_tools_menu.get_screen_position() + Vector2(0, btn_tools_menu.size.y)
		show_quick_menu(pos)
	)
	add_child(btn_tools_menu)
	
	# Compact Material Swatch + Paint + Pick
	btn_mat_preview = MenuButton.new()
	btn_mat_preview.flat = false
	btn_mat_preview.custom_minimum_size = Vector2(22, 20)
	btn_mat_preview.tooltip_text = "Select active prototype material"
	_populate_material_popup()
	add_child(btn_mat_preview)
	
	btn_apply_mat = Button.new()
	btn_apply_mat.text = "M"
	btn_apply_mat.tooltip_text = "Apply active material to selection [M]"
	btn_apply_mat.pressed.connect(func(): material_applied_requested.emit(active_material_id))
	add_child(btn_apply_mat)
	
	btn_pick_mat = Button.new()
	btn_pick_mat.text = "Pick"
	btn_pick_mat.toggle_mode = true
	btn_pick_mat.tooltip_text = "Eyedropper: Click any face in 3D view to sample material (or Alt+Left-Click)"
	btn_pick_mat.toggled.connect(func(pressed): eyedropper_toggled.emit(pressed))
	add_child(btn_pick_mat)
	
	# Hidden/internal spin_step kept for API compatibility
	spin_step = SpinBox.new()
	spin_step.min_value = 0.05
	spin_step.max_value = 20.0
	spin_step.step = 0.25
	spin_step.value = 1.0
	spin_step.value_changed.connect(_on_step_value_changed)
	
	# Separate Bottom Viewport Bar (has full viewport width for Shape/Snap/Step, Modeling Tools, Wall Finish, and Status)
	bottom_bar = HBoxContainer.new()
	bottom_bar.add_theme_constant_override("separation", 3)
	bottom_bar.hide()
	
	btn_draw_shape = MenuButton.new()
	btn_draw_shape.flat = false
	btn_draw_shape.text = "Box"
	btn_draw_shape.tooltip_text = "Shape for Draw & Carve tools (Box / Rect, Cylinder / Round, Archway, or Polygon)"
	_populate_draw_shape_popup()
	bottom_bar.add_child(btn_draw_shape)
	
	btn_draw_snap = MenuButton.new()
	btn_draw_snap.flat = false
	btn_draw_snap.text = "0.25"
	btn_draw_snap.tooltip_text = "Draw/Carve/Wall cursor snap (select Free to place anywhere off-grid, or hold Shift)"
	_populate_draw_snap_popup()
	bottom_bar.add_child(btn_draw_snap)
	
	btn_step_menu = MenuButton.new()
	btn_step_menu.flat = false
	btn_step_menu.text = "1m"
	btn_step_menu.tooltip_text = "Modeling step for Push/Pull, Extrude, and Grid Snap"
	_populate_step_popup()
	bottom_bar.add_child(btn_step_menu)
	
	bottom_bar.add_child(VSeparator.new())
	
	btn_push_pull = _create_tool_button("Push", "push_pull", "", "Push/Pull [P]: Slide face(s) along normal without adding side walls (resizes block)")
	btn_extrude = _create_tool_button("", "extrude", "res://addons/greyboxer/icons/extrude.svg", "Extrude [X/E]: Pull out a new section with side walls (or Shift+Drag face handle)")
	btn_inset = _create_tool_button("", "inset", "res://addons/greyboxer/icons/inset.svg", "Inset [I]: Create a uniform inner face border (great before Extrude or Bridge)")
	btn_bevel = _create_tool_button("", "bevel", "res://addons/greyboxer/icons/bevel.svg", "Bevel [B]: Chamfer/round selected face perimeter (or selected edge in Edge mode)")
	btn_delete = _create_tool_button("", "delete", "res://addons/greyboxer/icons/delete.svg", "Delete selected [Del]")
	
	btn_bridge = Button.new()
	btn_bridge.text = "Bridge"
	btn_bridge.tooltip_text = "Bridge: Connect 2 selected faces (punches a tunnel through a wall or spans a gap)"
	btn_bridge.pressed.connect(func(): quick_action_requested.emit("bridge", {}))
	
	btn_chamfer = Button.new()
	btn_chamfer.text = "Chamfer"
	btn_chamfer.tooltip_text = "Chamfer: Bevel selected edge into a flat/smooth chamfer"
	btn_chamfer.pressed.connect(func(): quick_action_requested.emit("bevel_edge", { "amount": _get_scaled_bevel_amount() }))
	
	btn_flip = _create_tool_button("", "flip", "res://addons/greyboxer/icons/flip.svg", "Flip normal [Shift+F]")
	btn_snap_grid = _create_tool_button("Snap", "snap_grid", "", "Snap vertices to active step grid")
	var btn_rot_ccw: Button = _create_tool_button("↶", "rotate_y_ccw", "", "Rotate -90° Y (Yaw) [ [ ]")
	var btn_rot_cw: Button = _create_tool_button("↷", "rotate_y_cw", "", "Rotate +90° Y (Yaw) [ ] ]")
	
	for tbtn: Button in [btn_push_pull, btn_extrude, btn_inset, btn_bevel, btn_bridge, btn_chamfer, btn_flip, btn_delete, btn_snap_grid, btn_rot_ccw, btn_rot_cw]:
		bottom_bar.add_child(tbtn)
	
	wall_actions_box = HBoxContainer.new()
	wall_actions_box.add_theme_constant_override("separation", 3)
	wall_actions_box.visible = false
	
	btn_wall_finish = Button.new()
	btn_wall_finish.text = "Finish Wall"
	btn_wall_finish.add_theme_color_override("font_color", Color(0.4, 0.95, 0.55))
	btn_wall_finish.tooltip_text = "Complete open wall chain without closing [Enter / Space / Click last point]"
	btn_wall_finish.pressed.connect(func(): wall_action_requested.emit("finish_open"))
	wall_actions_box.add_child(btn_wall_finish)
	
	btn_wall_close = Button.new()
	btn_wall_close.text = "Close"
	btn_wall_close.tooltip_text = "Close loop into an enclosed room"
	btn_wall_close.pressed.connect(func(): wall_action_requested.emit("finish_closed"))
	wall_actions_box.add_child(btn_wall_close)
	
	btn_wall_undo = Button.new()
	btn_wall_undo.text = "Undo Pt"
	btn_wall_undo.tooltip_text = "Remove last placed point [Backspace]"
	btn_wall_undo.pressed.connect(func(): wall_action_requested.emit("undo_point"))
	wall_actions_box.add_child(btn_wall_undo)
	
	btn_wall_cancel = Button.new()
	btn_wall_cancel.text = "Cancel"
	btn_wall_cancel.tooltip_text = "Cancel drawing [Esc]"
	btn_wall_cancel.pressed.connect(func(): wall_action_requested.emit("cancel"))
	wall_actions_box.add_child(btn_wall_cancel)
	bottom_bar.add_child(wall_actions_box)
	
	bottom_bar.add_child(VSeparator.new())
	
	lbl_status = Label.new()
	lbl_status.text = "Ready"
	lbl_status.clip_text = true
	lbl_status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lbl_status.custom_minimum_size = Vector2(60, 0)
	lbl_status.tooltip_text = "Greybox metrics"
	lbl_status.add_theme_color_override("font_color", Color(0.85, 0.9, 0.95))
	lbl_status.add_theme_font_size_override("font_size", 12)
	bottom_bar.add_child(lbl_status)
	
	_build_quick_menu()
	_update_context_buttons()
	set_active_material(0)

func _populate_material_popup() -> void:
	var popup: PopupMenu = btn_mat_preview.get_popup()
	popup.clear()
	for i in range(GreyboxMaterials.PRESET_COLORS.size()):
		var p: Dictionary = GreyboxMaterials.PRESET_COLORS[i]
		var col: Color = p["color"]
		var img: Image = Image.create(14, 14, false, Image.FORMAT_RGBA8)
		img.fill(col)
		var tex: ImageTexture = ImageTexture.create_from_image(img)
		popup.add_icon_item(tex, p["name"], p["id"])
	
	if not popup.id_pressed.is_connected(_on_material_popup_selected):
		popup.id_pressed.connect(_on_material_popup_selected)

func _on_material_popup_selected(mat_id: int) -> void:
	set_active_material(mat_id)

func _create_draw_tool_button(text: String, tool_mode: String, tooltip: String) -> Button:
	var btn: Button = Button.new()
	btn.text = text
	btn.tooltip_text = tooltip
	btn.toggle_mode = true
	btn.toggled.connect(func(pressed: bool): _on_draw_tool_toggled(pressed, tool_mode))
	_draw_tool_buttons[tool_mode] = btn
	return btn

func _on_draw_tool_toggled(pressed: bool, tool_mode: String) -> void:
	var next_tool: String = tool_mode if pressed else "select"
	set_active_tool_ui(next_tool)
	active_tool_changed.emit(next_tool)

func set_active_tool_ui(tool_mode: String) -> void:
	active_tool = tool_mode
	for key in _draw_tool_buttons.keys():
		var btn: Button = _draw_tool_buttons[key]
		if btn != null:
			btn.set_pressed_no_signal(key == tool_mode)
	_update_poly_actions_box()
	if tool_mode == "select":
		update_status()

func set_draw_shape_ui(shape_name: String) -> void:
	var matched: Dictionary = DRAW_SHAPE_OPTIONS[0]
	var matched_idx: int = 0
	for i in range(DRAW_SHAPE_OPTIONS.size()):
		if DRAW_SHAPE_OPTIONS[i]["value"] == shape_name:
			matched = DRAW_SHAPE_OPTIONS[i]
			matched_idx = i
			break
	draw_shape = matched["value"]
	if btn_draw_shape != null:
		btn_draw_shape.text = matched["short"]
		var popup: PopupMenu = btn_draw_shape.get_popup()
		for i in range(DRAW_SHAPE_OPTIONS.size()):
			popup.set_item_checked(i, i == matched_idx)
	_update_poly_actions_box()

func _is_polygon_draw_active() -> bool:
	return (active_tool in ["draw_box", "carve_box"]) and (draw_shape == "polygon")

func _update_poly_actions_box() -> void:
	if wall_actions_box == null:
		return
	var is_walls: bool = (active_tool == "draw_walls")
	var is_poly: bool = _is_polygon_draw_active()
	wall_actions_box.visible = is_walls or is_poly
	if is_walls:
		if btn_wall_finish != null:
			btn_wall_finish.text = "Finish Wall"
			btn_wall_finish.tooltip_text = "Complete open wall chain without closing [Enter / Space / Click last point]"
		if btn_wall_close != null:
			btn_wall_close.visible = true
			btn_wall_close.text = "Close"
		if btn_wall_cancel != null:
			btn_wall_cancel.tooltip_text = "Cancel wall drawing [Esc]"
	elif is_poly:
		if btn_wall_finish != null:
			btn_wall_finish.text = "Finish Shape"
			btn_wall_finish.tooltip_text = "Close polygon and extrude/carve [Enter / Space / Click first point]"
		if btn_wall_close != null:
			btn_wall_close.visible = false
		if btn_wall_cancel != null:
			btn_wall_cancel.tooltip_text = "Cancel polygon drawing [Esc]"

func _populate_draw_shape_popup() -> void:
	var popup: PopupMenu = btn_draw_shape.get_popup()
	popup.clear()
	for i in range(DRAW_SHAPE_OPTIONS.size()):
		var opt: Dictionary = DRAW_SHAPE_OPTIONS[i]
		popup.add_radio_check_item(opt["label"], i)
		popup.set_item_checked(i, opt["value"] == draw_shape)
	if not popup.id_pressed.is_connected(_on_draw_shape_selected):
		popup.id_pressed.connect(_on_draw_shape_selected)

func _on_draw_shape_selected(id: int) -> void:
	if id < 0 or id >= DRAW_SHAPE_OPTIONS.size():
		return
	var shape_name: String = DRAW_SHAPE_OPTIONS[id]["value"]
	set_draw_shape_ui(shape_name)
	draw_shape_changed.emit(draw_shape)

func set_draw_status_text(msg: String, tooltip: String = "") -> void:
	if lbl_status != null:
		lbl_status.text = msg
		lbl_status.tooltip_text = tooltip if tooltip != "" else msg

func update_wall_buttons(point_count: int) -> void:
	var min_finish_pts: int = 3 if _is_polygon_draw_active() else 2
	if btn_wall_finish != null:
		btn_wall_finish.disabled = point_count < min_finish_pts
	if btn_wall_close != null:
		btn_wall_close.disabled = point_count < 3
	if btn_wall_undo != null:
		btn_wall_undo.disabled = point_count < 1

func _populate_draw_snap_popup() -> void:
	var popup: PopupMenu = btn_draw_snap.get_popup()
	popup.clear()
	for i in range(DRAW_SNAP_OPTIONS.size()):
		var opt: Dictionary = DRAW_SNAP_OPTIONS[i]
		var lbl: String = "Free (No Snap)" if opt["value"] <= 0.0 else "Grid %s" % opt["label"]
		popup.add_radio_check_item(lbl, i)
		popup.set_item_checked(i, is_equal_approx(draw_snap, opt["value"]))
	if not popup.id_pressed.is_connected(_on_draw_snap_selected):
		popup.id_pressed.connect(_on_draw_snap_selected)

func _on_draw_snap_selected(id: int) -> void:
	if id < 0 or id >= DRAW_SNAP_OPTIONS.size():
		return
	var opt: Dictionary = DRAW_SNAP_OPTIONS[id]
	draw_snap = float(opt["value"])
	btn_draw_snap.text = "Free" if draw_snap <= 0.0 else opt["label"]
	var popup: PopupMenu = btn_draw_snap.get_popup()
	for i in range(DRAW_SNAP_OPTIONS.size()):
		popup.set_item_checked(i, i == id)

func get_effective_draw_snap() -> float:
	if Input.is_key_pressed(KEY_SHIFT):
		return 0.0
	return draw_snap

func _populate_step_popup() -> void:
	if btn_step_menu == null:
		return
	var popup: PopupMenu = btn_step_menu.get_popup()
	popup.clear()
	var steps: Array[float] = [0.25, 0.5, 1.0, 2.0, 4.0]
	for i in range(steps.size()):
		popup.add_radio_check_item("%sm" % str(steps[i]), i)
		popup.set_item_checked(i, is_equal_approx(current_step, steps[i]))
	if not popup.id_pressed.is_connected(_on_step_menu_selected):
		popup.id_pressed.connect(_on_step_menu_selected)

func _on_step_menu_selected(id: int) -> void:
	var steps: Array[float] = [0.25, 0.5, 1.0, 2.0, 4.0]
	if id >= 0 and id < steps.size():
		spin_step.value = steps[id]

func _on_step_value_changed(val: float) -> void:
	current_step = val
	if btn_step_menu != null:
		btn_step_menu.text = "%sm" % str(val)
		var steps: Array[float] = [0.25, 0.5, 1.0, 2.0, 4.0]
		var popup: PopupMenu = btn_step_menu.get_popup()
		for i in range(steps.size()):
			popup.set_item_checked(i, is_equal_approx(val, steps[i]))
	_sync_step_buttons()
	step_changed.emit(val)

func _on_quick_step_pressed(step_val: float) -> void:
	if is_equal_approx(spin_step.value, step_val):
		_sync_step_buttons()
	else:
		spin_step.value = step_val

func _sync_step_buttons() -> void:
	for s in _step_buttons.keys():
		var btn: Button = _step_buttons[s]
		if btn != null:
			btn.set_pressed_no_signal(is_equal_approx(current_step, s))

func _get_scaled_bevel_amount() -> float:
	return snappedf(clampf(current_step * 0.2, 0.05, 0.5), 0.05)

func _build_quick_menu() -> void:
	quick_menu = PopupMenu.new()
	quick_menu.name = "GreyboxQuickActionMenu"
	quick_menu.id_pressed.connect(_on_quick_menu_id_pressed)
	add_child(quick_menu)
	_populate_quick_menu()

func _populate_quick_menu() -> void:
	if quick_menu == null:
		return
	quick_menu.clear()
	_quick_menu_actions.clear()
	
	var step_str: String = String.num(current_step, 2)
	var bevel_amt: float = _get_scaled_bevel_amount()
	var items: Array[Dictionary] = [
		{
			"label": "Push/Pull Face (+%sm) [P]" % step_str,
			"tooltip": "Slide face(s) along normal without adding side walls (resizes block)",
			"op": "push_pull",
			"params": { "distance": current_step }
		},
		{
			"label": "Push/Pull Face (-%sm)" % step_str,
			"tooltip": "Slide face(s) inward along normal without adding side walls",
			"op": "push_pull",
			"params": { "distance": -current_step }
		},
		{
			"label": "Extrude Face (+%sm) [X/E]" % step_str,
			"tooltip": "Pull out a new section with side walls (or Shift+Drag face handle)",
			"op": "extrude",
			"params": { "distance": current_step }
		},
		{
			"label": "Inset Face [I]",
			"tooltip": "Create a uniform inner face border (great before Extrude or Bridge)",
			"op": "inset",
			"params": { "amount": bevel_amt }
		},
		{
			"label": "Bevel Face [B]",
			"tooltip": "Chamfer/round selected face perimeter (or selected edge in Edge mode)",
			"op": "bevel",
			"params": { "amount": snappedf(clampf(current_step * 0.1, 0.05, 0.25), 0.05) }
		},
		{ "separator": true },
		{
			"label": "Bridge 2 Faces",
			"tooltip": "Connect 2 selected faces: punches a tunnel through a wall or spans a gap",
			"op": "bridge",
			"params": {}
		},
		{
			"label": "Chamfer / Bevel Edge",
			"tooltip": "Bevel selected edge into a flat/smooth chamfer",
			"op": "bevel_edge",
			"params": { "amount": bevel_amt }
		},
		{ "label": "Flip Normal", "op": "flip_normal", "params": {} },
		{ "label": "Detach Faces", "op": "detach", "params": {} },
		{ "separator": true },
		{ "label": "Snap to Grid (%sm)" % step_str, "op": "snap_to_grid", "params": { "grid_size": current_step } },
		{ "label": "Subtract Selected Meshes", "op": "boolean_subtract", "params": {} },
		{ "label": "Merge Selected Meshes", "op": "merge_meshes", "params": {} },
		{ "separator": true },
		{ "label": "Delete Selected", "op": "delete_face", "params": {} },
	]
	
	for item in items:
		if item.get("separator", false):
			quick_menu.add_separator()
		else:
			var idx: int = _quick_menu_actions.size()
			_quick_menu_actions.append(item)
			quick_menu.add_item(item["label"], idx)
			if item.has("tooltip"):
				var item_pos: int = quick_menu.get_item_index(idx)
				quick_menu.set_item_tooltip(item_pos, item["tooltip"])

func _on_quick_menu_id_pressed(id: int) -> void:
	if id < 0 or id >= _quick_menu_actions.size():
		return
	var entry: Dictionary = _quick_menu_actions[id]
	quick_action_requested.emit(entry["op"], entry["params"])

## Opens the Alt+X Quick Action Menu at the given screen coordinates.
func show_quick_menu(screen_pos: Vector2) -> void:
	if quick_menu == null:
		return
	_populate_quick_menu()
	quick_menu.reset_size()
	quick_menu.position = Vector2i(screen_pos)
	quick_menu.popup()

func _create_mode_button(text: String, mode_id: int, icon_path: String, tooltip: String) -> Button:
	var btn: Button = Button.new()
	btn.text = text
	btn.tooltip_text = tooltip
	btn.toggle_mode = true
	btn.button_group = mode_group
	if ResourceLoader.exists(icon_path):
		btn.icon = load(icon_path)
	btn.pressed.connect(func(): mode_changed.emit(mode_id))
	return btn

func _create_tool_button(text: String, tool_id: String, icon_path: String, tooltip: String) -> Button:
	var btn: Button = Button.new()
	btn.text = text
	btn.tooltip_text = tooltip
	if icon_path != "" and ResourceLoader.exists(icon_path):
		btn.icon = load(icon_path)
	btn.pressed.connect(func(): tool_triggered.emit(tool_id))
	return btn

func set_active_material(mat_id: int) -> void:
	active_material_id = clampi(mat_id, 0, GreyboxMaterials.PRESET_COLORS.size() - 1)
	var p: Dictionary = GreyboxMaterials.PRESET_COLORS[active_material_id]
	var col: Color = p["color"]
	
	# Update MenuButton preview stylebox
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.bg_color = col
	style.set_corner_radius_all(3)
	style.border_width_left = 1
	style.border_width_top = 1
	style.border_width_right = 1
	style.border_width_bottom = 1
	style.border_color = Color(0.2, 0.2, 0.2, 0.8)
	btn_mat_preview.add_theme_stylebox_override("normal", style)
	btn_mat_preview.add_theme_stylebox_override("hover", style)
	btn_mat_preview.add_theme_stylebox_override("pressed", style)
	btn_mat_preview.tooltip_text = "Active Material: %s (Click to change)" % p["name"]
	
	material_selected.emit(active_material_id)

func set_eyedropper_active(active: bool) -> void:
	if btn_pick_mat != null:
		btn_pick_mat.set_pressed_no_signal(active)

func set_target_node(node: GreyboxMesh3D) -> void:
	_target_node = node
	if _target_node != null:
		set_mode_ui(_target_node.current_mode as int)
	update_status()

func set_mode_ui(mode_id: int) -> void:
	match mode_id:
		0: btn_object.set_pressed_no_signal(true)
		1: btn_face.set_pressed_no_signal(true)
		2: btn_edge.set_pressed_no_signal(true)
		3: btn_vertex.set_pressed_no_signal(true)
	update_status()

func _update_context_buttons() -> void:
	if btn_bridge == null or btn_chamfer == null:
		return
	if _target_node == null or _target_node.mesh_data == null:
		btn_bridge.visible = false
		btn_chamfer.visible = false
		return
	
	var mode: int = _target_node.current_mode
	var two_faces: bool = _target_node.selected_face_indices.size() == 2
	btn_bridge.visible = (mode == GreyboxMesh3D.SelectionMode.FACE) or two_faces
	btn_bridge.tooltip_text = "Bridge (Ready): Connect 2 selected faces: punches a tunnel through a wall or spans a gap" if two_faces else "Bridge (Shift+Click 2 faces): Connect 2 selected faces: punches a tunnel through a wall or spans a gap"
	btn_chamfer.visible = (mode == GreyboxMesh3D.SelectionMode.EDGE)

func update_status() -> void:
	_update_context_buttons()
	if _target_node == null or _target_node.mesh_data == null:
		lbl_status.text = "Ready"
		lbl_status.tooltip_text = "No GreyboxMesh3D selected"
		return
	
	var md: GreyboxMeshData = _target_node.mesh_data
	
	# Face Mode metrics
	if _target_node.current_mode == GreyboxMesh3D.SelectionMode.FACE:
		if _target_node.selected_face_indices.size() > 1:
			var total_area: float = 0.0
			for f_i in _target_node.selected_face_indices:
				total_area += GreyboxMeshOperations.get_face_area(md, f_i)
			lbl_status.text = "%d faces (%.1f m²)" % [_target_node.selected_face_indices.size(), total_area]
			lbl_status.tooltip_text = "%d faces selected\nTotal surface area: %.2f m²" % [_target_node.selected_face_indices.size(), total_area]
			return
		
		var f_idx: int = _target_node.selected_face_index
		if f_idx >= 0 and f_idx < md.get_face_count():
			var info: Dictionary = _target_node.get_face_info(f_idx)
			var dims: Vector2 = info.get("dimensions", Vector2.ZERO)
			var area: float = info.get("area", 0.0)
			var mat_name: String = info.get("material_name", "Mat")
			var norm: Vector3 = info.get("normal", Vector3.ZERO)
			lbl_status.text = "F #%d (%.1f×%.1fm)" % [f_idx, dims.x, dims.y]
			lbl_status.tooltip_text = "Face #%d\nDimensions: %.2f × %.2f m\nArea: %.2f m²\nNormal: (%.2f, %.2f, %.2f)\nMaterial: %s" % [
				f_idx, dims.x, dims.y, area, norm.x, norm.y, norm.z, mat_name
			]
		else:
			lbl_status.text = "%d faces" % md.get_face_count()
			lbl_status.tooltip_text = "%d faces, %d vertices\nClick a face to select\n[P]: Push/Pull  [X/E]: Extrude  [I]: Inset  [B]: Bevel" % [
				md.get_face_count(), md.get_vertex_count()
			]
	
	# Vertex Mode metrics
	elif _target_node.current_mode == GreyboxMesh3D.SelectionMode.VERTEX:
		if _target_node.selected_vertex_index >= 0 and _target_node.selected_vertex_index < md.vertices.size():
			var v: Vector3 = md.vertices[_target_node.selected_vertex_index]
			lbl_status.text = "V #%d" % _target_node.selected_vertex_index
			lbl_status.tooltip_text = "Vertex #%d\nLocal Position: (%.2f, %.2f, %.2f)\nDrag handle in viewport to move" % [
				_target_node.selected_vertex_index, v.x, v.y, v.z
			]
		else:
			lbl_status.text = "%d verts" % md.get_vertex_count()
			lbl_status.tooltip_text = "%d vertices\nClick a vertex handle to select" % md.get_vertex_count()
	
	# Edge Mode metrics
	elif _target_node.current_mode == GreyboxMesh3D.SelectionMode.EDGE:
		var edge: Vector2i = _target_node.selected_edge
		if edge.x >= 0 and edge.y >= 0:
			var l: float = md.get_edge_length(edge)
			lbl_status.text = "E (%d,%d) %.1fm" % [edge.x, edge.y, l]
			lbl_status.tooltip_text = "Edge (%d, %d)\nLength: %.2f m" % [edge.x, edge.y, l]
		else:
			lbl_status.text = "%d edges" % md.get_all_edges().size()
			lbl_status.tooltip_text = "%d edges\nClick an edge to select" % md.get_all_edges().size()
	
	# Object Mode
	else:
		lbl_status.text = "Obj: %s" % _target_node.name
		lbl_status.tooltip_text = "%s\nPosition: (%.2f, %.2f, %.2f)\nFaces: %d, Vertices: %d" % [
			_target_node.name,
			_target_node.global_position.x, _target_node.global_position.y, _target_node.global_position.z,
			md.get_face_count(), md.get_vertex_count()
		]
