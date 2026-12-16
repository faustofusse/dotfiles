# Report the working directory to the terminal (OSC 7) on every cd, so
# Rex/Ghostty/kitty know where the shell is (Rex: terminal.pwd_changed).
_osc7_report_pwd() {
  emulate -L zsh
  setopt extendedglob
  local url="file://${HOST}${PWD//(#m)[^A-Za-z0-9\/._~-]/%${(l:2::0:)$(([##16]#MATCH))}}"
  printf '\e]7;%s\e\\' "$url"
}
autoload -Uz add-zsh-hook
add-zsh-hook chpwd _osc7_report_pwd
_osc7_report_pwd
