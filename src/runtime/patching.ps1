function Install-AntigravityPlus {
    param(
        [ValidateSet('Hebrew', 'Off')]
        [string]$ReplyLanguage = 'Hebrew',
        [switch]$NoUpdate
    )

    $installInfo = Get-AntigravityInstallInfo
    if (-not $installInfo.Installed) {
        throw 'Antigravity was not found on this system.'
    }

    # Clean up any leftover orphaned background processes
    Clear-AntigravityOrphanedProcesses | Out-Null

    $sourceRoot = if ($PSScriptRoot) {
        Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
    } else {
        (Get-Location).Path
    }

    Write-Info "Installing Antigravity Plus runtime files..."
    $runtimeRoot = Install-AntigravityPlusRuntimeFiles -SourceRoot $sourceRoot
    $runtimePatchScript = Join-Path $runtimeRoot 'patch.ps1'

    Write-Info "Creating launcher scripts..."
    $launcherBatch = Install-AntigravityPlusLauncherBatch -PatchScriptPath $runtimePatchScript
    $launcherScript = Install-AntigravityPlusLauncherScript -PatchScriptPath $runtimePatchScript

    Write-Info "Creating Antigravity Plus shortcuts..."
    $ownedShortcuts = @(Install-AntigravityPlusShortcuts -PatchScriptPath $runtimePatchScript -ExeIconPath $installInfo.ExePath)

    $activePort = Get-AntigravityActiveDevToolsPort
    $state = New-AntigravityPlusState -InstallInfo $installInfo -Port $activePort -OwnedShortcuts $ownedShortcuts -NoUpdate:$NoUpdate
    Save-AntigravityPlusState -State $state

    Set-AntigravityPlusReplyLanguage -ReplyLanguage $ReplyLanguage

    Write-Success "Antigravity Plus installed successfully!"
    Write-Success "Created $($ownedShortcuts.Count) shortcut(s):"
    foreach ($sc in $ownedShortcuts) {
        Write-Host "    $sc" -ForegroundColor Cyan
    }

    Write-Info "Antigravity Plus runtime synchronized and launcher shortcuts ready."
}

function Restore-AntigravityPlus {
    Write-Info "Restoring Antigravity to original unpatched state..."
    Clear-AntigravityOrphanedProcesses | Out-Null

    $state = Read-AntigravityPlusState
    $ownedShortcuts = if ($state -and $state.OwnedShortcuts) { @($state.OwnedShortcuts) } else { @() }

    $removed = Remove-AntigravityPlusShortcuts -Shortcuts $ownedShortcuts
    Write-Success "Removed $removed owned Antigravity Plus shortcut(s)."

    $statePath = Get-AntigravityPlusStatePath
    if (Test-Path -LiteralPath $statePath) {
        Remove-Item -LiteralPath $statePath -Force -ErrorAction SilentlyContinue
    }

    $launcherBatch = Get-AntigravityPlusLauncherScriptPath
    if (Test-Path -LiteralPath $launcherBatch) {
        Remove-Item -LiteralPath $launcherBatch -Force -ErrorAction SilentlyContinue
    }

    Write-Success "Antigravity Plus runtime removed."
    Write-Info "You can now open Antigravity normally via its default shortcut."
}

function Test-AntigravityPlusLiveHealth {
    param(
        [Parameter(Mandatory)][int]$Port,
        [int]$TimeoutSeconds = 3
    )

    try {
        $page = Get-AntigravityActivePageTarget -Port $Port -TimeoutSeconds $TimeoutSeconds
        if (-not $page -or -not $page.webSocketDebuggerUrl) {
            return $null
        }
        $wsUrl = [string]$page.webSocketDebuggerUrl
        $js = @'
(() => {
  const health = window.__ANTIGRAVITY_PLUS_HEALTH && typeof window.__ANTIGRAVITY_PLUS_HEALTH.evaluate === 'function'
    ? window.__ANTIGRAVITY_PLUS_HEALTH.evaluate()
    : (window.__ANTIGRAVITY_PLUS_HEALTH || null);
  return JSON.stringify({
    injectionReady: Boolean(window.__GEMINI_PLUS_INJECTION_READY),
    health
  });
})()
'@
        $res = Invoke-CdpEvaluate -WebSocketDebuggerUrl $wsUrl -Expression $js -TimeoutSeconds $TimeoutSeconds
        if ($res -and $res.result -and $res.result.result -and $res.result.result.value) {
            return ($res.result.result.value | ConvertFrom-Json)
        }
    } catch {}
    return $null
}

function Invoke-AntigravityPlusDoctor {
    $activePorts = @(Get-AntigravityActiveDevToolsPorts)
    if ($activePorts.Count -eq 0) {
        $fallbackPort = Get-AntigravityActiveDevToolsPort
        if ($fallbackPort -gt 0) {
            $activePorts = @($fallbackPort)
        }
    }

    if ($activePorts.Count -eq 0) {
        throw "No active Antigravity DevTools session was found. Make sure Antigravity is running."
    }

    $hasFailure = $false
    foreach ($port in $activePorts) {
        Write-Info "Checking Antigravity Plus health on DevTools port $port..."
        $report = Test-AntigravityPlusLiveHealth -Port $port -TimeoutSeconds 5
        if (-not $report) {
            Write-Err "Port ${port}: Could not evaluate live health report."
            $hasFailure = $true
            continue
        }

        Write-Host "  Injection Ready : $($report.injectionReady)"
        if (-not $report.injectionReady) {
            $hasFailure = $true
        }

        $health = $report.health
        if (-not $health -or -not $health.modules) {
            Write-Warn "Port ${port}: No __ANTIGRAVITY_PLUS_HEALTH telemetry found (re-run -LiveInject)."
            $hasFailure = $true
            continue
        }

        foreach ($prop in $health.modules.PSObject.Properties) {
            $name = $prop.Name
            $mod = $prop.Value
            $statusStr = [string]$mod.status
            $reasonStr = if ($mod.reason) { " ($($mod.reason))" } else { "" }
            $color = if ($statusStr -eq 'ok') { 'Green' } elseif ($statusStr -eq 'degraded') { 'Yellow' } else { 'Red' }
            Write-Host ("  {0,-16}: {1}{2}" -f $name, $statusStr, $reasonStr) -ForegroundColor $color
            if ($statusStr -eq 'error' -or $statusStr -eq 'degraded') {
                $hasFailure = $true
            }
        }
    }

    if ($hasFailure) {
        throw "Antigravity Plus Doctor detected one or more issues."
    }
    Write-Success "Antigravity Plus Doctor: All checks passed."
}

function Invoke-AntigravityPlusLiveInject {
    $activePorts = @(Get-AntigravityActiveDevToolsPorts)
    if ($activePorts.Count -eq 0) {
        $fallbackPort = Get-AntigravityActiveDevToolsPort
        if ($fallbackPort -gt 0) {
            $activePorts = @($fallbackPort)
        }
    }

    if ($activePorts.Count -eq 0) {
        throw "No active Antigravity DevTools session was found. Make sure Antigravity is running."
    }

    $totalSuccess = 0
    foreach ($port in $activePorts) {
        Write-Info "Connecting to Antigravity on DevTools port $port..."
        $success = Invoke-AntigravityPlusInjectionOnPort -Port $port -TimeoutSeconds 10
        if ($success) {
            $totalSuccess++
            Write-Success "Antigravity Plus enhancements successfully injected into window on port $port!"
            $report = Test-AntigravityPlusLiveHealth -Port $port -TimeoutSeconds 3
            if ($report -and $report.health -and $report.health.overallStatus -ne 'ok') {
                $issues = @($report.health.unhealthy | ForEach-Object { "$($_.name):$($_.reason)" }) -join ', '
                Write-Warn "Health check warning on port ${port}: $issues"
            }
        }
    }

    if ($totalSuccess -eq 0) {
        Write-Err "Could not inject into running Antigravity targets."
    }
}
