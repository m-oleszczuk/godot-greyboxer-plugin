class_name DemoPlayer
extends CharacterBody3D

## Robust, responsive first-person character controller for testing greybox levels.

@export var move_speed: float = 7.0
@export var sprint_speed: float = 12.0
@export var jump_velocity: float = 6.0
@export var mouse_sensitivity: float = 0.003
@export var acceleration: float = 60.0 # Snappy responsive FPS acceleration

var gravity: float = 18.0 # Snappy responsive gravity
var camera_pitch: float = 0.0

# Direct key tracking fallback guarantees input works across all keyboard layouts & platforms
var _w_down: bool = false
var _s_down: bool = false
var _a_down: bool = false
var _d_down: bool = false
var _sprint_down: bool = false
var _jump_requested: bool = false
var jump_buffer_timer: float = 0.0
var coyote_timer: float = 0.0
const JUMP_BUFFER_TIME: float = 0.25
const COYOTE_TIME: float = 0.15

@onready var camera: Camera3D = $Camera3D

func _enter_tree() -> void:
	_setup_input_actions()

func _ready() -> void:
	Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
	floor_stop_on_slope = true
	floor_constant_speed = true
	floor_snap_length = 0.4
	floor_max_angle = deg_to_rad(46.0)
	_build_hud()

func _setup_input_actions() -> void:
	var actions = {
		"move_forward": [KEY_W, KEY_UP, KEY_Z],
		"move_backward": [KEY_S, KEY_DOWN],
		"move_left": [KEY_A, KEY_LEFT, KEY_Q],
		"move_right": [KEY_D, KEY_RIGHT],
		"jump": [KEY_SPACE],
		"sprint": [KEY_SHIFT]
	}
	
	for action_name in actions.keys():
		if not InputMap.has_action(action_name):
			InputMap.add_action(action_name)
		# Ensure all key events are bound with both keycode and physical_keycode
		for keycode in actions[action_name]:
			var has_ev = false
			for existing_ev in InputMap.action_get_events(action_name):
				if existing_ev is InputEventKey and (existing_ev.keycode == keycode or existing_ev.physical_keycode == keycode):
					has_ev = true
					break
			if not has_ev:
				var ev = InputEventKey.new()
				ev.keycode = keycode
				ev.physical_keycode = keycode
				InputMap.action_add_event(action_name, ev)

func _input(event: InputEvent) -> void:
	# Direct key polling backup: intercept key events immediately
	if event is InputEventKey:
		var k: InputEventKey = event as InputEventKey
		var pressed: bool = k.pressed and not k.echo
		var released: bool = not k.pressed
		
		var kc: Key = k.physical_keycode if k.physical_keycode != KEY_NONE else k.keycode
		match kc:
			KEY_W, KEY_UP, KEY_Z:
				_w_down = k.pressed
			KEY_S, KEY_DOWN:
				_s_down = k.pressed
			KEY_A, KEY_LEFT, KEY_Q:
				_a_down = k.pressed
			KEY_D, KEY_RIGHT:
				_d_down = k.pressed
			KEY_SHIFT:
				_sprint_down = k.pressed
			KEY_SPACE:
				if pressed:
					_jump_requested = true
		
		# Also check Latin-1 keycode if physical was different
		if k.keycode != kc and k.keycode != KEY_NONE:
			match k.keycode:
				KEY_W, KEY_UP, KEY_Z:
					_w_down = k.pressed
				KEY_S, KEY_DOWN:
					_s_down = k.pressed
				KEY_A, KEY_LEFT, KEY_Q:
					_a_down = k.pressed
				KEY_D, KEY_RIGHT:
					_d_down = k.pressed
				KEY_SHIFT:
					_sprint_down = k.pressed
				KEY_SPACE:
					if pressed:
						_jump_requested = true
		
		# Release mouse on ESC
		if pressed and (kc == KEY_ESCAPE or k.keycode == KEY_ESCAPE):
			if Input.get_mouse_mode() == Input.MOUSE_MODE_CAPTURED:
				Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
			else:
				Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)

func _unhandled_input(event: InputEvent) -> void:
	# Capture mouse on viewport click
	if event is InputEventMouseButton and event.pressed:
		if Input.get_mouse_mode() != Input.MOUSE_MODE_CAPTURED:
			Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
			get_viewport().set_input_as_handled()
	
	# Mouse look
	if event is InputEventMouseMotion and Input.get_mouse_mode() == Input.MOUSE_MODE_CAPTURED:
		var motion: Vector2 = event.relative * mouse_sensitivity
		rotate_y(-motion.x)
		if camera != null:
			camera_pitch = clampf(camera_pitch - motion.y, -deg_to_rad(85.0), deg_to_rad(85.0))
			camera.rotation.x = camera_pitch

func _physics_process(delta: float) -> void:
	# Timers & Gravity
	if is_on_floor():
		coyote_timer = COYOTE_TIME
	else:
		coyote_timer = maxf(0.0, coyote_timer - delta)
		velocity.y -= gravity * delta
	
	# Jump input buffering
	var wants_jump: bool = _jump_requested or Input.is_action_just_pressed("jump") or Input.is_physical_key_pressed(KEY_SPACE) or Input.is_key_pressed(KEY_SPACE)
	_jump_requested = false
	if wants_jump:
		jump_buffer_timer = JUMP_BUFFER_TIME
	else:
		jump_buffer_timer = maxf(0.0, jump_buffer_timer - delta)
	
	# Execute jump if buffered and on floor/coyote time
	if jump_buffer_timer > 0.0 and coyote_timer > 0.0:
		velocity.y = jump_velocity
		jump_buffer_timer = 0.0
		coyote_timer = 0.0
	
	# Calculate input vector combining InputMap, direct state, and physical key fallback
	var input_vec: Vector2 = Vector2.ZERO
	if InputMap.has_action("move_left"):
		input_vec = Input.get_vector("move_left", "move_right", "move_forward", "move_backward")
	
	# If InputMap was idle or unmapped, use direct key state
	if input_vec.is_zero_approx():
		if _w_down or Input.is_physical_key_pressed(KEY_W) or Input.is_key_pressed(KEY_W) or Input.is_physical_key_pressed(KEY_UP) or Input.is_key_pressed(KEY_UP) or Input.is_key_pressed(KEY_Z):
			input_vec.y -= 1.0
		if _s_down or Input.is_physical_key_pressed(KEY_S) or Input.is_key_pressed(KEY_S) or Input.is_physical_key_pressed(KEY_DOWN) or Input.is_key_pressed(KEY_DOWN):
			input_vec.y += 1.0
		if _a_down or Input.is_physical_key_pressed(KEY_A) or Input.is_key_pressed(KEY_A) or Input.is_physical_key_pressed(KEY_LEFT) or Input.is_key_pressed(KEY_LEFT) or Input.is_key_pressed(KEY_Q):
			input_vec.x -= 1.0
		if _d_down or Input.is_physical_key_pressed(KEY_D) or Input.is_key_pressed(KEY_D) or Input.is_physical_key_pressed(KEY_RIGHT) or Input.is_key_pressed(KEY_RIGHT):
			input_vec.x += 1.0
		if not input_vec.is_zero_approx():
			input_vec = input_vec.normalized()
	
	var is_sprinting: bool = _sprint_down or Input.is_action_pressed("sprint") or Input.is_physical_key_pressed(KEY_SHIFT) or Input.is_key_pressed(KEY_SHIFT)
	var target_speed: float = sprint_speed if is_sprinting else move_speed
	
	# Transform input direction to world space
	var wish_dir: Vector3 = (transform.basis * Vector3(input_vec.x, 0, input_vec.y)).normalized()
	
	# Crisp, responsive movement
	if wish_dir.length_squared() > 0.001:
		velocity.x = move_toward(velocity.x, wish_dir.x * target_speed, acceleration * delta)
		velocity.z = move_toward(velocity.z, wish_dir.z * target_speed, acceleration * delta)
	else:
		velocity.x = move_toward(velocity.x, 0.0, acceleration * delta)
		velocity.z = move_toward(velocity.z, 0.0, acceleration * delta)
	# Step-up stair assist allows walking up physical steps without bumping walls
	if (is_on_floor() or coyote_timer > 0.0) and wish_dir.length_squared() > 0.001:
		_snap_up_stairs_check(wish_dir, delta)
	
	move_and_slide()

const MAX_STEP_HEIGHT: float = 0.38

func _snap_up_stairs_check(wish_dir: Vector3, delta: float) -> void:
	var horiz_vel: Vector3 = Vector3(velocity.x, 0, velocity.z)
	var move_dist: Vector3 = (wish_dir * maxf(horiz_vel.length(), move_speed)) * delta
	if move_dist.length_squared() < 0.0001:
		return
	
	# 1. Test if horizontal movement is blocked by a step riser / wall
	var col: KinematicCollision3D = KinematicCollision3D.new()
	if not test_move(global_transform, move_dist, col):
		return # Free path ahead, move_and_slide will handle normal movement
	
	# 2. Test vertical clearance (room above to step up)
	var up_vec: Vector3 = Vector3(0, MAX_STEP_HEIGHT, 0)
	if test_move(global_transform, up_vec):
		return # Blocked overhead (ceiling)
	
	# 3. Test horizontal move at elevated height
	var elevated_xform: Transform3D = global_transform.translated(up_vec)
	if test_move(elevated_xform, move_dist):
		return # Wall is taller than MAX_STEP_HEIGHT
	
	# 4. Cast downward to find the step surface
	var elevated_forward_xform: Transform3D = elevated_xform.translated(move_dist)
	var down_col: KinematicCollision3D = KinematicCollision3D.new()
	if test_move(elevated_forward_xform, -up_vec, down_col):
		var normal: Vector3 = down_col.get_normal()
		if normal.y >= 0.6: # Walkable step surface
			var step_h: float = MAX_STEP_HEIGHT - down_col.get_travel().length()
			if step_h > 0.01 and step_h <= MAX_STEP_HEIGHT:
				global_position.y += step_h
				global_position += move_dist

func _build_hud() -> void:
	var canvas: CanvasLayer = CanvasLayer.new()
	canvas.name = "PlayerHUD"
	add_child(canvas)
	
	# Center crosshair
	var crosshair: Label = Label.new()
	crosshair.text = "+"
	crosshair.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	crosshair.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	crosshair.set_anchors_preset(Control.PRESET_CENTER)
	crosshair.add_theme_font_size_override("font_size", 22)
	crosshair.add_theme_color_override("font_color", Color(1, 1, 1, 0.8))
	canvas.add_child(crosshair)
	
	# Controls help label
	var info_box: PanelContainer = PanelContainer.new()
	info_box.set_anchors_preset(Control.PRESET_TOP_LEFT)
	info_box.position = Vector2(16, 16)
	
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.bg_color = Color(0.1, 0.12, 0.15, 0.8)
	style.set_corner_radius_all(6)
	style.content_margin_left = 12
	style.content_margin_right = 12
	style.content_margin_top = 8
	style.content_margin_bottom = 8
	info_box.add_theme_stylebox_override("panel", style)
	
	var info_lbl: Label = Label.new()
	info_lbl.text = "🎮 WASD / Arrow Keys : Move\nSPACE : Jump | SHIFT : Sprint\nMOUSE : Look Around | ESC : Toggle Mouse Cursor\n(Click anywhere in window to capture mouse)"
	info_lbl.add_theme_font_size_override("font_size", 13)
	info_lbl.add_theme_color_override("font_color", Color(0.9, 0.95, 1.0))
	info_box.add_child(info_lbl)
	canvas.add_child(info_box)
