# PowerShell profile gerenciado pelo dev-env-setup (Windows + WSL)
# Usa Starship por padrão, com alternância opcional via $env:DEV_PROMPT_PROVIDER (starship | oh-my-posh)

# ═══════════════════════════════════════════════════════════
# SSH Agent — Windows OpenSSH Service
# ═══════════════════════════════════════════════════════════

# Git deve usar o OpenSSH do Windows (não o bundled no Git Bash)
$windowsSsh = "C:/Windows/System32/OpenSSH/ssh.exe"
if (Test-Path $windowsSsh) {
    $env:GIT_SSH = $windowsSsh
}

$ripgrepConfig = Join-Path $env:USERPROFILE '.ripgreprc'
if (Test-Path $ripgrepConfig) { $env:RIPGREP_CONFIG_PATH = $ripgrepConfig }

# O serviço fica automático pelo windows/configuration.winget. Aqui só carrega
# as chaves id_* quando o agent está vazio (ssh-add -l sai 1): o agent do
# Windows guarda as chaves entre reboots, então isso roda uma vez, não a cada shell.
if ((Get-Service ssh-agent -ErrorAction SilentlyContinue).Status -eq 'Running') {
    ssh-add -l *> $null
    if ($LASTEXITCODE -eq 1) {
        Get-ChildItem (Join-Path $env:USERPROFILE ".ssh/id_*") -File -ErrorAction SilentlyContinue |
            Where-Object { $_.Extension -ne '.pub' } |
            ForEach-Object { ssh-add $_.FullName }
    }
}

function Initialize-StarshipPrompt {
    if (Get-Command starship -ErrorAction SilentlyContinue) {
        Invoke-Expression (& starship init powershell)
        return $true
    }
    return $false
}

# Observação: os arquivos fullstack-dev.omp.json e dev-env-theme.omp.json NÃO são criados pelo script.
# Copie manualmente seus temas Oh My Posh para esses caminhos caso queira usá-los.
function Initialize-OhMyPoshPrompt {
    if (-not (Get-Command oh-my-posh -ErrorAction SilentlyContinue)) {
        return $false
    }

    $themeCandidates = @(
        @{
            Path = $env:DEV_OMP_THEME
            Note = "Tema definido em DEV_OMP_THEME (caminho completo)"
        },
        @{
            Path = "$env:USERPROFILE\.config\omp\fullstack-dev.omp.json"
            Note = "Tema personalizado em %USERPROFILE%\.config\omp"
        },
        @{
            Path = "$env:LOCALAPPDATA\Programs\oh-my-posh\themes\dev-env-theme.omp.json"
            Note = "Tema dev-env (copie aqui se quiser usá-lo)"
        }
    )

    foreach ($candidate in $themeCandidates) {
        if (-not [string]::IsNullOrWhiteSpace($candidate.Path) -and (Test-Path $candidate.Path)) {
            oh-my-posh init pwsh --config $candidate.Path | Invoke-Expression
            return $true
        }
        Write-Verbose "Tema Oh My Posh não encontrado: $($candidate.Note) -> $($candidate.Path)"
    }

    if ($env:POSH_THEMES_PATH) {
        $defaultTheme = Join-Path $env:POSH_THEMES_PATH "jandedobbeleer.omp.json"
        if (Test-Path $defaultTheme) {
            oh-my-posh init pwsh --config $defaultTheme | Invoke-Expression
            return $true
        }
    }

    return $false
}

function Set-DevPromptTheme {
    param(
        [ValidateSet("starship", "oh-my-posh")]
        [string]$Name,
        [switch]$Persist
    )

    $env:DEV_PROMPT_PROVIDER = $Name
    if ($Persist) {
        [Environment]::SetEnvironmentVariable("DEV_PROMPT_PROVIDER", $Name, "User")
    }
    Write-Host "Prompt configurado para '$Name'. Reinicie o terminal para aplicar completamente." -ForegroundColor Green
}

<# ------------------------------ Prompt Setup ------------------------------ #>
$promptPreference = $env:DEV_PROMPT_PROVIDER
if ([string]::IsNullOrWhiteSpace($promptPreference)) {
    $promptPreference = "starship"
}
$promptPreference = $promptPreference.ToLowerInvariant()

switch ($promptPreference) {
    "oh-my-posh" {
        if (-not (Initialize-OhMyPoshPrompt)) {
            Write-Warning "Oh My Posh indisponível. Tentando Starship..."
            if (-not (Initialize-StarshipPrompt)) {
                Write-Warning "Starship também indisponível. Usando prompt padrão do PowerShell."
            }
        }
    }
    default {
        if (-not (Initialize-StarshipPrompt)) {
            Write-Warning "Starship indisponível. Tentando Oh My Posh..."
            if (-not (Initialize-OhMyPoshPrompt)) {
                Write-Warning "Oh My Posh também indisponível. Usando prompt padrão do PowerShell."
            }
        }
    }
}

<# --------------------------- PSReadLine Setup ----------------------------- #>
# O PowerShell 7 já carrega o PSReadLine; Get-Module -ListAvailable varria o
# PSModulePath (no OneDrive) a cada abertura.
Set-PSReadLineOption -EditMode Emacs
Set-PSReadLineOption -BellStyle None
# Predição exige terminal com VT e saída não redirecionada; fora disso (tarefas
# do VS Code, pipes) lançava erro e abortava o resto do perfil.
if ($Host.UI.SupportsVirtualTerminal -and -not [Console]::IsOutputRedirected) {
    Set-PSReadLineOption -PredictionSource HistoryAndPlugin
    Set-PSReadLineOption -PredictionViewStyle ListView
}
Set-PSReadLineKeyHandler -Key UpArrow -Function HistorySearchBackward
Set-PSReadLineKeyHandler -Key DownArrow -Function HistorySearchForward
Set-PSReadLineKeyHandler -Key Tab -Function MenuComplete
Set-PSReadLineKeyHandler -Key Ctrl+f -Function ForwardWord

<# ------------------------ Package Manager Hooks --------------------------- #>
$ChocolateyProfile = "$env:ChocolateyInstall\helpers\chocolateyProfile.psm1"
if (Test-Path $ChocolateyProfile) {
    Import-Module $ChocolateyProfile
}

Import-Module Microsoft.WinGet.CommandNotFound -ErrorAction SilentlyContinue

<# ----------------------- Runtime & Tool Activation ------------------------ #>
# Out-String junta o script num texto só: passado por pipe direto, o
# Invoke-Expression recebe linha por linha e quebra em todo bloco { }.
if (Get-Command mise -ErrorAction SilentlyContinue) {
    (& mise activate pwsh) | Out-String | Invoke-Expression
}

if (Get-Command direnv -ErrorAction SilentlyContinue) {
    (& direnv hook pwsh) | Out-String | Invoke-Expression
}

if (Get-Command zoxide -ErrorAction SilentlyContinue) {
    (& zoxide init powershell) | Out-String | Invoke-Expression
}

Import-Module Terminal-Icons -ErrorAction SilentlyContinue

# Completions do carapace (as mesmas em zsh, fish, nushell e pwsh)
if (Get-Command carapace -ErrorAction SilentlyContinue) {
    (& carapace _carapace powershell) | Out-String | Invoke-Expression
}

<# ---------------------------- Helper Functions ---------------------------- #>
# Alias tem precedência sobre função no PowerShell: sem remover os nativos
# (gc=Get-Content, gp=Get-ItemProperty, gl=Get-Location, ni=New-Item, ls, cat),
# as funções abaixo nunca rodam. Os nomes ficam iguais aos atalhos do zsh/fish.
foreach ($nativo in 'ls', 'cat', 'gc', 'gp', 'gl', 'ni') {
    if (Test-Path "Alias:$nativo") { Remove-Item "Alias:$nativo" -Force }
}

function Test-Command {
    param([string]$Name)
    return [bool](Get-Command $Name -ErrorAction SilentlyContinue)
}

function ls {
    if (Test-Command "eza") {
        eza --icons @args
    } else {
        Get-ChildItem @args
    }
}

function ll {
    if (Test-Command "eza") {
        eza --icons -l --git @args
    } else {
        Get-ChildItem -Force @args
    }
}

function la {
    if (Test-Command "eza") {
        eza --icons -la @args
    } else {
        Get-ChildItem -Force @args
    }
}

function cat {
    if (Test-Command "bat") {
        bat --paging=never @args
    } else {
        Get-Content @args
    }
}

Set-Alias -Name g -Value git
Set-Alias -Name lg -Value lazygit
Set-Alias -Name vim -Value nvim

function mkcd {
    param([string]$Path)
    if (-not $Path) {
        Write-Warning "Usage: mkcd <directory>"
        return
    }
    New-Item -ItemType Directory -Force -Path $Path | Out-Null
    Set-Location $Path
}

<# ----------------------------- Git Helpers -------------------------------- #>
function gs { git status @args }
function ga { git add @args }
function gc { git commit -m @args }
function gp { git push @args }
function gl { git log --oneline --graph @args }
function gco { git checkout @args }
function gb { git branch @args }

<# --------------------------- Node / React --------------------------------- #>
function ni { npm install @args }
function nr { npm run @args }
function ns { npm start @args }
function nt { npm test @args }
function nb { npm run build @args }
function nx { npx @args }

<# ------------------------------ Python ------------------------------------ #>
function pip3 { python -m pip @args }
function venv { python -m venv @args }
function activate { .\venv\Scripts\Activate.ps1 }

<# ---------------------------- PHP / Laravel ------------------------------- #>
function art { php artisan @args }
function serve { php artisan serve @args }
function migrate { php artisan migrate @args }
function tinker { php artisan tinker @args }

<# ------------------------------- Docker ----------------------------------- #>
function dps { docker ps @args }
function dimg { docker images @args }
function drun { docker run @args }
function dexec { docker exec -it @args }
function dcompose { docker compose @args }
function dup { docker compose up -d @args }
function ddown { docker compose down @args }

<# -------------------------- Navegação Rápida ------------------------------ #>
function .. { Set-Location .. }
function ... { Set-Location ..\.. }
function .... { Set-Location ..\..\.. }

<# ------------------------- Servidores Locais ------------------------------ #>
function dev-react { npm start }
function dev-next { npm run dev }
function dev-laravel { php artisan serve }
function dev-django { python manage.py runserver }

<# --------------------------- Projetos Rápidos ----------------------------- #>
function create-react { npx create-react-app @args }
function create-next { npx create-next-app@latest @args }
function create-laravel { composer create-project laravel/laravel @args }

<# ----------------------------- Ambiente ---------------------------------- #>
function env-node { $env:NODE_ENV = "development" }
function env-prod { $env:NODE_ENV = "production" }

