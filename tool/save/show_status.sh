#!/bin/bash
# Крючок SessionStart: где остановились по 3D — читается из закрытого репозитория AvailApp13/teddytales-3d.
N="${TEDDY3D:-/home/user/teddytales-3d}"
[ -x "$N/tool/save/show_status.sh" ] && exec "$N/tool/save/show_status.sh"
echo '{"hookSpecificOutput":{"hookEventName":"SessionStart","additionalContext":"3D живёт в закрытом репозитории AvailApp13/teddytales-3d, на этой машине его папки нет: взять его (add_repo, потом git clone), прочитать CLAUDE.md и docs/status-3d.md."}}'
exit 0
