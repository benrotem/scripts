# WMV sorter: play each file, ask what to do with it, then act.
# Put this script in the folder of WMVs and run it from PowerShell there.

# VLC, at its default 64-bit install location
$vlc = "$env:ProgramFiles\VideoLAN\VLC\vlc.exe"

# Create the destination folders
# -Force: no error if they already exist. Out-Null: hide the listing.
mkdir "output 3", "output 4", processed, skipped -Force | Out-Null

# Used to send a keypress when pulling focus back from the player
$shell = New-Object -ComObject WScript.Shell

# Windows functions for restoring and positioning another program's window
Add-Type -AssemblyName System.Windows.Forms
$win = Add-Type -Name Win -Namespace Native -PassThru -MemberDefinition '
[DllImport("user32.dll")] public static extern bool ShowWindow(IntPtr h, int cmd);
[DllImport("user32.dll")] public static extern bool MoveWindow(IntPtr h, int x, int y, int w, int ht, bool repaint);
[DllImport("user32.dll")] public static extern IntPtr GetForegroundWindow();
[DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr h);'
# Primary screen, excluding the taskbar
$area = [System.Windows.Forms.Screen]::PrimaryScreen.WorkingArea

# The window you launched the script from (it has focus right now)
$me = $win::GetForegroundWindow()

# Only WMV files in this folder; subfolders are not searched
foreach ($f in Get-ChildItem -File -Filter *.wmv) {

    # Play the file. The inner quotes keep names with spaces intact.
    #   --no-fullscreen             start in a window
    #   --no-qt-video-autoresize    stop VLC resizing itself to the video
    # -PassThru: keep a handle on the VLC process so we can find its window
    $v = Start-Process $vlc "--no-fullscreen --no-qt-video-autoresize `"$($f.FullName)`"" -PassThru

    # Give the player time to open before moving it and taking focus back
    Start-Sleep -Seconds 2
    $v.Refresh()
    # 9 = restore (un-maximise), then place on the left half
    $win::ShowWindow($v.MainWindowHandle, 9) | Out-Null
    $win::MoveWindow($v.MainWindowHandle, $area.X, $area.Y, $area.Width / 2, $area.Height, $true) | Out-Null
    # Windows blocks background programs from taking focus.
    # Sending an Alt keypress first is a common workaround.
    $shell.SendKeys('%')
    $win::SetForegroundWindow($me) | Out-Null

    # Repeat until the answer is valid. Read-Host requires Enter.
    do { $a = Read-Host "$($f.Name) [3=mp3, 4=mp4, s=skip, q=quit]" }
    until ($a -in '3', '4', 's', 'q')

    # Close the player and wait until it has exited, so the file is
    # no longer locked. This closes any open VLC window.
    $p = Get-Process vlc -ErrorAction SilentlyContinue
    $p | Stop-Process
    $p | Wait-Process

    # -LiteralPath: treat [ ] in filenames as ordinary characters
    if ($a -eq 'q') { break }
    if ($a -eq 's') { Move-Item -LiteralPath $f.FullName skipped; continue }

    # 3 gives .mp3 and 4 gives .mp4
    $out = "$($f.BaseName).mp$a"

    # ffmpeg flags:
    #   -i   input file
    #   -vn  no video (mp3 only, so the album cover is not embedded)
    # Everything else is left at ffmpeg's defaults, as you prefer.
    # For mp4, $vn is empty and PowerShell passes nothing.
    $vn = if ($a -eq '3') { '-vn' }
    ffmpeg -i $f.FullName $vn $out

    # Exit code 0 means ffmpeg reported success (it is not a playback check).
    # Only then are the output and the original moved.
    if ($LASTEXITCODE -eq 0) {
        Move-Item -LiteralPath $out "output $a"
        Move-Item -LiteralPath $f.FullName processed
    } else {
        # Pause so you can read the error; the original stays put
        Read-Host "Conversion failed. Press Enter to continue"
    }
}
