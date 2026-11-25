#!/usr/bin/env bats
# End to end: source real oh-my-zsh.sh after omz-plus.sh and check what loads.

load helpers

setup_file() {
  # Real OMZ, cloned once per file. The only test that needs the network.
  export OMZ_REAL="$BATS_FILE_TMPDIR/ohmyzsh"
  git clone --quiet --depth 1 https://github.com/ohmyzsh/ohmyzsh "$OMZ_REAL" 2>/dev/null || true
}

setup() {
  [ -f "$OMZ_REAL/oh-my-zsh.sh" ] || skip "needs network to clone oh-my-zsh"
  setup_sandbox
  export ZSH="$OMZ_REAL" ZSH_CUSTOM="$SANDBOX/custom"
}

# Source omz-plus.sh then oh-my-zsh.sh. Args: plugins, zsh_custom, theme, extra.
run_full() {
  zsh -f -c "
    export ZSH='$ZSH' ZSH_CUSTOM='$ZSH_CUSTOM' ZSH_CACHE_DIR='$ZSH_CACHE_DIR'
    export OMZ_PLUS='$OMZ_PLUS'
    ZSH_COMPDUMP='$SANDBOX/zcompdump' ZSH_DISABLE_COMPFIX=true
    zstyle ':omz:update' mode disabled
    plugins=($1); ZSH_THEME='$3'; zsh_custom=($2)
    source \"\$OMZ_PLUS/omz-plus.sh\"
    source \"\$ZSH/oh-my-zsh.sh\"
    $4
  " 2>&1
}

@test "OMZ loads every kind of item from a local custom dir" {
  L="$SANDBOX/local"
  mkdir -p "$L/plugins/myplug" "$L/functions" "$L/completions"
  echo 'MYPLUG=1' > "$L/plugins/myplug/myplug.plugin.zsh"
  echo 'MYROOT=1' > "$L/root.zsh"
  echo 'print -r -- myfn-ran' > "$L/functions/myfn"
  echo '#compdef myfn' > "$L/completions/_myfn"
  echo 'MYTHEME=1' > "$L/mytheme.zsh-theme"
  run run_full "myplug" "$L" "mytheme" \
    'print -r -- "p=$MYPLUG r=$MYROOT t=$MYTHEME c=${_comps[myfn]}"; autoload -Uz myfn; myfn'
  [[ "$output" == *"p=1 r=1 t=1 c=_myfn"* ]]
  [[ "$output" == *"myfn-ran"* ]]
  [[ "$output" != *"not found"* ]]
}

@test "OMZ loads git-hosted plugins and themes" {
  make_fixture_repo fake/gplug 'gplug.plugin.zsh=GPLUG=1'
  make_fixture_repo fake/gtheme 'gtheme.zsh-theme=GTHEME=1'
  run run_full "fake/gplug" "" "fake/gtheme" 'print -r -- "p=$GPLUG t=$GTHEME"'
  [[ "$output" == *"p=1 t=1"* ]]
  [[ "$output" != *"not found"* ]]
}

@test "blocked remote shadow leaves the stock OMZ plugin loaded" {
  make_fixture_repo fake/col 'plugins/git/git.plugin.zsh=SHADOWED=1'
  run run_full "git" "fake/col" "" 'print -r -- "s=${SHADOWED:-no} gst=${aliases[gst]}"'
  [[ "$output" == *"s=no gst=git status"* ]]
}
