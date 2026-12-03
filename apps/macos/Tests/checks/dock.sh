# The Calendar window's Dock icon: the engine starts through the app file, whose starter runs Mozilla's Firefox, so the Dock and
# Cmd-Tab show the Calendar app's icon and name from the start, never Firefox's.
check engine-start-table    "$BIN" --engine-start-table
