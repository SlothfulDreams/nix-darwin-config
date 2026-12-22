# OmniWM tiling window manager: Home Manager installs it and runs it as a
# launchd agent.
{
  pkgs,
  username,
  ...
}: {
  # Pin 0.9.5 (main-thread blocking fixes; 0.9.0 froze after waking from
  # sleep) ahead of nixpkgs-unstable. An overlay so SketchyBar's omniwmctl
  # matches (0.9.5 speaks IPC protocol 25, 0.9.0 spoke 23). Drop it once
  # nixpkgs-unstable ships 0.9.5.
  nixpkgs.overlays = [
    (final: prev: {
      omniwm = prev.omniwm.overrideAttrs (_: rec {
        version = "0.9.5";
        src = final.fetchurl {
          url = "https://github.com/OmniNull/OmniWM/releases/download/v${version}/OmniWM-v${version}.zip";
          hash = "sha256-f7HbyJ6BhFk+6u7UY2YZU7uaQ2Gq/Kvq+9B3i5IZJC4=";
        };
      });
    })
  ];

  home-manager.users.${username}.programs.omniwm = {
    enable = true;
    # Hotkeys, gaps sized for SketchyBar and app rules. Home Manager re-links
    # this file on every switch, so a change made in OmniWM's Settings window
    # only sticks if it is copied back here
    # (`cp ~/.config/omniwm/settings.toml omniwm/`).
    settings = ../omniwm/settings.toml;
  };

  # Free ctrl+opt+space (input source switching) for OmniWM's command palette.
  system.defaults.CustomUserPreferences."com.apple.symbolichotkeys".AppleSymbolicHotKeys."61".enabled = false;

  # `wm off` / `wm on`: stop or start OmniWM and SketchyBar for now, showing or
  # hiding the macOS menu bar to match (see ../omniwm/wm.sh).
  environment.systemPackages = [
    (pkgs.writeShellApplication {
      name = "wm";
      text = builtins.readFile ../omniwm/wm.sh;
    })
  ];
}
