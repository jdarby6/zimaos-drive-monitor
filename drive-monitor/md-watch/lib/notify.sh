# notify <priority> <title> <message> [tags]
# Sends an ntfy push to $NTFY_URL/$NTFY_TOPIC (optional $NTFY_TOKEN access token).
# Returns non-zero on failure so callers can retry later.
notify() {
  local prio="$1" title="$2" msg="$3" tags="${4:-}"
  if [ "${NOTIFY_FAIL:-0}" = 1 ]; then return 1; fi
  if [ "${DRY_RUN:-0}" = 1 ]; then
    mkdir -p "$STATE_DIR"
    printf 'NOTIFY|%s|%s|%s\n' "$prio" "$title" "$msg" >> "$STATE_DIR/notify.log"
    return 0
  fi
  if [ -z "${NTFY_TOPIC:-}" ]; then
    echo "notify: NTFY_TOPIC is not set" >&2
    return 2
  fi
  curl -fsS --max-time 15 -o /dev/null \
    -H "Priority: $prio" -H "Title: $title" ${tags:+-H "Tags: $tags"} \
    ${NTFY_TOKEN:+-H "Authorization: Bearer $NTFY_TOKEN"} \
    --data-binary "$msg" "${NTFY_URL:-https://ntfy.sh}/$NTFY_TOPIC"
}
