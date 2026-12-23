extends Node3D

# Sky, sun, clouds, cloud shadows and weather for a match.
#
# Gameplay: the current weather is pushed into the match's WeatherEffects node (ground speed,
# vision, air vision, plus low air vision zones under thick cloud), which the game systems read.
# Extra hooks for economy/combat code:
#   var atmosphere = get_tree().get_first_node_in_group("atmosphere")
#   atmosphere.weather_changed                       # signal(weather: StringName)
#   atmosphere.get_weather() -> StringName           # &"clear", &"hazy", &"overcast", ...
#   atmosphere.get_vision_multiplier() -> float      # scale unit sight ranges
#   atmosphere.get_ground_speed_multiplier() -> float
#   atmosphere.get_wood_growth_multiplier() -> float
#   atmosphere.get_air_scouting_multiplier_at(pos) -> float   # < 1 under thick cloud
#   atmosphere.get_cloud_density_at(pos) -> float    # 0..1 cloud above a world position
#   atmosphere.get_wind() -> Vector2                 # m/s on the XZ plane
#   atmosphere.set_weather(weather, transition_s)    # force a weather (scripts, missions)
#   atmosphere.get_time_of_day()                     # the match clock, see TimeOfDay.gd
#   atmosphere.get_wetness() -> float                # 0..1 how soaked the ground is
#   atmosphere.lightning_struck                      # signal(world_position: Vector3)
#   atmosphere.strike_lightning()                    # a bolt in view now
#   atmosphere.ball_lightning_burst                  # signal(world_position: Vector3)
#   atmosphere.show_ball_lightning()                 # ball lightning in view now
# Multipliers blend smoothly during weather transitions.

signal weather_changed(weather)
signal lightning_struck(world_position)  # for thunder: the bolt lands here
signal ball_lightning_burst(world_position)  # the moment a ball of lightning goes off

const CloudShader = preload("res://source/shaders/3d/clouds.gdshader")
const CloudTexture = preload("res://assets/textures/clouds_tile.png")
const CloudShadowShader = preload("res://source/shaders/3d/cloud_shadows.gdshader")
const TimeOfDay = preload("res://source/match/environment/TimeOfDay.gd")
const Lightning = preload("res://source/match/environment/Lightning.gd")
const BallLightning = preload("res://source/match/environment/BallLightning.gd")
const GroundFogShader = preload("res://source/shaders/3d/ground_fog.gdshader")
const TerrainMaterial = preload(
	"res://source/match/resources/materials/desert_terrain.material.tres"
)

const CLOUD_HEIGHT = 32.0
const CLOUD_ZONE_SPACING = 12.0
const CLOUD_ZONE_REFRESH_S = 2.0
const THICK_CLOUD_DENSITY = 0.6
const CLOUD_PERIOD = 360.0
const CLOUDS_FADE_IN_CAMERA_SIZES = Vector2(42.0, 85.0)
# the sun turns in steps this big, so shadow edges don't crawl every frame
const SUN_ANGLE_STEP_DEG = 0.25
const MIN_SUN_ELEVATION_DEG = 6.0
# the ground soaks in about half a minute of rain and takes a couple of minutes to dry
const SOAK_PER_S = 1.0 / 30.0
const DRY_PER_S = 1.0 / 120.0
const WETNESS_STEP = 0.01  # the terrain material is only touched when wetness moves this much
const FOG_PERIOD = 150.0
const FOG_BREATH_S = 80.0  # banks of ground fog swell and shrink over about this long
const FOG_BREATH = 0.28  # and lose this share of their cover at the low point
const FOG_DENSITY = 0.7  # how much the thickest fog hides by day
const FOG_NIGHT_DENSITY = 0.6  # that share of it at night: a dark picture has less to lose
const BALL_LIGHTNING_HEIGHT = Vector2(8.0, 12.0)
const WEATHERS = {
	&"clear":
	{
		"weight": 45.0,
		"coverage": 0.45,
		"shadow_opacity": 0.7,
		"sun_energy": 1.15,
		"sun_color": Color(1.0, 0.93, 0.82),
		"ambient_energy": 1.0,
		"haze": 0.0,
		"haze_color": Color(0.93, 0.8, 0.65),
		"rain": 0.0,
		"dust": 0.0,
		"wind_speed": 3.0,
		"vision": 1.0,
		"ground_speed": 1.0,
		"wood_growth": 1.0,
		"fog": 0.0,
	},
	&"hazy":
	{
		"weight": 20.0,
		"coverage": 0.22,
		"shadow_opacity": 0.45,
		"sun_energy": 1.05,
		"sun_color": Color(1.0, 0.88, 0.72),
		"ambient_energy": 1.1,
		"haze": 0.25,
		"haze_color": Color(0.95, 0.82, 0.66),
		"rain": 0.0,
		"dust": 0.15,
		"wind_speed": 4.0,
		"vision": 0.9,
		"ground_speed": 1.0,
		"wood_growth": 0.9,
		"fog": 0.3,
	},
	&"overcast":
	{
		"weight": 15.0,
		"coverage": 0.72,
		"shadow_opacity": 0.3,
		"sun_energy": 0.7,
		"sun_color": Color(0.9, 0.9, 0.92),
		"ambient_energy": 1.05,
		"haze": 0.1,
		"haze_color": Color(0.75, 0.75, 0.78),
		"rain": 0.0,
		"dust": 0.0,
		"wind_speed": 5.0,
		"vision": 0.95,
		"ground_speed": 1.0,
		"wood_growth": 1.15,
		"fog": 0.25,
	},
	&"rain":
	{
		"weight": 8.0,
		"coverage": 0.88,
		"shadow_opacity": 0.2,
		"sun_energy": 0.5,
		"sun_color": Color(0.8, 0.84, 0.9),
		"ambient_energy": 0.9,
		"haze": 0.3,
		"haze_color": Color(0.58, 0.62, 0.68),
		"rain": 1.0,
		"dust": 0.0,
		"wind_speed": 6.0,
		"vision": 0.8,
		"ground_speed": 0.85,
		"wood_growth": 1.6,
		"fog": 0.2,
	},
	&"sandstorm":
	{
		"weight": 12.0,
		"coverage": 0.3,
		"shadow_opacity": 0.15,
		"sun_energy": 0.65,
		"sun_color": Color(1.0, 0.75, 0.5),
		"ambient_energy": 0.95,
		"haze": 0.6,
		"haze_color": Color(0.86, 0.6, 0.38),
		"rain": 0.0,
		"dust": 1.0,
		"wind_speed": 14.0,
		"vision": 0.55,
		"ground_speed": 0.7,
		"wood_growth": 0.8,
		"fog": 0.0,
	},
	&"fog":
	{
		"weight": 0.0,  # only under looks that give it a weight
		"coverage": 0.8,
		"shadow_opacity": 0.15,
		"sun_energy": 0.5,
		"sun_color": Color(0.86, 0.88, 0.9),
		"ambient_energy": 1.0,
		"haze": 0.35,
		"haze_color": Color(0.7, 0.72, 0.74),
		"rain": 0.0,
		"dust": 0.0,
		"wind_speed": 2.0,
		"vision": 0.65,
		"ground_speed": 1.0,
		"wood_growth": 1.2,
		"fog": 0.76,
	},
}
const BLENDED_KEYS = [
	"coverage",
	"shadow_opacity",
	"sun_energy",
	"sun_color",
	"ambient_energy",
	"haze",
	"haze_color",
	"rain",
	"dust",
	"wind_speed",
	"vision",
	"ground_speed",
	"wood_growth",
	"fog",
]

@export var initial_weather = &"clear"
@export var random_weather = true
@export var weather_duration_range_s = Vector2(150.0, 320.0)
@export var transition_duration_s = 18.0

var _weather = &"clear"
var _current = {}
var _from = {}
var _transition_progress = 1.0
var _transition_duration = 1.0
var _time_to_next_weather = 0.0
var _wind_angle = 0.6
var _cloud_offset = Vector2.ZERO
var _cloud_image = null
var _rng = RandomNumberGenerator.new()
var _lightning_cooldown = 6.0
var _flash = 0.0
var _cloud_shadows = MeshInstance3D.new()
var _cloud_zone_timer = 0.0
var _particle_areas = {}  # particles -> emission half-size last applied
var _time_of_day = TimeOfDay.new()
var _lightning = Lightning.new()
var _ball_lightning = BallLightning.new()
var _dry_lightning_cooldown = -1.0  # below 0: not drawn yet
var _ball_lightning_cooldown = -1.0
var _ground_fog = MeshInstance3D.new()
var _fog_offset = Vector2.ZERO
var _fog_offset_fine = Vector2.ZERO
var _fog_time = 0.0
var _wetness = 0.0
var _applied_wetness = -1.0
var _ambient_base = {"environment": null, "color": Color.WHITE, "exposure": 1.0}

@onready var _match = find_parent("Match")
@onready var _clouds = $Clouds
@onready var _rain = $Rain
@onready var _dust = $Dust
@onready var _dust_haze = $DustHaze
@onready var _splashes = $Splashes


func _ready():
	add_to_group("atmosphere")
	_rng.randomize()
	_time_of_day.name = "TimeOfDay"
	add_child(_time_of_day)
	_lightning.name = "Lightning"
	_lightning.struck.connect(func(world_position): lightning_struck.emit(world_position))
	add_child(_lightning)
	_ball_lightning.name = "BallLightning"
	_ball_lightning.burst.connect(_on_ball_lightning_burst)
	add_child(_ball_lightning)
	_cloud_image = CloudTexture.get_image()
	if _cloud_image.is_compressed():
		_cloud_image.decompress()
	_setup_clouds()
	_setup_cloud_shadows()
	_setup_ground_fog()
	_weather = initial_weather if initial_weather in WEATHERS else &"clear"
	_current = WEATHERS[_weather].duplicate()
	_time_to_next_weather = _rng.randf_range(weather_duration_range_s.x, weather_duration_range_s.y)
	_apply()


func _process(delta):
	_advance_weather(delta)
	_advance_wind(delta)
	_apply()
	_follow_camera()
	_update_lightning(delta)
	_update_wetness(delta)
	_update_weather_effects(delta)


func get_weather():
	return _weather


func get_vision_multiplier():
	return _current.vision * _time_of_day.get_light().vision


func get_time_of_day():
	return _time_of_day


func get_wetness():
	return _wetness


func get_ground_speed_multiplier():
	return _current.ground_speed


func get_wood_growth_multiplier():
	return _current.wood_growth


func get_rain_intensity():
	return _current.rain


func get_dust_intensity():
	return _current.dust


func get_wind():
	return Vector2.from_angle(_wind_angle) * _current.wind_speed


func get_cloud_density_at(world_position: Vector3) -> float:
	var uv = (Vector2(world_position.x, world_position.z) - _cloud_offset) / CLOUD_PERIOD
	var pixel = Vector2i(
		posmod(int(uv.x * _cloud_image.get_width()), _cloud_image.get_width()),
		posmod(int(uv.y * _cloud_image.get_height()), _cloud_image.get_height())
	)
	var value = _cloud_image.get_pixelv(pixel).r
	var threshold = 1.0 - _current.coverage
	return smoothstep(threshold, threshold + 0.18, value)


func get_air_scouting_multiplier_at(world_position: Vector3) -> float:
	"""air units see less of what lies under thick cloud; sandstorms blind them further"""
	var cloud = get_cloud_density_at(world_position)
	return clamp(1.0 - cloud * 0.6, 0.3, 1.0) * lerp(1.0, 0.6, _current.dust)


func set_weather(weather, transition_s = -1.0):
	assert(weather in WEATHERS, "unknown weather: {0}".format([weather]))
	_from = _current.duplicate()
	_weather = weather
	_transition_duration = transition_duration_s if transition_s < 0.0 else transition_s
	_transition_progress = 0.0 if _transition_duration > 0.0 else 1.0
	if _transition_progress >= 1.0:
		_current = WEATHERS[weather].duplicate()
	weather_changed.emit(weather)


func set_weather_immediately(weather):
	"""used by screenshot tooling and debug menus"""
	set_weather(StringName(weather), 0.0)
	_apply()


func _setup_clouds():
	var plane = PlaneMesh.new()
	plane.size = Vector2(900.0, 900.0)
	_clouds.mesh = plane
	var material = ShaderMaterial.new()
	material.shader = CloudShader
	material.set_shader_parameter("cloud_texture", CloudTexture)
	material.set_shader_parameter("period", CLOUD_PERIOD)
	material.render_priority = 3  # above the fog of war overlay, so map edges don't cut clouds
	_clouds.material_override = material
	_clouds.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _setup_cloud_shadows():
	_cloud_shadows.name = "CloudShadows"
	var quad = QuadMesh.new()
	quad.size = Vector2(2.0, 2.0)
	quad.flip_faces = true
	_cloud_shadows.mesh = quad
	_cloud_shadows.extra_cull_margin = 16384.0
	_cloud_shadows.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var material = ShaderMaterial.new()
	material.shader = CloudShadowShader
	material.render_priority = 1  # below the fog of war overlay
	material.set_shader_parameter("cloud_texture", CloudTexture)
	material.set_shader_parameter("period", CLOUD_PERIOD)
	material.set_shader_parameter("cloud_height", CLOUD_HEIGHT)
	_cloud_shadows.material_override = material
	add_child(_cloud_shadows)


func _setup_ground_fog():
	_ground_fog.name = "GroundFog"
	var quad = QuadMesh.new()
	quad.size = Vector2(2.0, 2.0)
	quad.flip_faces = true
	_ground_fog.mesh = quad
	_ground_fog.extra_cull_margin = 16384.0
	_ground_fog.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var material = ShaderMaterial.new()
	material.shader = GroundFogShader
	material.render_priority = 1  # below the fog of war overlay, like the cloud shadows
	material.set_shader_parameter("noise_texture", CloudTexture)
	material.set_shader_parameter("period", FOG_PERIOD)
	_ground_fog.material_override = material
	_ground_fog.visible = false
	add_child(_ground_fog)


func _advance_weather(delta):
	if _transition_progress < 1.0:
		_transition_progress = min(_transition_progress + delta / _transition_duration, 1.0)
		var target = WEATHERS[_weather]
		var weight = smoothstep(0.0, 1.0, _transition_progress)
		for key in BLENDED_KEYS:
			_current[key] = lerp(_from[key], target[key], weight)
	if not random_weather:
		return
	_time_to_next_weather -= delta
	if _time_to_next_weather <= 0.0:
		_time_to_next_weather = _rng.randf_range(
			weather_duration_range_s.x, weather_duration_range_s.y
		)
		set_weather(_pick_next_weather())


func _pick_next_weather():
	var weights = {}
	var total = 0.0
	for weather in WEATHERS:
		if weather != _weather:
			weights[weather] = _weather_weight(weather)
			total += weights[weather]
	if total <= 0.0:
		return _weather
	var roll = _rng.randf() * total
	for weather in weights:
		roll -= weights[weather]
		if roll <= 0.0 and weights[weather] > 0.0:
			return weather
	return _weather


func _weather_weight(weather):
	"""the look may change how often a weather comes up (the Zone has no sandstorms)"""
	var look = get_tree().get_first_node_in_group("look")
	var weight = WEATHERS[weather].weight
	return look.get_weather_weight(String(weather), weight) if look != null else weight


func _advance_wind(delta):
	_wind_angle += sin(Time.get_ticks_msec() / 40000.0) * delta * 0.01
	_cloud_offset += get_wind() * delta * 0.6
	# ground fog creeps along slower than the clouds, its two layers at different speeds
	_fog_offset += get_wind() * delta * 0.3
	_fog_offset_fine += get_wind().rotated(0.7) * delta * 0.5
	_fog_time += delta


func _apply():
	# the art direction (Look.gd) scales and tints what the weather sets
	var look = get_tree().get_first_node_in_group("look")
	var look_sun_energy = look.get_sun_energy_multiplier() if look != null else 1.0
	var look_sun_tint = look.get_sun_tint() if look != null else Color.WHITE
	var look_ambient = look.get_ambient_multiplier() if look != null else 1.0
	var look_haze = look.get_haze_multiplier() if look != null else 1.0
	var haze = _current.haze * look_haze + (look.get_base_haze() if look != null else 0.0)
	var cloud_material = _clouds.material_override
	cloud_material.set_shader_parameter("coverage", _current.coverage)
	cloud_material.set_shader_parameter("offset", _cloud_offset)
	var camera = get_viewport().get_camera_3d()
	var zoom_visibility = 0.0
	if camera != null:
		zoom_visibility = smoothstep(
			CLOUDS_FADE_IN_CAMERA_SIZES.x, CLOUDS_FADE_IN_CAMERA_SIZES.y, camera.size
		)
	cloud_material.set_shader_parameter("visibility", zoom_visibility)
	var shadow_material = _cloud_shadows.material_override
	shadow_material.set_shader_parameter("opacity", _current.shadow_opacity)
	shadow_material.set_shader_parameter("coverage", _current.coverage)
	shadow_material.set_shader_parameter("offset", _cloud_offset)
	var hour_light = _time_of_day.get_light()
	var look_haze_color = look.get_haze_color() if look != null else null
	var haze_color = look_haze_color if look_haze_color != null else _current.haze_color
	# banks of ground fog, under looks that show them: they drift with the wind and swell and
	# shrink, so the fog moves in and out even while the weather holds
	var fog_banks = _current.fog * (look.get_fog_banks() if look != null else 0.0)
	_ground_fog.visible = fog_banks > 0.01
	if _ground_fog.visible:
		var fog_material = _ground_fog.material_override
		var breath = 1.0 - FOG_BREATH * (0.5 - 0.5 * sin(_fog_time * TAU / FOG_BREATH_S))
		# the haze tint of the hour is the measure of daylight: about 0.5 at night, 1 at noon
		var daylight = smoothstep(0.5, 0.75, hour_light.haze_tint.get_luminance())
		var density = FOG_DENSITY * lerp(FOG_NIGHT_DENSITY, 1.0, daylight)
		fog_material.set_shader_parameter("coverage", fog_banks * breath)
		fog_material.set_shader_parameter("density", density)
		fog_material.set_shader_parameter("offset", _fog_offset)
		fog_material.set_shader_parameter("offset_fine", _fog_offset_fine)
		fog_material.set_shader_parameter("fog_color", haze_color * hour_light.haze_tint)
	var sun = _get_sun()
	if sun != null:
		if _time_of_day.enabled:
			_turn_sun(sun, look, hour_light)
		shadow_material.set_shader_parameter("sun_direction", -sun.global_transform.basis.z)
		sun.light_energy = (
			_current.sun_energy * look_sun_energy * hour_light.energy + _flash * 3.0
		)
		sun.light_color = _current.sun_color * look_sun_tint * hour_light.color
	var environment = _get_environment()
	if environment != null:
		if _ambient_base.environment != environment:
			_ambient_base = {
				"environment": environment,
				"color": environment.ambient_light_color,
				"exposure": environment.tonemap_exposure,
			}
		environment.ambient_light_energy = (
			_current.ambient_energy * look_ambient * hour_light.ambient
		)
		environment.ambient_light_color = _ambient_base.color * hour_light.ambient_tint
		environment.tonemap_exposure = _ambient_base.exposure * hour_light.exposure
		environment.fog_enabled = haze > 0.01
		environment.fog_light_color = haze_color * hour_light.haze_tint
		# the camera looks down at 30 degrees, so the ground is about twice its height away
		var camera_distance = 80.0 if camera == null else max(camera.global_position.y, 1.0) * 2.0
		environment.fog_density = haze * 0.55 / camera_distance
		environment.fog_sky_affect = 0.0
	# zoomed out, single drops and dust grains are too small to see: emit fewer of them
	var particle_share = lerp(1.0, 0.4, zoom_visibility)
	_set_particles(_rain, _current.rain, particle_share)
	_set_particles(_splashes, _current.rain, particle_share)
	_set_particles(_dust, _current.dust, particle_share)
	_set_particles(_dust_haze, _current.dust, 1.0)
	if not _dust.emitting:
		return
	var wind = get_wind()
	for particles in [_dust, _dust_haze]:
		var process_material = particles.process_material
		process_material.direction = Vector3(wind.x, 0.0, wind.y).normalized()
		process_material.initial_velocity_min = _current.wind_speed * 1.2
		process_material.initial_velocity_max = _current.wind_speed * 2.0


func _turn_sun(sun, look, hour_light):
	"""the look sets the noon sun; the hour lowers it and swings it round, the moon included"""
	var look_angles = look.get_sun_angles() if look != null else Vector2(40.0, 0.0)
	var elevation = clamp(look_angles.x * hour_light.height, MIN_SUN_ELEVATION_DEG, 85.0)
	var azimuth = look_angles.y + hour_light.azimuth
	var rotation_target = Vector3(
		-deg_to_rad(snappedf(elevation, SUN_ANGLE_STEP_DEG)),
		deg_to_rad(snappedf(azimuth, SUN_ANGLE_STEP_DEG)),
		0.0
	)
	if not sun.rotation.is_equal_approx(rotation_target):
		sun.rotation = rotation_target


func _set_particles(particles, intensity, share):
	"""only touches the particle system when something changed: idle weather costs nothing"""
	var emitting = intensity > 0.02
	if particles.emitting != emitting:
		particles.emitting = emitting
	var ratio = snappedf(intensity * share, 0.02)
	if emitting and not is_equal_approx(particles.amount_ratio, ratio):
		particles.amount_ratio = ratio


func _follow_camera():
	var camera = get_viewport().get_camera_3d()
	if camera == null or not camera.has_method("get_ray_intersection"):
		return
	var pivot = camera.get_ray_intersection(get_viewport().get_visible_rect().size / 2.0)
	if pivot == null:
		return
	_clouds.global_position = Vector3(pivot.x, CLOUD_HEIGHT, pivot.z)
	var area = clamp(camera.size * 1.4, 12.0, 90.0)
	for particles in [_rain, _splashes, _dust, _dust_haze]:
		if not particles.emitting:
			continue
		particles.global_position = Vector3(pivot.x, 0.0, pivot.z)
		if is_equal_approx(_particle_areas.get(particles, 0.0), area):
			continue
		_particle_areas[particles] = area
		particles.process_material.emission_box_extents.x = area
		particles.process_material.emission_box_extents.z = area
		particles.visibility_aabb = AABB(
			Vector3(-area - 30.0, -5.0, -area - 30.0),
			Vector3(area * 2.0 + 60.0, 45.0, area * 2.0 + 60.0)
		)


func _update_lightning(delta):
	_flash = max(_flash - delta * 6.0, 0.0)
	if not random_weather:
		return  # a held weather (screenshots, tests, the harness) keeps a quiet sky
	var raining = _current.rain >= 0.8
	if raining:
		_lightning_cooldown -= delta
		if _lightning_cooldown <= 0.0:
			_lightning_cooldown = _rng.randf_range(5.0, 18.0)
			strike_lightning()
	var look = get_tree().get_first_node_in_group("look")
	if look == null:
		return
	# some looks have lightning out of a dry sky by day, and ball lightning at any hour
	var dry_range = look.get_dry_lightning_range()
	if dry_range != null and not raining and not _time_of_day.is_night():
		if _dry_lightning_cooldown < 0.0:
			_dry_lightning_cooldown = _rng.randf_range(dry_range.x, dry_range.y)
		_dry_lightning_cooldown -= delta
		if _dry_lightning_cooldown <= 0.0:
			_dry_lightning_cooldown = -1.0
			strike_lightning()
	var ball_range = look.get_ball_lightning_range()
	if ball_range != null and not _ball_lightning.is_active():
		if _ball_lightning_cooldown < 0.0:
			_ball_lightning_cooldown = _rng.randf_range(ball_range.x, ball_range.y)
		_ball_lightning_cooldown -= delta
		if _ball_lightning_cooldown <= 0.0:
			_ball_lightning_cooldown = -1.0
			show_ball_lightning()


func strike_lightning():
	"""a bolt somewhere in view now, whatever the weather (screenshots, missions)"""
	_flash = 1.0
	var ground = _ground_in_view(Vector2(0.15, 0.85), Vector2(0.2, 0.8))
	if ground != null:
		_lightning.strike(ground)


func show_ball_lightning():
	"""ball lightning in the sky in view now: it hangs a few seconds, then bursts
	(screenshots, missions)"""
	# the camera looks down at an angle, so what hangs in the sky shows well above the ground
	# under it: pick ground low on the screen
	var ground = _ground_in_view(Vector2(0.15, 0.85), Vector2(0.6, 0.95))
	if ground != null:
		var height = _rng.randf_range(BALL_LIGHTNING_HEIGHT.x, BALL_LIGHTNING_HEIGHT.y)
		_ball_lightning.appear(ground + Vector3.UP * height)


func _on_ball_lightning_burst(world_position):
	_flash = 0.5
	ball_lightning_burst.emit(world_position)


func _ground_in_view(across, down):
	"""a random ground point on screen, `across` and `down` being ranges in screen fractions"""
	var camera = get_viewport().get_camera_3d()
	if camera == null or not camera.has_method("get_ray_intersection"):
		return null
	var size = get_viewport().get_visible_rect().size
	var screen_point = (
		Vector2(_rng.randf_range(across.x, across.y), _rng.randf_range(down.x, down.y)) * size
	)
	return camera.get_ray_intersection(screen_point)


func set_wetness(wetness):
	"""soak or dry the ground at once (screenshots, missions)"""
	_wetness = clamp(wetness, 0.0, 1.0)
	_update_wetness(0.0)


func _update_wetness(delta):
	# rain soaks the ground; it dries afterwards, faster in a hot dry wind
	var target = _current.rain
	if _wetness < target:
		_wetness = min(_wetness + delta * SOAK_PER_S * (0.4 + target), target)
	else:
		var drying = DRY_PER_S * (1.0 + _current.dust * 3.0 + _current.wind_speed / 10.0)
		_wetness = max(_wetness - delta * drying, target)
	if (
		abs(_wetness - _applied_wetness) >= WETNESS_STEP
		or (_wetness == 0.0 and _applied_wetness > 0.0)
	):
		_applied_wetness = _wetness
		TerrainMaterial.set_shader_parameter("wetness", _wetness)


func _update_weather_effects(delta):
	var weather_effects = _match.get_node_or_null("WeatherEffects") if _match != null else null
	if weather_effects == null:
		return
	weather_effects.speed_multiplier = _current.ground_speed
	weather_effects.vision_multiplier = get_vision_multiplier()
	weather_effects.air_vision_multiplier = lerp(1.0, 0.6, _current.dust)
	_cloud_zone_timer -= delta
	if _cloud_zone_timer > 0.0 or _match.map == null:
		return
	_cloud_zone_timer = CLOUD_ZONE_REFRESH_S
	var zones = []
	var x = CLOUD_ZONE_SPACING / 2.0
	while x < _match.map.size.x:
		var z = CLOUD_ZONE_SPACING / 2.0
		while z < _match.map.size.y:
			var point = Vector3(x, 0.0, z)
			if get_cloud_density_at(point) > THICK_CLOUD_DENSITY:
				zones.append(
					{"center": point, "radius": CLOUD_ZONE_SPACING * 0.7, "air_vision": 0.5}
				)
			z += CLOUD_ZONE_SPACING
		x += CLOUD_ZONE_SPACING
	weather_effects.zones = zones


func _get_sun():
	return _match.find_child("DirectionalLight3D", false) if _match != null else null


func _get_environment():
	if _match == null:
		return null
	var world_environment = _match.find_child("WorldEnvironment", false)
	return world_environment.environment if world_environment != null else null
