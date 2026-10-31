# Sourced by every zsh, interactive or not (Rex panes, `zsh -c`, scripts).

# claude-code: nixpkgs wrapper defaults to CLAUDE_CODE_CERT_STORE=system, which
# fails TLS verification on macOS (UNABLE_TO_GET_ISSUER_CERT_LOCALLY)
[[ $OSTYPE == darwin* ]] && export CLAUDE_CODE_CERT_STORE="bundled,system"

# Local-only environment, not committed (keychain-backed secrets, per-machine bits)
[ -f "$HOME/.zshenv.local" ] && . "$HOME/.zshenv.local"
