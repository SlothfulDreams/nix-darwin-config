# Remote Management / Screen Sharing lockdown, and Remote Apple Events off.
# Import it from any host that runs Screen Sharing.
#
# On Dec 21, 2026, slouch had "All local users" plus legacy VNC enabled, and a
# botnet brute-forced root over an internet-exposed port 5900. This limits
# access to the primary user, with account auth only. It runs on every switch,
# so a System Settings change can't quietly widen access again.
#
# kickstart -configure only changes who may connect; it never turns the
# service on.
{username, ...}: {
  system.activationScripts.postActivation.text = ''
    echo >&2 "restricting remote management..."
    kickstart=/System/Library/CoreServices/RemoteManagement/ARDAgent.app/Contents/Resources/kickstart
    $kickstart -configure -allowAccessFor -specifiedUsers
    $kickstart -configure -access -on -users ${username} -privs -all
    $kickstart -configure -clientopts -setvnclegacy -vnclegacy no
    defaults write /Library/Preferences/com.apple.RemoteManagement allowInsecureDH -bool false
    rm -f /Library/Preferences/com.apple.VNCSettings.txt

    # Remote Apple Events (port 3031) lets other computers control apps with
    # just the account password. Nothing here uses it.
    if [[ "$(systemsetup -getremoteappleevents | sed 's/Remote Apple Events: //')" == "On" ]]; then
      echo >&2 "disabling remote apple events..."
      launchctl bootout system/com.apple.AEServer
      launchctl disable system/com.apple.AEServer
    fi
  '';
}
