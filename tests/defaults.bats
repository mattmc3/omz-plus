#!/usr/bin/env bats
# Default ZSH and ZSH_CACHE_DIR when the user sets neither.

load helpers

setup() { setup_sandbox; }

# Source omz-plus.sh with only the given env, then print the defaults.
run_defaults() {
  env -u ZSH -u ZSH_CUSTOM -u ZSH_CACHE_DIR -u XDG_CACHE_HOME -u ZDOTDIR \
    HOME="$SANDBOX/home" "$@" zsh -f -c '
      plugins=(git); ZSH_THEME=""; zsh_custom=()
      source "$OMZ_PLUS/omz-plus.sh"
      print -r -- "zsh=$ZSH cache=$ZSH_CACHE_DIR"
    ' 2>&1
}

@test "ZSH defaults to ~/.oh-my-zsh and cache to \$ZSH/cache" {
  run run_defaults
  [[ "$output" == *"zsh=$SANDBOX/home/.oh-my-zsh cache=$SANDBOX/home/.oh-my-zsh/cache"* ]]
}

@test "ZSH defaults under ZDOTDIR when it is set" {
  run run_defaults ZDOTDIR="$SANDBOX/zdot"
  [[ "$output" == *"zsh=$SANDBOX/zdot/ohmyzsh "* ]]
}

@test "XDG_CACHE_HOME moves the cache dir" {
  run run_defaults XDG_CACHE_HOME="$SANDBOX/xdg"
  [[ "$output" == *"cache=$SANDBOX/xdg/oh-my-zsh"* ]]
  [ -f "$SANDBOX/xdg/oh-my-zsh/omz-plus/prior.zsh" ]
}
