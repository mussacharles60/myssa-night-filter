# Myssa Night Filter

Dims and warms the colours of chosen screens on Windows. By Myssa Technologies Company Ltd (Myssa Tech).

## Files

| File | Purpose |
|---|---|
| `night-filter-pro.ps1` | The app itself |
| `build.ps1` | Builds the `.exe` launcher |
| `myssa.ico` | App icon |
| `Myssa Night Filter.exe` | Created by the build; double-click to run |
| `night-filter.json` | Your saved settings (created by the app) |

Keep all files together in one permanent folder.

## How to rebuild

1. Exit the app (right-click the tray icon, then **Exit**).
2. Open PowerShell in the app folder.
3. Run:

   ```powershell
   powershell -ExecutionPolicy Bypass -File .\build.ps1
   ```

4. Look for `Built Myssa Night Filter.exe`.

Rebuild after changing the icon (`myssa.ico`) or `build.ps1`. Changes to `night-filter-pro.ps1` only need an app restart.

To change the version or company details, edit the `[assembly: ...]` lines in `build.ps1`.

## Using the app

- **Display buttons:** choose which screen to adjust.
- **Intensity:** strength of the filter.
- **Red, Green, Blue:** filter colour. **All RGB** moves them together.
- **Reading, Night, Dim only:** presets.
- **Apply / Off / All off:** turn the filter on or off.
- **Change all external screens:** adjusts every screen except the main one.
- **Only from 18:00 to 06:00:** schedule for the filter.
- **Start with Windows:** opens in the tray when you sign in.
- **To tray** or **X:** keeps the app running. **Exit** quits and restores normal colours.

## Troubleshooting

- **"Already running":** look for the tray icon, possibly under the **^** arrow.
- **Filter has no effect:** turn off HDR for that screen.
- **Screen stays tinted after a crash:** open the app and click **All off**, or restart the PC.
- **Settings look wrong after replugging cables:** Windows may have renumbered the screens. Set them again.
- **Start fresh:** exit the app and delete `night-filter.json`.

## Uninstall

1. Untick **Start with Windows**.
2. Click **Exit**.
3. Delete the app folder and any desktop shortcut.

## Notes

- The filter changes colour output only. It does not lower the screen backlight, so use the TV remote for that.
- The `.exe` is a launcher and is not code-signed, so Windows does not treat Myssa Tech as a verified publisher.
