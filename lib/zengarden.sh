# shellcheck shell=bash
# lib/zengarden.sh — tmux-zengarden source resolution + deployment, oh-my-posh theme
# (sourced by setup.sh)

ZENGARDEN_REPO="https://github.com/roundzero-ai/rz-tmux-zengarden.git"

# Decide where tmux-zengarden comes from and make sure it's current.
# Normal mode: GitHub clone in .cache/, updated every run.
# --local mode: the checkout beside this one, as it is (for testing
# unpushed changes end-to-end before they reach GitHub main).
resolve_zengarden() {
    if [[ "$LOCAL_MODE" == true ]]; then
        ZENGARDEN_DIR="$(cd "$SCRIPT_DIR/.." && pwd)/rz-tmux-zengarden"
        [[ -f "$ZENGARDEN_DIR/tmux.conf" ]] || die "--local: no checkout at $ZENGARDEN_DIR
       Clone it beside this one:  git clone $ZENGARDEN_REPO $ZENGARDEN_DIR"
        warn "--local mode: using $ZENGARDEN_DIR as it is (may differ from GitHub main)."
        return 0
    fi

    ZENGARDEN_DIR="$SCRIPT_DIR/.cache/tmux-zengarden"
    if [[ "$DRY_RUN" == true ]]; then
        would "update the tmux-zengarden copy in .cache"
        [[ -f "$ZENGARDEN_DIR/tmux.conf" ]] || ZENGARDEN_DIR=""
        return 0
    fi
    if [[ ! -d "$ZENGARDEN_DIR/.git" ]]; then
        info "Cloning tmux-zengarden..."
        mkdir -p "$(dirname "$ZENGARDEN_DIR")"
        git clone -q "$ZENGARDEN_REPO" "$ZENGARDEN_DIR"
    else
        info "Updating tmux-zengarden..."
        # A cache, never edited by hand: it simply becomes what main is
        git -C "$ZENGARDEN_DIR" remote set-url origin "$ZENGARDEN_REPO"
        git -C "$ZENGARDEN_DIR" fetch -q origin main
        git -C "$ZENGARDEN_DIR" reset -q --hard origin/main
    fi
}

deploy_zengarden() {
    if [[ "$DRY_RUN" == true ]]; then
        would "run tmux-zengarden's deploy.sh --reload (~/.tmux.conf, ~/.tmux/scripts/, the running tmux)"
        return 0
    fi
    info "Deploying tmux ZenGarden config..."
    bash "$ZENGARDEN_DIR/deploy.sh" --reload
}

# oh-my-posh theme (lives in this repo: config/oh-my-posh.json)
deploy_posh_theme() {
    OMP_CONFIG="$HOME/.config/oh-my-posh/zengarden.json"
    deploy_file "$SCRIPT_DIR/config/oh-my-posh.json" "$OMP_CONFIG" "oh-my-posh theme"
}

# What this machine runs, for `sync-fleet.sh --check`
write_version() {
    [[ "$DRY_RUN" == true ]] && return 0
    local dir version=''
    for dir in "$SCRIPT_DIR" "$ZENGARDEN_DIR"; do
        version+="$(git -C "$dir" rev-parse --short=7 HEAD 2>/dev/null || echo unknown)"
        [[ -z "$(git -C "$dir" status --porcelain 2>/dev/null)" ]] || version+="+changes"
        version+=' '
    done
    echo "${version% }" > "$HOME/.config/zening/version"
}
