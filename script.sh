#!/usr/bin/env bash
set -Eeuo pipefail

# Безопасный мастер восстановления пользовательских настроек.
ROOT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"
BACKUP_ROOT="${XDG_STATE_HOME:-$HOME/.local/state}/mineconfigreturner/backups"
STAMP="$(date +%Y%m%d-%H%M%S)"

if [[ ! -d "$HOME" || ! -w "$HOME" ]]; then
  echo "Ошибка: домашний каталог недоступен для записи: $HOME" >&2
  exit 1
fi

has_cmd() { command -v "$1" >/dev/null 2>&1; }

ask_yes_no() {
  local answer
  while true; do
    read -r -p "$1 [y/N] " answer || return 1
    case "${answer,,}" in
      y|yes|д|да) return 0 ;;
      n|no|н|нет|'') return 1 ;;
      *) echo "Введите y или n." ;;
    esac
  done
}

backup_existing() {
  local target="$1" backup
  [[ -e "$target" || -L "$target" ]] || return 0
  backup="$BACKUP_ROOT/$STAMP${target#"$HOME"}"
  mkdir -p -- "$(dirname -- "$backup")"
  cp -a -- "$target" "$backup"
  printf '  Резервная копия: %s\n' "$backup"
}

install_file() {
  local source="$1" target="$2" temp
  [[ -f "$source" && -r "$source" ]] || { echo "  Пропуск: нет шаблона $source"; return 1; }
  mkdir -p -- "$(dirname -- "$target")"
  backup_existing "$target"
  temp="$(mktemp "$(dirname -- "$target")/.mineconfigreturner.XXXXXX")"
  if ! install -m 0644 -- "$source" "$temp"; then rm -f -- "$temp"; return 1; fi
  mv -f -- "$temp" "$target"
  echo "  Восстановлен: $target"
}

selected=()
while true; do
  cat <<'MENU'

MineconfigReturner — выберите, что восстанавливать:
  1) Fastfetch
  2) Kitty
  3) Тема Openbox (установщик obconf/obconf-qt)
  a) Все доступные компоненты
  q) Выход
MENU
  read -r -p 'Выбор (можно перечислить, например 1 2): ' choice || exit 0
  case "${choice,,}" in
    q|выход) exit 0 ;;
    a|все) selected=(fastfetch kitty openbox); break ;;
    *)
      selected=()
      for item in $choice; do
        case "$item" in
          1) selected+=(fastfetch) ;;
          2) selected+=(kitty) ;;
          3) selected+=(openbox) ;;
          *) echo "Неизвестный пункт: $item"; selected=(); break ;;
        esac
      done
      ((${#selected[@]})) && break
      ;;
  esac
done

printf '\nПроверка доступности (ничего пока не изменяется):\n'
ready=()
for component in "${selected[@]}"; do
  case "$component" in
    fastfetch)
      if ! has_cmd fastfetch; then echo '  Fastfetch: пропуск — программа не установлена.'; continue; fi
      if [[ ! -r "$ROOT_DIR/fastfetch.conf" ]]; then echo '  Fastfetch: пропуск — шаблон недоступен.'; continue; fi
      ready+=(fastfetch); echo '  Fastfetch: готов.' ;;
    kitty)
      if ! has_cmd kitty; then echo '  Kitty: пропуск — программа не установлена.'; continue; fi
      if [[ ! -r "$ROOT_DIR/kitty.conf" ]]; then echo '  Kitty: пропуск — шаблон недоступен.'; continue; fi
      ready+=(kitty); echo '  Kitty: готов.' ;;
    openbox)
      if [[ ! -r "$ROOT_DIR/Infetheme.obt" ]]; then echo '  Openbox: пропуск — файл темы недоступен.'; continue; fi
      if has_cmd obconf; then ready+=(openbox); echo '  Openbox: будет использован obconf.'
      elif has_cmd obconf-qt; then ready+=(openbox); echo '  Openbox: будет использован obconf-qt.'
      else echo '  Openbox: пропуск — не найден obconf или obconf-qt.'; fi ;;
  esac
done

if ((${#ready[@]} == 0)); then echo 'Нет доступных для восстановления компонентов.'; exit 0; fi
printf '\nБудут изменены только выбранные файлы в %s. Существующие файлы сначала копируются в %s.\n' "$HOME/.config" "$BACKUP_ROOT"
ask_yes_no 'Продолжить?' || { echo 'Отменено; система не изменена.'; exit 0; }

mkdir -p -- "$BACKUP_ROOT"
failures=0
for component in "${ready[@]}"; do
  case "$component" in
    fastfetch)
      install_file "$ROOT_DIR/fastfetch.conf" "$HOME/.config/fastfetch/config.jsonc" || failures=$((failures + 1)) ;;
    kitty)
      install_file "$ROOT_DIR/kitty.conf" "$HOME/.config/kitty/kitty.conf" || failures=$((failures + 1)) ;;
    openbox)
      installer=obconf; has_cmd obconf || installer=obconf-qt
      if ask_yes_no 'Установить тему Openbox из Infetheme.obt?'; then
        if ! "$installer" --install "$ROOT_DIR/Infetheme.obt"; then echo "  Ошибка установки темы."; failures=$((failures + 1)); fi
      else echo '  Openbox: пропущено пользователем.'; fi ;;
  esac
done

if ((failures)); then echo "Завершено с ошибками: $failures. Резервные копии (если создавались): $BACKUP_ROOT" >&2; exit 1; fi
echo "Готово. Резервные копии: $BACKUP_ROOT"
