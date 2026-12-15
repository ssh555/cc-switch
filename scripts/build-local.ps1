param(
    [switch]$SkipInstall,
    [switch]$Deploy,
    [switch]$Launch,
    [string]$BuildRoot = 'D:\APP\CCSwitchBuild-v4055',
    [string]$RuntimeRoot = 'D:\APP\CCSwitch',
    [string]$StoreDir = 'D:\APP\pnpm-store'
)

$ErrorActionPreference = 'Stop'

$repoRoot = Split-Path -Parent $PSScriptRoot
$proxy = 'http://127.0.0.1:7897'

$env:CARGO_HOME = 'D:\APP\Rust\cargo'
$env:RUSTUP_HOME = 'D:\APP\Rust\rustup'
$env:CARGO_TARGET_DIR = $BuildRoot
$env:PNPM_HOME = 'D:\APP\pnpm-home'
$env:HTTP_PROXY = $proxy
$env:HTTPS_PROXY = $proxy
$env:PATH = 'D:\APP\Rust\cargo\bin;' + $env:PATH

New-Item -ItemType Directory -Path $BuildRoot -Force | Out-Null

Push-Location $repoRoot
try {
    if (-not $SkipInstall) {
        $installArgs = @(
            'dlx',
            'pnpm@10.12.3',
            'install',
            '--frozen-lockfile',
            '--store-dir',
            $StoreDir
        )
        $modulesMetadata = Join-Path $repoRoot 'node_modules\.modules.yaml'
        $pnpmMatches = (Test-Path -LiteralPath $modulesMetadata) -and
            [bool](Select-String -LiteralPath $modulesMetadata -SimpleMatch 'packageManager: pnpm@10.12.3' -Quiet)
        if (-not $pnpmMatches) {
            $installArgs += '--force'
        }

        & pnpm.cmd @installArgs
        if ($LASTEXITCODE -ne 0) {
            throw "pnpm install failed with exit code $LASTEXITCODE"
        }
    }

    & pnpm.cmd dlx pnpm@10.12.3 --config.verify-deps-before-run=false tauri build --no-bundle
    if ($LASTEXITCODE -ne 0) {
        throw "Tauri build failed with exit code $LASTEXITCODE"
    }

    $builtExe = Join-Path $BuildRoot 'release\cc-switch.exe'
    if (-not (Test-Path -LiteralPath $builtExe)) {
        throw "Built executable not found: $builtExe"
    }

    $builtHash = (Get-FileHash -Algorithm SHA256 -LiteralPath $builtExe).Hash
    Write-Output "BUILT_EXE=$builtExe"
    Write-Output "BUILT_SHA256=$builtHash"

    if ($Deploy) {
        $running = Get-Process | Where-Object { $_.ProcessName -eq 'cc-switch' }
        if ($running) {
            throw 'CC Switch is running. Exit it from the tray, then rerun with -Deploy.'
        }

        New-Item -ItemType Directory -Path $RuntimeRoot -Force | Out-Null
        $runtimeExe = Join-Path $RuntimeRoot 'cc-switch.exe'
        Copy-Item -LiteralPath $builtExe -Destination $runtimeExe -Force

        $runtimeHash = (Get-FileHash -Algorithm SHA256 -LiteralPath $runtimeExe).Hash
        if ($runtimeHash -ne $builtHash) {
            throw "Published executable hash mismatch: $runtimeHash"
        }

        Write-Output "RUNTIME_EXE=$runtimeExe"
        Write-Output "RUNTIME_SHA256=$runtimeHash"

        if ($Launch) {
            Start-Process -FilePath $runtimeExe
        }
    }
} finally {
    Pop-Location
}
