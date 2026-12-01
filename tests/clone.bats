#!/usr/bin/env bats
# Cloning repo specs: URL forms, dedupe, and failure handling.

load helpers

setup() { setup_sandbox; }

@test ".git URL suffix is stripped from all names" {
  run run_omz "https://github.com/mattmc3/zsh_custom.git" "" "" 'print -r -- "plugins=$plugins"'
  [ -d "$ZSH_CUSTOM/repos/zsh_custom/.git" ]
  [ -L "$ZSH_CUSTOM/plugins/zsh_custom" ]
  [[ "$output" == *"plugins=git zsh_custom"* ]]
}

@test "duplicate specs resolving to the same repo clone once" {
  run run_omz "mattmc3/zsh_custom https://github.com/mattmc3/zsh_custom"
  [ "$(grep -c 'Cloning' <<< "$output")" = "1" ]
  [ -d "$ZSH_CUSTOM/repos/zsh_custom/.git" ]
}

@test "switching a spec to a fork with the same name clones the fork" {
  make_fixture_repo foo/bar 'bar.plugin.zsh=# upstream'
  make_fixture_repo baz/bar 'bar.plugin.zsh=# fork'
  run run_omz "foo/bar"
  [ "$(cat "$ZSH_CUSTOM/repos/bar/bar.plugin.zsh")" = "# upstream" ]
  run run_omz "baz/bar"
  [ "$(git -C "$ZSH_CUSTOM/repos/bar" config --get remote.origin.url)" = "https://github.com/baz/bar" ]
  [ "$(cat "$ZSH_CUSTOM/repos/bar/bar.plugin.zsh")" = "# fork" ]
}

@test "a clone that matches its spec is not cloned again" {
  make_fixture_repo foo/bar 'bar.plugin.zsh=# upstream'
  run run_omz "foo/bar"
  rm -f "$ZSH_CACHE_DIR/omz-plus/prior.zsh"
  # Same repo, spelled as a full URL with .git.
  run run_omz "https://github.com/foo/bar.git"
  [ "$status" -eq 0 ]
  [[ "$output" != *"Cloning"* ]]
}

@test "failed clone skips the cache so the next start retries" {
  run run_omz "mattmc3/no-such-repo-omz-plus-test"
  [ ! -f "$ZSH_CACHE_DIR/omz-plus/prior.zsh" ]
}

@test "completion-only plugin repo links without an init file" {
  make_fixture_repo fake/conly '_conly=#compdef conly'
  run run_omz "fake/conly"
  [[ "$output" != *"No init file"* ]]
  [ -L "$ZSH_CUSTOM/plugins/conly" ]
  [ -f "$ZSH_CUSTOM/plugins/conly/_conly" ]
}

@test "theme repo links its theme and ZSH_THEME gets the bare name" {
  make_fixture_repo fake/gtheme 'gtheme.zsh-theme=PROMPT=x'
  run run_omz "" "" "fake/gtheme" 'print -r -- "theme=$ZSH_THEME"'
  [ "$(readlink "$ZSH_CUSTOM/themes/gtheme.zsh-theme")" = "$ZSH_CUSTOM/repos/gtheme/gtheme.zsh-theme" ]
  [[ "$output" == *"theme=gtheme"* ]]
}

@test "theme repo without a .zsh-theme falls back to another init file" {
  make_fixture_repo fake/pure 'pure.zsh=PROMPT=x'
  run_omz "" "" "fake/pure" > /dev/null
  [ "$(readlink "$ZSH_CUSTOM/repos/pure/pure.zsh-theme")" = "$ZSH_CUSTOM/repos/pure/pure.zsh" ]
  [ -e "$ZSH_CUSTOM/themes/pure.zsh-theme" ]
}

@test "plugin repo without <name>.plugin.zsh falls back to another init file" {
  make_fixture_repo fake/zsh-foo 'foo.plugin.zsh=FOO=1'
  run_omz "fake/zsh-foo" > /dev/null
  [ "$(readlink "$ZSH_CUSTOM/plugins/zsh-foo/zsh-foo.plugin.zsh")" = "$ZSH_CUSTOM/repos/zsh-foo/foo.plugin.zsh" ]
}

@test "clones never prompt for credentials" {
  # Fake git on PATH records the prompt setting, then runs real git
  mkdir -p "$SANDBOX/bin"
  printf '#!/bin/sh\necho "prompt=${GIT_TERMINAL_PROMPT-unset}" >> "%s"\nexec %s "$@"\n' \
    "$SANDBOX/git.log" "$(command -v git)" > "$SANDBOX/bin/git"
  chmod +x "$SANDBOX/bin/git"
  env -u GIT_TERMINAL_PROMPT PATH="$SANDBOX/bin:$PATH" zsh -f -c "
    export ZSH='$ZSH' ZSH_CUSTOM='$ZSH_CUSTOM' ZSH_CACHE_DIR='$ZSH_CACHE_DIR'
    plugins=(mattmc3/zsh_custom@$PIN_SHA); ZSH_THEME=''; zsh_custom=()
    source '$OMZ_PLUS/omz-plus.sh'
  " > /dev/null 2>&1
  [ -s "$SANDBOX/git.log" ]
  [ -z "$(grep -v 'prompt=0' "$SANDBOX/git.log")" ]
}

@test "concurrent first starts don't race on the same clone" {
  # Slow git clone widens the race window
  mkdir -p "$SANDBOX/bin"
  printf '#!/bin/sh\n[ "$1" = clone ] && sleep 1\nexec %s "$@"\n' "$(command -v git)" > "$SANDBOX/bin/git"
  chmod +x "$SANDBOX/bin/git"
  PATH="$SANDBOX/bin:$PATH" run_omz "mattmc3/zsh_custom" > "$SANDBOX/a.log" &
  PATH="$SANDBOX/bin:$PATH" run_omz "mattmc3/zsh_custom" > "$SANDBOX/b.log"
  wait
  [ -z "$(grep -E 'fatal|No init file' "$SANDBOX/a.log" "$SANDBOX/b.log")" ]
  [ -L "$ZSH_CUSTOM/plugins/zsh_custom" ]
}

# Fake git that logs GIT_SSH_COMMAND per call; ssh specs map to fixtures.
spy_ssh() {
  mkdir -p "$SANDBOX/bin"
  printf '#!/bin/sh\necho "ssh=${GIT_SSH_COMMAND-unset}" >> "%s"\nexec %s "$@"\n' \
    "$SANDBOX/git.log" "$(command -v git)" > "$SANDBOX/bin/git"
  chmod +x "$SANDBOX/bin/git"
  export PATH="$SANDBOX/bin:$PATH" GIT_CONFIG_COUNT=3
  export GIT_CONFIG_KEY_2="url.file://$REMOTE/.insteadOf" GIT_CONFIG_VALUE_2="git@github.com:"
}

@test "ssh clones run ssh in batch mode so they can't prompt" {
  spy_ssh
  run_omz "git@github.com:mattmc3/zsh_custom" > /dev/null
  [ -L "$ZSH_CUSTOM/plugins/zsh_custom" ]
  grep -q '^ssh=ssh -o BatchMode=yes$' "$SANDBOX/git.log"
}

@test "ssh batch mode leaves a user's ssh command alone" {
  spy_ssh
  GIT_SSH_COMMAND=myssh run_omz "git@github.com:mattmc3/zsh_custom" > /dev/null
  [ -z "$(grep -v '^ssh=myssh$' "$SANDBOX/git.log")" ]
  rm -rf "$ZSH_CUSTOM" "$ZSH_CACHE_DIR" "$SANDBOX/git.log"
  export GIT_CONFIG_COUNT=4 GIT_CONFIG_KEY_3=core.sshCommand GIT_CONFIG_VALUE_3=myssh
  run_omz "git@github.com:mattmc3/zsh_custom" > /dev/null
  [ -z "$(grep -v '^ssh=unset$' "$SANDBOX/git.log")" ]
}
