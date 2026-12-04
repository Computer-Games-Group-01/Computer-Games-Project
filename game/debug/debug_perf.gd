class_name DebugPerf
extends Node
## Measurements of the debug mode. Every frame it stores the frame time, the GPU time, the time
## the CPU spends on drawing, the script and physics time, the boid count and every step of the
## boid simulation ([member BoidWorld.profile_usec]) in a ring buffer. A few times per second it
## turns them into what the panel shows: FPS, 1 % low, a status against the target FPS and the
## share of the frame each part takes. It also logs drops and runs the scaling test.
##
## Frame time is the time between two frames, like in the Debug Menu add-on by Calinou. GPU and
## CPU drawing time come from RenderingServer's render-time measurement, which is on while
## [member active]. Script time runs from SceneTree.process_frame to
## RenderingServer.frame_pre_draw (every _process call of the frame), physics time from the first
## SceneTree.physics_frame to process_frame. Both are exact per frame.

## New values in [member averages], [member fps] and the others.
signal stats_updated
## The scaling test has ended. [param text] summarises it, [param path] is its CSV file
## (empty if it could not be written).
signal scaling_finished(text: String, path: String)

## Columns of the ring buffer, in ms (BOIDS: count). The boid steps follow from STEP_0 on.
enum Col { FRAME, DRAWING, GPU, SCRIPTS, PHYSICS, BOIDS, SIM, STEP_0 }
## How the game runs compared with [member target_fps].
enum Status { SMOOTH, STUTTERS, TOO_SLOW }

## Lines of the drop log.
const DROP_LINES := 5

@export_group("Window")
## Frames the graph and the averages cover. 300 = about 5 s at 60 FPS.
@export_range(60, 3000, 10) var history_frames: int = 300:
	set(value):
		history_frames = value
		_reset_buffer()
## FPS the game should reach. The status and the graph line refer to it.
@export_range(15, 360, 1, "suffix:FPS") var target_fps: int = 60
## A frame is a drop when its FPS fall below this share of the usual FPS (0.5 = half).
@export_range(0.1, 0.9, 0.05) var drop_share: float = 0.5
## Seconds between two updates of the numbers.
@export_range(0.05, 2.0, 0.05, "suffix:s") var stats_interval: float = 0.25

@export_group("Scaling test")
## Folder for the result files. user:// is the app data folder of the game.
@export var output_dir: String = "user://debug"
## Boids added per step.
@export_range(10, 2000, 10) var scaling_step: int = 100
## Seconds measured per step.
@export_range(0.5, 10.0, 0.5, "suffix:s") var scaling_interval: float = 2.0
## The test stops at this many boids, or earlier when the FPS fall below a third of the target.
@export_range(100, 50000, 100) var scaling_max_boids: int = 3000

## Measure only while true; set by the debug mode.
var active: bool = false:
	set(value):
		if value != active:
			active = value
			_last_tick = 0
			if is_inside_tree():
				RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(),
						value)
## The simulation whose steps are measured. null = only engine values.
var boid_world: BoidWorld
## Average of every column over the window. Empty before the first update.
var averages := PackedFloat32Array()
## Average FPS over the window.
var fps: float = 0.0
## FPS of the slowest 1 % of the frames in the window. Low = stutters.
var low_fps: float = 0.0
## Frames below these FPS count as drops.
var drop_fps: float = 0.0
## Newest drops first, one line each.
var drops := PackedStringArray()
## Drops since the debug mode started.
var drop_count: int = 0
var scaling: bool = false
## Points of the running or last scaling test: x = boids, y = FPS.
var scaling_points := PackedVector2Array()

var _columns: int = Col.STEP_0 + BoidWorld.PROFILE_STEPS.size()
## Samples of all columns, column after column, each history_frames long.
var _data := PackedFloat32Array()
var _head: int = 0
var _count: int = 0
var _last_tick: int = 0
var _stats_timer: float = 0.0
var _median_frame: float = 0.0
var _physics_start: int = 0
var _physics_usec: int = 0
var _process_start: int = 0
## Script and physics time of the last finished frame.
var _scripts_done: int = 0
var _physics_done: int = 0

var _scaling_center := Vector2.ZERO
var _scaling_type: BoidType
var _scaling_time: float = 0.0
var _scaling_sim: float = 0.0
var _scaling_frame: float = 0.0
var _scaling_samples: int = 0
## x = boids, y = boid simulation time in ms, for the estimate of the simulation alone.
var _scaling_sim_points := PackedVector2Array()


func _ready() -> void:
	_reset_buffer()
	get_tree().physics_frame.connect(_on_physics_frame)
	get_tree().process_frame.connect(_on_process_frame)
	RenderingServer.frame_pre_draw.connect(_on_frame_pre_draw)


func _process(delta: float) -> void:
	var now := Time.get_ticks_usec()
	var frame := (now - _last_tick) * 0.001 if _last_tick > 0 else delta * 1000.0
	_last_tick = now
	if not active:
		return
	_sample(frame)
	_stats_timer -= frame * 0.001
	if _stats_timer <= 0.0:
		_stats_timer = stats_interval
		_update_stats()


## Frame time in ms that [member target_fps] allows.
func budget_ms() -> float:
	return 1000.0 / target_fps


## Values of column [param col] in the window, oldest first.
func series(col: int) -> PackedFloat32Array:
	var base := col * history_frames
	if _count < history_frames:
		return _data.slice(base, base + _count)
	return _data.slice(base + _head, base + history_frames) + _data.slice(base, base + _head)


## Newest value of column [param col].
func latest(col: int) -> float:
	if _count == 0:
		return 0.0
	return _data[col * history_frames + posmod(_head - 1, history_frames)]


## Average of column [param col] over the window. 0 before the first update.
func average(col: int) -> float:
	return averages[col] if col < averages.size() else 0.0


## Too slow when the average misses the target, stutters when the slowest frames do.
func status() -> Status:
	if fps < target_fps * 0.95:
		return Status.TOO_SLOW
	if low_fps < target_fps * 0.8:
		return Status.STUTTERS
	return Status.SMOOTH


## FPS the work of a frame would allow without VSync or an FPS limit: CPU (scripts, physics,
## drawing) and GPU work in parallel, so the slower of the two decides.
func possible_fps() -> float:
	var cpu := average(Col.SCRIPTS) + average(Col.PHYSICS) + average(Col.DRAWING)
	return 1000.0 / maxf(maxf(cpu, average(Col.GPU)), 0.001)


# --------------------------------------------------------------------------
# Scaling test
# --------------------------------------------------------------------------

## Adds [member scaling_step] boids of [param type] at [param center] every
## [member scaling_interval] seconds and measures the FPS for every boid count.
func start_scaling(center: Vector2, type: BoidType) -> void:
	if scaling or boid_world == null:
		return
	_scaling_center = center
	_scaling_type = type
	_scaling_time = 0.0
	_scaling_sim = 0.0
	_scaling_frame = 0.0
	_scaling_samples = 0
	scaling_points.clear()
	_scaling_sim_points.clear()
	scaling = true


## Ends the scaling test and reports the result.
func stop_scaling() -> void:
	if not scaling:
		return
	scaling = false
	var text := _scaling_report()
	var path := "%s/scaling_%s.csv" % [output_dir,
			Time.get_datetime_string_from_system().replace(":", "-")]
	DirAccess.make_dir_recursive_absolute(output_dir)
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		path = ""
	else:
		file.store_line("boids,fps,boid_simulation_ms")
		for k in scaling_points.size():
			file.store_line("%d,%.2f,%.4f" % [roundi(scaling_points[k].x), scaling_points[k].y,
					_scaling_sim_points[k].y])
		file.close()
		var summary := FileAccess.open(path.get_basename() + ".txt", FileAccess.WRITE)
		if summary != null:
			summary.store_string(text + "\n")
	print(text)
	scaling_finished.emit(text, path)


func _scaling_report() -> String:
	if scaling_points.is_empty():
		return "Scaling test: no measurements."
	var first := roundi(scaling_points[0].x)
	var last := roundi(scaling_points[scaling_points.size() - 1].x)
	var text := "Scaling test: %d steps, %d to %d boids\n" % [scaling_points.size(), first, last]
	var held := -1
	for p in scaling_points:
		if p.y < target_fps:
			break
		held = roundi(p.x)
	if held < 0:
		text += "Below %d FPS from the start.\n" % target_fps
	elif held == last:
		text += "Keeps %d FPS for every tested count (up to %d boids).\n" % [target_fps, last]
	else:
		text += "Keeps %d FPS up to about %d boids.\n" % [target_fps, held]
	if _scaling_sim_points.size() >= 2:
		# Least squares: simulation time = base + slope * boids.
		var n := float(_scaling_sim_points.size())
		var sx := 0.0
		var sy := 0.0
		var sxx := 0.0
		var sxy := 0.0
		for p in _scaling_sim_points:
			sx += p.x
			sy += p.y
			sxx += p.x * p.x
			sxy += p.x * p.y
		var slope := (n * sxy - sx * sy) / maxf(n * sxx - sx * sx, 0.0001)
		var base := (sy - slope * sx) / n
		if slope > 0.0:
			text += "The boid simulation alone would keep %d FPS up to about %d boids.\n" % [
					target_fps, roundi((budget_ms() - base) / slope)]
	return text + system_info()


# --------------------------------------------------------------------------
# Measuring
# --------------------------------------------------------------------------

func _sample(frame: float) -> void:
	var viewport := get_viewport().get_viewport_rid()
	var drawing := RenderingServer.viewport_get_measured_render_time_cpu(viewport) \
			+ RenderingServer.get_frame_setup_time_cpu()
	var gpu := RenderingServer.viewport_get_measured_render_time_gpu(viewport)
	var scripts := _scripts_done * 0.001
	var physics := _physics_done * 0.001
	var boids := 0.0
	var sim := 0.0
	var worst_step := 0
	if boid_world != null:
		boids = boid_world.boid_count()
		for k in boid_world.profile_usec.size():
			var ms := boid_world.profile_usec[k] * 0.001
			_put(Col.STEP_0 + k, ms)
			sim += ms
			if ms > _cell(Col.STEP_0 + worst_step):
				worst_step = k
	_put(Col.FRAME, frame)
	_put(Col.DRAWING, drawing)
	_put(Col.GPU, gpu)
	_put(Col.SCRIPTS, scripts)
	_put(Col.PHYSICS, physics)
	_put(Col.BOIDS, boids)
	_put(Col.SIM, sim)
	_head = (_head + 1) % history_frames
	_count = mini(_count + 1, history_frames)

	if _count > 30 and _median_frame > 0.0 and not get_tree().paused \
			and frame * drop_share > _median_frame:
		var causes := {
			"GPU": gpu,
			"drawing (CPU)": drawing,
			"other scripts": scripts - sim,
			"physics": physics,
		}
		if boid_world != null:
			var step_name := "boids: " + BoidWorld.PROFILE_STEPS[worst_step]
			causes[step_name] = _cell(Col.STEP_0 + worst_step, -1)
		var cause := ""
		var worst := -1.0
		for key: String in causes:
			if float(causes[key]) > worst:
				worst = causes[key]
				cause = key
		drops.insert(0, "%7.1f s  %4d FPS  %s" % [Time.get_ticks_msec() * 0.001,
				roundi(1000.0 / frame), cause])
		if drops.size() > DROP_LINES:
			drops.resize(DROP_LINES)
		drop_count += 1

	if scaling:
		_scale(frame, sim)


func _on_physics_frame() -> void:
	if _physics_start == 0:
		_physics_start = Time.get_ticks_usec()


func _on_process_frame() -> void:
	var now := Time.get_ticks_usec()
	_physics_usec = now - _physics_start if _physics_start > 0 else 0
	_physics_start = 0
	_process_start = now


func _on_frame_pre_draw() -> void:
	_scripts_done = Time.get_ticks_usec() - _process_start
	_physics_done = _physics_usec


func _put(col: int, value: float) -> void:
	_data[col * history_frames + _head] = value


## Value of [param col] in the slot being written ([param offset] 0) or relative to it.
func _cell(col: int, offset: int = 0) -> float:
	return _data[col * history_frames + posmod(_head + offset, history_frames)]


func _scale(frame: float, sim: float) -> void:
	_scaling_time += frame * 0.001
	_scaling_sim += sim
	_scaling_frame += frame
	_scaling_samples += 1
	if _scaling_time < scaling_interval:
		return
	var boids := float(boid_world.boid_count())
	var step_fps := 1000.0 / maxf(_scaling_frame / _scaling_samples, 0.001)
	scaling_points.append(Vector2(boids, step_fps))
	_scaling_sim_points.append(Vector2(boids, _scaling_sim / _scaling_samples))
	_scaling_time = 0.0
	_scaling_sim = 0.0
	_scaling_frame = 0.0
	_scaling_samples = 0
	if boids + scaling_step > scaling_max_boids or step_fps < target_fps / 3.0:
		stop_scaling()
	else:
		boid_world.spawn(_scaling_center, scaling_step, 250.0, _scaling_type)


func _update_stats() -> void:
	averages.resize(_columns)
	for col in _columns:
		var values := series(col)
		var sum := 0.0
		for v in values:
			sum += v
		averages[col] = sum / maxi(values.size(), 1)
	var frames := series(Col.FRAME)
	frames.sort()
	if not frames.is_empty():
		_median_frame = frames[int((frames.size() - 1) * 0.5)]
		# Slowest 1 % (at least one frame).
		var slowest := maxi(1, int(frames.size() * 0.01))
		var slow_sum := 0.0
		for k in slowest:
			slow_sum += frames[frames.size() - 1 - k]
		low_fps = 1000.0 / maxf(slow_sum / slowest, 0.001)
	fps = 1000.0 / maxf(average(Col.FRAME), 0.001)
	drop_fps = drop_share * 1000.0 / maxf(_median_frame, 0.001)
	stats_updated.emit()


func _reset_buffer() -> void:
	_data.resize(_columns * history_frames)
	_data.fill(0.0)
	_head = 0
	_count = 0


## Engine, renderer, GPU, CPU and OS in one line.
static func system_info() -> String:
	var parts := PackedStringArray(["Godot %s" % Engine.get_version_info()["string"],
			"%s/%s" % [RenderingServer.get_current_rendering_method(),
				RenderingServer.get_current_rendering_driver_name()],
			RenderingServer.get_video_adapter_name(),
			"%s (%d threads)" % [OS.get_processor_name(), OS.get_processor_count()], OS.get_name()])
	for k in range(parts.size() - 1, -1, -1):
		if parts[k].strip_edges().is_empty():
			parts.remove_at(k)
	return " · ".join(parts)
