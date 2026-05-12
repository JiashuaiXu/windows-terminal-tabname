# Windows Terminal title handling for local prompts and ssh sessions.
__wt_set_title() {
  if [ -w /dev/tty ]; then
    printf '\033]0;%s\007\033]2;%s\007' "$1" "$1" > /dev/tty
  elif [ -t 1 ]; then
    printf '\033]0;%s\007\033]2;%s\007' "$1" "$1"
  fi
}

__wt_local_title() {
  __wt_set_title "${USER}@${HOSTNAME}: ${PWD/#$HOME/~}"
}

__ssh_title_target() {
  while [ "$#" -gt 0 ]; do
    case "$1" in
      --)
        shift
        [ "$#" -gt 0 ] && printf '%s\n' "$1"
        return
        ;;
      -[46AaCfGgKkMNnqsTtVvXxYy])
        shift
        ;;
      -[bcDEeFIiJLlmOopQRSWw])
        shift 2
        ;;
      -[bcDEeFIiJLlmOopQRSWw]*)
        shift
        ;;
      -*)
        shift
        ;;
      *)
        printf '%s\n' "$1"
        return
        ;;
    esac
  done
}

ssh() {
  local target title title_pid rc

  if [[ $- != *i* ]] || { ! [ -t 1 ] && ! [ -w /dev/tty ]; }; then
    command ssh "$@"
    return
  fi

  target="$(__ssh_title_target "$@")"
  if [ -n "$target" ]; then
    title="ssh ${target}"
  else
    title="ssh"
  fi

  __wt_set_title "$title"
  (
    trap 'exit 0' INT TERM
    while :; do
      __wt_set_title "$title"
      sleep 2 || exit
    done
  ) &
  title_pid=$!

  command ssh "$@"
  rc=$?
  kill "$title_pid" 2>/dev/null
  wait "$title_pid" 2>/dev/null
  __wt_local_title
  return "$rc"
}

__wt_prompt_command() {
  local rc=$?
  __wt_local_title
  return "$rc"
}

case "${PROMPT_COMMAND:-}" in
  *__wt_prompt_command*) ;;
  "") PROMPT_COMMAND="__wt_prompt_command" ;;
  *) PROMPT_COMMAND="__wt_prompt_command; ${PROMPT_COMMAND}" ;;
esac
