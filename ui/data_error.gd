class_name DataErrorPanel
extends CanvasLayer
## The blocking panel a release build shows when the data set fails validation
## (docs/ARCHITECTURE.md 6.3). It lists every problem at once, not the first one, because the
## person reading it is going to fix them in one pass.
##
## Built in code rather than a scene: it has to work when the data set is broken, so it cannot
## depend on a resource that might be the thing that failed. No literal text: the two strings
## are keys in data/i18n/strings.csv like every other player-visible string (agents.md 5).

const MAX_SHOWN := 40

var problems: Array[String] = []


func _ready() -> void:
	layer = 128
	var backdrop := ColorRect.new()
	backdrop.color = Color(0.06, 0.05, 0.08, 1.0)
	backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(backdrop)

	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "top", "right", "bottom"]:
		margin.add_theme_constant_override("margin_%s" % side, 24)
	add_child(margin)

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 12)
	margin.add_child(column)

	var title := Label.new()
	title.text = tr("error.data.title")
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(title)

	var body := Label.new()
	body.text = tr("error.data.body").format({"n": problems.size()})
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(body)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(scroll)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(list)
	for i in mini(problems.size(), MAX_SHOWN):
		var row := Label.new()
		row.text = problems[i]
		row.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		list.add_child(row)
	if problems.size() > MAX_SHOWN:
		var more := Label.new()
		more.text = tr("error.data.more").format({"n": problems.size() - MAX_SHOWN})
		list.add_child(more)
