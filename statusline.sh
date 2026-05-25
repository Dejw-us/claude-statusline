#!/usr/bin/env bash
# Claude Code statusline script
# Receives JSON via stdin from Claude Code

input=$(cat)

# Extract values from JSON
model_display=$(echo "$input" | jq -r '.model.display_name // "Claude"')
used_pct=$(echo "$input" | jq -r '.context_window.used_percentage // empty')
remaining_pct=$(echo "$input" | jq -r '.context_window.remaining_percentage // empty')
window_size=$(echo "$input" | jq -r '.context_window.context_window_size // 0')
input_tokens=$(echo "$input" | jq -r '.context_window.current_usage.input_tokens // 0')
cache_read=$(echo "$input" | jq -r '.context_window.current_usage.cache_read_input_tokens // 0')
cache_create=$(echo "$input" | jq -r '.context_window.current_usage.cache_creation_input_tokens // 0')
five_hour_pct=$(echo "$input" | jq -r '.rate_limits.five_hour.used_percentage // empty')
five_hour_resets_at=$(echo "$input" | jq -r '.rate_limits.five_hour.resets_at // empty')
seven_day_pct=$(echo "$input" | jq -r '.rate_limits.seven_day.used_percentage // empty')

# Shorten model display name: strip "Claude " prefix and keep the rest
short_model=$(echo "$model_display" | sed 's/^Claude //')

# Build progress bar (10 chars wide, based on used percentage)
build_bar() {
  local pct="${1:-0}"
  local filled=$(( (pct * 10 + 50) / 100 ))
  local empty=$(( 10 - filled ))
  local bar=""
  local i
  for (( i=0; i<filled; i++ )); do bar="${bar}█"; done
  for (( i=0; i<empty; i++ )); do  bar="${bar}░"; done
  echo "$bar"
}

# Format a token count as K (thousands) with no decimal
fmt_k() {
  local n="${1:-0}"
  if [ "$n" -ge 1000 ] 2>/dev/null; then
    echo "$(( n / 1000 ))K"
  else
    echo "${n}"
  fi
}

# Calculate tokens used (input context is the best proxy for total used)
tokens_used=$(( input_tokens + cache_read + cache_create ))

# Tokens remaining
if [ -n "$used_pct" ] && [ "$window_size" -gt 0 ] 2>/dev/null; then
  tokens_remaining=$(( window_size - tokens_used ))
  [ "$tokens_remaining" -lt 0 ] && tokens_remaining=0
  pct_display="${used_pct%.*}"
  bar=$(build_bar "$pct_display")
  remaining_fmt=$(fmt_k "$tokens_remaining")
  total_fmt=$(fmt_k "$window_size")
  left_side=$(printf "%s [%s] %s%% %s/%s" \
    "$short_model" "$bar" "$pct_display" "$remaining_fmt" "$total_fmt")
else
  # No context data yet — show placeholder bar
  bar=$(build_bar 0)
  total_fmt=$(fmt_k "$window_size")
  [ "$total_fmt" = "0" ] && total_fmt="?"
  left_side=$(printf "%s [%s] --%% --/%s" "$short_model" "$bar" "$total_fmt")
fi

# Format a future Unix epoch as "in Xh Ymin" (or "in Ymin" / "in Xh")
fmt_resets_in() {
  local epoch="${1:-}"
  [ -z "$epoch" ] && return
  local now
  now=$(date +%s)
  local diff=$(( epoch - now ))
  [ "$diff" -le 0 ] && return
  local h=$(( diff / 3600 ))
  local m=$(( (diff % 3600) / 60 ))
  if [ "$h" -gt 0 ] && [ "$m" -gt 0 ]; then
    echo "in ${h}h ${m}min"
  elif [ "$h" -gt 0 ]; then
    echo "in ${h}h"
  else
    echo "in ${m}min"
  fi
}

# Build session limits section (right of |)
rate_parts=""
if [ -n "$five_hour_pct" ]; then
  five_str="5h:$(printf '%.0f' "$five_hour_pct")%"
  reset_str=$(fmt_resets_in "$five_hour_resets_at")
  [ -n "$reset_str" ] && five_str="${five_str} (${reset_str})"
  rate_parts="${rate_parts}${five_str}"
fi
if [ -n "$seven_day_pct" ]; then
  [ -n "$rate_parts" ] && rate_parts="${rate_parts} "
  rate_parts="${rate_parts}7d:$(printf '%.0f' "$seven_day_pct")%"
fi

if [ -n "$rate_parts" ]; then
  printf "%s | %s" "$left_side" "$rate_parts"
else
  printf "%s" "$left_side"
fi
