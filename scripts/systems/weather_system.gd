extends Node
## weather_system.gd — rain/fog particles, daylight tint and rain ambience.
## Owns its nodes and its last-weather cache; main.gd only calls setup/refresh.
var main: Node
var _daylight: CanvasModulate = null
var _weather_layer: CanvasLayer = null
var _rain: GPUParticles2D = null
var _fog: ColorRect = null
var _last_weather := ""
const NIGHT_COLOR := Color(0.46, 0.52, 0.70)
const DAY_COLOR := Color(1.0, 0.98, 0.92)
const WEATHER_TINTS := {
	"sun": Color.WHITE,
	"cloud": Color(0.88, 0.91, 0.96),
	"rain": Color(0.72, 0.80, 0.92),
	"storm": Color(0.48, 0.56, 0.72),
	"fog": Color(0.88, 0.92, 0.94),
}

## ----------------------------------------------------------- time / weather --

func setup(main_node: Node) -> void:
	main = main_node
	_daylight = CanvasModulate.new()
	_daylight.name = "Daylight"
	main.add_child(_daylight)

	_weather_layer = CanvasLayer.new()
	_weather_layer.name = "WeatherFX"
	_weather_layer.layer = 5 # above the world, below HUD and dialog (layer 10)
	main.add_child(_weather_layer)

	_fog = ColorRect.new()
	_fog.name = "Fog"
	_fog.color = Color(0.72, 0.80, 0.86, 0.24)
	_fog.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_weather_layer.add_child(_fog)

	_rain = GPUParticles2D.new()
	_rain.name = "Rain"
	_rain.texture = _make_rain_texture()
	_rain.process_material = _make_rain_material()
	_rain.lifetime = 1.4
	_rain.preprocess = 1.0
	_rain.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_rain.emitting = false
	_weather_layer.add_child(_rain)

	main.get_viewport().size_changed.connect(_layout_weather)
	_layout_weather()
	refresh()

func _make_rain_texture() -> GradientTexture2D:
	var gradient := Gradient.new()
	gradient.set_color(0, Color(0.75, 0.86, 1.0, 0.0))
	gradient.set_color(1, Color(0.75, 0.86, 1.0, 0.8))
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.width = 2
	texture.height = 14
	texture.fill_from = Vector2.ZERO
	texture.fill_to = Vector2(0.0, 1.0)
	return texture

func _make_rain_material() -> ParticleProcessMaterial:
	var material := ParticleProcessMaterial.new()
	material.direction = Vector3(0.18, 1.0, 0.0).normalized()
	material.spread = 3.0
	material.initial_velocity_min = 420.0
	material.initial_velocity_max = 540.0
	material.gravity = Vector3(40.0, 180.0, 0.0)
	material.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	material.emission_box_extents = Vector3(640.0, 4.0, 0.0)
	material.scale_min = 0.8
	material.scale_max = 1.3
	return material

func _layout_weather() -> void:
	if _rain == null or _fog == null:
		return
	var size := main.get_viewport().get_visible_rect().size
	_fog.size = size
	_rain.position = Vector2(size.x * 0.5, -16.0)
	_rain.visibility_rect = Rect2(-size.x, -64.0, size.x * 3.0, size.y + 256.0)
	var material := _rain.process_material as ParticleProcessMaterial
	if material != null:
		material.emission_box_extents = Vector3(size.x * 0.65, 4.0, 0.0)

func refresh() -> void:
	if _daylight == null or _rain == null or _fog == null:
		return
	var weather := str(Game.snapshot.get("weather", "sun"))
	var hour := float(Game.snapshot.get("hour", 8)) \
			+ float(Game.snapshot.get("minute", 0)) / 60.0
	var tint: Color = WEATHER_TINTS.get(weather, Color.WHITE)
	_daylight.color = _daylight_color(hour) * tint
	_fog.visible = weather == "fog"
	if weather == _last_weather:
		return
	_last_weather = weather
	var raining := weather == "rain" or weather == "storm"
	_rain.amount = 420 if weather == "storm" else 180
	_rain.speed_scale = 1.3 if weather == "storm" else 1.0
	_rain.emitting = raining
	_rain.visible = raining
	refresh_ambience()

## Rain ambience follows the same switch as the particles, and goes quiet
## indoors. The Audio autoload
## fades the loop and remembers the request if the bridge is not up yet.
func refresh_ambience() -> void:
	var weather := str(Game.snapshot.get("weather", "sun"))
	var raining := weather == "rain" or weather == "storm"
	Audio.set_ambience("rain", raining and main.current_map_id() != "smithy")

func _daylight_color(hour: float) -> Color:
	if hour < 5.0 or hour >= 20.0:
		return NIGHT_COLOR
	if hour < 8.0:
		return NIGHT_COLOR.lerp(DAY_COLOR, (hour - 5.0) / 3.0)
	if hour < 17.0:
		return DAY_COLOR
	return DAY_COLOR.lerp(NIGHT_COLOR, (hour - 17.0) / 3.0)
