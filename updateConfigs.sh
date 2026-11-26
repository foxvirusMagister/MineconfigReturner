#!/usr/bin/env bash
set -Eeuo pipefail

# Обновление файлов конфига внутри проекта из системы (обратная операция к script.sh).

ROOT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"
BACKUP_ROOT="${XDG_STATE_HOME:-$HOME/.local/state}/mineconfigreturner/repo-backups"
STAMP="$(date +%Y%m%d-%H%M%S)"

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

# Сохраняет текущее содержимое файла/каталога репозитория перед перезаписью.
backup_target() {
  local target="$1" backup
  [[ -e "$target" || -L "$target" ]] || return 0
  backup="$BACKUP_ROOT/$STAMP/${target#"$ROOT_DIR"/}"
  mkdir -p -- "$(dirname -- "$backup")"
  cp -a -- "$target" "$backup"
  printf '  Резервная копия: %s\n' "$backup"
}

# Копирует один файл из системы в шаблон репозитория.
update_file() {
  local source="$1" target="$2" temp
  [[ -f "$source" && -r "$source" ]] || { echo "  Пропуск: нет источника $source"; return 1; }
  backup_target "$target"
  mkdir -p -- "$(dirname -- "$target")"
  temp="$(mktemp "$(dirname -- "$target")/.mineconfigreturner.XXXXXX")"
  if ! install -m 0644 -- "$source" "$temp"; then rm -f -- "$temp"; return 1; fi
  mv -f -- "$temp" "$target"
  echo "  Обновлён: $target"
}

# Копирует дерево файлов из системы в каталог шаблона (объединением, без удаления).
update_tree() {
  local source_dir="$1" target_dir="$2" source relative target
  [[ -d "$source_dir" && -r "$source_dir" ]] || { echo "  Пропуск: нет источника $source_dir"; return 1; }
  backup_target "$target_dir"
  while IFS= read -r -d '' source; do
    relative="${source#"$source_dir"/}"
    target="$target_dir/$relative"
    mkdir -p -- "$(dirname -- "$target")"
    install -m 0644 -- "$source" "$target" || return 1
  done < <(find "$source_dir" -type f -print0)
  echo "  Обновлён каталог: $target_dir"
}

# Копирует ~/.gitconfig в шаблон, вырезая секции credentials и строки с секретами.
update_gitconfig() {
  local source="$1" target="$2" temp
  [[ -f "$source" && -r "$source" ]] || { echo "  Пропуск: нет источника $source"; return 1; }
  backup_target "$target"
  mkdir -p -- "$(dirname -- "$target")"
  temp="$(mktemp "$(dirname -- "$target")/.mineconfigreturner.XXXXXX")"
  awk '
    /^[[:space:]]*\[/ {
      section = $0
      gsub(/^[[:space:]]*\[/, "", section)
      gsub(/\].*$/, "", section)
      skip = (index(section, "credential") == 1)
      if (skip) next
    }
    skip { next }
    /^[[:space:]]*(helper|password|token)[[:space:]]*=/ { next }
    { print }
  ' "$source" > "$temp"
  mv -f -- "$temp" "$target"
  echo "  Обновлён: $target (секции credentials удалены)"
}

# Упаковывает установленную тему ~/.themes/Infetheme обратно в Infetheme.obt.
update_openbox() {
  local source_dir="$HOME/.themes/Infetheme" target="$ROOT_DIR/Infetheme.obt" temp
  [[ -d "$source_dir" && -r "$source_dir" ]] || { echo "  Пропуск: нет установленной темы $source_dir"; return 1; }
  backup_target "$target"
  temp="$(mktemp "$(dirname -- "$target")/.mineconfigreturner.XXXXXX")"
  if ! tar -czf "$temp" -C "$(dirname -- "$source_dir")" "$(basename -- "$source_dir")"; then rm -f -- "$temp"; return 1; fi
  mv -f -- "$temp" "$target"
  echo "  Обновлён: $target (из $source_dir)"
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

printf '\nПроверка источников в системе (ничего пока не изменяется):\n'
ready=()
for component in "${selected[@]}"; do
  case "$component" in
    fastfetch)
      src="$HOME/.config/fastfetch/config.jsonc"
      if [[ -f "$src" ]]; then ready+=(fastfetch); echo "  Fastfetch: готов ($src)."
      else echo "  Fastfetch: пропуск — нет $src."; fi ;;
    kitty)
      src="$HOME/.config/kitty/kitty.conf"
      if [[ -f "$src" ]]; then ready+=(kitty); echo "  Kitty: готов ($src)."
      else echo "  Kitty: пропуск — нет $src."; fi ;;
    openbox)
      src="$HOME/.themes/Infetheme"
      if [[ -d "$src" ]]; then ready+=(openbox); echo "  Openbox: готов (тема $src будет упакована в Infetheme.obt)."
      else echo "  Openbox: пропуск — нет установленной темы $src."; fi ;;
    nvim)
      src="$HOME/.config/nvim"
      if [[ -d "$src" ]]; then ready+=(nvim); echo "  Neovim: готов ($src)."
      else echo "  Neovim: пропуск — нет $src."; fi ;;
    vim)
      src="$HOME/.vimrc"
      if [[ -f "$src" ]]; then ready+=(vim); echo "  Vim: готов ($src)."
      else echo "  Vim: пропуск — нет $src."; fi ;;
    git)
      src="$HOME/.gitconfig"
      if [[ -f "$src" ]]; then ready+=(git); echo "  Git: готов ($src; credentials будут вырезаны)."
      else echo "  Git: пропуск — нет $src."; fi ;;
    mpv)
      src="$HOME/.config/mpv"
      if [[ -d "$src" ]]; then ready+=(mpv); echo "  mpv: готов ($src)."
      else echo "  mpv: пропуск — нет $src."; fi ;;
    gtk)
      found=0
      for d in "$HOME/.config"/gtk-*; do [[ -d "$d" ]] && found=1; done
      if ((found)); then ready+=(gtk); echo "  GTK: готов ($HOME/.config/gtk-*)."
      else echo "  GTK: пропуск — нет каталогов gtk-*."; fi ;;
    mimeapps)
      src="$HOME/.config/mimeapps.list"
      if [[ -f "$src" ]]; then ready+=(mimeapps); echo "  MIME: готов ($src)."
      else echo "  MIME: пропуск — нет $src."; fi ;;
  esac
done

if ((${#ready[@]} == 0)); then echo 'Нет доступных источников для обновления.'; exit 0; fi
printf '\nБудут обновлены шаблоны репозитория: %s\n' "${ready[*]}"
printf 'Перед изменением текущие файлы репозитория сохраняются в резервную копию.\n'
if ! ask_yes_no 'Обновить файлы в репозитории?'; then echo 'Отменено.'; exit 0; fi

printf '\nОбновление:\n'
failures=0
for component in "${ready[@]}"; do
  case "$component" in
    fastfetch) update_file "$HOME/.config/fastfetch/config.jsonc" "$ROOT_DIR/fastfetch.conf" || failures=$((failures + 1)) ;;
    kitty) update_file "$HOME/.config/kitty/kitty.conf" "$ROOT_DIR/kitty.conf" || failures=$((failures + 1)) ;;
    openbox) update_openbox || failures=$((failures + 1)) ;;
    nvim) update_tree "$HOME/.config/nvim" "$ROOT_DIR/nvim" || failures=$((failures + 1)) ;;
    vim) update_file "$HOME/.vimrc" "$ROOT_DIR/vimrc" || failures=$((failures + 1)) ;;
    git) update_gitconfig "$HOME/.gitconfig" "$ROOT_DIR/gitconfig" || failures=$((failures + 1)) ;;
    mpv) update_tree "$HOME/.config/mpv" "$ROOT_DIR/mpv" || failures=$((failures + 1)) ;;
    gtk)
      for d in "$HOME/.config"/gtk-*; do
        [[ -d "$d" ]] || continue
        update_tree "$d" "$ROOT_DIR/gtk/$(basename -- "$d")" || failures=$((failures + 1))
      done ;;
    mimeapps) update_file "$HOME/.config/mimeapps.list" "$ROOT_DIR/mimeapps.list" || failures=$((failures + 1)) ;;
  esac
done

if ((failures)); then echo "Завершено с ошибками: $failures. Резервные копии (если создавались): $BACKUP_ROOT" >&2; exit 1; fi
echo "Готово. Резервные копии: $BACKUP_ROOT"
