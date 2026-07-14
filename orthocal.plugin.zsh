# Orthodox Calendar plugin for oh-my-zsh
#
# Displays today's Orthodox feast/saint information in your prompt
# using the Orthocal.info API (https://orthocal.info).
#
# Usage:
#   Add 'orthocal' to the plugins array in your .zshrc:
#     plugins=(... orthocal)
#
#   Then use any of the prompt functions in your PROMPT or RPROMPT:
#     RPROMPT='$(orthocal_saint) [$(orthocal_fasting)]'
#
# Prompt functions (all accept an optional calendar argument: "gregorian" or "julian"):
#   orthocal_saint [calendar]        - today's primary saint/feast name
#   orthocal_fasting [calendar]      - current fasting level description
#   orthocal_readings [calendar]     - today's scripture readings
#   orthocal [calendar]              - full detail card printed to terminal
#
# Configuration (set in .zshrc or environment):
#   ORTHOCAL_CALENDAR         - default calendar type (default: "gregorian")

# Configuration:
#   ORTHOCAL_CALENDAR env var  - default calendar type: "gregorian" or "julian"
#                                (falls back to "gregorian" if unset)

# Per-calendar caches: associative arrays keyed by calendar type
typeset -gA _orthocal_cache
typeset -gA _orthocal_cache_date

# Resolve which calendar to use: argument > ORTHOCAL_CALENDAR env var > gregorian
_orthocal_calendar() {
  local cal="${1:-${ORTHOCAL_CALENDAR:-gregorian}}"
  if [[ "$cal" != "gregorian" && "$cal" != "julian" ]]; then
    echo "orthocal: invalid calendar '$cal' (use 'gregorian' or 'julian')" >&2
    return 1
  fi
  echo "$cal"
}

# Fetch and cache today's Orthodox calendar data for the given calendar
_orthocal_fetch() {
  local cal="$1"
  local today
  today=$(date +%Y-%m-%d)

  # Return cached data if still valid for today
  if [[ "${_orthocal_cache_date[$cal]}" == "$today" && -n "${_orthocal_cache[$cal]}" ]]; then
    return 0
  fi

  local api_url="https://orthocal.info/api/${cal}/"
  local response

  if command -v curl &>/dev/null; then
    response=$(curl -sf --max-time 5 "$api_url" 2>/dev/null)
  elif command -v wget &>/dev/null; then
    response=$(wget -qO- --timeout=5 "$api_url" 2>/dev/null)
  else
    return 1
  fi

  [[ -z "$response" ]] && return 1

  _orthocal_cache[$cal]="$response"
  _orthocal_cache_date[$cal]="$today"
}

# Extract a JSON string value (simple parser — no jq dependency required)
_orthocal_json_get() {
  local key="$1" json="$2"
  printf '%s' "$json" | command grep -oP "\"${key}\"\s*:\s*\"\\K[^\"]*" | head -1
}

# Returns today's primary saint/feast name
# Usage: orthocal_saint [gregorian|julian]
orthocal_saint() {
  local cal
  cal=$(_orthocal_calendar "$1") || return 1
  _orthocal_fetch "$cal" || return 1

  local title
  if command -v jq &>/dev/null; then
    title=$(printf '%s' "${_orthocal_cache[$cal]}" | jq -r '.summary_title // empty' 2>/dev/null)
  else
    title=$(_orthocal_json_get "summary_title" "${_orthocal_cache[$cal]}")
  fi

  [[ -n "$title" ]] && echo "$title"
}

# Returns today's fasting level description
# Usage: orthocal_fasting [gregorian|julian]
orthocal_fasting() {
  local cal
  cal=$(_orthocal_calendar "$1") || return 1
  _orthocal_fetch "$cal" || return 1

  local fast_desc
  if command -v jq &>/dev/null; then
    fast_desc=$(printf '%s' "${_orthocal_cache[$cal]}" | jq -r '.fast_level_desc // empty' 2>/dev/null)
  else
    fast_desc=$(_orthocal_json_get "fast_level_desc" "${_orthocal_cache[$cal]}")
  fi

  [[ -n "$fast_desc" ]] && echo "$fast_desc"
}

# Returns today's scripture readings (one per line)
# Usage: orthocal_readings [gregorian|julian]
orthocal_readings() {
  local cal
  cal=$(_orthocal_calendar "$1") || return 1
  _orthocal_fetch "$cal" || return 1

  if command -v jq &>/dev/null; then
    printf '%s' "${_orthocal_cache[$cal]}" | jq -r '.readings[]?.display // empty' 2>/dev/null
  else
    echo "(install jq for scripture readings)"
  fi
}

# Full detail card printed to terminal
# Usage: orthocal [gregorian|julian]
orthocal() {
  local cal
  cal=$(_orthocal_calendar "$1") || return 1
  _orthocal_fetch "$cal" || { echo "Failed to fetch Orthodox calendar data." >&2; return 1; }

  local title saints fast_desc readings cal_label

  cal_label="${(C)cal}"

  if command -v jq &>/dev/null; then
    title=$(printf '%s' "${_orthocal_cache[$cal]}" | jq -r '.summary_title // "Unknown"')
    saints=$(printf '%s' "${_orthocal_cache[$cal]}" | jq -r '.saints[]? // empty' 2>/dev/null)
    fast_desc=$(printf '%s' "${_orthocal_cache[$cal]}" | jq -r '.fast_level_desc // "Unknown"')
    readings=$(printf '%s' "${_orthocal_cache[$cal]}" | jq -r '.readings[]?.display // empty' 2>/dev/null)
  else
    title=$(_orthocal_json_get "summary_title" "${_orthocal_cache[$cal]}")
    fast_desc=$(_orthocal_json_get "fast_level_desc" "${_orthocal_cache[$cal]}")
    saints="(install jq for full saint listing)"
    readings="(install jq for readings)"
  fi

  echo "╔══════════════════════════════════════════════╗"
  echo "║  ☦  Orthodox Calendar — Today (${cal_label})"
  echo "╠══════════════════════════════════════════════╣"
  echo "║  Feast: ${title}"
  echo "║  Fast:  ${fast_desc}"
  echo "╠══════════════════════════════════════════════╣"
  if [[ -n "$saints" ]]; then
    echo "║  Saints:"
    echo "$saints" | while IFS= read -r saint; do
      echo "║    • ${saint}"
    done
  fi
  if [[ -n "$readings" ]]; then
    echo "╠══════════════════════════════════════════════╣"
    echo "║  Readings:"
    echo "$readings" | while IFS= read -r reading; do
      echo "║    📖 ${reading}"
    done
  fi
  echo "╚══════════════════════════════════════════════╝"
}
