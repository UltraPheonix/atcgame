# Installs Halden Tower on Windows 10 and 11, or brings it up to date. Open PowerShell (Start menu, type "powershell") and paste this line:
#
#   irm https://raw.githubusercontent.com/UltraPheonix/atcgame/next040/install.ps1 | iex
#
# It loads the setup of the newest version from https://github.com/UltraPheonix/atcgame/releases, compares it with the check sum that is published there, and runs it without questions.
# No administrator is needed. The game goes to %LOCALAPPDATA%\Programs\Halden Tower, saved airports stay as they are. To remove it: Settings, Apps, Installed apps.
# Before the line, for special cases:  $env:HALDEN_AGAIN = 1  installs it although it is up to date.   $env:HALDEN_FROM = "https://..."  another place that holds latest.txt and the setup.
& {
	$ErrorActionPreference = 'Stop'; $ProgressPreference = 'SilentlyContinue'
	$from = 'https://github.com/UltraPheonix/atcgame/releases/latest/download'; if ($env:HALDEN_FROM) { $from = $env:HALDEN_FROM.TrimEnd('/') }
	$page = 'https://github.com/UltraPheonix/atcgame/releases/latest'
	$key = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall\HaldenTower'
	$here = Join-Path ([IO.Path]::GetTempPath()) 'HaldenTowerSetup'
	function Say($t) { Write-Host $t }
	function Sorry($t) { Write-Host ''; Write-Host $t -ForegroundColor Yellow }
	# The game that is installed: its version and its folder, or nothing
	function Installed { if (Test-Path $key) { $k = Get-ItemProperty $key; if ($k.InstallLocation -and (Test-Path (Join-Path $k.InstallLocation 'Halden Tower.exe'))) { return $k } }; return $null }
	# A file from the internet. curl.exe belongs to Windows 10 and 11, shows how far it is and goes on where it stopped
	function Load($url, $to) {
		if (Get-Command curl.exe -CommandType Application -ErrorAction SilentlyContinue) {
			& curl.exe --fail --location --progress-bar --retry 5 --retry-delay 3 --connect-timeout 30 --continue-at - --output $to $url
			if ($LASTEXITCODE -ne 0) { throw "curl ended with $LASTEXITCODE" }
		} else { Invoke-WebRequest -Uri $url -OutFile $to -UseBasicParsing }
	}
	try {
		[Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
		Say 'Halden Tower for Windows'
		if (-not [Environment]::Is64BitOperatingSystem -or $env:PROCESSOR_ARCHITECTURE -eq 'ARM64' -or $env:PROCESSOR_ARCHITEW6432 -eq 'ARM64') { Sorry 'The game needs a 64-bit Windows on an Intel or AMD processor, and this PC has another one.'; return }

		# 1. What is the newest version?
		$text = (Invoke-WebRequest -Uri "$from/latest.txt" -UseBasicParsing).Content; if ($text -is [byte[]]) { $text = [Text.Encoding]::UTF8.GetString($text) }
		$new = @{}; foreach ($l in $text -split "`r?`n") { $p = $l.Trim() -split '\s+', 2; if ($p.Count -eq 2) { $new[$p[0]] = $p[1] } }
		if ($new.version -notmatch '^\d+\.\d+\.\d+$' -or $new.windows_file -notmatch '^HaldenTower-[\d.]+-Setup\.exe$' -or $new.windows_sha256 -notmatch '^[0-9a-f]{64}$' -or $new.windows_size -notmatch '^\d+$') { Sorry "The newest version has no setup for Windows yet. Look here: $page"; return }
		$old = Installed
		if ($old -and $old.DisplayVersion -eq $new.version -and -not $env:HALDEN_AGAIN) { Say "You already have the newest version, $($new.version). It is in the Start menu: Halden Tower."; return }
		if ($old) { Say "You have version $($old.DisplayVersion). The new one is $($new.version)." } else { Say "The newest version is $($new.version)." }
		if (Get-Process -Name 'Halden Tower' -ErrorAction SilentlyContinue) { Sorry 'The game is open. Close it, then paste the line again.'; return }

		# 2. Load it, or take what an earlier try has loaded
		$size = [long]$new.windows_size; $file = Join-Path $here $new.windows_file; New-Item -ItemType Directory -Force -Path $here | Out-Null
		$has = 0; if (Test-Path $file) { $has = (Get-Item $file).Length; if ($has -gt $size) { Remove-Item $file; $has = 0 } }
		$free = (New-Object IO.DriveInfo ([IO.Path]::GetPathRoot($env:LOCALAPPDATA))).AvailableFreeSpace
		$need = $size - $has + 2500MB; if ($free -lt $need) { Sorry ('There is not enough room: the setup and the game need {0:N1} GB, and {1:N1} GB are free.' -f ($need / 1GB), ($free / 1GB)); return }
		if ($has -lt $size) { Say ('Loading {0:N0} MB. If it stops, paste the line again: it goes on from there.' -f (($size - $has) / 1MB)); Load "$from/$($new.windows_file)" $file }
		Say 'Checking the file'
		if ((Get-FileHash -Algorithm SHA256 -Path $file).Hash -ne $new.windows_sha256) { Remove-Item $file; Sorry 'The file was damaged on the way, so I have removed it. Nothing was installed. Paste the line again.'; return }

		# 3. Install it
		Say 'Installing, this takes a few minutes'
		$run = Start-Process -FilePath $file -ArgumentList '/S' -PassThru -Wait
		if ($run.ExitCode -eq 5) { Sorry 'The game is open. Close it, then paste the line again.'; return }
		$now = Installed
		if ($run.ExitCode -ne 0 -or -not $now -or $now.DisplayVersion -ne $new.version) { Sorry "The setup could not finish (code $($run.ExitCode)). Nothing was changed. Open this file yourself, then it says why: $file"; return }
		Remove-Item -Recurse -Force $here -ErrorAction SilentlyContinue
		Write-Host ''; Write-Host "Halden Tower $($new.version) is installed. You find it in the Start menu." -ForegroundColor Green
		Say 'The first start takes longer, because your PC prepares the graphics.'
	} catch { Sorry "That did not work: $($_.Exception.Message)"; Say 'Paste the line again. If it still fails, copy this text and send it.' }
}
