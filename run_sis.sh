#! /bin/sh
# Runs Spaceships in Space. Extra arguments go to Godot, for example:
#   ./run_sis.sh --editor
#   ./run_sis.sh --headless --quit-after 120
# Set GODOT_BIN to use another binary:
#   GODOT_BIN=../GodotEngine/4.7/Godot_v4.7.2-stable_linux.x86_64 ./run_sis.sh

cd "$(dirname "$0")" || exit 1

GODOT_BIN=${GODOT_BIN:-../GodotEngine/4.7/Godot_v4.7.2-stable_linux.x86_64}

if [ ! -x "$GODOT_BIN" ]; then
	echo "run_sis.sh: Godot binary not found or not executable: $GODOT_BIN" >&2
	echo "Set the GODOT_BIN environment variable to its path." >&2
	exit 1
fi

# A fresh checkout has no .godot/ folder, so the class_name globals are not
# registered yet.
if [ ! -d .godot ]; then
	echo "First run: importing the project..."
	"$GODOT_BIN" --headless --path . --import
fi

exec "$GODOT_BIN" --path . "$@"
