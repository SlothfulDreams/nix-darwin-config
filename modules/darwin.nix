# Shared nix-darwin config applied to every host. Host-specific tweaks live in
# ../hosts/<host>.nix.
{
  pkgs,
  self,
  username,
  ...
}: let
  homeDir = "/Users/${username}";
in {
  # ---- Nixpkgs ------------------------------------------------------------
  nixpkgs.config.allowUnfree = true;

  # ---- Packages ----------------------------------------------------------
  # List packages installed in system profile. To search by name, run:
  # $ nix-env -qaP | grep wget
  environment.systemPackages = [
    # Shell utilities
    pkgs.bat
    pkgs.eza
    pkgs.fd
    pkgs.fastfetch
    pkgs.fzf
    pkgs.ripgrep
    pkgs.tldr
    pkgs.television
    pkgs.tree
    pkgs.uv
    pkgs.pixi
    pkgs.zoxide

    # Version control
    pkgs.git
    pkgs.gh

    # Cloud
    pkgs.awscli2

    # Containers (engine runs in the OrbStack cask below)
    pkgs.docker

    # Media tools
    pkgs.ffmpeg
    pkgs.yt-dlp

    # Editors and terminals
    pkgs.neovim

    # ipynb.nvim prerequisites
    pkgs.imagemagick
    pkgs.pkg-config
    pkgs.tree-sitter

    # Go tooling
    pkgs.air
    pkgs.go
    pkgs.golangci-lint
    pkgs.gopls

    # JavaScript tooling
    pkgs.bun
    pkgs.cocoapods
    pkgs.fnm
    pkgs.nodejs
    pkgs.pnpm
    pkgs.rustup
    pkgs.xcodegen
  ];

  # ---- Homebrew ----------------------------------------------------------
  # Homebrew refuses to load third-party tap formulae/casks until trusted.
  nix-homebrew.trust.formulae = ["anomalyco/tap/blood" "anomalyco/tap/bloodshot" "greptileai/tap/greptile"];
  nix-homebrew.trust.casks = ["ardia-browser/tap/ardia"];

  homebrew = {
    enable = true;
    taps = [
      "anomalyco/tap"
      "greptileai/tap"
      "ardia-browser/tap"
    ];
    brews = [
      "mole"
      "herdr"
      "pi-coding-agent"
      {
        name = "ollama";
        start_service = true;
        restart_service = "changed";
      }
      "anomalyco/tap/blood"
      "anomalyco/tap/bloodshot"
      "greptileai/tap/greptile"
    ];
    casks = [
      "orbstack"
      "ardia-browser/tap/ardia"
      "1password"
      "obsidian"
      "raycast"
      "slack"
      "claude-code@latest"
      "chatgpt"
      "codex"
      "cursor-cli"
      "openlogi"
    ];

    masApps = {};

    # Brew Activation
    onActivation = {
      cleanup = "zap";
      upgrade = true;
      autoUpdate = true;
      # Before its first sudo, brew runs `sudo --reset-timestamp`, wiping the
      # credential `drs` cached, so casks prompt for the password again.
      # Mark the check as already done, for activation only.
      extraEnv.HOMEBREW_SUDO_CHECKED = "1";
    };
  };

  # ---- Fonts -------------------------------------------------------------
  fonts.packages = [
    pkgs.nerd-fonts.jetbrains-mono
  ];

  # ---- Services ----------------------------------------------------------
  services.openssh = {
    enable = true;
    # Keys only, so nobody on the same network can guess the account password.
    # Tailscale SSH doesn't go through sshd and is unaffected.
    extraConfig = ''
      PasswordAuthentication no
      KbdInteractiveAuthentication no
    '';
  };

  # ---- App Configuration -------------------------------------------------
  environment.etc."1password/custom_allowed_browsers".text = ''
    com.ardia.browser
  '';

  system.primaryUser = username;
  users.users.${username}.home = homeDir;

  system.defaults = {
    CustomUserPreferences = {
      "com.raycast.macos" = {
        raycastGlobalHotkey = "Command-49";
        commandAliases = {
          windowManagementToggleFullscreen = "fs";
          windowManagementMaximize = "mx";
          windowManagementLeftHalf = "lh";
          windowManagementRightHalf = "rh";
        };
      };
      "com.apple.symbolichotkeys" = {
        AppleSymbolicHotKeys = {
          "60".enabled = false; # disable ctrl+space input source switching
          "64".enabled = false; # disable cmd+space for Spotlight Search
        };
      };
    };

    # ---- macOS Defaults --------------------------------------------------
    NSGlobalDomain = {
      AppleIconAppearanceTheme = "RegularDark";
      AppleInterfaceStyle = "Dark";
    };
    dock = {
      autohide = true;
      largesize = 128;
      magnification = true;
      persistent-apps = [
        "/Applications/Ardia.app"
        "/Applications/Rex.app"
        "/Applications/Claude.app"
        "/Applications/ChatGPT.app"
      ];
      persistent-others = [];
    };
  };

  # ---- Keyboard ----------------------------------------------------------
  system.keyboard = {
    enableKeyMapping = true;
    remapCapsLockToEscape = true;
  };

  # ---- Sudo --------------------------------------------------------------
  # sudo >= 1.9.14 runs commands in a fresh pty (use_pty), and timestamps are
  # per-tty, so brew's nested `sudo` during activation can't see the credential
  # `drs` cached and prompts again. Keep the rebuild chain on the caller's tty:
  # slothy -> darwin-rebuild (as root) -> `sudo --user=slothy brew bundle`.
  security.sudo.extraConfig = ''
    Defaults!/run/current-system/sw/bin/darwin-rebuild !use_pty
    Defaults:root !use_pty
  '';

  # ---- Shell -------------------------------------------------------------
  programs.zsh.enable = true;

  # ---- Activation --------------------------------------------------------
  # Make macOS apply nix-darwin's user defaults in the current GUI session.
  # Without this, settings may be written but not visible until logout/restart.
  system.activationScripts.postActivation.text = ''
    echo >&2 "activating user defaults..."
    sudo -u ${username} /System/Library/PrivateFrameworks/SystemAdministration.framework/Resources/activateSettings -u

    # Cap system generations at 5 on every switch; the weekly job below
    # frees their store paths.
    ${pkgs.nix}/bin/nix-env --profile /nix/var/nix/profiles/system --delete-generations +5
  '';

  # ---- Garbage Collection ------------------------------------------------
  launchd.daemons.nix-generation-cleanup = {
    script = ''
      set -eu

      keep_generations() {
        profile="$1"
        if [ -e "$profile" ]; then
          ${pkgs.nix}/bin/nix-env --profile "$profile" --delete-generations +5
        fi
      }

      keep_generations /nix/var/nix/profiles/system
      keep_generations /nix/var/nix/profiles/per-user/root/profile
      keep_generations /nix/var/nix/profiles/per-user/${username}/profile
      keep_generations /nix/var/nix/profiles/per-user/${username}/home-manager
      keep_generations ${homeDir}/.local/state/nix/profiles/profile
      keep_generations ${homeDir}/.local/state/nix/profiles/home-manager

      ${pkgs.nix}/bin/nix-store --gc
    '';
    serviceConfig = {
      StartCalendarInterval = [
        {
          Weekday = 0;
          Hour = 3;
          Minute = 30;
        }
      ];
      StandardOutPath = "/var/log/nix-generation-cleanup.log";
      StandardErrorPath = "/var/log/nix-generation-cleanup.log";
    };
  };

  # ---- Nix ---------------------------------------------------------------
  # Necessary for using flakes on this system.
  nix.settings.experimental-features = "nix-command flakes";

  # Set Git commit hash for darwin-version.
  system.configurationRevision = self.rev or self.dirtyRev or null;

  # ---- System Metadata ---------------------------------------------------
  # Used for backwards compatibility, please read the changelog before changing.
  # $ darwin-rebuild changelog
  system.stateVersion = 6;

  # The platform the configuration will be used on.
  nixpkgs.hostPlatform = "aarch64-darwin";
}
