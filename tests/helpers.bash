# Shared helpers for OMZ Plus! bats tests.
# GitHub URLs are rewritten to local fixture repos, so tests run offline.

setup_sandbox() {
  SANDBOX="$BATS_TEST_TMPDIR/sandbox"
  export ZSH="$SANDBOX/oh-my-zsh"
  export ZSH_CUSTOM="$ZSH/custom"
  export ZSH_CACHE_DIR="$SANDBOX/cache"
  export OMZ_PLUS="${OMZ_PLUS:-$BATS_TEST_DIRNAME/..}"
  # Fail fast on bad clones: no terminal prompts, no askpass GUI, and an
  # empty credential.helper clears any configured helper (eg: osxkeychain).
  export GIT_TERMINAL_PROMPT=0 GIT_ASKPASS=echo SSH_ASKPASS=echo
  export GIT_CONFIG_COUNT=2 GIT_CONFIG_KEY_0=credential.helper GIT_CONFIG_VALUE_0=
  REMOTE="$SANDBOX/remote"
  export GIT_CONFIG_KEY_1="url.file://$REMOTE/.insteadOf" GIT_CONFIG_VALUE_1="https://github.com/"
  mkdir -p "$SANDBOX"
  make_fixture_repo mattmc3/zsh_custom
}

# Commit files into a local repo served as github.com/<owner/name>.
# Args: owner/name, then path=content pairs.
make_fixture_repo() {
  local r="$REMOTE/$1" pair; shift
  git init -q -b main "$r"
  # GitHub serves both repo and repo.git; local file:// URLs don't
  ln -s "${r##*/}" "$r.git"
  for pair in "$@"; do
    mkdir -p "$(dirname "$r/${pair%%=*}")"
    printf '%s\n' "${pair#*=}" > "$r/${pair%%=*}"
  done
  # default contents work as both a plugin and a custom dir
  if [ $# -eq 0 ]; then
    mkdir -p "$r/plugins/utility"
    echo '# zc' > "$r/${r##*/}.plugin.zsh"
    echo '# utility' > "$r/plugins/utility/utility.plugin.zsh"
  fi
  # --force so a global gitignore can't drop fixture files
  git -C "$r" add -A --force
  git -C "$r" -c user.email=t@t -c user.name=t commit -qm one
  # a second commit so a pin to the first is not HEAD
  PIN_SHA=$(git -C "$r" rev-parse HEAD) PIN_SHORT=${PIN_SHA:0:7}
  git -C "$r" -c user.email=t@t -c user.name=t commit -qm two --allow-empty
}

# Source omz-plus.sh in a fresh zsh with the given config, then run any
# extra zsh code. Args: plugins, zsh_custom, ZSH_THEME, extra zsh code,
# pre-source zsh code (eg: zstyle config).
run_omz() {
  local plugins_spec="${1:-}" custom_spec="${2:-}" theme="${3:-}" extra="${4:-}" pre="${5:-}"
  zsh -f -c "
    export ZSH='$ZSH' ZSH_CUSTOM='$ZSH_CUSTOM' ZSH_CACHE_DIR='$ZSH_CACHE_DIR'
    export OMZ_PLUS='$OMZ_PLUS' GIT_TERMINAL_PROMPT=0
    plugins=(git $plugins_spec)
    ZSH_THEME='$theme'
    zsh_custom=($custom_spec)
    $pre
    source \"\$OMZ_PLUS/omz-plus.sh\"
    $extra
  " 2>&1
}

# Make a committed sandbox copy of omz-plus so omz_plus_update's self-pull
# never touches the real working repo.
make_omz_copy() {
  git clone --quiet "$OMZ_PLUS" "$SANDBOX/omz-src"
  cp "$OMZ_PLUS/omz-plus.sh" "$SANDBOX/omz-src/omz-plus.sh"
  git -C "$SANDBOX/omz-src" add -A
  git -C "$SANDBOX/omz-src" -c user.email=t@t -c user.name=t commit -qm wip --allow-empty
}
