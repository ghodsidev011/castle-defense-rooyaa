extends SceneTree
## Rasterises res://icon.svg into the launcher icon PNGs (run with --headless --script).

func _init() -> void:
	var svg := FileAccess.get_file_as_string("res://icon.svg")
	var jobs := {
		"res://assets/icons/icon_192.png": 192,
		"res://assets/icons/icon_432.png": 432,
		"res://assets/icons/adaptive_fg_432.png": 432,
		"res://assets/icons/adaptive_bg_432.png": 432,
	}
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://assets/icons"))
	for path in jobs:
		var size := int(jobs[path])
		var img := Image.new()
		if path.ends_with("adaptive_fg_432.png"):
			# foreground only: transparent background, castle centred at 66% scale
			var fg_svg := svg.replace('<rect width="432" height="432" rx="92" fill="url(#bg)"/>', "")
			fg_svg = fg_svg.replace('<circle cx="330" cy="96" r="38" fill="#FFE08A" opacity="0.95"/>', "")
			fg_svg = fg_svg.replace('<path d="M0 320 Q110 270 216 305 T432 295 L432 432 L0 432 Z" fill="url(#grass)"/>', "")
			fg_svg = fg_svg.replace('width="432" height="432" viewBox="0 0 432 432"', 'width="432" height="432" viewBox="40 22 352 352"')
			var err_fg := img.load_svg_from_string(fg_svg, 1.0)
			if err_fg != OK:
				push_error("svg load failed for " + path)
			img.convert(Image.FORMAT_RGBA8)
			print("[icon] ", path, " ", img.get_width(), "x", img.get_height())
			img.save_png(path)
		elif path.ends_with("adaptive_bg_432.png"):
			var bg := Image.create(432, 432, false, Image.FORMAT_RGBA8)
			bg.fill(Color("1D4E66"))
			print("[icon] ", path, " ", bg.get_width(), "x", bg.get_height())
			bg.save_png(path)
		else:
			var err := img.load_svg_from_string(svg, float(size) / 432.0)
			if err != OK:
				push_error("svg load failed for " + path)
			img.convert(Image.FORMAT_RGBA8)
			print("[icon] ", path, " ", img.get_width(), "x", img.get_height())
			img.save_png(path)
	quit()
