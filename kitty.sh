#!/usr/bin/env bash
# Совместимая точка входа: выбор и проверки выполняет общий мастер.
exec "$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)/script.sh"
