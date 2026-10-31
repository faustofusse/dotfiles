#!/bin/sh
# pi-style footer for Claude Code's statusLine. Reads session JSON on stdin.
in=$(cat)

dir=$(printf '%s' "$in" | jq -r '.workspace.current_dir // .cwd' | sed "s|^$HOME|~|")
branch=$(git -C "$(printf '%s' "$in" | jq -r '.workspace.current_dir // .cwd')" branch --show-current 2>/dev/null)

stats=$(printf '%s' "$in" | jq -r '
  def k: if . >= 1000000 then "\((. / 100000 | floor) / 10)M"
         elif . >= 1000 then "\((. / 100 | floor) / 10)k"
         else tostring end;
  .context_window as $c
  | ($c.current_usage // {}) as $u
  | (($u.input_tokens // 0) + ($u.cache_creation_input_tokens // 0) + ($u.cache_read_input_tokens // 0)) as $ctx
  | [
      "↑\($c.total_input_tokens // 0 | k) ↓\($c.total_output_tokens // 0 | k)",
      "ctx \($ctx | k)/\($c.context_window_size // 0 | k) (\($c.used_percentage // 0)%)",
      "$\(.cost.total_cost_usd // 0 | . * 1000 | round / 1000)",
      (if .rate_limits then "5h \(.rate_limits.five_hour.used_percentage)% · 7d \(.rate_limits.seven_day.used_percentage)%" else empty end),
      "\(.model.display_name)\(if .effort.level then " · " + .effort.level else "" end)"
    ] | join(" · ")')

dim=$(printf '\033[2m'); reset=$(printf '\033[0m')
printf '%s%s%s%s\n' "$dim" "$dir" "${branch:+ ($branch)}" "$reset"
printf '%s%s%s\n' "$dim" "$stats" "$reset"
