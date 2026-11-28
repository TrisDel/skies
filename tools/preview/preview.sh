#!/bin/sh
# preview.sh APP_DIR OUT_DIR [scenarios...]  — renders under a virtual X display with OpenGL
PY=${PYTHON:-python3}
exec env QT_QPA_PLATFORM=xcb QT_QUICK_BACKEND= xvfb-run -a -s "-screen 0 1280x1800x24" \
    "$PY" "$(dirname "$0")/render.py" "$@"
