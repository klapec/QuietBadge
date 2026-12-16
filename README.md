# QuietBadge

QuietBadge hides the **System & App Protection Override** badge that stays in the macOS menu bar after you turn off an app’s Live Activity. It runs in the background without a Dock icon or menu bar item. Clicking the clock still opens Notification Center.

> [!WARNING]
> The badge tells you when apps use powerful permissions to control your Mac. Hiding it removes that warning for **all apps**. QuietBadge leaves their permissions and Live Activity settings unchanged. Review the apps you trust in **System Settings → Privacy & Security → System & App Protection Override**.

## Requirements

- macOS 27.3.x. Tested on Apple silicon with macOS 27.3 (26C62).
- Xcode with the macOS SDK and command-line tools for building from source.

QuietBadge uses private CoreFoundation APIs. A macOS update can change how the badge works. The app checks the OS version and skips writes outside the 27.3 series.

## Build and install

Run these commands from the repository root.

```sh
./build.sh
mkdir -p ~/Applications
ditto build/QuietBadge.app ~/Applications/QuietBadge.app
open ~/Applications/QuietBadge.app
```

The build script runs the tests against synthetic data, generates the icon, builds the app and verifies its local ad hoc signature. The build is not notarized. Quit any running copy before replacing it.

## First launch

1. In the folder picker, select the Control Center **Preferences** folder. If needed, press **⌘⇧G** and paste the path below.

   ```text
   ~/Library/Group Containers/group.com.apple.controlcenter/Library/Preferences/
   ```

2. Click **Use This Folder**. QuietBadge applies the setting and reads it back from disk.
3. Check **Start at login**. QuietBadge requests registration after the first successful setup. If macOS asks for approval, review it in **System Settings → General → Login Items & Extensions**.
4. Close the window. Reopen QuietBadge in Finder whenever you want to change its settings.

The sandboxed app saves a security-scoped bookmark for the selected folder. It needs read and write access to that folder. It does not request Full Disk Access, Accessibility, Screen Recording or control over other apps. It has no network entitlement.

## Everyday use

| Action | Result |
| --- | --- |
| **Hide the badge on launch, wake, and unlock** | Reapplies the setting at those events and when your session becomes active again. |
| **Hide Now** | Reapplies the setting immediately and turns automatic hiding back on. |
| **Choose Folder…** | Renews folder access, for example after moving or rebuilding the app. |
| **Quit** | Stops the current session. The saved preference and login setting remain in place. |

If macOS recreates the badge while you’re working, click **Hide Now**. The success message confirms the preference on disk. QuietBadge does not capture the screen to check whether the badge is visible.

## Restore the badge and uninstall

Turn off automatic hiding to allow the badge again. Wait for confirmation, then turn off **Start at login**, click **Quit**, and move QuietBadge to the Trash. macOS decides when the badge appears next.

## How it works

QuietBadge updates the `isAllowed` flag for `com.apple.accessibility.AXVisualSupportAgent` in Control Center’s `trackedApplications` preference. When macOS ignores an existing hidden setting, QuietBadge briefly allows the badge, waits 400 ms and hides it again. It rereads the list before writing to preserve changes from other apps. It never restarts the menu bar or simulates mouse clicks.

The preference format and container APIs are undocumented. Related work includes [MenuDot](https://github.com/glebo309/MenuDot) and [CleanBar](https://github.com/LK024/cleanbar).

## License

QuietBadge is available under the [MIT License](LICENSE).
