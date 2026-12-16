if [[ $(uname) == "Darwin" ]]; then
    source ~/.config/zsh/macos.zsh
else
    source ~/.config/zsh/linux.zsh
fi

source ~/.config/zsh/theme.zsh
source ~/.config/zsh/history.zsh
source ~/.config/zsh/options.zsh
source ~/.config/zsh/keymaps.zsh
source ~/.config/zsh/aliases.zsh
source ~/.config/zsh/exa-key.sh
source ~/.config/zsh/gh.zsh
source ~/.config/zsh/osc7.zsh

# Turso
export PATH="$PATH:/Users/fausto/.turso"
