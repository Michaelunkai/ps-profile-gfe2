$__extractedFunctionName = 'gfe2'
$__extractedCommandName = 'gfe2'
$__extractedScriptPath = $PSCommandPath
$__extractedArgs = @($args)
if ($__extractedArgs -contains '-SelfTest') {
    [pscustomobject]@{
        Function = $__extractedFunctionName
        Command = $__extractedCommandName
        Script = $__extractedScriptPath
        Exists = [bool](Test-Path -LiteralPath $__extractedScriptPath)
        Mode = 'SelfTest'
    } | ConvertTo-Json -Compress
    return
}

function gfe2 {
    # HypervisorPlatform MUST come before VirtualMachinePlatform (dependency order)
    $f = @(
        "HypervisorPlatform",
        "VirtualMachinePlatform",
        "Microsoft-Hyper-V-All",
        "Microsoft-Windows-Subsystem-Linux",
        "Containers"
    )
    Write-Host "=== GFE2: Enable WSL2/Hyper-V/Docker Features ===" -ForegroundColor Magenta
    $total = $f.Count; $i = 0; $startTime = Get-Date
    if (-not ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
        Write-Host "ERROR: gfe2 requires Administrator privileges. Re-run as admin." -ForegroundColor Red; return
    }
    $maxWaitSec = 300; $failed = @()
    foreach ($feat in $f) {
        $i++
        $pct = [math]::Round(($i / $total) * 100, 2)
        Write-Host "[$pct%] [$i/$total] $feat " -NoNewline -ForegroundColor Cyan
        $state = (dism.exe /online /get-featureinfo /featurename:$feat 2>$null) | Select-String "State :" | Select-Object -First 1
        if ($state -match "Enabled") { Write-Host " ALREADY ON" -ForegroundColor DarkGreen; continue }
        $proc = Start-Process -FilePath "dism.exe" -ArgumentList "/online /enable-feature /featurename:$feat /all /norestart /quiet" -PassThru -WindowStyle Hidden
        $waited = 0; $exited = $false
        while ($waited -lt $maxWaitSec) {
            $exited = $proc.WaitForExit(500)
            if ($exited) { break }
            $waited += 0.5
            Write-Host "." -NoNewline -ForegroundColor DarkGray
        }
        if (-not $exited) {
            try { $proc.Kill() } catch {}
            Start-Sleep -Milliseconds 200
            Get-Process -Name "dism","dismhost","TiWorker" -EA 0 | Stop-Process -Force -EA 0
            Write-Host " TIMEOUT" -ForegroundColor DarkYellow; $failed += $feat
        } elseif ($proc.ExitCode -eq 0 -or $proc.ExitCode -eq 3010) {
            Write-Host " OK" -ForegroundColor Green
        } elseif ($proc.ExitCode -eq 50 -or $proc.ExitCode -eq 87) {
            Write-Host " SKIP" -ForegroundColor Yellow
        } else {
            Write-Host " ERR$($proc.ExitCode)" -ForegroundColor Red; $failed += $feat
        }
    }
    if ($failed.Count -gt 0) {
        Write-Host "`n=== RETRY PASS: $($failed.Count) failed features ===" -ForegroundColor Yellow
        foreach ($feat in $failed) {
            Write-Host "RETRY $feat " -NoNewline -ForegroundColor Yellow
            $proc = Start-Process -FilePath "dism.exe" -ArgumentList "/online /enable-feature /featurename:$feat /all /norestart /quiet" -PassThru -WindowStyle Hidden
            $exited = $proc.WaitForExit(300000)
            if (-not $exited) { try { $proc.Kill() } catch {}; Write-Host " TIMEOUT" -ForegroundColor Red }
            elseif ($proc.ExitCode -eq 0 -or $proc.ExitCode -eq 3010) { Write-Host " OK" -ForegroundColor Green }
            else { Write-Host " ERR$($proc.ExitCode)" -ForegroundColor Red }
        }
    }
    $totalTime = [math]::Round(((Get-Date) - $startTime).TotalSeconds, 1)
    Write-Host "`n=== GFE2 COMPLETE === ($totalTime sec)" -ForegroundColor Magenta
    Write-Host "Force rebooting now..." -ForegroundColor Red
    Restart-Computer -Force
}

& $__extractedCommandName @__extractedArgs