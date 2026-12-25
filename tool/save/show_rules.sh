#!/bin/bash
# Крючок SessionStart: правила 3D (CLAUDE.md закрытого репозитория) — в чате, открытом здесь, сами они не читаются.
N="${TEDDY3D:-/home/user/teddytales-3d}"
[ -x "$N/tool/save/show_rules.sh" ] && exec "$N/tool/save/show_rules.sh"
exit 0
