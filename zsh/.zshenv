# Sourced by every zsh, interactive or not (Rex panes, `zsh -c`, scripts).

# claude-code: nixpkgs wrapper defaults to CLAUDE_CODE_CERT_STORE=system, which
# fails TLS verification on macOS (UNABLE_TO_GET_ISSUER_CERT_LOCALLY)
[[ $OSTYPE == darwin* ]] && export CLAUDE_CODE_CERT_STORE="bundled,system"

# terminal-browser profile by folder: ~/dex and ~/sw each have their own (cookies,
# Google logins); everywhere else uses the default one. Lives here, not in .zshrc,
# because `terminal-browser open --split` starts the browser through Rex with only
# the login environment, in the same folder. A value set by hand is left alone.
# The daemon socket lives in $XDG_RUNTIME_DIR (else ~/.local/state) and ignores
# TERMINAL_BROWSER_APPDATA, so each profile also gets its own runtime dir; otherwise
# whichever folder starts the daemon first wins and the other reuses its profile.
_tb_profile() {
  [[ -n $TERMINAL_BROWSER_APPDATA && $TERMINAL_BROWSER_APPDATA != $_TB_PROFILE_SET ]] && return
  local appdata=
  case $PWD/ in
    $HOME/dex/*) appdata="$HOME/Library/Application Support/tb-dex" ;;
    $HOME/sw/*) appdata="$HOME/Library/Application Support/tb-sw" ;;
  esac
  if [[ -n $appdata ]]; then
    export TERMINAL_BROWSER_APPDATA=$appdata _TB_PROFILE_SET=$appdata
    if [[ -z $XDG_RUNTIME_DIR || $XDG_RUNTIME_DIR == $_TB_RUNTIME_SET ]]; then
      local runtime="$HOME/.local/state/${appdata:t}"
      export XDG_RUNTIME_DIR=$runtime _TB_RUNTIME_SET=$runtime
    fi
  else
    unset TERMINAL_BROWSER_APPDATA _TB_PROFILE_SET
    if [[ -n $_TB_RUNTIME_SET && $XDG_RUNTIME_DIR == $_TB_RUNTIME_SET ]]; then
      unset XDG_RUNTIME_DIR
    fi
    unset _TB_RUNTIME_SET
  fi
}
[[ $OSTYPE == darwin* ]] && { _tb_profile; autoload -Uz add-zsh-hook && add-zsh-hook chpwd _tb_profile; }

# Local-only environment, not committed (keychain-backed secrets, per-machine bits)
[ -f "$HOME/.zshenv.local" ] && . "$HOME/.zshenv.local"
