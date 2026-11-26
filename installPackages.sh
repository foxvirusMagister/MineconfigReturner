#!/usr/bin/env bash
set -Eeuo pipefail

# Установка приложений из списка APPS: по отдельности, несколько сразу или все.
# Формат строки: "Подпись|имя-пакета|источник", источник — repo (официальные) или aur.
APPS=(
  "mpv|mpv|repo"
  "Firefox|firefox|repo"
  "Kdenlive|kdenlive|repo"
  "Strawberry|strawberry|repo"
  "OBS Studio|obs-studio|repo"
  "IDA (просмотр фото)|fbida|repo"
  "Inkscape|inkscape|repo"
  "LibreOffice|libreoffice-fresh|repo"
  "LocalSend|localsend-bin|aur"
  "Thunderbird|thunderbird|repo"
  "Telegram|telegram-desktop|repo"
  "qBittorrent|qbittorrent|repo"
  "Obsidian|obsidian|repo"
  "Atril|atril|repo"
  "DBeaver|dbeaver|repo"
  "Neovim|neovim|repo"
  "Kitty|kitty|repo"
  "btop++|btop|repo"
  "VS Code (OSS)|code|repo"
  "PyCharm Community|pycharm-community-edition|repo"
)

has_cmd() { command -v "$1" >/dev/null 2>&1; }

if [[ $EUID -eq 0 ]]; then
  SUDO=()
else
  has_cmd sudo || { echo "Ошибка: нужен sudo или запуск от root." >&2; exit 1; }
  SUDO=(sudo)
fi

is_installed() { pacman -Qq "$1" >/dev/null 2>&1; }

# Ставит yay-bin через makepkg и печатает путь к yay. Диагностика — в stderr.
ensure_yay() {
  local dir
  echo "AUR-хелпер не найден, устанавливаю yay-bin…" >&2
  "${SUDO[@]}" pacman -S --needed --noconfirm base-devel git >&2 || return 1
  dir="$(mktemp -d)" || return 1
  if ! git clone --depth=1 https://aur.archlinux.org/yay-bin.git "$dir/yay-bin" >&2; then
    rm -rf -- "$dir"; return 1
  fi
  if ! (cd -- "$dir/yay-bin" && makepkg -si --noconfirm) >&2; then
    rm -rf -- "$dir"; return 1
  fi
  rm -rf -- "$dir"
  command -v yay
}

print_menu() {
  local i entry title pkg src
  echo "Доступные приложения:"
  for i in "${!APPS[@]}"; do
    IFS='|' read -r title pkg src <<<"${APPS[$i]}"
    printf '  %2d) %-24s %s:%s%s\n' "$((i + 1))" "$title" "$src" "$pkg" \
      "$(is_installed "$pkg" && echo ' (установлено)')"
  done
  echo
  echo "Введите номера через пробел или запятую, 'a' — все, 'q' — выход."
}

# Печатает выбранные строки APPS; завершается ошибкой при неверном вводе.
select_apps() {
  local input="$1" token i
  local -a chosen=()
  input="${input//,/ }"
  for token in $input; do
    case "${token,,}" in
      a|all|все) chosen=("${!APPS[@]}"); break ;;
      ''|q|quit|exit|выход) return 1 ;;
      *[!0-9]*) echo "Неизвестный пункт: $token" >&2; return 1 ;;
    esac
    i=$((token - 1))
    if ((i < 0 || i >= ${#APPS[@]})); then
      echo "Нет пункта $token (1..${#APPS[@]})." >&2
      return 1
    fi
    chosen+=("$i")
  done
  ((${#chosen[@]})) || { echo "Ничего не выбрано." >&2; return 1; }
  printf '%s\n' "${chosen[@]}" | sort -un
}

main() {
  local selection="${*:-}" helper="" fail=0 title pkg src output i
  local -a sel_repo=() sel_aur=()

  if [[ -z "$selection" ]]; then
    while true; do
      print_menu
      read -r -p "Выбор: " selection || exit 1
      case "${selection,,}" in q|quit|exit|выход) echo "Выход."; exit 0 ;; esac
      select_apps "$selection" >/dev/null 2>&1 && break
      echo "Некорректный ввод, попробуйте снова."
      echo
    done
  else
    print_menu
  fi

  local -a idx
  output="$(select_apps "$selection")" || return 1
  mapfile -t idx <<<"$output"

  echo
  echo "Выбрано:"
  for i in "${idx[@]}"; do
    IFS='|' read -r title pkg src <<<"${APPS[$i]}"
    if is_installed "$pkg"; then
      echo "  - $title ($pkg): уже установлен, пропуск"
      continue
    fi
    echo "  - $title ($pkg, $src)"
    if [[ "$src" == aur ]]; then sel_aur+=("$pkg"); else sel_repo+=("$pkg"); fi
  done

  if ((${#sel_repo[@]} == 0 && ${#sel_aur[@]} == 0)); then
    echo "Нечего устанавливать."
    return 0
  fi

  if ((${#sel_aur[@]})); then
    if [[ $EUID -eq 0 ]]; then
      echo "Ошибка: AUR-хелперы нельзя запускать от root. Запустите скрипт обычным пользователем." >&2
      return 1
    fi
    helper="$(command -v yay || command -v paru || true)"
    [[ -n "$helper" ]] || echo "AUR-хелпер не найден: yay будет установлен автоматически."
  fi

  echo
  read -r -p "Установить? [y/N] " answer || exit 1
  case "${answer,,}" in
    y|yes|д|да) ;;
    *) echo "Отменено."; return 0 ;;
  esac

  if ((${#sel_repo[@]})); then
    echo
    echo "== Официальные репозитории =="
    "${SUDO[@]}" pacman -S --needed --noconfirm "${sel_repo[@]}" || fail=1
  fi
  if ((${#sel_aur[@]})); then
    echo
    echo "== AUR =="
    if [[ -z "$helper" ]] && ! helper="$(ensure_yay)"; then
      echo "Ошибка: не удалось установить yay." >&2
      fail=1
    fi
    if [[ -n "$helper" ]]; then
      "$helper" -S --needed --noconfirm "${sel_aur[@]}" || fail=1
    fi
  fi

  echo
  echo "Итог:"
  for pkg in "${sel_repo[@]}" "${sel_aur[@]}"; do
    if is_installed "$pkg"; then
      echo "  OK: $pkg"
    else
      echo "  НЕ УСТАНОВЛЕН: $pkg"
      fail=1
    fi
  done
  ((fail == 0)) || { echo "Часть пакетов не установлена, смотрите вывод выше." >&2; return 1; }
  echo "Готово."
}

main "$@"
