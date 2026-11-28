# wm off: stop OmniWM and SketchyBar (with its helpers), put back any windows
#         OmniWM left parked off-screen, and show the macOS menu bar
#         (auto-hide "In Full Screen Only").
# wm on:  auto-hide the macOS menu bar again ("Always") and start them back up.
# Either lasts until the other is run, or until the next login or switch,
# which start everything again.
agents=(
  org.nix-community.home.omniwm
  org.nixos.sketchybar
  org.nixos.sketchybar-omniwm
  org.nixos.sketchybar-menubar
)

# The System Events setting applies at once; the Control Center option is
# what System Settings shows (0 Always, 2 In Full Screen Only).
menu_bar_autohide() {
  osascript -e "tell application \"System Events\" to set autohide menu bar of dock preferences to $1" >/dev/null
  defaults write com.apple.controlcenter AutoHideMenuBarOption -int "$2"
}

# OmniWM hides other workspaces and scrolled-away columns by parking windows
# just past the screen edge, and leaves them there when it quits.
rescue_windows() {
  osascript >/dev/null <<'EOF'
tell application "Finder" to set screenWidth to item 3 of (get bounds of window of desktop)
tell application "System Events"
  repeat with proc in (every process whose background only is false)
    try
      repeat with win in (every window of proc)
        set {x, y} to position of win
        set {w, h} to size of win
        if x + w < 40 or x > screenWidth - 40 then
          set newX to (screenWidth - w) div 2
          if newX < 6 then set newX to 6
          set position of win to {newX, 46}
        end if
      end repeat
    end try
  end repeat
end tell
EOF
}

case "${1:-}" in
  off)
    for agent in "${agents[@]}"; do
      launchctl bootout "gui/$UID/$agent" 2>/dev/null || true
    done
    rescue_windows
    menu_bar_autohide false 2
    ;;
  on)
    menu_bar_autohide true 0
    for agent in "${agents[@]}"; do
      launchctl bootstrap "gui/$UID" "$HOME/Library/LaunchAgents/$agent.plist" 2>/dev/null || true
    done
    ;;
  *)
    echo "usage: wm on|off" >&2
    exit 64
    ;;
esac
