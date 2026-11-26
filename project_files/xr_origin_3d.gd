extends XROrigin3D

# --- PARAMETRY Z INSTRUKCJI (PKT 5.1) ---
@export var move_speed: float = 2.5
@export var deadzone: float = 0.15

# --- PARAMETRY NASZYCH MODYFIKACJI (SNAP TURN + GRAWITACJA + KOLIZJE) ---
@export var snap_turn_angle: float = 45.0
@export var gravity: float = 9.8

@onready var xr_camera: XRCamera3D = $XRCamera3D
@onready var left_ctrl: XRController3D = $LeftController
@onready var right_ctrl: XRController3D = $RightController

var left_stick: Vector2 = Vector2.ZERO
var right_stick: Vector2 = Vector2.ZERO
var can_snap_turn: bool = true
var vertical_velocity: float = 0.0
var player_body: CharacterBody3D

func _ready() -> void:
	if left_ctrl:
		left_ctrl.input_vector2_changed.connect(_on_left_stick_changed)
	if right_ctrl:
		right_ctrl.input_vector2_changed.connect(_on_right_stick_changed)
	_setup_player_collision()

func _setup_player_collision() -> void:
	# Tworzymy kapsułę kolizyjną automatycznie z kodu (bez klikania w drzewie sceny)
	player_body = CharacterBody3D.new()
	player_body.name = "PlayerBody"
	# Warstwa 0, żeby laser teleportu nie trafiał w gracza; maska 1, żeby wykrywać figury i podłogę
	player_body.collision_layer = 0
	player_body.collision_mask = 1

	var col := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.25
	capsule.height = 1.6
	col.shape = capsule
	col.position.y = 0.8

	player_body.add_child(col)
	get_parent().add_child.call_deferred(player_body)
	player_body.set_deferred("global_position", global_position)

func _on_left_stick_changed(action_name: String, value: Vector2) -> void:
	if action_name == "primary" or action_name == "thumbstick":
		left_stick = value

func _on_right_stick_changed(action_name: String, value: Vector2) -> void:
	if action_name == "primary" or action_name == "thumbstick":
		right_stick = value

func _physics_process(delta: float) -> void:
	_handle_snap_turn()
	_handle_movement_and_gravity(delta)

# --- 1. PŁYNNA LOKOMOCJA Z KOLIZJAMI I GRAWITACJĄ ---
func _handle_movement_and_gravity(delta: float) -> void:
	if not is_instance_valid(player_body) or not player_body.is_inside_tree():
		return

	# Ustawiamy kapsułę dokładnie pod aktualną pozycją głowy gracza
	var start_pos := Vector3(xr_camera.global_position.x, global_position.y, xr_camera.global_position.z)
	player_body.global_position = start_pos

	var v: Vector2 = left_stick
	if left_ctrl:
		var polled: Vector2 = left_ctrl.get_vector2("primary")
		if polled != Vector2.ZERO:
			v = polled

	var horizontal_vel := Vector3.ZERO
	if v.length() >= deadzone:
		var fwd := -xr_camera.global_transform.basis.z
		fwd.y = 0.0
		fwd = fwd.normalized()

		var right := xr_camera.global_transform.basis.x
		right.y = 0.0
		right = right.normalized()

		var dir := fwd * (-v.y) + right * (v.x)
		if dir.length() > 0.0:
			horizontal_vel = dir.normalized() * move_speed

	# Grawitacja i opadanie z figur
	if player_body.is_on_floor() and vertical_velocity <= 0.0:
		vertical_velocity = -0.1
	else:
		vertical_velocity -= gravity * delta

	player_body.velocity = Vector3(horizontal_vel.x, vertical_velocity, horizontal_vel.z)
	player_body.move_and_slide()

	# Przesuwamy gracza VR dokładnie o tyle, ile pozwoliła fizyka (zatrzymanie na ścianie)
	var moved := player_body.global_position - start_pos
	global_position += moved

	# Zabezpieczenie przed zapadnięciem się pod podłogę
	if global_position.y < 0.0:
		global_position.y = 0.0
		vertical_velocity = 0.0

# --- 2. OBRÓT SKOKOWY ---
func _handle_snap_turn() -> void:
	var v: Vector2 = right_stick
	if right_ctrl:
		var polled: Vector2 = right_ctrl.get_vector2("primary")
		if polled != Vector2.ZERO:
			v = polled

	if abs(v.x) > 0.6 and can_snap_turn:
		var angle_rad := deg_to_rad(-sign(v.x) * snap_turn_angle)
		var cam_pos := xr_camera.global_position
		global_position -= cam_pos
		global_position = global_position.rotated(Vector3.UP, angle_rad)
		global_position += cam_pos
		rotate_y(angle_rad)
		can_snap_turn = false
	elif abs(v.x) < 0.3:
		can_snap_turn = true
