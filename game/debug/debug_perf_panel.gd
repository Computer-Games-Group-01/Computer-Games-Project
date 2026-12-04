class_name DebugPerfPanel
extends PanelContainer
## Performance panel of the debug mode, in FPS and shares instead of milliseconds.
## Level 1: FPS, 1 % low, a status word and the boid count. Levels 2 and 3 add an FPS graph,
## a plain sentence on what limits the game, bars that show where the frame time goes and what
## the boid simulation spends it on, drops, the round, render and memory values.
## Shows what DebugPerf measured; computes nothing itself.

## Space that never breaks a line.
const NBSP := "\u00a0"

@export_group("Colours")
@export var good_color: Color = Color("a9dc76")
@export var warn_color: Color = Color("ffd866")
@export var bad_color: Color = Color("ff6188")
@export var dim_color: Color = Color(1, 1, 1, 0.5)
@export var fps_color: Color = Color(1, 1, 1, 0.9)
## Bar "where the frame time goes": boids, other scripts, physics, drawing, free.
@export var frame_colors: PackedColorArray = PackedColorArray([
	Color("ffd866"), Color("78dce8"), Color("ab9df2"), Color("a9dc76"), Color(1, 1, 1, 0.15),
])
## Bar of the boid simulation, in the order of BoidWorld.PROFILE_STEPS.
@export var step_colors: PackedColorArray = PackedColorArray([
	Color("ff6188"), Color("fc9867"), Color("ffd866"), Color("a9dc76"),
	Color("78dce8"), Color("ab9df2"), Color("c1c0c0"),
])

## The debug mode, set by it.
var debug: DebugMode
## true = everything, false = only the summary.
var detailed: bool = false:
	set(value):
		detailed = value
		if is_node_ready():
			_summary.custom_minimum_size.x = 450.0 if value else 300.0
			for part: Control in [_fps_graph, _frame_text, _frame_bar, _sim_text, _sim_bar,
					_more_text]:
				part.visible = value

var _system: String = ""

@onready var _summary: RichTextLabel = %Summary
@onready var _fps_graph: DebugGraph = %FpsGraph
@onready var _frame_text: RichTextLabel = %FrameText
@onready var _frame_bar: DebugGraph = %FrameBar
@onready var _sim_text: RichTextLabel = %SimText
@onready var _sim_bar: DebugGraph = %SimBar
@onready var _more_text: RichTextLabel = %MoreText


func _ready() -> void:
	detailed = detailed
	_system = DebugPerf.system_info()


func _process(_delta: float) -> void:
	if not visible or not detailed or debug == null:
		return
	var perf := debug.perf
	var frames := perf.series(DebugPerf.Col.FRAME)
	for i in frames.size():
		frames[i] = 1000.0 / maxf(frames[i], 0.001)
	var lines: Array[PackedFloat32Array] = [frames]
	_fps_graph.min_top = perf.target_fps * 1.25
	_fps_graph.show_series(lines, PackedColorArray([fps_color]),
			PackedFloat32Array([perf.target_fps]))


## Writes the texts and bars again. Connected to DebugPerf.stats_updated.
func refresh() -> void:
	if not visible or debug == null:
		return
	var perf := debug.perf
	var frame := maxf(perf.average(DebugPerf.Col.FRAME), 0.001)
	var sim := perf.average(DebugPerf.Col.SIM)
	_summary.text = _summary_text(perf, frame, sim)
	if not detailed:
		return
	_frame_text.text = _verdict(perf) + "\n\nWhere the frame time goes"
	# Scripts include the boids; the larger of the two guards against a missing measurement.
	var scripts := maxf(perf.average(DebugPerf.Col.SCRIPTS), sim)
	var physics := perf.average(DebugPerf.Col.PHYSICS)
	var drawing := perf.average(DebugPerf.Col.DRAWING)
	var used := scripts + physics + drawing
	var parts := PackedFloat32Array([sim, scripts - sim, physics, drawing, maxf(frame - used, 0.0)])
	_frame_bar.show_shares(parts, frame_colors)
	var total := maxf(frame, used)
	var legend := PackedStringArray()
	var names := ["Boids", "Other scripts", "Physics", "Drawing", "Free"]
	for k in parts.size():
		var share := roundi(parts[k] / total * 100.0)
		legend.append(_key(frame_colors[k], "%s %d%%" % [names[k], share]))
	var gpu := roundi(minf(perf.average(DebugPerf.Col.GPU) / frame, 1.0) * 100.0)
	_sim_text.text = "  ".join(legend) + "\nGPU busy %d%% of the frame" % gpu \
			+ "\n\nBoid simulation: %d%% of the frame" % roundi(sim / frame * 100.0)
	var steps := PackedFloat32Array()
	for k in BoidWorld.PROFILE_STEPS.size():
		steps.append(perf.average(DebugPerf.Col.STEP_0 + k))
	_sim_bar.show_shares(steps, step_colors)
	_more_text.text = _more(perf, steps, sim)


func _summary_text(perf: DebugPerf, frame: float, sim: float) -> String:
	var words := ["Smooth", "Stutters", "Too slow"]
	var colors := [good_color, warn_color, bad_color]
	var status := perf.status()
	var text := "[font_size=22][b]%d[/b][/font_size] FPS   1%% low %d   %s" % [roundi(perf.fps),
			roundi(perf.low_fps), _colored(colors[status], "[b]%s[/b]" % words[status])]
	if get_tree().paused:
		text += "   " + _colored(warn_color, "[b]PAUSED[/b]")
	if not is_equal_approx(Engine.time_scale, 1.0):
		var speed := snappedf(Engine.time_scale, 0.01)
		text += "   " + _colored(warn_color, "[b]%s× speed[/b]" % speed)
	var boids := roundi(perf.latest(DebugPerf.Col.BOIDS))
	var share := roundi(sim / frame * 100.0)
	return text + "\n%d boids · boids take %d%% of the frame" % [boids, share]


## One or two plain sentences: does the game reach the target FPS, and if not, what limits it.
func _verdict(perf: DebugPerf) -> String:
	var target := perf.target_fps
	match perf.status():
		DebugPerf.Status.SMOOTH:
			var text := _colored(good_color, "Runs smoothly above the target of %d FPS." % target)
			var capped := DisplayServer.window_get_vsync_mode() != DisplayServer.VSYNC_DISABLED \
					or Engine.max_fps > 0
			if capped and perf.possible_fps() > perf.fps * 1.2:
				text += "\nCapped by VSync or the FPS limit. Without it: about %d FPS." \
						% roundi(perf.possible_fps())
			return text
		DebugPerf.Status.STUTTERS:
			return _colored(warn_color, "Stutters: the slowest frames fall below %d FPS." \
					% roundi(target * 0.8)) + "\nMain cost: %s." % _main_cost(perf)
	return _colored(bad_color, "Too slow: below the target of %d FPS." % target) \
			+ "\nLimited by: %s." % _main_cost(perf)


## The part of the frame that costs most: the GPU, or the biggest part on the CPU.
func _main_cost(perf: DebugPerf) -> String:
	var sim := perf.average(DebugPerf.Col.SIM)
	var step := 0
	for k in BoidWorld.PROFILE_STEPS.size():
		if perf.average(DebugPerf.Col.STEP_0 + k) > perf.average(DebugPerf.Col.STEP_0 + step):
			step = k
	var costs := {
		"the GPU": perf.average(DebugPerf.Col.GPU),
		"the boid simulation (mostly %s)" % BoidWorld.PROFILE_STEPS[step]: sim,
		"other scripts": perf.average(DebugPerf.Col.SCRIPTS) - sim,
		"drawing on the CPU": perf.average(DebugPerf.Col.DRAWING),
		"physics": perf.average(DebugPerf.Col.PHYSICS),
	}
	var main := ""
	var most := -1.0
	for key: String in costs:
		if float(costs[key]) > most:
			most = costs[key]
			main = key
	return main


func _more(perf: DebugPerf, steps: PackedFloat32Array, sim: float) -> String:
	var lines := PackedStringArray()
	var legend := PackedStringArray()
	for k in steps.size():
		var share := roundi(steps[k] / maxf(sim, 0.001) * 100.0)
		if share > 0:
			legend.append(_key(step_colors[k % step_colors.size()],
					"%s %d%%" % [BoidWorld.PROFILE_STEPS[k], share]))
	lines.append("  ".join(legend))
	var world := debug.boid_world
	if world != null:
		lines.append("%d groups · %d dead boids · %d zones" % [world.group_ids().size(),
				world.corpse_count(), debug.zones().size()])
		var stride := world.settings.steering_stride
		lines.append("Threads %s · %s" % ["on" if world.settings.use_threads else "off",
				"all boids every frame" if stride <= 1 else "each boid every %d frames" % stride])

	lines.append("")
	lines.append("Drops below %d FPS: %d" % [roundi(perf.drop_fps), perf.drop_count])
	for drop in perf.drops:
		lines.append(_colored(dim_color, drop))

	var result := debug.round_result
	if result != null:
		lines.append("")
		var level_name := result.level_info.display_name if result.level_info != null else "?"
		var seconds := roundi(result.duration)
		lines.append("Round   %s · %d:%02d · goal %d of %d" % [level_name, floori(seconds / 60.0),
				seconds % 60, result.required, result.total])
		lines.append("        %d rescued · %d dead · %d left" % [result.rescued, result.died,
				result.remaining])
		if debug.debug_spawns > 0:
			lines.append(_colored(warn_color, "        +%d boids spawned by the debug mode"
					% debug.debug_spawns))
		if not result.item_usage.is_empty():
			var items := PackedStringArray()
			for id: StringName in result.item_usage:
				items.append("%s %d" % [id, result.item_usage[id]])
			lines.append("Items   " + " · ".join(items))

	lines.append("")
	lines.append("Render  %d draw calls · %d objects · %s VRAM" % [
			_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
			_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME),
			String.humanize_size(_monitor(Performance.RENDER_VIDEO_MEM_USED))])
	var orphans := _monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)
	lines.append("Memory  %s RAM · %d nodes · %s" % [
			String.humanize_size(_monitor(Performance.MEMORY_STATIC)),
			_monitor(Performance.OBJECT_NODE_COUNT),
			_colored(warn_color if orphans > 0 else dim_color, "%d orphan nodes" % orphans)])
	lines.append(_colored(dim_color, _system))
	lines.append(_colored(dim_color,
			"F3 next level · Shift+F3 off · F5 pause · F6 one frame · Alt+click select"))
	return "\n".join(lines)


func _colored(color: Color, text: String) -> String:
	return "[color=#%s]%s[/color]" % [color.to_html(), text]


## Coloured square and [param text], for a legend. Non-breaking spaces keep an entry on one line.
func _key(color: Color, text: String) -> String:
	return _colored(color, "■") + NBSP + text.replace(" ", NBSP)


static func _monitor(monitor: Performance.Monitor) -> int:
	return roundi(Performance.get_monitor(monitor))
