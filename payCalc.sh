#!/usr/bin/env bash
# payCalc.sh — Overtime Pay Calculator (Linux port of payCalc.ps1)
# Version: 1.0.0  Date: 2026-02-19
#
# Daily OT  = hours over 8/day
# Weekly OT = hours over 40/week
# Both buckets are summed (intentional double-counting policy).

set -euo pipefail

# ---------------------------------------------------------------------------
# Config / logging
# ---------------------------------------------------------------------------
LOG_DIR="${XDG_DATA_HOME:-$HOME/.local/share}/payCalc/logs"
mkdir -p "$LOG_DIR"
LOG_PATH="$LOG_DIR/payCalc_$(date '+%Y%m%d_%H%M%S').log"

# Rotate: remove logs older than 30 days
find "$LOG_DIR" -name 'payCalc_*.log' -mtime +30 -delete 2>/dev/null || true

# Tee all output to log file
exec > >(tee -a "$LOG_PATH") 2>&1

# ---------------------------------------------------------------------------
# Colors (ANSI)
# ---------------------------------------------------------------------------
CYAN=$'\e[36m'
YELLOW=$'\e[33m'
GREEN=$'\e[32m'
WHITE=$'\e[97m'
GRAY=$'\e[90m'
RED=$'\e[31m'
BOLD=$'\e[1m'
RESET=$'\e[0m'

# ---------------------------------------------------------------------------
# Helper: read a validated decimal number
#   get_decimal_input <prompt> <min> <max> -> sets REPLY_VAL
# ---------------------------------------------------------------------------
get_decimal_input() {
    local prompt="$1"
    local min="$2"
    local max="$3"

    while true; do
        read -r -p "$prompt: " raw
        # Accept integers and decimals (optional leading minus handled by range check)
        if [[ "$raw" =~ ^-?[0-9]+([.][0-9]+)?$ ]]; then
            # Use awk for float comparison (bash can't do it natively)
            if awk -v v="$raw" -v lo="$min" -v hi="$max" \
                   'BEGIN { exit !(v >= lo && v <= hi) }'; then
                REPLY_VAL="$raw"
                return 0
            else
                echo "  ${RED}Invalid: must be between $min and $max${RESET}"
            fi
        else
            echo "  ${RED}Invalid: enter a number (decimals OK, e.g., 4.25)${RESET}"
        fi
    done
}

# ---------------------------------------------------------------------------
# Main
# ---------------------------------------------------------------------------
trap 'echo -e "\n${RED}FATAL ERROR on line $LINENO${RESET}"; exit 2' ERR

echo ""
echo "${CYAN}${BOLD}=== OVERTIME PAY CALCULATOR ===${RESET}"
echo "Daily OT = hours over 8/day | Weekly OT = hours over 40/week"
echo "${YELLOW}Both are counted (double-counting)${RESET}"
echo ""

# Hourly rate
get_decimal_input "Enter hourly rate (e.g., 27.50)" 0.01 999
hourly_rate="$REPLY_VAL"
ot_rate=$(awk -v r="$hourly_rate" 'BEGIN { printf "%.10f", r * 1.5 }')

# Daily hours
days=(Sunday Monday Tuesday Wednesday Thursday Friday Saturday)
declare -a hours

echo ""
echo "${CYAN}Enter hours for each day:${RESET}"
for day in "${days[@]}"; do
    get_decimal_input "  $day" 0 24
    hours+=("$REPLY_VAL")
done

# ---------------------------------------------------------------------------
# Daily breakdown
# ---------------------------------------------------------------------------
echo ""
echo "${CYAN}--- DAILY BREAKDOWN ---${RESET}"

daily_ot=0
total_hours=0

for i in "${!days[@]}"; do
    h="${hours[$i]}"
    total_hours=$(awk -v a="$total_hours" -v b="$h" 'BEGIN { printf "%.10f", a + b }')
    day_ot=$(awk -v h="$h" 'BEGIN { v = h - 8; printf "%.10f", (v > 0 ? v : 0) }')
    daily_ot=$(awk -v a="$daily_ot" -v b="$day_ot" 'BEGIN { printf "%.10f", a + b }')

    day_ot_display=$(awk -v v="$day_ot" 'BEGIN { printf "%.2f", v }')
    h_display=$(awk -v v="$h" 'BEGIN { printf "%.2f", v }')

    if awk -v v="$day_ot" 'BEGIN { exit !(v > 0) }'; then
        printf "${YELLOW}%-10s %6s hours (+%s OT)${RESET}\n" \
               "${days[$i]}" "$h_display" "$day_ot_display"
    else
        printf "${GRAY}%-10s %6s hours${RESET}\n" "${days[$i]}" "$h_display"
    fi
done

# ---------------------------------------------------------------------------
# OT calculations
# ---------------------------------------------------------------------------
weekly_ot=$(awk -v t="$total_hours" 'BEGIN { v = t - 40; printf "%.10f", (v > 0 ? v : 0) }')
total_ot=$(awk -v d="$daily_ot" -v w="$weekly_ot" 'BEGIN { printf "%.10f", d + w }')
regular_hours=$(awk -v t="$total_hours" -v o="$total_ot" \
    'BEGIN { v = t - o; printf "%.10f", (v > 0 ? v : 0) }')

regular_pay=$(awk -v h="$regular_hours" -v r="$hourly_rate" \
    'BEGIN { printf "%.10f", h * r }')
ot_pay=$(awk -v h="$total_ot" -v r="$ot_rate" \
    'BEGIN { printf "%.10f", h * r }')
total_pay=$(awk -v a="$regular_pay" -v b="$ot_pay" \
    'BEGIN { printf "%.10f", a + b }')

# ---------------------------------------------------------------------------
# Display results
# ---------------------------------------------------------------------------
echo ""
echo "${CYAN}--- OVERTIME CALCULATION ---${RESET}"
printf "${WHITE}Total Hours Worked:     %6.2f${RESET}\n"       "$total_hours"
printf "${YELLOW}Daily OT (over 8/day):  %6.2f hours${RESET}\n" "$daily_ot"
printf "${YELLOW}Weekly OT (over 40):    %6.2f hours${RESET}\n" "$weekly_ot"
printf "${GREEN}Total OT (double count):%6.2f hours${RESET}\n"  "$total_ot"
printf "${GRAY}Regular Hours:          %6.2f hours${RESET}\n"   "$regular_hours"

echo ""
echo "${CYAN}--- PAYCHECK ---${RESET}"
printf "${WHITE}Regular Pay:  %6.2f hrs x \$%.2f = \$%9.2f${RESET}\n" \
       "$regular_hours" "$hourly_rate" "$regular_pay"
printf "${YELLOW}Overtime Pay: %6.2f hrs x \$%.2f = \$%9.2f${RESET}\n" \
       "$total_ot" "$ot_rate" "$ot_pay"
printf "${GRAY}-----------------------------------------${RESET}\n"
printf "${BOLD}${GREEN}TOTAL PAYCHECK:                 \$%9.2f${RESET}\n" "$total_pay"

echo ""
exit 0
