# Measures how fast Halden Tower draws on this PC, and writes a short text to send. Install the game first (install.ps1), then open PowerShell and paste this line:
#
#   irm https://raw.githubusercontent.com/UltraPheonix/atcgame/next040/speedtest.ps1 | iex
#
# The game opens three times by itself over the whole screen, shows eight places in the tower and closes again. Do not touch the PC while it runs.
# It changes nothing: the test has a folder of its own, your settings and your saved airports are only looked at, never written. The text holds the graphics card, the processor, the screen,
# the picture settings of the game and the times, no names and no files. It lies on the desktop and in the clipboard; nothing is sent by itself.
& {
	$ErrorActionPreference = 'Stop'; $ProgressPreference = 'SilentlyContinue'
	$key = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall\HaldenTower'
	$work = Join-Path $env:LOCALAPPDATA 'HaldenSpeedTest'; $user = 'Godot\app_userdata\Halden Tower'.Replace('\', [string][IO.Path]::DirectorySeparatorChar)
	$text = New-Object Collections.Generic.List[string]
	function Say($t) { Write-Host $t }
	function Note($t) { $text.Add([string]$t) }
	function Add-Fact($what, $how) { try { Note "$what $(& $how)" } catch { Note "$what not known" } }
	# One run of the game with a folder of its own. Gives back the lines that it has measured.
	function Measure-Game($name, $driver, $what, $minutes) {
		$own = Join-Path $work $driver; $dir = Join-Path $own $user; New-Item -ItemType Directory -Force -Path $dir | Out-Null
		Set-Content -Path (Join-Path $dir 'settings.cfg') -Encoding ASCII -Value "[gfx]`nfullscreen=true`nauto=false`n[file]`nversion=2"
		$out = Join-Path $work "$name.txt"; $log = Join-Path $work "$name.log"; Remove-Item $out, $log -ErrorAction SilentlyContinue
		$i = New-Object Diagnostics.ProcessStartInfo; $i.FileName = $exe; $i.UseShellExecute = $false; $i.WorkingDirectory = Split-Path $exe; $i.EnvironmentVariables['APPDATA'] = $own
		$i.Arguments = '--rendering-driver {0} --audio-driver Dummy --disable-vsync --fixed-fps 60 --log-file "{1}" -- --bench {2} "--out={3}"' -f $driver, $log.Replace('\', '/'), $what, $out.Replace('\', '/')
		$t = Get-Date; $p = [Diagnostics.Process]::Start($i); $end = 'closed by itself'
		if (-not $p.WaitForExit($minutes * 60000)) { $p.Kill(); $p.WaitForExit(); $end = "stopped by the script after $minutes minutes" }
		$lines = @(); if (Test-Path $out) { $lines = @(Get-Content $out | Where-Object { $_ }) }
		Note ''; Note "== $name, $what"; foreach ($l in $lines) { Note $l }
		Note ('{0} lines in {1:N0} s, {2}, code {3}' -f $lines.Count, ((Get-Date) - $t).TotalSeconds, $end, $p.ExitCode)
		if (Test-Path $log) { Get-Content $log | Where-Object { $_ -match '^(SCRIPT |USER |SHADER )?ERROR|^BENCH .*(no |cannot)|^(Vulkan|D3D12|Direct3D)' } | Group-Object | Select-Object -First 12 | ForEach-Object { Note "log $($_.Count)x $($_.Name)" } }
		return ,$lines
	}
	# The middle time of a picture over all places, in ms
	function Middle($lines) { $l = @($lines | ForEach-Object { if ($_ -match '\| frame\s+([\d.]+) /') { [double]::Parse($Matches[1], [Globalization.CultureInfo]::InvariantCulture) } }); if ($l.Count -eq 0) { return [double]::MaxValue }; return ($l | Measure-Object -Average).Average }
	try {
		$k = $null; if (Test-Path $key) { $k = Get-ItemProperty $key }
		$exe = ''; if ($k -and $k.InstallLocation) { $exe = Join-Path $k.InstallLocation 'Halden Tower.exe' }
		if (-not $exe -or -not (Test-Path $exe)) { Say 'The game is not installed yet. Install it first with the other line, then paste this one again.'; return }
		if ([version]$k.DisplayVersion -lt [version]'0.3.5') { Say "You have version $($k.DisplayVersion), and the test needs 0.3.5 or newer. Update it first with the other line."; return }
		if (Get-Process -Name 'Halden Tower' -ErrorAction SilentlyContinue) { Say 'The game is open. Close it, then paste the line again.'; return }
		New-Item -ItemType Directory -Force -Path $work | Out-Null
		Note "Speed test of Halden Tower $($k.DisplayVersion)"
		Add-Fact 'Windows' { [Environment]::OSVersion.Version.ToString() }
		Add-Fact 'Processor' { $c = Get-CimInstance Win32_Processor | Select-Object -First 1; "$($c.Name.Trim()), $($c.NumberOfCores) cores" }
		Add-Fact 'Memory' { '{0:N0} GB' -f ((Get-CimInstance Win32_ComputerSystem).TotalPhysicalMemory / 1GB) }
		Add-Fact 'Graphics' { (Get-CimInstance Win32_VideoController | ForEach-Object { "$($_.Name), driver $($_.DriverVersion), $($_.CurrentHorizontalResolution) x $($_.CurrentVerticalResolution) at $($_.CurrentRefreshRate) Hz" }) -join '; ' }
		Add-Fact 'Windows makes everything larger by' { '{0:N0} %' -f ((Get-ItemProperty 'HKCU:\Control Panel\Desktop\WindowMetrics').AppliedDPI / 96 * 100) }
		$mine = Join-Path $env:APPDATA $user; $cfg = Join-Path $mine 'settings.cfg'; $logs = Join-Path $mine 'logs'
		Note ''; Note '== your picture settings in the game'
		if (Test-Path $cfg) { $on = $false; foreach ($l in Get-Content $cfg) { if ($l -match '^\[') { $on = $l -eq '[gfx]' } elseif ($on -and $l) { Note $l } } } else { Note 'none saved yet' }
		if (Test-Path $logs) { foreach ($f in Get-ChildItem $logs -Filter '*.log' | Sort-Object LastWriteTime -Descending | Select-Object -First 5) { Get-Content $f.FullName | Where-Object { $_ -match '^(Best setting|Vulkan|D3D12|Direct3D)' } | Select-Object -First 8 | ForEach-Object { Note "$($f.LastWriteTime.ToString('MM-dd HH:mm')) $_" } } }

		Say 'The game now opens three times by itself, over the whole screen. Please do not touch the PC until this window says that it is done.'
		Say '1 of 3: the usual way (Vulkan). The first time takes longest, because the graphics are prepared.'; $a = Measure-Game 'Vulkan' 'vulkan' '--level=medium,high' 25
		Say '2 of 3: the other way (Direct3D 12)'; $b = Measure-Game 'Direct3D 12' 'd3d12' '--level=medium,high' 25
		$best = 'vulkan'; if ((Middle $b) -lt (Middle $a)) { $best = 'd3d12' }
		Say '3 of 3: what each effect costs'; [void](Measure-Game "Each effect, $best" $best '--level=high --off=all --views=tower,boss' 25)

		$all = ($text -join "`r`n"); foreach ($n in @($env:USERPROFILE, $env:USERPROFILE.Replace('\', '/'))) { $all = $all.Replace($n, '~') }; if ($env:USERNAME.Length -gt 2) { $all = $all -replace ('(?i)\b' + [regex]::Escape($env:USERNAME) + '\b'), 'me' }
		$desk = [Environment]::GetFolderPath('Desktop'); if (-not $desk) { $desk = $env:USERPROFILE }; $to = Join-Path $desk 'Halden Tower speed.txt'; [IO.File]::WriteAllText($to, $all); Remove-Item -Recurse -Force $work -ErrorAction SilentlyContinue
		$clip = $true; try { Set-Clipboard -Value $all } catch { $clip = $false }
		Write-Host ''; Write-Host "Done. The result lies here: $to" -ForegroundColor Green
		if ($clip) { Say 'It is in the clipboard too: click into the chat with Claude and press Ctrl and V.' }
	} catch { Write-Host ''; Write-Host "That did not work: $($_.Exception.Message)" -ForegroundColor Yellow; Say 'Copy this text and send it.' }
}
