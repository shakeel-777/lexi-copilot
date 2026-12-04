# ==============================================================================
#  [+] Lexi Dynamic Island & ShareMe Copilot - 1-Command Windows Installer
# ==============================================================================
# Usage in PowerShell:
#   irm https://raw.githubusercontent.com/shakeel-777/lexi-copilot/master/windows/install.ps1 | iex
# ==============================================================================

[CmdletBinding()]
param(
    [string]$ApiKey = "",
    [string]$Provider = "",
    [string]$Model = "",
    [switch]$Unattended,
    [switch]$Force,
    [switch]$NoLaunch,
    [switch]$SkipOptionalSetup
)

$ErrorActionPreference = "Stop"
$ProgressPreference = "SilentlyContinue"

function Find-LexiPython {
    $candidates = @("python", "py", "python3")
    $candidates += @(Get-ChildItem "$env:LOCALAPPDATA\Programs\Python\Python*\python.exe" -ErrorAction SilentlyContinue |
        Sort-Object FullName -Descending | ForEach-Object FullName)
    $candidates += @(Get-ChildItem "$env:ProgramFiles\Python*\python.exe" -ErrorAction SilentlyContinue |
        Sort-Object FullName -Descending | ForEach-Object FullName)
    $candidates += @("C:\Python312\python.exe", "C:\Python311\python.exe")

    foreach ($candidate in $candidates) {
        try {
            $exe = & $candidate -c "import sys; assert sys.version_info >= (3, 11); print(sys.executable)" 2>$null
            if ($LASTEXITCODE -eq 0 -and $exe -and (Test-Path -LiteralPath $exe -PathType Leaf)) {
                return $exe
            }
        } catch {
            continue
        }
    }
}

Write-Host "[1/5] Checking Python 3.11 or later..."
$pyCmd = Find-LexiPython
if (-not $pyCmd) {
    if (Get-Command winget -ErrorAction SilentlyContinue) {
        winget install --id Python.Python.3.12 --exact --silent --accept-package-agreements --accept-source-agreements | Out-Host
        if ($LASTEXITCODE -eq 0) {
            $pyCmd = Find-LexiPython
        }
    }
    if (-not $pyCmd) {
        throw "Python 3.11 or later is required. Install 64-bit Python from https://www.python.org/downloads/windows/ and run Lexi setup again."
    }
}

$installDir = Join-Path $env:LOCALAPPDATA "Lexi"
$venvDir = Join-Path $installDir ".venv"
$venvPython = Join-Path $venvDir "Scripts\python.exe"
$venvPythonW = Join-Path $venvDir "Scripts\pythonw.exe"
$stage = Join-Path $env:TEMP ("lexi-" + [Guid]::NewGuid().ToString("N"))

Write-Host "[2/5] Preparing Windows application files..."
$files = @("lexi_win_island.py", "lexi_win_actions.py", "lexi_win_drop.py", "requirements-windows.txt", "lexi_icon.png", "lexi.ico")
$isLocal = $PSScriptRoot -and (Test-Path (Join-Path $PSScriptRoot "lexi_win_island.py"))
New-Item -ItemType Directory -Path $installDir, $stage -Force | Out-Null
try {
    foreach ($file in $files) {
        $dest = Join-Path $stage $file
        if ($isLocal) {
            Copy-Item -LiteralPath (Join-Path $PSScriptRoot $file) -Destination $dest
        } else {
            $baseUrl = "https://raw.githubusercontent.com/shakeel-777/lexi-copilot/master/windows"
            Invoke-WebRequest -Uri "$baseUrl/$file" -OutFile $dest -UseBasicParsing
        }
    }

    Write-Host "[3/5] Installing and checking Lexi's Python runtime..."
    if (!(Test-Path -LiteralPath $venvPython -PathType Leaf)) {
        & $pyCmd -m venv $venvDir
        if ($LASTEXITCODE -ne 0) {
            throw "Could not create Lexi's virtual environment at $venvDir."
        }
    }
    $reqFile = Join-Path $stage "requirements-windows.txt"
    & $venvPython -m pip install -r $reqFile
    if ($LASTEXITCODE -ne 0) {
        throw "Lexi dependencies could not be installed. Check the pip error above and rerun setup."
    }
    if (!(Test-Path -LiteralPath $venvPythonW -PathType Leaf)) {
        throw "The Python launcher is missing at $venvPythonW."
    }

    & $venvPython (Join-Path $stage "lexi_win_island.py") --check
    if ($LASTEXITCODE -ne 0) {
        throw "Lexi could not initialize Qt. Check the error above and rerun setup."
    }
    foreach ($file in $files) {
        Copy-Item -LiteralPath (Join-Path $stage $file) -Destination (Join-Path $installDir $file) -Force
    }
} finally {
    Remove-Item -LiteralPath $stage -Recurse -Force -ErrorAction SilentlyContinue
}

if (-not $SkipOptionalSetup) {
    if (!(Get-Command scrcpy -ErrorAction SilentlyContinue) -and !(Test-Path "$env:LOCALAPPDATA\Programs\scrcpy\scrcpy.exe") -and !(Test-Path "C:\scrcpy\scrcpy.exe")) {
        if (Get-Command winget -ErrorAction SilentlyContinue) {
            winget install --id Genymobile.scrcpy --exact --silent --accept-package-agreements --accept-source-agreements
            if ($LASTEXITCODE -ne 0) {
                Write-Warning "Phone mirroring requires scrcpy. You can install it separately."
            }
        } else {
            Write-Warning "Phone mirroring requires scrcpy. You can install it separately."
        }
    }

    $principal = [Security.Principal.WindowsPrincipal]::new([Security.Principal.WindowsIdentity]::GetCurrent())
    if ($principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
        foreach ($rule in @(
            @{ Name = "Lexi Beam TCP (Port 7890)"; Protocol = "TCP"; Port = 7890 },
            @{ Name = "Lexi Beam UDP Beacon (Port 7891)"; Protocol = "UDP"; Port = 7891 }
        )) {
            try {
                $existing = Get-NetFirewallRule -DisplayName $rule.Name -ErrorAction SilentlyContinue
                if ($existing) {
                    $existing | Set-NetFirewallRule -Profile Private -RemoteAddress LocalSubnet
                } else {
                    New-NetFirewallRule -DisplayName $rule.Name -Direction Inbound -LocalPort $rule.Port -Protocol $rule.Protocol -Action Allow -Profile Private -RemoteAddress LocalSubnet | Out-Null
                }
            } catch {
                Write-Warning "Could not update the private-network firewall rule for $($rule.Protocol) $($rule.Port)."
            }
        }
    }
}

Write-Host "[4/5] Checking AI settings..."
$configPath = Join-Path $env:USERPROFILE ".lexi_config.json"
$config = [ordered]@{}
$previousConfig = @($configPath, (Join-Path $installDir ".lexi_config.json"), (Join-Path $installDir "config.json")) |
    Where-Object { Test-Path -LiteralPath $_ -PathType Leaf } | Select-Object -First 1

if ([string]::IsNullOrWhiteSpace($ApiKey) -and -not $previousConfig) {
    if ($env:GROQ_API_KEY -and (-not $Provider -or $Provider -eq "groq")) {
        $ApiKey = $env:GROQ_API_KEY
        $Provider = "groq"
    } elseif ($env:LEXI_API_KEY) {
        $ApiKey = $env:LEXI_API_KEY
    }
}

if (-not $previousConfig -and -not $ApiKey -and -not $Provider -and -not $Unattended -and -not [Console]::IsInputRedirected) {
    Write-Host "Configure an AI provider in Settings after Lexi starts. You can also use Ollama locally."
}

if ($ApiKey -or $Provider -or $Model -or $Force -or ($previousConfig -and $previousConfig -ne $configPath)) {
    if ($previousConfig) {
        $existingConfig = Get-Content -LiteralPath $previousConfig -Raw | ConvertFrom-Json
        if ($existingConfig -isnot [PSCustomObject]) {
            throw "Lexi expected a JSON object in $previousConfig. Settings were preserved."
        }
        foreach ($property in $existingConfig.PSObject.Properties) {
            $config[$property.Name] = $property.Value
        }
    }
    $key = $ApiKey.Trim()
    $prov = if ($Provider) { $Provider.Trim().ToLowerInvariant() } else { $config["provider"] }
    if (-not $Provider -and $key) {
        if ($key.StartsWith("gsk_")) { $prov = "groq" }
        elseif ($key.StartsWith("sk-or-")) { $prov = "openrouter" }
        elseif ($key.StartsWith("sk-proj-")) { $prov = "openai" }
    }
    if (-not $prov) { $prov = "deepseek" }

    $presets = @{
        deepseek = @("https://api.deepseek.com", "deepseek-flash")
        groq = @("https://api.groq.com/openai/v1", "llama-3.3-70b-versatile")
        openrouter = @("https://openrouter.ai/api/v1", "deepseek/deepseek-v4.1-flash")
        openai = @("https://api.openai.com/v1", "gpt-4o-mini")
        ollama = @("http://localhost:11434/v1", "llama3.2")
        omniroute = @("http://localhost:8000/v1", "deepseek/deepseek-chat")
    }
    if (-not $presets.ContainsKey($prov)) {
        throw "Unsupported AI provider: $prov."
    }

    $baseField = "${prov}_api_base"
    $modelField = "${prov}_model"
    $keyField = "${prov}_api_key"
    if ($config["provider"] -eq $prov) {
        if (!$config[$baseField]) { $config[$baseField] = $config["api_base"] }
        if (!$config[$modelField]) { $config[$modelField] = $config["model"] }
        if (!$config[$keyField]) { $config[$keyField] = $config["api_key"] }
    }
    if ($key) { $config[$keyField] = $key }
    if ($Model) { $config[$modelField] = $Model.Trim() }
    if (!$config[$baseField]) { $config[$baseField] = $presets[$prov][0] }
    if (!$config[$modelField]) { $config[$modelField] = $presets[$prov][1] }

    $config["provider"] = $prov
    $config["api_base"] = $config[$baseField]
    $config["model"] = $config[$modelField]
    $config["api_key"] = $config[$keyField]
    $configTemp = "$configPath.$([Guid]::NewGuid().ToString('N')).tmp"
    try {
        [IO.File]::WriteAllText($configTemp, ($config | ConvertTo-Json -Depth 10), [Text.UTF8Encoding]::new($false))
        if ([IO.File]::Exists($configPath)) {
            [IO.File]::Replace($configTemp, $configPath, [NullString]::Value)
        } else {
            [IO.File]::Move($configTemp, $configPath)
        }
    } finally {
        Remove-Item -LiteralPath $configTemp -Force -ErrorAction SilentlyContinue
    }
}

# 6. Create Desktop & Startup Shortcuts
Write-Host "[5/5] Creating Desktop & Startup shortcuts..." -ForegroundColor Yellow
$wsh = New-Object -ComObject WScript.Shell

# Desktop shortcut
$desktopLnk = Join-Path ([System.Environment]::GetFolderPath("Desktop")) "Lexi Copilot.lnk"
$sc = $wsh.CreateShortcut($desktopLnk)
$sc.TargetPath = $venvPythonW
$sc.Arguments = "`"$installDir\lexi_win_island.py`""
$sc.WorkingDirectory = $installDir
$sc.Description = "Lexi Dynamic Island Copilot"
if (Test-Path "$installDir\lexi.ico") {
    $sc.IconLocation = "$installDir\lexi.ico,0"
}
$sc.Save()

# Windows Startup shortcut (Auto-start on boot)
$startupFolder = [System.Environment]::GetFolderPath("Startup")
$startupLnk = Join-Path $startupFolder "Lexi Copilot.lnk"
$sc2 = $wsh.CreateShortcut($startupLnk)
$sc2.TargetPath = $venvPythonW
$sc2.Arguments = "`"$installDir\lexi_win_island.py`""
$sc2.WorkingDirectory = $installDir
$sc2.Description = "Lexi Dynamic Island Copilot"
if (Test-Path "$installDir\lexi.ico") {
    $sc2.IconLocation = "$installDir\lexi.ico,0"
}
$sc2.Save()

Write-Host "      [OK] Shortcuts created on Desktop and Windows Startup." -ForegroundColor Green

if (-not $NoLaunch) {
    Start-Process -FilePath $venvPythonW -ArgumentList ('"' + (Join-Path $installDir "lexi_win_island.py") + '"') -WorkingDirectory $installDir
}
Write-Host "Lexi Copilot is installed. Open it from the Desktop shortcut."
