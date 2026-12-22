# Slouch: personal Mac Studio used as a cloud computer. No window manager, desktop
# apps or games (except Roblox Studio).
{
  pkgs,
  username,
  ...
}: {
  imports = [../modules/personal.nix];

  # Remote Management / Screen Sharing: only the primary user may connect, and only with
  # account auth. On Dec 21, 2026, "All local users" plus legacy VNC let a botnet
  # brute-force root over an internet-exposed port 5900. Re-applied on every switch
  # so a System Settings change can't quietly widen it again. kickstart -configure
  # only changes who may connect; it never turns the service on.
  system.activationScripts.postActivation.text = ''
    echo >&2 "restricting remote management..."
    kickstart=/System/Library/CoreServices/RemoteManagement/ARDAgent.app/Contents/Resources/kickstart
    $kickstart -configure -allowAccessFor -specifiedUsers
    $kickstart -configure -access -on -users ${username} -privs -all
    $kickstart -configure -clientopts -setvnclegacy -vnclegacy no
    defaults write /Library/Preferences/com.apple.RemoteManagement allowInsecureDH -bool false
    rm -f /Library/Preferences/com.apple.VNCSettings.txt
  '';

  environment.systemPackages = [
    pkgs.deno # yt-dlp's default JavaScript runtime
  ];

  homebrew.casks = ["robloxstudio" "blender" "claude"];

  # imsg: iMessage/SMS CLI so agents can read and send Messages.
  homebrew.taps = ["steipete/tap"];
  # whisper-cpp: local speech-to-text; HyperFrames (`hyperframes transcribe`) uses it
  # and brew-installs it on its own if missing, so keep it listed or a switch zaps it.
  homebrew.brews = ["steipete/tap/imsg" "whisper-cpp"];
  nix-homebrew.trust.formulae = ["steipete/tap/imsg"];
}
