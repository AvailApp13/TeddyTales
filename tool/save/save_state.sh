#!/bin/bash
# Крючок PreCompact: состояние 3D сохраняется в закрытый репозиторий AvailApp13/teddytales-3d, сюда ничего не пишется.
N="${TEDDY3D:-/home/user/teddytales-3d}"
[ -x "$N/tool/save/save_state.sh" ] && exec "$N/tool/save/save_state.sh" "$@"
echo "3D НЕ СОХРАНЕНО: нет папки $N. Взять закрытый репозиторий AvailApp13/teddytales-3d (add_repo, потом git clone) и повторить."
exit 0
