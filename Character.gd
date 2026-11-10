extends CharacterBody3D

const SPEED = 3.0
const MOUSE_SENSITIVITY = 0.003

@onready var neck: Node3D = $Neck
@onready var camera: Camera3D = $Neck/Camera3D

func _ready() -> void:
    # Capture the mouse cursor inside the game window
    Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)

func _unhandled_input(event: InputEvent) -> void:
    # Handle looking around with the mouse
    if event is InputEventMouseMotion:
        rotate_y(-event.relative.x * MOUSE_SENSITIVITY)
        neck.rotate_x(-event.relative.y * MOUSE_SENSITIVITY)
        # Prevent the camera from flipping completely upside down
        neck.rotation.x = clamp(neck.rotation.x, deg_to_rad(-80), deg_to_rad(80))
        
    # Allow unlocking the mouse by hitting Escape (to click UI overlays)
    if event.is_action_pressed("ui_cancel"):
        if Input.get_mouse_mode() == Input.MOUSE_MODE_CAPTURED:
            Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
        else:
            Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)

func _physics_process(delta: float) -> void:
    # Simple keyboard movement input
    var input_dir := Input.get_vector("ui_left", "ui_right", "ui_up", "ui_down")
    var direction := (transform.basis * Vector3(input_dir.x, 0, input_dir.y)).normalized()
    
    if direction:
        velocity.x = direction.x * SPEED
        velocity.z = direction.z * SPEED
    else:
        velocity.x = move_toward(velocity.x, 0, SPEED)
        velocity.z = move_toward(velocity.z, 0, SPEED)

    move_and_slide()
