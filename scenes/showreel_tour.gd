extends Node3D

## Greyboxer Showcase & Interactive Best-Practices Tour
## Demonstrates procedural primitives, in-engine face modeling, prototype palettes, and physics traversal.

@onready var cinematic_camera: Camera3D = $CinematicCamera
@onready var player: DemoPlayer = $Player
var hud: CanvasLayer = null

# Waypoints for the 5 showcase stations:
# Each waypoint: [camera_pos, look_at_target, title, description, pro_tip]
var stations: Array[Dictionary] = [
	{
		"title": "Station 1: Rapid Primitive Library",
		"desc": "Spawn 12+ pre-calculated, manifold primitives (Boxes, Stairs, Arches, Pillars, Pipes, Doorways, Cones, Toruses) with 100% metric grid alignment.",
		"tip": "💡 Best Practice: Keep 'Pivot at Bottom (Y=0)' enabled so shapes immediately snap to floor level without needing vertical realignment.",
		"cam_pos": Vector3(-12.0, 5.0, 10.0),
		"cam_look": Vector3(-12.0, 1.5, 0.0)
	},
	{
		"title": "Station 2: ProBuilder In-Engine Modeling",
		"desc": "Select any face in the 3D viewport to Extrude rooms, Inset doors/windows, Bevel edges, and Subdivide panels without ever leaving Godot.",
		"tip": "💡 Shortcuts: [E] Extrude Face | [I] Inset Face | [B] Bevel Edge | [F] Flip Normal | [Del] Delete Face",
		"cam_pos": Vector3(0.0, 4.5, 8.5),
		"cam_look": Vector3(0.0, 1.5, 0.0)
	},
	{
		"title": "Station 3: Prototype Color-Coded Palette",
		"desc": "Use high-contrast prototype materials (Orange pathing, Slate walls, Concrete floors, Teal interactables, Red hazard) with World-Triplanar metric grid scaling.",
		"tip": "💡 Triplanar Perfection: Textures scale seamlessly across adjoining walls and floors—never stretch, distort, or break UVs.",
		"cam_pos": Vector3(14.0, 6.0, 10.0),
		"cam_look": Vector3(14.0, 2.0, 0.0)
	},
	{
		"title": "Station 4: Glitch-Free Physics & Traversal",
		"desc": "Built-in trimesh collision winding and FPS step-up assist provide buttery traversal across stairs, ramps, and curved platforms without snagging.",
		"tip": "💡 Stair Design: For high-speed combat, enable 'Smooth Ramp Collider' on stairs to eliminate all camera bob and simplify AI NavMeshes.",
		"cam_pos": Vector3(8.0, 7.5, -8.0),
		"cam_look": Vector3(8.0, 3.0, -18.0)
	},
	{
		"title": "Station 5: 1-Click Release Baking & Blender Export",
		"desc": "Bake interactive Greybox meshes into optimized static MeshInstance3Ds for 60+ FPS release builds, or export directly to Wavefront .OBJ for 3D artists.",
		"tip": "💡 Production Pipeline: Greybox gameplay in Godot -> Playtest & Validate -> Export .OBJ -> Artist details in Blender -> Re-import!",
		"cam_pos": Vector3(-10.0, 6.0, -9.0),
		"cam_look": Vector3(-10.0, 2.5, -18.0)
	}
]

var current_station: int = 0
var station_timer: float = 0.0
const STATION_DURATION: float = 8.0 # Seconds per station in auto-tour

var is_free_walk_mode: bool = false
var target_cam_transform: Transform3D

# UI References
var title_label: Label
var desc_label: Label
var tip_label: Label
var progress_bar: ProgressBar
var mode_btn: Button

func _ready() -> void:
	_setup_environment()
	_build_hud()
	_switch_to_station(0, true)

func _setup_environment() -> void:
	# Ensure camera starts active
	cinematic_camera.current = true
	if player != null:
		player.visible = false
		player.set_physics_process(false)
		var p_hud: CanvasLayer = player.get_node_or_null("PlayerHUD") as CanvasLayer
		if p_hud != null:
			p_hud.visible = false

func _process(delta: float) -> void:
	if is_free_walk_mode:
		return
	
	station_timer += delta
	if station_timer >= STATION_DURATION:
		station_timer = 0.0
		_switch_to_station((current_station + 1) % stations.size())
	
	if progress_bar != null:
		progress_bar.value = (station_timer / STATION_DURATION) * 100.0
	
	# Smooth cinematic camera interpolation
	if cinematic_camera != null:
		cinematic_camera.global_transform = cinematic_camera.global_transform.interpolate_with(target_cam_transform, delta * 3.5)

func _switch_to_station(index: int, instant: bool = false) -> void:
	current_station = clampi(index, 0, stations.size() - 1)
	station_timer = 0.0
	
	var data: Dictionary = stations[current_station]
	if title_label != null:
		title_label.text = data["title"]
	if desc_label != null:
		desc_label.text = data["desc"]
	if tip_label != null:
		tip_label.text = data["tip"]
	
	# Position and look_at target
	var pos: Vector3 = data["cam_pos"]
	var target: Vector3 = data["cam_look"]
	var dummy_cam: Camera3D = Camera3D.new()
	add_child(dummy_cam)
	dummy_cam.global_position = pos
	dummy_cam.look_at(target, Vector3.UP)
	target_cam_transform = dummy_cam.global_transform
	dummy_cam.queue_free()
	
	if instant and cinematic_camera != null:
		cinematic_camera.global_transform = target_cam_transform

func toggle_mode() -> void:
	is_free_walk_mode = not is_free_walk_mode
	if is_free_walk_mode:
		# Switch to first person player
		cinematic_camera.current = false
		if player != null:
			player.visible = true
			player.set_physics_process(true)
			var p_hud: CanvasLayer = player.get_node_or_null("PlayerHUD") as CanvasLayer
			if p_hud != null:
				p_hud.visible = true
			# Spawn player near current station
			var target_pos: Vector3 = stations[current_station]["cam_look"] + Vector3(0, 0.9, 4.0)
			player.global_position = target_pos
			Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
		if mode_btn != null:
			mode_btn.text = "🎥 Switch to Cinematic Tour [Tab]"
	else:
		# Return to cinematic tour
		Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
		if player != null:
			player.set_physics_process(false)
			player.visible = false
			var p_hud: CanvasLayer = player.get_node_or_null("PlayerHUD") as CanvasLayer
			if p_hud != null:
				p_hud.visible = false
		cinematic_camera.current = true
		_switch_to_station(current_station, true)
		if mode_btn != null:
			mode_btn.text = "🎮 Switch to Free Walk (WASD) [Tab]"

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_TAB:
			toggle_mode()
			get_viewport().set_input_as_handled()
		elif not is_free_walk_mode:
			if event.keycode >= KEY_1 and event.keycode <= KEY_5:
				_switch_to_station(event.keycode - KEY_1)
			elif event.keycode == KEY_RIGHT or event.keycode == KEY_D:
				_switch_to_station((current_station + 1) % stations.size())
			elif event.keycode == KEY_LEFT or event.keycode == KEY_A:
				_switch_to_station((current_station - 1 + stations.size()) % stations.size())

func _build_hud() -> void:
	var canvas: CanvasLayer = CanvasLayer.new()
	canvas.name = "TourHUD"
	add_child(canvas)
	
	# Top Header Bar
	var top_panel: PanelContainer = PanelContainer.new()
	top_panel.set_anchors_preset(Control.PRESET_TOP_WIDE)
	var top_style: StyleBoxFlat = StyleBoxFlat.new()
	top_style.bg_color = Color(0.08, 0.10, 0.14, 0.88)
	top_style.content_margin_left = 24
	top_style.content_margin_right = 24
	top_style.content_margin_top = 12
	top_style.content_margin_bottom = 12
	top_panel.add_theme_stylebox_override("panel", top_style)
	canvas.add_child(top_panel)
	
	var top_hbox: HBoxContainer = HBoxContainer.new()
	top_panel.add_child(top_hbox)
	
	var brand_lbl: Label = Label.new()
	brand_lbl.text = "📐 GREYBOXER MASTERCLASS SHOWREEL"
	brand_lbl.add_theme_font_size_override("font_size", 18)
	brand_lbl.add_theme_color_override("font_color", Color(1.0, 0.65, 0.2))
	top_hbox.add_child(brand_lbl)
	
	var spacer: Control = Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_hbox.add_child(spacer)
	
	mode_btn = Button.new()
	mode_btn.text = "🎮 Switch to Free Walk (WASD) [Tab]"
	mode_btn.pressed.connect(toggle_mode)
	top_hbox.add_child(mode_btn)
	
	# Bottom Feature Info Card
	var bottom_panel: PanelContainer = PanelContainer.new()
	bottom_panel.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	bottom_panel.offset_top = -180
	var b_style: StyleBoxFlat = StyleBoxFlat.new()
	b_style.bg_color = Color(0.07, 0.09, 0.13, 0.92)
	b_style.set_corner_radius_all(10)
	b_style.content_margin_left = 32
	b_style.content_margin_right = 32
	b_style.content_margin_top = 16
	b_style.content_margin_bottom = 16
	bottom_panel.add_theme_stylebox_override("panel", b_style)
	canvas.add_child(bottom_panel)
	
	var b_vbox: VBoxContainer = VBoxContainer.new()
	bottom_panel.add_child(b_vbox)
	
	# Chapter Nav Buttons
	var nav_hbox: HBoxContainer = HBoxContainer.new()
	b_vbox.add_child(nav_hbox)
	
	for i in range(stations.size()):
		var btn: Button = Button.new()
		btn.text = " Station %d " % (i + 1)
		btn.pressed.connect(func(): _switch_to_station(i))
		nav_hbox.add_child(btn)
	
	var nav_spacer: Control = Control.new()
	nav_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	nav_hbox.add_child(nav_spacer)
	
	var prev_btn: Button = Button.new()
	prev_btn.text = " ◀ Prev "
	prev_btn.pressed.connect(func(): _switch_to_station((current_station - 1 + stations.size()) % stations.size()))
	nav_hbox.add_child(prev_btn)
	
	var next_btn: Button = Button.new()
	next_btn.text = " Next ▶ "
	next_btn.pressed.connect(func(): _switch_to_station((current_station + 1) % stations.size()))
	nav_hbox.add_child(next_btn)
	
	# Title & Descriptions
	title_label = Label.new()
	title_label.text = stations[0]["title"]
	title_label.add_theme_font_size_override("font_size", 20)
	title_label.add_theme_color_override("font_color", Color(1.0, 1.0, 1.0))
	b_vbox.add_child(title_label)
	
	desc_label = Label.new()
	desc_label.text = stations[0]["desc"]
	desc_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc_label.add_theme_font_size_override("font_size", 14)
	desc_label.add_theme_color_override("font_color", Color(0.85, 0.90, 0.95))
	b_vbox.add_child(desc_label)
	
	tip_label = Label.new()
	tip_label.text = stations[0]["tip"]
	tip_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	tip_label.add_theme_font_size_override("font_size", 13)
	tip_label.add_theme_color_override("font_color", Color(0.3, 0.9, 0.5))
	b_vbox.add_child(tip_label)
	
	progress_bar = ProgressBar.new()
	progress_bar.custom_minimum_size = Vector2(0, 4)
	progress_bar.show_percentage = false
	b_vbox.add_child(progress_bar)
