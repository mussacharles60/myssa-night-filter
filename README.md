# Myssa Night Filter

Dims and warms the colours of chosen screens on Windows. By Myssa Technologies Company Ltd (Myssa Tech).

## Files

| File | Purpose |
|---|---|
| `night-filter-pro.ps1` | The app itself |
| `build.ps1` | Builds the `.exe` launcher |
| `myssa.ico` | App icon |
| `installer.iss` | Installer definition |
| `build.bat` | One-click build |
| `night-filter.json` | Your saved settings (created by the app) |

Build output goes to `dist\`: the runnable app in `dist\app\` and the installer as `dist\MyssaNightFilter-Setup-v<version>.exe`. Neither is committed to git.

## How to rebuild

Quick way: exit the app, then double-click `build.bat`.

One-time setup, to create the installer: `winget install JRSoftware.InnoSetup`

The build creates `dist\app\` and `dist\MyssaNightFilter-Setup-v<version>.exe` (defined in `installer.iss`). Share the setup file; it runs on its own.

1. Exit the app (right-click the tray icon, then **Exit**).
2. Open PowerShell in the app folder.
3. Run:

   ```powershell
   powershell -ExecutionPolicy Bypass -File .\build.ps1
   ```

4. Look for `Setup file is in the dist folder`.

Rebuild after changing the icon (`myssa.ico`) or `build.ps1`. Changes to `night-filter-pro.ps1` only need an app restart, but rebuild to include them in the setup file.

## App details and versioning

`app.json` holds the name, version, description, company, copyright, website and setup file name. The build reads it, and the window title shows the version.

To release a new version, raise `version` (for example `1.0.0` to `1.0.1` for a fix, `1.1.0` for a new feature), then run `build.bat`. To keep a record in git:

```powershell
git commit -am "Release 1.0.1"
git tag v1.0.1
```

Changing `name` also needs the text inside `night-filter-pro.ps1` updated.

## Using the app

Pick a page from the left menu: **Filter, Displays, Schedule, Hotkeys, Settings, About**. The display buttons stay at the top.

- **Display buttons:** choose which screen to adjust.
- **Identify displays:** shows each screen's name on it for 3 seconds.
- **Intensity:** strength of the filter.
- **Red, Green, Blue:** filter colour. **All RGB** moves them together.
- **Reading, Night, Dim only:** presets.
- **Apply / Off / All off:** turn the filter on or off.
- **Change all external screens:** adjusts every screen except the main one.
- **Only during these hours:** runs the filter between the **From** and **To** times. Equal times mean all day.
- **Start with Windows:** opens in the tray when you sign in.
- **To tray** or **X:** keeps the app running. **Exit** quits and restores normal colours.

## Theme

On the **Settings** page choose **System**, **Light** or **Dark**.

## Hotkeys (external screens)

| Keys | Action |
|---|---|
| Ctrl + Alt + Page Up | Brighten |
| Ctrl + Alt + Page Down | Dim |
| Ctrl + Alt + N | Filter on / off |

Untick **Enable hotkeys** to turn them off. To change the keys (the table shows the defaults), click **Change...**, click a box and press the new combination.

## Pause and presets

- Right-click the tray icon for **Pause for 1 hour** or **Resume**.
- To save a preset, type a name in **My presets** and click **Save**. Pick it from the list to apply it, or click **Delete** to remove it.

## Troubleshooting

- **"Already running":** look for the tray icon, possibly under the **^** arrow.
- **Filter has no effect:** turn off HDR for that screen.
- **Screen stays tinted after a crash:** open the app and click **All off**, or restart the PC.
- **Settings look wrong after replugging cables:** Windows may have renumbered the screens. Set them again.
- **Start fresh:** exit the app and delete `night-filter.json`.

- **"Publisher could not be verified" when opening `build.bat`:** Windows marks downloaded files as coming from the internet. If you trust the files, remove the mark (change the path if your folder differs):

  ```powershell
  Get-ChildItem "D:\myssa\myssa-night-filter" -File -Recurse | Unblock-File
  ```

  Run it again after downloading new files. This does not sign the app.

## Uninstall

1. Untick **Start with Windows**.
2. Click **Exit**.
3. Delete the app folder and any desktop shortcut.

## Notes

- The filter changes colour output only. It does not lower the screen backlight, so use the TV remote for that.
- The `.exe` is a launcher and is not code-signed, so Windows does not treat Myssa Tech as a verified publisher.

## License

MIT License. See `LICENSE.txt`.
