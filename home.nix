{
  pkgs,
  lib,
  host,
  ...
}: {
  home.stateVersion = "26.05";

  home.sessionPath = [
    "$HOME/.local/bin"
  ];

  home.sessionVariables = {
    EDITOR = "nvim";
    VISUAL = "nvim";
    PI_FFF_MODE = "override";
    # TLC for the pi statechart skill; skips its mise-based install.
    TLA2TOOLS = "${pkgs.tlaplus}/share/java/tla2tools.jar";
  };

  home.file.".hushlogin".text = "";

  # Ensure home-manager-managed configs land under
  # ~/.config rather than dotfiles in $HOME.
  xdg.enable = true;

  # Herdr is installed through Homebrew in modules/darwin.nix. Home Manager
  # owns its configuration without installing a second copy from nixpkgs.
  programs.herdr = {
    enable = true;
    package = null;
    settings = {
      onboarding = false;

      terminal.new_cwd = "follow";

      ui = {
        show_agent_labels_on_pane_borders = true;
        toast.delivery = "herdr";
      };

      keys = {
        # Herdr keymap: direct Vim-style movement plus prefixed actions.
        prefix = "ctrl+a";

        open_worktree = "prefix+f";
        remove_worktree = "prefix+d";

        focus_pane_left = "ctrl+h";
        focus_pane_down = "ctrl+j";
        focus_pane_up = "ctrl+k";
        focus_pane_right = "ctrl+l";

        previous_workspace = "prefix+h";
        next_workspace = "prefix+l";
        previous_agent = "prefix+k";
        next_agent = "prefix+j";

        switch_workspace = "prefix+shift+1..9";
        focus_agent = "prefix+alt+1..9";

        command = [
          {
            key = "cmd+r";
            type = "plugin_action";
            command = "persiyanov.reviewr.toggle";
          }
        ];
      };

      experimental = {
        pane_history = false;
        kitty_graphics = true;
      };
    };
  };

  # reviewr keeps its own config; herdr's settings never reach it. Stop it from
  # auto-opening on every new worktree and rely on the cmd+r toggle above.
  xdg.configFile."herdr/plugins/config/persiyanov.reviewr/config.toml".source =
    (pkgs.formats.toml { }).generate "reviewr-config.toml" {
      auto_open = false;
    };

  # Rex reads keybindings from ~/.config/rex/init.lua. Run `rex config reload`
  # after switching for a running Rex server to pick up changes.
  xdg.configFile."rex/init.lua".text = ''
    rex.bind("shift+cmd+l", "session.next")
    rex.bind("shift+cmd+h", "session.previous")
    rex.bind("shift+cmd+j", "client.tab.next")
    rex.bind("shift+cmd+k", "client.tab.previous")

    -- cmd+r enters resize mode; h/j/k/l resize, escape or enter leaves.
    rex.mode("resize", { exclusive = true })
    rex.bind("cmd+r", "client.mode.enter", { name = "resize" })
    rex.bind("resize/h", "pane.resize", { direction = "left" })
    rex.bind("resize/j", "pane.resize", { direction = "down" })
    rex.bind("resize/k", "pane.resize", { direction = "up" })
    rex.bind("resize/l", "pane.resize", { direction = "right" })
    rex.bind("resize/escape", "client.mode.exit")
    rex.bind("resize/enter", "client.mode.exit")
  '';

  home.activation.setCodexVimMode = lib.hm.dag.entryAfter ["writeBoundary"] ''
    config="$HOME/.codex/config.toml"
    mkdir -p "$(dirname "$config")"

    if [ ! -f "$config" ]; then
      printf '[tui]\nvim_mode_default = true\n' > "$config"
    elif grep -q '^[[:space:]]*vim_mode_default[[:space:]]*=' "$config"; then
      ${pkgs.perl}/bin/perl -0pi -e 's/^[ \t]*vim_mode_default[ \t]*=.*$/vim_mode_default = true/m' "$config"
    elif grep -q '^[[:space:]]*\[tui\][[:space:]]*$' "$config"; then
      ${pkgs.perl}/bin/perl -0pi -e 's/^(\[tui\][^\n]*\n)/$1vim_mode_default = true\n/m' "$config"
    else
      printf '\n[tui]\nvim_mode_default = true\n' >> "$config"
    fi
  '';

  programs.home-manager.enable = true;

  programs.git = {
    enable = true;
    lfs.enable = true;
    settings = {
      init.defaultBranch = "main";
      pull.rebase = false;
      push.autoSetupRemote = true;
      # HTTPS GitHub auth through the signed-in gh CLI only. The empty entry drops
      # Apple's system osxkeychain helper, which can hang on a keychain prompt.
      credential."https://github.com".helper = [ "" "!${pkgs.gh}/bin/gh auth git-credential" ];
      # Hosts can override this (see hosts/work.nix).
      user = lib.mkDefault {
        name = "SlothfulDreams";
        email = "85036693+SlothfulDreams@users.noreply.github.com";
      };
    };
  };

  programs.zsh = {
    enable = true;
    enableCompletion = true;

    autosuggestion.enable = true;
    syntaxHighlighting.enable = true;

    oh-my-zsh = {
      enable = true;
      theme = "robbyrussell";
      plugins = ["git" "colored-man-pages" "copypath" "copyfile"];
    };

    shellAliases = {
      nup = "nix flake update --flake $HOME/.config/nix && drs";
    };

    initContent = ''
      eval "$(${pkgs.fnm}/bin/fnm env --use-on-cd --shell zsh)"

      # Local secrets (API keys etc.): one KEY=value per line in
      # $ZDOTDIR/secrets.env. The file is never managed by Nix or committed.
      # Lines are exported literally, never evaluated.
      _load_secrets() {
        local line
        [[ -r $ZDOTDIR/secrets.env ]] || return 0
        while IFS= read -r line; do
          [[ -z $line || $line == \#* ]] && continue
          export "$line"
        done < $ZDOTDIR/secrets.env
      }
      _load_secrets

      # Edit secrets.env (created owner-only on first use), then export it.
      secrets() {
        (umask 077 && touch $ZDOTDIR/secrets.env) || return
        ''${=EDITOR} $ZDOTDIR/secrets.env && _load_secrets
      }

      drs() {
        sudo -v || return
        (
          while sudo -n true 2>/dev/null; do
            sleep 50
          done
        ) &
        local sudo_keepalive_pid=$!

        local flake="$HOME/.config/nix#${host}" rc
        if [[ -n $SSH_CONNECTION ]]; then
          # Over SSH, run the switch detached from this session and follow its
          # log. Activation can restart tailscaled, which ends a Tailscale SSH
          # session and would otherwise kill the switch half-way through.
          local log=$HOME/.cache/drs.log
          mkdir -p ''${log:h} && : >"$log"
          sudo nohup darwin-rebuild switch --flake "$flake" </dev/null >"$log" 2>&1 &
          local switch_pid=$!
          tail -f "$log" &!
          local tail_pid=$!
          wait "$switch_pid"
          rc=$?
          kill "$tail_pid" 2>/dev/null
        else
          sudo darwin-rebuild switch --flake "$flake"
          rc=$?
        fi

        kill "$sudo_keepalive_pid" 2>/dev/null
        wait "$sudo_keepalive_pid" 2>/dev/null
        return "$rc"
      }

      # Rex puts its CLI at the front of PATH, but nix-darwin resets PATH on
      # shell start. Restore it so `rex` matches the running server.
      if [ -n "$REX_BIN_DIR" ]; then
        export PATH="$REX_BIN_DIR:$PATH"
      fi
    '';
  };

  programs.eza = {
    enable = true;
    enableZshIntegration = true;
    icons = "auto";
    git = true;
    extraOptions = ["--group-directories-first"];
  };

  programs.fzf = {
    enable = true;
    enableZshIntegration = true;
  };

  programs.direnv = {
    enable = true;
    enableZshIntegration = true;
    nix-direnv.enable = true;
  };

  # Sets JAVA_HOME. Projects needing another JDK pin it in their own flake.
  programs.java = {
    enable = true;
    package = pkgs.temurin-bin-25;
  };

  programs.zoxide = {
    enable = true;
    enableZshIntegration = true;
    options = ["--cmd cd"];
  };
}
