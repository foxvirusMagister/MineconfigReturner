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

install_tree() {
  local source_dir="$1" target_dir="$2" source relative target
  [[ -d "$source_dir" && -r "$source_dir" ]] || { echo "  Пропуск: нет шаблонов $source_dir"; return 1; }
  while IFS= read -r -d '' source; do
    relative="${source#"$source_dir"/}"
    target="$target_dir/$relative"
    install_file "$source" "$target" || return 1
  done < <(find "$source_dir" -type f -print0)
}

selected=()
while true; do
  cat <<'MENU'

MineconfigReturner — выберите, что восстанавливать:
  1) Fastfetch
  2) Kitty
  3) Тема Openbox (установщик obconf/obconf-qt)
  4) Neovim (~/.config/nvim)
  5) Vim (~/.vimrc)
  6) Git (~/.gitconfig; без credentials)
  7) mpv (~/.config/mpv)
  8) GTK 3/4 (~/.config/gtk-*)
  9) MIME-ассоциации (~/.config/mimeapps.list)
  a) Все доступные компоненты
  q) Выход
MENU
  read -r -p 'Выбор (можно перечислить, например 1 2): ' choice || exit 0
  case "${choice,,}" in
    q|выход) exit 0 ;;
    a|все) selected=(fastfetch kitty openbox nvim vim git mpv gtk mimeapps); break ;;
    *)
      selected=()
      for item in $choice; do
        case "$item" in
          1) selected+=(fastfetch) ;;
          2) selected+=(kitty) ;;
          3) selected+=(openbox) ;;
          4) selected+=(nvim) ;;
          5) selected+=(vim) ;;
          6) selected+=(git) ;;
          7) selected+=(mpv) ;;
          8) selected+=(gtk) ;;
          9) selected+=(mimeapps) ;;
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
    nvim)
      if ! has_cmd nvim || [[ ! -d "$ROOT_DIR/nvim" ]]; then echo '  Neovim: пропуск — нет программы или шаблонов nvim/.'; continue; fi
      ready+=(nvim); echo '  Neovim: готов.' ;;
    vim)
      if ! has_cmd vim || [[ ! -r "$ROOT_DIR/vimrc" ]]; then echo '  Vim: пропуск — нет программы или шаблона vimrc.'; continue; fi
      ready+=(vim); echo '  Vim: готов.' ;;
    git)
      if ! has_cmd git || [[ ! -r "$ROOT_DIR/gitconfig" ]]; then echo '  Git: пропуск — нет программы или шаблона gitconfig.'; continue; fi
      ready+=(git); echo '  Git: готов (только настройки, без credentials).' ;;
    mpv)
      if ! has_cmd mpv || [[ ! -d "$ROOT_DIR/mpv" ]]; then echo '  mpv: пропуск — нет программы или шаблонов mpv/.'; continue; fi
      ready+=(mpv); echo '  mpv: готов.' ;;
    gtk)
      if [[ ! -d "$ROOT_DIR/gtk" ]]; then echo '  GTK: пропуск — нет шаблонов gtk/.'; continue; fi
      ready+=(gtk); echo '  GTK 3/4: готов.' ;;
    mimeapps)
      if [[ ! -r "$ROOT_DIR/mimeapps.list" ]]; then echo '  MIME: пропуск — нет шаблона mimeapps.list.'; continue; fi
      ready+=(mimeapps); echo '  MIME-ассоциации: готов.' ;;
  esac
done

if ((${#ready[@]} == 0)); then echo 'Нет доступных для восстановления компонентов.'; exit 0; fi
printf '\nБудут восстановлены следующие компоненты: %s\n' "${ready[*]}"
printf 'Будут затронуты только пользовательские конфиги. Перед перезаписью существующие файлы копируются в %s.\n' "$BACKUP_ROOT"
ask_yes_no 'Продолжить?' || { echo 'Отменено; система не изменена.'; exit 0; }
if [[ " ${ready[*]} " == *' nvim '* ]] && ! ask_yes_no 'Neovim шаблоны могут скачивать плагины при первом запуске. Вы доверяете им и продолжить?'; then
  ready=("${ready[@]/nvim/}")
fi
if ((${#ready[@]} == 0)); then echo 'Нет подтверждённых компонентов; система не изменена.'; exit 0; fi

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
    nvim) install_tree "$ROOT_DIR/nvim" "$HOME/.config/nvim" || failures=$((failures + 1)) ;;
    vim) install_file "$ROOT_DIR/vimrc" "$HOME/.vimrc" || failures=$((failures + 1)) ;;
    git) install_file "$ROOT_DIR/gitconfig" "$HOME/.gitconfig" || failures=$((failures + 1)) ;;
    mpv) install_tree "$ROOT_DIR/mpv" "$HOME/.config/mpv" || failures=$((failures + 1)) ;;
    gtk) install_tree "$ROOT_DIR/gtk" "$HOME/.config" || failures=$((failures + 1)) ;;
    mimeapps) install_file "$ROOT_DIR/mimeapps.list" "$HOME/.config/mimeapps.list" || failures=$((failures + 1)) ;;
  esac
done

if ((failures)); then echo "Завершено с ошибками: $failures. Резервные копии (если создавались): $BACKUP_ROOT" >&2; exit 1; fi
echo "Готово. Резервные копии: $BACKUP_ROOT"
