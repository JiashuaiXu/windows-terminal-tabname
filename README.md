# Windows Terminal Preview title from WSL ssh

This repository documents the working setup for changing the Windows Terminal
Preview window/tab title when starting SSH from WSL.

The tested workflow is:

```bash
ssh nixos
```

During the SSH session, the Windows Terminal title becomes:

```text
ssh nixos
```

After SSH exits, the title is restored to a local WSL title such as:

```text
jesse@HOSTNAME: ~/current/path
```

## Why this works

Windows Terminal supports terminal title escape sequences, usually called OSC
sequences:

```bash
printf '\e]0;manual-title-test\a'
```

From WSL, that sequence is forwarded to Windows Terminal. If Windows Terminal
allows application-controlled titles, the tab title changes. If the setting
`showTerminalTitleInTitlebar` is enabled, the window title bar also follows the
active tab title.

If the command above does not change the title, the problem is not the SSH
wrapper. Fix Windows Terminal Preview settings first.

## Files changed on the machine

### WSL bash config

File:

```text
/home/jesse/.bashrc
```

The SSH title logic was added near the end of the file, after Starship
initialization. Keeping it after Starship matters because prompt tools can set
their own title hooks.

Reference copy:

```text
bashrc-snippet.sh
```

### Windows Terminal Preview settings

File:

```text
/mnt/c/Users/Jesse/AppData/Local/Packages/Microsoft.WindowsTerminalPreview_8wekyb3d8bbwe/LocalState/settings.json
```

Global settings added:

```json
"showTabsInTitlebar": false,
"showTerminalTitleInTitlebar": true
```

WSL profile setting added to the `Ubuntu-24.04` profile whose GUID is
`{0c0f2c92-0ab5-5c60-ab4f-27f5028378d0}`:

```json
"suppressApplicationTitle": false
```

After editing this file, fully close all Windows Terminal Preview windows and
open a new Preview window.

## Bash snippet

Add this near the end of `~/.bashrc`, after prompt initialization such as
Starship:

```bash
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
```

## Verification

After restoring the config, run:

```bash
source ~/.bashrc
type ssh
printf '\e]0;manual-title-test\a'; sleep 5
ssh nixos
```

Expected results:

- `type ssh` prints `ssh is a function`.
- `manual-title-test` appears in the Windows Terminal Preview title for five
  seconds.
- `ssh nixos` changes the title to `ssh nixos`.
- Exiting SSH restores the local WSL title.

## Troubleshooting

If `printf '\e]0;manual-title-test\a'` does not change the title:

1. Make sure you are using Windows Terminal Preview, not classic conhost or
   another terminal.
2. Fully close all Windows Terminal Preview windows and reopen them after
   changing `settings.json`.
3. Confirm the active Preview settings file is:

   ```text
   /mnt/c/Users/Jesse/AppData/Local/Packages/Microsoft.WindowsTerminalPreview_8wekyb3d8bbwe/LocalState/settings.json
   ```

4. Confirm the active WSL profile has:

   ```json
   "suppressApplicationTitle": false
   ```

5. If the tab was manually renamed, reset the tab name or open a new tab.
6. If running inside `tmux` or `screen`, OSC sequences can be intercepted. Test
   outside tmux/screen first.

If `printf` works but `ssh nixos` does not:

1. Run `source ~/.bashrc`.
2. Run `type ssh`; it must say `ssh is a function`.
3. Confirm the snippet is after Starship or other prompt initialization.
4. Test the target parser:

   ```bash
   __ssh_title_target nixos
   __ssh_title_target -p 22 jesse@nixos
   __ssh_title_target -J jump nixos
   ```

## Notes

This setup only affects SSH commands started from the WSL bash shell, for
example `ssh nixos`.

It does not affect Windows Terminal's built-in SSH profiles such as
`SSH - nixos`, because those profiles start Windows-side SSH directly and do
not load WSL's `~/.bashrc`.
