# Inside ~/dex, run gh as the faustodex account; elsewhere use the active account.
# `gh auth ...` is left alone so login/switch/status manage the stored accounts normally.
gh() {
    if [[ $1 != auth && ( $PWD == $HOME/dex || $PWD == $HOME/dex/* ) ]]; then
        GH_TOKEN=$(command gh auth token -u faustodex) command gh "$@"
    else
        command gh "$@"
    fi
}
