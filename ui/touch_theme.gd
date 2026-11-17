class_name TouchTheme
extends RefCounted
## Bigger retro menus for finger taps. Experiment, local to this project: it
## sets the "RetroMenu" theme entries (font size, row padding) that the
## bdg_retro_menu addon already reads, so the addon itself is untouched.

const FONT_SIZE := 30
const ITEM_PADDING := 16
## Plain labels and buttons (the duel HUD and log).
const DEFAULT_FONT_SIZE := 20


## True on Android, or on desktop when run with `-- --touch-ui` to try it.
static func wanted() -> bool:
	return OS.has_feature("android") or "--touch-ui" in OS.get_cmdline_user_args()


## True when the frame rate readout should show: in an Android debug build (to
## measure on a phone), or on desktop when run with `-- --fps`.
static func show_fps() -> bool:
	return "--fps" in OS.get_cmdline_user_args() or (OS.has_feature("android") and OS.is_debug_build())


static func make() -> Theme:
	var theme := Theme.new()
	theme.set_font_size(&"font_size", RetroLook.THEME_TYPE, FONT_SIZE)
	theme.set_constant(&"item_padding", RetroLook.THEME_TYPE, ITEM_PADDING)
	theme.default_font_size = DEFAULT_FONT_SIZE
	return theme
