# WMV sorter: play each file, ask what to do with it, then act.
# Put this script in the folder of WMVs and run it from PowerShell there.

# Windows Media Player, your first choice of player
$wmp = "$env:ProgramFiles\Windows Media Player\wmplayer.exe"

# Create the destination folders
# -Force: no error if they already exist. Out-Null: hide the listing.
mkdir "output 3", "output 4", processed, skipped -Force | Out-Null

# Used to pull keyboard focus back from the player, found by window title
$shell = New-Object -ComObject WScript.Shell
$Host.UI.RawUI.WindowTitle = "WMV sorter"

# Only WMV files in this folder; subfolders are not searched
foreach ($f in Get-ChildItem -File -Filter *.wmv) {

    # Play the file. The inner quotes keep names with spaces intact.
    Start-Process $wmp "`"$($f.FullName)`""

    # Give the player time to open before taking focus back
    Start-Sleep -Seconds 1
    $shell.AppActivate("WMV sorter") | Out-Null

    # Repeat until the answer is valid. Read-Host requires Enter.
    do { $a = Read-Host "$($f.Name) [3=mp3, 4=mp4, s=skip, q=quit]" }
    until ($a -in '3', '4', 's', 'q')

    # Close the player and wait until it has exited, so the file is
    # no longer locked. This closes any open Windows Media Player.
    $p = Get-Process wmplayer -ErrorAction SilentlyContinue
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
