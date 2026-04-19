#!/bin/bash

# ╔══════════════════════════════════════════════════╗
# ║           workblock — рабочий таймер             ║
# ║  Использование: workblock [минуты] [перерыв]     ║
# ║  Пример: workblock 25 5                          ║
# ╚══════════════════════════════════════════════════╝

# ── Цвета ──────────────────────────────────────────
R='\033[0;31m'  GR='\033[0;32m'  YL='\033[0;33m'
BL='\033[0;34m' CY='\033[0;36m'  WH='\033[1;37m'
DIM='\033[2m'   BOLD='\033[1m'   NC='\033[0m'

# ── Хранилище данных ────────────────────────────────
DATA_DIR="${HOME}/.workblock"
LOG_FILE="${DATA_DIR}/log.csv"
STATS_FILE="${DATA_DIR}/stats.dat"
mkdir -p "$DATA_DIR"
[[ ! -f "$LOG_FILE" ]] && echo "date,time,type,minutes,completed" > "$LOG_FILE"
[[ ! -f "$STATS_FILE" ]] && echo "total_blocks=0
total_minutes=0
streak=0
last_date=" > "$STATS_FILE"

# ── Загрузка статистики ─────────────────────────────
load_stats() {
  source "$STATS_FILE" 2>/dev/null
  total_blocks=${total_blocks:-0}
  total_minutes=${total_minutes:-0}
  streak=${streak:-0}
  last_date=${last_date:-}
}

save_stats() {
  cat > "$STATS_FILE" <<EOF
total_blocks=$total_blocks
total_minutes=$total_minutes
streak=$streak
last_date=$last_date
EOF
}

# ── Нотификации ─────────────────────────────────────
notify() {
  local title="$1" body="$2"
  if command -v notify-send &>/dev/null; then
    notify-send -u normal -t 8000 "$title" "$body" 2>/dev/null
  elif command -v osascript &>/dev/null; then
    osascript -e "display notification \"$body\" with title \"$title\"" 2>/dev/null
  fi
  # Звук терминала
  printf '\a'
}

# ── Прогресс-бар ────────────────────────────────────
draw_bar() {
  local elapsed=$1 total=$2 width=40
  local filled=$(( elapsed * width / total ))
  local empty=$(( width - filled ))
  printf "${GR}["
  printf '%0.s█' $(seq 1 $filled) 2>/dev/null || printf "%${filled}s" | tr ' ' '█'
  printf '%0.s░' $(seq 1 $empty)  2>/dev/null || printf "%${empty}s"  | tr ' ' '░'
  printf "]${NC}"
}

# ── Заголовок ────────────────────────────────────────
print_header() {
  clear
  echo -e "${BOLD}${WH}"
  echo "  ┌─────────────────────────────────────────┐"
  echo "  │           W O R K B L O C K             │"
  echo "  └─────────────────────────────────────────┘"
  echo ""
}

# ── Вывод статистики ─────────────────────────────────
show_live_stats() {
  local session_blocks=$1 session_min=$2
  echo -e "  ${DIM}Сессия: ${BOLD}${session_blocks}${NC}${DIM} блоков · ${BOLD}${session_min}${NC}${DIM} мин  │  Всего: ${BOLD}${total_blocks}${NC}${DIM} блоков · ${BOLD}${total_minutes}${NC}${DIM} мин  │  Серия: ${BOLD}${streak}${NC}${DIM} дней${NC}"
  echo ""
}

# ── Основной таймер ──────────────────────────────────
run_timer() {
  local label="$1" color="$2" total_sec=$3 icon="$4"
  local elapsed=0 remaining=$total_sec
  local start_time=$(date +%s)

  while [[ $remaining -gt 0 ]]; do
    local m=$(( remaining / 60 ))
    local s=$(( remaining % 60 ))
    local pct=$(( elapsed * 100 / total_sec ))

    printf "\r  ${color}${icon} ${label}${NC}  ${BOLD}%02d:%02d${NC}  " "$m" "$s"
    draw_bar "$elapsed" "$total_sec"
    printf "  ${DIM}%3d%%${NC}  " "$pct"

    # Предупреждения
    if [[ $remaining -eq 300 ]]; then
      printf "${YL}[5 мин]${NC}"
    elif [[ $remaining -eq 60 ]]; then
      printf "${R}[1 мин]${NC}"
    fi

    sleep 1
    (( elapsed++ )) || true
    (( remaining-- )) || true
  done

  printf "\r  ${color}${icon} ${label}${NC}  ${BOLD}%02d:%02d${NC}  " 0 0
  draw_bar "$total_sec" "$total_sec"
  printf "  ${GR}100%%${NC}  ✓\n"
}

# ── Экран итогов сессии ──────────────────────────────
show_summary() {
  local session_blocks=$1 session_min=$2
  print_header
  echo -e "  ${BOLD}${GR}Сессия завершена${NC}\n"
  echo -e "  ┌───────────────────────────────────┐"
  printf  "  │  Блоков в сессии:  ${BOLD}%-15s${NC}│\n" "${session_blocks}"
  printf  "  │  Отработано мин:   ${BOLD}%-15s${NC}│\n" "${session_min}"
  printf  "  │  Всего блоков:     ${BOLD}%-15s${NC}│\n" "${total_blocks}"
  printf  "  │  Всего минут:      ${BOLD}%-15s${NC}│\n" "${total_minutes}"
  printf  "  │  Серия дней:       ${BOLD}%-15s${NC}│\n" "${streak}"
  echo -e "  └───────────────────────────────────┘\n"
}

# ── Просмотр истории ─────────────────────────────────
show_history() {
  print_header
  echo -e "  ${BOLD}История (последние 20 блоков)${NC}\n"
  if [[ ! -s "$LOG_FILE" ]] || [[ $(wc -l < "$LOG_FILE") -le 1 ]]; then
    echo -e "  ${DIM}История пуста${NC}"
  else
    echo -e "  ${DIM}Дата        Время   Тип         Мин  Статус${NC}"
    echo    "  ──────────────────────────────────────────────"
    tail -n 20 "$LOG_FILE" | grep -v "^date" | while IFS=, read -r d t tp mn ok; do
      local st_color="${GR}" ok_str="✓"
      [[ "$ok" == "0" ]] && st_color="${YL}" && ok_str="—"
      [[ "$tp" == "break" ]] && st_color="${CY}"
      printf "  ${DIM}%-10s  %-6s${NC}  ${st_color}%-10s  %-4s  %s${NC}\n" "$d" "$t" "$tp" "$mn" "$ok_str"
    done
  fi
  echo ""
  load_stats
  echo -e "  ${DIM}Всего блоков: ${BOLD}${total_blocks}${NC}${DIM}  │  Всего минут: ${BOLD}${total_minutes}${NC}${DIM}  │  Серия: ${BOLD}${streak}${NC}${DIM} дней${NC}"
  echo ""
  read -rp "  Нажмите Enter..." _
}

# ── Обновление серии ─────────────────────────────────
update_streak() {
  local today=$(date +%Y-%m-%d)
  local yesterday=$(date -d "yesterday" +%Y-%m-%d 2>/dev/null || date -v-1d +%Y-%m-%d 2>/dev/null)
  if [[ "$last_date" == "$today" ]]; then
    : # уже считали сегодня
  elif [[ "$last_date" == "$yesterday" ]]; then
    (( streak++ )) || true
  else
    streak=1
  fi
  last_date="$today"
}

# ── Интерактивный режим ──────────────────────────────
interactive_mode() {
  load_stats
  print_header
  echo -e "  ${BOLD}Настройки блока${NC}\n"

  local work_min break_min cycles

  read -rp "  Рабочий блок (мин) [25]: " work_min
  work_min=${work_min:-25}
  read -rp "  Перерыв (мин)      [5]:  " break_min
  break_min=${break_min:-5}
  read -rp "  Кол-во циклов      [∞]:  " cycles
  cycles=${cycles:-0}

  echo ""
  read -rp "  Описание задачи (опц.): " task_desc
  echo ""

  # Подтверждение
  echo -e "  ${DIM}Работа: ${BOLD}${work_min}мин${NC}${DIM}  Перерыв: ${BOLD}${break_min}мин${NC}${DIM}  Циклов: ${BOLD}${cycles:-∞}${NC}"
  echo ""
  read -rp "  Старт? [Enter / q=выход] " confirm
  [[ "$confirm" == "q" ]] && return

  START "$work_min" "$break_min" "$cycles" "$task_desc"
}

# ── Главная логика ────────────────────────────────────
START() {
  local work_min=${1:-25}
  local break_min=${2:-5}
  local max_cycles=${3:-0}
  local task_desc="${4:-}"
  local work_sec=$(( work_min * 60 ))
  local break_sec=$(( break_min * 60 ))
  local cycle=0
  local session_blocks=0
  local session_min=0

  load_stats

  # Trap для корректного выхода
  trap 'echo -e "\n\n  ${YL}Прервано.${NC}"; tput cnorm; exit 0' INT TERM

  tput civis  # скрыть курсор

  while true; do
    (( cycle++ )) || true

    # ── Рабочий блок ──
    print_header
    show_live_stats "$session_blocks" "$session_min"
    [[ -n "$task_desc" ]] && echo -e "  ${DIM}Задача: ${BOLD}${task_desc}${NC}\n"
    echo -e "  ${BOLD}Цикл ${cycle}${NC}${max_cycles:+/${max_cycles}}\n"

    notify "Старт блока #${cycle}" "Работаем ${work_min} мин${task_desc:+ — $task_desc}"
    run_timer "РАБОТА" "$GR" "$work_sec" "*"
    echo ""

    # Лог и статистика
    echo "$(date +%Y-%m-%d),$(date +%H:%M),work,${work_min},1" >> "$LOG_FILE"
    (( session_blocks++ )) || true
    (( session_min += work_min )) || true
    (( total_blocks++ )) || true
    (( total_minutes += work_min )) || true
    update_streak
    save_stats

    notify "Блок #${cycle} завершён" "Отработано ${work_min} мин. Перерыв ${break_min} мин."

    # Проверка макс. циклов
    if [[ $max_cycles -gt 0 && $cycle -ge $max_cycles ]]; then
      tput cnorm
      show_summary "$session_blocks" "$session_min"
      notify "Сессия завершена" "${session_blocks} блоков · ${session_min} мин"
      return
    fi

    # ── Перерыв ──
    print_header
    show_live_stats "$session_blocks" "$session_min"
    echo -e "  ${BOLD}Перерыв после цикла ${cycle}${NC}\n"

    run_timer "ПЕРЕРЫВ" "$CY" "$break_sec" "-"
    echo ""
    notify "Перерыв окончен" "Готов к блоку #$(( cycle + 1 ))?"
    echo -e "  ${YL}Нажмите Enter для следующего блока (q = стоп)...${NC}"
    tput cnorm
    read -rp "  " ans
    tput civis
    [[ "$ans" == "q" ]] && break
  done

  tput cnorm
  show_summary "$session_blocks" "$session_min"
}

# ── Точка входа ───────────────────────────────────────
case "${1:-}" in
  history|h|--history)
    load_stats
    show_history
    ;;
  stats|s|--stats)
    load_stats
    print_header
    echo -e "  ${BOLD}Общая статистика${NC}\n"
    echo -e "  Всего блоков:   ${BOLD}${total_blocks}${NC}"
    echo -e "  Всего минут:    ${BOLD}${total_minutes}${NC}"
    echo -e "  Серия дней:     ${BOLD}${streak}${NC}"
    echo -e "  Последний день: ${BOLD}${last_date:-—}${NC}"
    echo ""
    ;;
  reset|--reset)
    read -rp "  Сбросить всю статистику? [y/N] " c
    [[ "$c" == "y" ]] && echo "total_blocks=0
total_minutes=0
streak=0
last_date=" > "$STATS_FILE" && echo "" > "$LOG_FILE" && echo "  ✓ Сброшено."
    ;;
  help|-h|--help)
    echo ""
    echo -e "  ${BOLD}workblock${NC} — продвинутый трекер рабочих блоков\n"
    echo "  Использование:"
    echo "    workblock                  интерактивный режим"
    echo "    workblock 25               работа 25 мин, перерыв 5 мин"
    echo "    workblock 45 10            работа 45 мин, перерыв 10 мин"
    echo "    workblock 25 5 4           4 цикла по 25/5"
    echo "    workblock history          история блоков"
    echo "    workblock stats            общая статистика"
    echo "    workblock reset            сброс статистики"
    echo ""
    ;;
  "")
    interactive_mode
    ;;
  *)
    # workblock [work] [break] [cycles]
    START "${1}" "${2:-5}" "${3:-0}" "${4:-}"
    ;;
esac
