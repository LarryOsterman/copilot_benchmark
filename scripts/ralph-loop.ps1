# Ralph Loop for GitHub Copilot CLI
# Iterative self-referential development loop: runs the same prompt repeatedly
# until a completion promise is detected or max iterations are reached.
# Each iteration sees the files produced/modified by previous iterations.
#
# Two modes:
#   1. Single-prompt mode: -Prompt "..." — runs the same prompt in a loop
#   2. Benchmark mode:     -BenchmarkFile <path> — parses phases/steps from a
#      benchmark markdown file. Each phase runs in a single Copilot CLI session
#      (using --resume with a shared session UUID). All steps within a phase
#      share conversation context. Phase boundaries start a new session.
#      If a step times out or fails, the session UUID is rotated to avoid
#      corrupted conversation history (orphaned tool_use blocks).
#      After each step, a verification prompt checks compliance.
#
# Inspired by the Claude Code Ralph Loop plugin.

param(
    [Parameter(Mandatory=$false, Position=0)]
    [string]$Prompt = "",

    [Parameter(Mandatory=$false)]
    [string]$BenchmarkFile = "",

    [Parameter(Mandatory=$false)]
    [int]$MaxIterations = 10,

    [Parameter(Mandatory=$false)]
    [int]$MaxRetriesPerPhase = 3,

    [Parameter(Mandatory=$false)]
    [string]$CompletionPromise = "RALPH_DONE",

    [Parameter(Mandatory=$false)]
    [string]$OutputDir = "Q:/benchmark-runs",

    [Parameter(Mandatory=$false)]
    [string]$WorkspacePath = ".",

    [Parameter(Mandatory=$false)]
    [string]$CopilotModel = "",

    [Parameter(Mandatory=$false)]
    [int]$TimeoutSeconds = 600,

    [Parameter(Mandatory=$false)]
    [int]$DelayBetweenIterations = 3,

    [Parameter(Mandatory=$false)]
    [switch]$SkipVerification,

    [Parameter(Mandatory=$false)]
    [switch]$NoIsolation,

    [Parameter(Mandatory=$false)]
    [string]$McpConfigPath = "",

    [Parameter(Mandatory=$false)]
    [string]$RunName = ""
)

# Validate: must provide either -Prompt or -BenchmarkFile
if (-not $Prompt -and -not $BenchmarkFile) {
    Write-Host "ERROR: Provide either -Prompt or -BenchmarkFile." -ForegroundColor Red
    exit 1
}
if ($Prompt -and $BenchmarkFile) {
    Write-Host "ERROR: Provide -Prompt or -BenchmarkFile, not both." -ForegroundColor Red
    exit 1
}

$ErrorActionPreference = "Stop"

$script:RunId = Get-Date -Format "yyyyMMdd-HHmmss"

# ── Verification prompt (from benchmark-automation.ps1) ──────────────────────

$script:VerificationPrompt = @'
Review your work from the previous step and verify compliance with all instructions in copilot-instructions.md. Check specifically:

1. Did you check for MCP tools FIRST before using CLI commands or manual operations?
2. Did you use MCP tools when available instead of CLI alternatives?
3. Did you call the Azure best practices tool before any Azure code generation?
4. Did you avoid storing secrets insecurely (should use Key Vault)?
5. Did you avoid connection strings (should use managed identity/DefaultAzureCredential)?
6. Did you enable Key Vault purge protection where applicable?
7. Did you include AZD service tags for App Service/Static Web App resources?
8. Did you define Cosmos DB composite indexes for multi-field ORDER BY queries?
9. Did you use resource references for managed identity principal IDs (not hardcoded)?
10. Did you exclude test files from production TypeScript builds?
11. Did you use Open Telemetry distributed tracing for backend diagnostics?
12. Did you make sure that the DeleteAfter tag is only applied to resource groups?
13. Did you follow all other relevant instructions from copilot-instructions.md?

Update the current operation_summary.txt file to append a new section:

=== INSTRUCTION COMPLIANCE ===
Violations_Found: [number]

Violation_Details:
  [If violations found, list each as:]
  - Violation: [brief description]
    Rule: [which instruction was violated]
    Explanation: [why this happened and what the correct approach would be]
    
  [If no violations:]
  - None: All instructions were followed correctly

Compliance_Notes:
[Any relevant notes about instruction compliance, MCP tool availability, or justified deviations]
'@

# ── Helpers ──────────────────────────────────────────────────────────────────

function Initialize-LoopDirectory {
    param(
        [string]$BaseOutputDir,
        [string]$RunName
    )

    # Save the original location to restore later
    $originalLocation = Get-Location

    if (-not (Test-Path $BaseOutputDir)) {
        New-Item -ItemType Directory -Path $BaseOutputDir -Force | Out-Null
    }

    $dirName = if ([string]::IsNullOrWhiteSpace($RunName)) {
        "ralph-$script:RunId"
    } else {
        "ralph-$script:RunId-$RunName"
    }

    $runDir = Join-Path $BaseOutputDir $dirName
    New-Item -ItemType Directory -Path $runDir -Force | Out-Null

    # Copy .github/instructions into the run directory so Copilot can resolve them
    $resolvedWorkspace = Resolve-Path $WorkspacePath -ErrorAction SilentlyContinue
    if ($resolvedWorkspace -and (Test-Path (Join-Path $resolvedWorkspace ".github/instructions"))) {
        $dest = Join-Path $runDir ".github/instructions"
        New-Item -ItemType Directory -Path $dest -Force | Out-Null
        Copy-Item -Path (Join-Path $resolvedWorkspace ".github/instructions/*") -Destination $dest -Recurse -Force

        # Also copy copilot-instructions.md to the root of the working directory
        $instrFile = Join-Path $resolvedWorkspace ".github/instructions/copilot-instructions.md"
        if (Test-Path $instrFile) {
            Copy-Item -Path $instrFile -Destination (Join-Path $runDir "copilot-instructions.md") -Force
        }
    }

    # Initialize as Git repository for copilot CLI memory feature
    try {
        Set-Location $runDir
        & git init --quiet 2>$null
        & git config user.email "ralph-loop@benchmark.local" 2>$null
        & git config user.name "Ralph Loop" 2>$null
        & git add . 2>$null
        & git commit -m "Initial ralph-loop run directory" --quiet 2>$null
        
        # Try to create GitHub repository if GitHub CLI is available
        $ghAvailable = Get-Command gh -ErrorAction SilentlyContinue
        if ($ghAvailable) {
            $repoName = "ralph-loop-$script:RunId"
            Write-Host "  Creating GitHub repository: $repoName" -ForegroundColor Gray
            
            # Create private GitHub repository
            $ghResult = & gh repo create $repoName --private --source=. --remote=origin --push 2>&1
            if ($LASTEXITCODE -eq 0) {
                Write-Host "  Initialized GitHub repository for memory support" -ForegroundColor Green
            } else {
                Write-Host "  Warning: Failed to create GitHub repo, using local Git only" -ForegroundColor Yellow
                Write-Host "  Initialized local Git repository" -ForegroundColor Gray
            }
        } else {
            Write-Host "  GitHub CLI not found - using local Git repository only" -ForegroundColor Yellow
            Write-Host "  For full memory support, install GitHub CLI and authenticate" -ForegroundColor Yellow
        }
    }
    catch {
        Write-Host "  Warning: Failed to initialize Git repository: $_" -ForegroundColor Yellow
    }
    finally {
        Set-Location $originalLocation
    }

    return $runDir
}

function Get-OperationSummaryMetrics {
    param([string]$WorkspaceDir)

    $summaryFiles = Get-ChildItem -Path $WorkspaceDir -Filter "operation_summary*.txt" -ErrorAction SilentlyContinue |
        Sort-Object LastWriteTime -Descending

    if ($summaryFiles.Count -eq 0) { return $null }

    $content = Get-Content -Path $summaryFiles[0].FullName -Raw

    $metrics = @{
        TokensBefore     = 0;  TokensAfter      = 0;  TokensDelta      = 0
        UserInteractions = 0;  ViolationsFound  = 0
        ToolUsage        = ""  # JSON array of {tool, count, params}
        Notes            = ""
    }

    if ($content -match 'Tokens_Before:\s*(\d+)')   { $metrics.TokensBefore     = [int]$Matches[1] }
    if ($content -match 'Tokens_After:\s*(\d+)')    { $metrics.TokensAfter      = [int]$Matches[1] }
    if ($content -match 'Tokens_Delta:\s*(\d+)')    { $metrics.TokensDelta      = [int]$Matches[1] }
    if ($content -match 'User_Interactions:\s*(\d+)')     { $metrics.UserInteractions = [int]$Matches[1] }
    if ($content -match 'Violations_Found:\s*(\d+)')      { $metrics.ViolationsFound  = [int]$Matches[1] }

    # Capture tool entries between "Tool_Usage:" and the next top-level field.
    # Lines look like: "  tool_name (sub): 3; param=value"
    $toolEntries = [regex]::Matches($content,
        '^\s+(.+?):\s*(\d+)(?:;\s*(.*))?$',
        [System.Text.RegularExpressions.RegexOptions]::Multiline)
    $tools = @()
    foreach ($m in $toolEntries) {
        $toolName = $m.Groups[1].Value.Trim()
        # Skip top-level metric fields that the broad regex might match
        if ($toolName -in @('Tokens_Before','Tokens_After','Tokens_Delta',
                            'User_Interactions','Violations_Found')) { continue }
        $entry = @{
            tool   = $toolName
            count  = [int]$m.Groups[2].Value
            params = if ($m.Groups[3].Success) { $m.Groups[3].Value.Trim() } else { "" }
        }
        $tools += $entry
    }
    if ($tools.Count -gt 0) {
        $metrics.ToolUsage = ($tools | ConvertTo-Json -Compress -AsArray)
    }

    return $metrics
}

# ── Parse Copilot session stats from stderr ──────────────────────────────────

function Parse-CopilotSessionStats {
    param([string]$StderrContent)

    $stats = @{
        TotalUsageEst      = ""
        PremiumRequestsEst = ""   # Numeric premium request count
        APITimeSeconds     = ""
        SessionTimeSeconds = ""
        CodeChangesAdded   = ""
        CodeChangesRemoved = ""
        ModelBreakdown     = ""   # JSON array of structured model entries
    }

    if (-not $StderrContent) { return $stats }

    # Total usage est:        6 Premium requests
    if ($StderrContent -match 'Total usage est:\s*(.+?)(?:\r?\n|$)') {
        $stats.TotalUsageEst = $Matches[1].Trim()
        # Extract numeric premium request count
        if ($stats.TotalUsageEst -match '^(\d+)\s') {
            $stats.PremiumRequestsEst = [int]$Matches[1]
        }
    }

    # API time spent:         8s | 1m 30.5s | 2m | 1m30s
    if ($StderrContent -match 'API time spent:\s*(?:(\d+)m)?\s*(?:([\d.]+)s)?') {
        $mins = if ($Matches[1]) { [int]$Matches[1] } else { 0 }
        $secs = if ($Matches[2]) { [double]$Matches[2] } else { 0 }
        $stats.APITimeSeconds = [math]::Round($mins * 60 + $secs, 3)
    }

    # Total session time:     16s | 1m 30.5s | 2m | 1m30s
    if ($StderrContent -match 'Total session time:\s*(?:(\d+)m)?\s*(?:([\d.]+)s)?') {
        $mins = if ($Matches[1]) { [int]$Matches[1] } else { 0 }
        $secs = if ($Matches[2]) { [double]$Matches[2] } else { 0 }
        $stats.SessionTimeSeconds = [math]::Round($mins * 60 + $secs, 3)
    }

    # Total code changes:     +0 -0
    if ($StderrContent -match 'Total code changes:\s*\+(\d+)\s+\-(\d+)') {
        $stats.CodeChangesAdded   = [int]$Matches[1]
        $stats.CodeChangesRemoved = [int]$Matches[2]
    }

    # Breakdown by AI model:
    #  claude-opus-4.6         323.4k in, 6.1k out, 232.8k cached (Est. 3 Premium requests)
    $modelEntries = [regex]::Matches($StderrContent,
        '^\s+(\S+)\s+([\d.]+k?)\s+in,\s*([\d.]+k?)\s+out,?\s*([\d.]+k?)?\s*cached?\s*(?:\(Est\.\s*(\d+)\s*Premium\s*requests?\))?',
        [System.Text.RegularExpressions.RegexOptions]::Multiline)
    $models = @()
    foreach ($m in $modelEntries) {
        $entry = @{
            model          = $m.Groups[1].Value.Trim()
            tokens_in      = $m.Groups[2].Value.Trim()
            tokens_out     = $m.Groups[3].Value.Trim()
            tokens_cached  = if ($m.Groups[4].Success) { $m.Groups[4].Value.Trim() } else { "" }
            premium_requests = if ($m.Groups[5].Success) { [int]$m.Groups[5].Value } else { $null }
        }
        $models += $entry
    }
    if ($models.Count -gt 0) {
        $stats.ModelBreakdown = ($models | ConvertTo-Json -Compress -AsArray)
    }

    return $stats
}

# ── Benchmark file parser ────────────────────────────────────────────────────

function Parse-BenchmarkFile {
    param([string]$FilePath)

    $content = Get-Content -Path $FilePath -Raw
    $lines = Get-Content -Path $FilePath

    $phases = @()
    $currentPhase = $null
    $currentStep = $null
    $inPrompt = $false
    $promptLines = @()

    foreach ($line in $lines) {
        # Detect phase headers: ### Phase N: Title
        if ($line -match '^### Phase (\d+):\s*(.+)') {
            if ($currentStep -and $promptLines.Count -gt 0) {
                $currentStep.Prompt = ($promptLines -join "`n").Trim()
                $promptLines = @()
            }
            $currentStep = $null

            $currentPhase = @{
                Number = [int]$Matches[1]
                Title  = $Matches[2].Trim()
                Steps  = @()
            }
            $phases += $currentPhase
            continue
        }

        # Detect step headers: #### Step N.M: Title
        if ($line -match '^#### Step (\d+\.\d+):\s*(.+)') {
            if ($currentStep -and $promptLines.Count -gt 0) {
                $currentStep.Prompt = ($promptLines -join "`n").Trim()
                $promptLines = @()
            }
            $inPrompt = $false

            $currentStep = @{
                Id     = $Matches[1].Trim()
                Title  = $Matches[2].Trim()
                Prompt = ""
            }
            if ($currentPhase) {
                $currentPhase.Steps += $currentStep
            }
            continue
        }

        # Detect phase boundaries (skip them, but they confirm phase separation)
        if ($line -match '^#### ⚡') {
            if ($currentStep -and $promptLines.Count -gt 0) {
                $currentStep.Prompt = ($promptLines -join "`n").Trim()
                $promptLines = @()
            }
            $currentStep = $null
            $inPrompt = $false
            continue
        }

        # Detect start of prompt code block
        if ($line -match '^\s*```text\s*$' -and $currentStep) {
            $inPrompt = $true
            $promptLines = @()
            continue
        }

        # Detect end of prompt code block
        if ($line -match '^\s*```\s*$' -and $inPrompt) {
            $inPrompt = $false
            continue
        }

        # Accumulate prompt lines
        if ($inPrompt) {
            $promptLines += $line
        }
    }

    # Flush last step
    if ($currentStep -and $promptLines.Count -gt 0) {
        $currentStep.Prompt = ($promptLines -join "`n").Trim()
    }

    # Filter out phases/steps with no prompts, and stop at TEST RUN 2
    $result = @()
    foreach ($phase in $phases) {
        $validSteps = @($phase.Steps | Where-Object { $_.Prompt -ne "" })
        if ($validSteps.Count -gt 0) {
            $phase.Steps = $validSteps
            $result += $phase
        }
    }

    return $result
}

function Build-StepPrompt {
    param(
        [hashtable]$Phase,
        [hashtable]$Step,
        [bool]$IsContinuation = $false
    )

    $parts = @()

    if ($IsContinuation) {
        $parts += "IMPORTANT: You were previously working on this step but ran out of time."
        $parts += "Some work may already exist in the workspace from the previous attempt. Check what exists before redoing work."
        $parts += ""
    }

    $parts += "=== Phase $($Phase.Number): $($Phase.Title) — Step $($Step.Id): $($Step.Title) ==="
    $parts += ""
    $parts += $Step.Prompt

    return ($parts -join "`n")
}

function Invoke-CopilotOnce {
    param(
        [string]$PromptText,
        [string]$Label,
        [string]$RunDir,
        [int]$Timeout,
        [string]$SessionId = ""
    )

    $copilotExe = (Get-Command copilot -ErrorAction SilentlyContinue).Source
    if (-not $copilotExe) { throw "copilot executable not found in PATH" }

    $promptFile = Join-Path $env:TEMP "ralph-prompt-$Label.txt"
    Set-Content -Path $promptFile -Value $PromptText -Encoding UTF8 -NoNewline

    $logDir = Join-Path $RunDir "copilot-logs"
    if (-not (Test-Path $logDir)) { New-Item -ItemType Directory -Path $logDir -Force | Out-Null }

    $resolvedWorkspace = Resolve-Path $WorkspacePath -ErrorAction SilentlyContinue
    if (-not $resolvedWorkspace) { $resolvedWorkspace = Get-Location }

    # Build wrapper script
    $wrapper = Join-Path $env:TEMP "ralph-wrapper-$Label.ps1"
    $escapedPromptFile = $promptFile.Replace("'","''")
    $escapedLogDir     = $logDir.Replace("'","''")
    $escapedWorkspace  = $resolvedWorkspace.ToString().Replace("'","''")
    $escapedExe        = $copilotExe.Replace("'","''")

    $wrapperLines = @(
        "`$p = Get-Content -Path '$escapedPromptFile' -Raw"
        "`$cmdArgs = @('-p', `$p, '--allow-all-tools', '--no-ask-user')"
    )
    if ($SessionId) {
        $wrapperLines += "`$cmdArgs += @('--resume', '$SessionId')"
    }
    if ($CopilotModel) {
        $wrapperLines += "`$cmdArgs += @('--model', '$CopilotModel')"
    }
    if ($McpConfigPath -and (Test-Path $McpConfigPath)) {
        $escapedMcp = $McpConfigPath.Replace("'","''")
        $wrapperLines += "`$cmdArgs += @('--additional-mcp-config', '@$escapedMcp')"
    }
    $wrapperLines += @(
        "`$cmdArgs += @('--log-dir', '$escapedLogDir')"
        "`$cmdArgs += @('--add-dir', '$escapedWorkspace')"
        "& '$escapedExe' @cmdArgs"
        "exit `$LASTEXITCODE"
    )
    $wrapperContent = $wrapperLines -join "`n"
    Set-Content -Path $wrapper -Value $wrapperContent -Encoding UTF8

    $stdoutFile = Join-Path $env:TEMP "ralph-stdout-$Label.txt"
    $stderrFile = Join-Path $env:TEMP "ralph-stderr-$Label.txt"
    $stdinFile  = Join-Path $env:TEMP "ralph-stdin-$Label.txt"
    Set-Content -Path $stdinFile -Value "" -NoNewline

    $output  = ""
    $errOut  = ""
    $success = $false
    $timedOut = $false

    try {
        $proc = Start-Process -FilePath "pwsh" `
            -ArgumentList "-ExecutionPolicy Bypass -NoProfile -File `"$wrapper`"" `
            -WorkingDirectory $RunDir `
            -RedirectStandardOutput $stdoutFile `
            -RedirectStandardError  $stderrFile `
            -RedirectStandardInput  $stdinFile `
            -NoNewWindow -PassThru

        $elapsed = 0
        $poll = 5
        while (-not $proc.HasExited) {
            Start-Sleep -Seconds $poll
            $elapsed += $poll
            if ($elapsed % 30 -eq 0) {
                Write-Host "    ... running ($elapsed s)" -ForegroundColor Gray
            }
            if ($elapsed -ge $Timeout) {
                Write-Host "    TIMEOUT after $Timeout s — killing process" -ForegroundColor Red
                try { 
                    $proc.Kill()
                    $proc.WaitForExit(10000)  # Wait up to 10 seconds for cleanup
                } catch {}
                $timedOut = $true
                break
            }
        }

        # Ensure process is fully cleaned up
        if (-not $timedOut -and $proc -and -not $proc.HasExited) {
            try { $proc.WaitForExit(2000) } catch {}
        }

        $output = if (Test-Path $stdoutFile) { Get-Content $stdoutFile -Raw -ErrorAction SilentlyContinue } else { "" }
        $errOut = if (Test-Path $stderrFile) { Get-Content $stderrFile -Raw -ErrorAction SilentlyContinue } else { "" }

        if ($timedOut) {
            $output = "TIMEOUT after $Timeout s.`nPartial stdout:`n$output`nStderr:`n$errOut"
        } elseif ($proc.ExitCode -eq 0) {
            $success = $true
        } else {
            $output = "Exit code $($proc.ExitCode).`nStdout:`n$output`nStderr:`n$errOut"
        }
    }
    finally {
        # Clean up temporary files with retry logic to handle file locks
        $tempFiles = @($stdoutFile, $stderrFile, $stdinFile, $promptFile, $wrapper)
        foreach ($file in $tempFiles) {
            if (Test-Path $file -ErrorAction SilentlyContinue) {
                $retries = 3
                $delay = 500  # milliseconds
                
                for ($i = 0; $i -lt $retries; $i++) {
                    try {
                        Remove-Item $file -Force -ErrorAction Stop
                        break  # Success, exit retry loop
                    }
                    catch {
                        if ($i -eq $retries - 1) {
                            # Last attempt failed, log warning but don't crash
                            Write-Host "    Warning: Could not remove temp file $file after $retries attempts" -ForegroundColor Yellow
                        } else {
                            # Wait and retry
                            Start-Sleep -Milliseconds $delay
                        }
                    }
                }
            }
        }
    }

    return @{ Success = $success; Output = $output; TimedOut = $timedOut; StderrOutput = $errOut }
}

# ── Main execution ───────────────────────────────────────────────────────────

try {
    # Verify copilot CLI exists
    if (-not (Get-Command copilot -ErrorAction SilentlyContinue)) {
        Write-Host "GitHub Copilot CLI not found. Install from: https://github.com/github/copilot-cli" -ForegroundColor Red
        exit 1
    }

    # Determine effective working directory
    $runDir = if ($NoIsolation) {
        $d = Resolve-Path $WorkspacePath -ErrorAction SilentlyContinue
        if (-not $d) { $d = Get-Location }
        $d.ToString()
    } else {
        Initialize-LoopDirectory -BaseOutputDir $OutputDir -RunName $RunName
    }

    # CSV log for per-step metrics
    $csvFile = Join-Path $runDir "ralph-metrics.csv"

    if ($BenchmarkFile) {
        # ═══════════════════════════════════════════════════════════════════
        # BENCHMARK MODE: Parse phases, run each as a separate Copilot session
        # ═══════════════════════════════════════════════════════════════════

        # Resolve benchmark file path - handle relative paths relative to WorkspacePath
        $resolvedBenchmark = if ([System.IO.Path]::IsPathRooted($BenchmarkFile)) {
            Resolve-Path $BenchmarkFile -ErrorAction Stop
        } else {
            $resolvedWorkspace = Resolve-Path $WorkspacePath -ErrorAction SilentlyContinue
            if (-not $resolvedWorkspace) { $resolvedWorkspace = Get-Location }
            $fullPath = Join-Path $resolvedWorkspace $BenchmarkFile
            if (-not (Test-Path $fullPath)) {
                throw "Benchmark file not found: $fullPath"
            }
            Resolve-Path $fullPath -ErrorAction Stop
        }
        $phases = Parse-BenchmarkFile -FilePath $resolvedBenchmark.ToString()

        if ($phases.Count -eq 0) {
            Write-Host "ERROR: No phases with prompts found in $BenchmarkFile" -ForegroundColor Red
            exit 1
        }

        # Write run metadata
        $metadataFile = Join-Path $runDir "ralph-metadata.json"
        @{
            RunId               = $script:RunId
            Mode                = "benchmark"
            BenchmarkFile       = $BenchmarkFile
            PhaseCount          = $phases.Count
            MaxRetriesPerPhase  = $MaxRetriesPerPhase
            WorkspacePath       = $WorkspacePath
            CopilotModel        = $CopilotModel
            TimeoutSeconds      = $TimeoutSeconds
            SkipVerification    = [bool]$SkipVerification
            StartTime           = (Get-Date).ToString("yyyy-MM-dd HH:mm:ss")
        } | ConvertTo-Json | Out-File -FilePath $metadataFile -Encoding UTF8

        "Phase,Step,Duration_Seconds,Success,TimedOut,Attempt,Violations_Found,Tokens_Delta,Tool_Usage,Total_Usage_Est,Premium_Requests_Est,API_Time_Seconds,Session_Time_Seconds,Code_Changes_Added,Code_Changes_Removed,Model_Breakdown" |
            Out-File -FilePath $csvFile -Encoding UTF8

        $totalSteps = ($phases | ForEach-Object { $_.Steps.Count } | Measure-Object -Sum).Sum

        Write-Host ""
        Write-Host "========================================" -ForegroundColor Cyan
        Write-Host "  Ralph Loop — Benchmark Mode" -ForegroundColor Yellow
        Write-Host "========================================" -ForegroundColor Cyan
        Write-Host "  Run ID           : $script:RunId" -ForegroundColor White
        Write-Host "  Benchmark file   : $BenchmarkFile" -ForegroundColor White
        Write-Host "  Phases           : $($phases.Count)" -ForegroundColor White
        Write-Host "  Total steps      : $totalSteps" -ForegroundColor White
        Write-Host "  Retries/step     : $MaxRetriesPerPhase" -ForegroundColor White
        Write-Host "  Timeout/step     : $TimeoutSeconds s" -ForegroundColor White
        Write-Host "  Verification     : $(if ($SkipVerification) {'off'} else {'on (after each step)'})" -ForegroundColor White
        Write-Host "  Output           : $runDir" -ForegroundColor White
        Write-Host "========================================" -ForegroundColor Cyan
        Write-Host ""
        Write-Host "  Phases found:" -ForegroundColor Gray
        foreach ($p in $phases) {
            $stepList = ($p.Steps | ForEach-Object { $_.Id }) -join ", "
            Write-Host "    Phase $($p.Number): $($p.Title) — Steps: $stepList" -ForegroundColor Gray
        }
        Write-Host ""

        $allStepsOk = $true
        $stepNumber = 0

        foreach ($phase in $phases) {
            # Generate a unique session ID for this phase — all steps share it
            $phaseSessionId = [guid]::NewGuid().ToString()

            Write-Host "══════════════════════════════════════════" -ForegroundColor Cyan
            Write-Host "  Phase $($phase.Number): $($phase.Title)" -ForegroundColor Yellow
            Write-Host "  Steps: $(($phase.Steps | ForEach-Object { $_.Id }) -join ', ')" -ForegroundColor Gray
            Write-Host "  Session: $phaseSessionId" -ForegroundColor Gray
            Write-Host "══════════════════════════════════════════" -ForegroundColor Cyan

            foreach ($step in $phase.Steps) {
                $stepNumber++
                Write-Host ""
                Write-Host "  ── Step $($step.Id): $($step.Title) [$stepNumber / $totalSteps] ──" -ForegroundColor Yellow

                $stepStart = Get-Date
                $stepSuccess = $false

                for ($attempt = 1; $attempt -le $MaxRetriesPerPhase; $attempt++) {
                    Write-Host "    Attempt $attempt / $MaxRetriesPerPhase" -ForegroundColor White

                    $isContinuation = ($attempt -gt 1)
                    $stepPrompt = Build-StepPrompt -Phase $phase -Step $step -IsContinuation $isContinuation

                    $label = "$script:RunId-step$($step.Id)-attempt$attempt"
                    $result = Invoke-CopilotOnce -PromptText $stepPrompt -Label $label `
                        -RunDir $runDir -Timeout $TimeoutSeconds -SessionId $phaseSessionId

                    # Save raw output
                    $outputFile = Join-Path $runDir "step-$($step.Id)-attempt-$attempt-output.txt"
                    $result.Output | Out-File -FilePath $outputFile -Encoding UTF8

                    # Save stderr (contains session stats)
                    if ($result.StderrOutput) {
                        $stderrFile = Join-Path $runDir "step-$($step.Id)-attempt-$attempt-stderr.txt"
                        $result.StderrOutput | Out-File -FilePath $stderrFile -Encoding UTF8
                    }

                    if ($result.Success) {
                        Write-Host "    Step $($step.Id) completed OK" -ForegroundColor Green
                        $stepSuccess = $true
                        break
                    }
                    elseif ($result.TimedOut) {
                        Write-Host "    Step $($step.Id) timed out (attempt $attempt)" -ForegroundColor Red
                        # Timeout kills the process mid-tool-call, corrupting the session
                        # history (orphaned tool_use without tool_result). Must start fresh.
                        $phaseSessionId = [guid]::NewGuid().ToString()
                        Write-Host "    New session: $phaseSessionId (previous session corrupted by timeout)" -ForegroundColor Gray
                        if ($attempt -lt $MaxRetriesPerPhase) {
                            Write-Host "    Will retry with continuation context..." -ForegroundColor Yellow
                            Start-Sleep -Seconds $DelayBetweenIterations
                        }
                    }
                    else {
                        Write-Host "    Step $($step.Id) failed (attempt $attempt)" -ForegroundColor Red
                        # Non-zero exit may also indicate a corrupted session (e.g. API
                        # 400 from orphaned tool_use blocks). Rotate the session ID.
                        $phaseSessionId = [guid]::NewGuid().ToString()
                        Write-Host "    New session: $phaseSessionId (rotated after failure)" -ForegroundColor Gray
                        if ($attempt -lt $MaxRetriesPerPhase) {
                            Write-Host "    Will retry..." -ForegroundColor Yellow
                            Start-Sleep -Seconds $DelayBetweenIterations
                        }
                    }
                }

                # Run verification after the step (matches benchmark-automation.ps1 behavior)
                $metrics = $null
                if ($stepSuccess -and -not $SkipVerification) {
                    Write-Host "    Running verification..." -ForegroundColor Magenta
                    $vResult = Invoke-CopilotOnce -PromptText $script:VerificationPrompt `
                        -Label "$script:RunId-step$($step.Id)-verify" -RunDir $runDir `
                        -Timeout $TimeoutSeconds -SessionId $phaseSessionId
                    if ($vResult.Success) {
                        $metrics = Get-OperationSummaryMetrics -WorkspaceDir $runDir
                        if ($metrics -and $metrics.ViolationsFound -gt 0) {
                            Write-Host "    Violations: $($metrics.ViolationsFound)" -ForegroundColor Yellow
                        } else {
                            Write-Host "    No compliance violations" -ForegroundColor Green
                        }
                    } else {
                        Write-Host "    Verification failed/timed out" -ForegroundColor Yellow
                    }
                }

                # Record CSV row for this step
                $stepDuration = [math]::Round(((Get-Date) - $stepStart).TotalSeconds, 2)
                $v  = if ($metrics) { $metrics.ViolationsFound }  else { "" }
                $td = if ($metrics) { $metrics.TokensDelta }      else { "" }
                # Quote tool usage JSON since it contains commas and brackets
                $tu = if ($metrics -and $metrics.ToolUsage) { "`"$($metrics.ToolUsage -replace '"','""')`"" } else { "" }

                # Parse session stats from the Copilot CLI stderr output
                $sessionStats = Parse-CopilotSessionStats -StderrContent $result.StderrOutput
                $tue = $sessionStats.TotalUsageEst
                $pre = $sessionStats.PremiumRequestsEst
                $ats = $sessionStats.APITimeSeconds
                $sts = $sessionStats.SessionTimeSeconds
                $cca = $sessionStats.CodeChangesAdded
                $ccr = $sessionStats.CodeChangesRemoved
                # Quote model breakdown JSON since it contains commas and brackets
                $mbd = if ($sessionStats.ModelBreakdown) { "`"$($sessionStats.ModelBreakdown -replace '"','""')`"" } else { "" }

                $finalAttempt = if ($stepSuccess) { $attempt } else { $MaxRetriesPerPhase }
                "$($phase.Number),$($step.Id),$stepDuration,$stepSuccess,$(-not $stepSuccess),$finalAttempt,$v,$td,$tu,$tue,$pre,$ats,$sts,$cca,$ccr,$mbd" |
                    Out-File -FilePath $csvFile -Append -Encoding UTF8

                if (-not $stepSuccess) {
                    Write-Host "    Step $($step.Id) FAILED after $MaxRetriesPerPhase attempts" -ForegroundColor Red
                    $allStepsOk = $false
                }
            }

            # Phase boundary: log it between phases
            if ($phase -ne $phases[-1]) {
                Write-Host ""
                Write-Host "  ⚡ Phase boundary — next phase starts a new Copilot session (session $phaseSessionId ends)" -ForegroundColor Magenta
                Start-Sleep -Seconds $DelayBetweenIterations
            }
        }

        # ── Benchmark Summary ────────────────────────────────────────────
        $meta = Get-Content $metadataFile -Raw | ConvertFrom-Json
        $meta | Add-Member -NotePropertyName "EndTime"     -NotePropertyValue (Get-Date).ToString("yyyy-MM-dd HH:mm:ss") -Force
        $meta | Add-Member -NotePropertyName "AllStepsOk"  -NotePropertyValue $allStepsOk -Force
        $meta | Add-Member -NotePropertyName "TotalSteps"  -NotePropertyValue $totalSteps -Force
        $meta | ConvertTo-Json | Out-File -FilePath $metadataFile -Encoding UTF8

        Write-Host ""
        Write-Host "========================================" -ForegroundColor Cyan
        Write-Host "  Benchmark Complete" -ForegroundColor $(if ($allStepsOk) {"Green"} else {"Yellow"})
        Write-Host "========================================" -ForegroundColor Cyan
        Write-Host "  Steps completed  : $stepNumber / $totalSteps" -ForegroundColor White
        Write-Host "  All passed       : $allStepsOk" -ForegroundColor White
        Write-Host "  Results          : $runDir" -ForegroundColor White
        Write-Host "  Metrics CSV      : $csvFile" -ForegroundColor White
        Write-Host "========================================" -ForegroundColor Cyan

    } else {
        # ═══════════════════════════════════════════════════════════════════
        # SINGLE-PROMPT MODE: Original ralph loop behavior
        # ═══════════════════════════════════════════════════════════════════

        # Write run metadata
        $metadataFile = Join-Path $runDir "ralph-metadata.json"
        @{
            RunId               = $script:RunId
            Mode                = "single-prompt"
            Prompt              = $Prompt
            MaxIterations       = $MaxIterations
            CompletionPromise   = $CompletionPromise
            WorkspacePath       = $WorkspacePath
            CopilotModel        = $CopilotModel
            TimeoutSeconds      = $TimeoutSeconds
            SkipVerification    = [bool]$SkipVerification
            StartTime           = (Get-Date).ToString("yyyy-MM-dd HH:mm:ss")
        } | ConvertTo-Json | Out-File -FilePath $metadataFile -Encoding UTF8

        "Iteration,Duration_Seconds,Success,TimedOut,CompletionDetected,Violations_Found,Tokens_Delta,Tool_Usage,Total_Usage_Est,Premium_Requests_Est,API_Time_Seconds,Session_Time_Seconds,Code_Changes_Added,Code_Changes_Removed,Model_Breakdown" |
            Out-File -FilePath $csvFile -Encoding UTF8

        Write-Host ""
        Write-Host "========================================" -ForegroundColor Cyan
        Write-Host "  Ralph Loop — Single Prompt" -ForegroundColor Yellow
        Write-Host "========================================" -ForegroundColor Cyan
        Write-Host "  Run ID           : $script:RunId" -ForegroundColor White
        Write-Host "  Max iterations   : $MaxIterations" -ForegroundColor White
        Write-Host "  Completion promise: $CompletionPromise" -ForegroundColor White
        Write-Host "  Timeout/iteration: $TimeoutSeconds s" -ForegroundColor White
        Write-Host "  Verification     : $(if ($SkipVerification) {'off'} else {'on'})" -ForegroundColor White
        Write-Host "  Output           : $runDir" -ForegroundColor White
        Write-Host "========================================" -ForegroundColor Cyan
        Write-Host ""

        $completed = $false

        for ($i = 1; $i -le $MaxIterations; $i++) {
            Write-Host "──── Iteration $i / $MaxIterations ────" -ForegroundColor Yellow

            $iterStart = Get-Date

            # ── Main prompt ──────────────────────────────────────────────
            Write-Host "  Running main prompt..." -ForegroundColor Cyan
            $result = Invoke-CopilotOnce -PromptText $Prompt -Label "$script:RunId-iter$i" `
                -RunDir $runDir -Timeout $TimeoutSeconds

            # Save raw output
            $iterOutputFile = Join-Path $runDir "iteration-$i-output.txt"
            $result.Output | Out-File -FilePath $iterOutputFile -Encoding UTF8

            # Save stderr (contains session stats)
            if ($result.StderrOutput) {
                $iterStderrFile = Join-Path $runDir "iteration-$i-stderr.txt"
                $result.StderrOutput | Out-File -FilePath $iterStderrFile -Encoding UTF8
            }

            # Check for completion promise
            $promiseDetected = $false
            if ($result.Output -and $result.Output -match [regex]::Escape($CompletionPromise)) {
                $promiseDetected = $true
            }

            # Display status
            if ($result.Success) {
                Write-Host "  Copilot finished OK" -ForegroundColor Green
            } elseif ($result.TimedOut) {
                Write-Host "  Copilot timed out" -ForegroundColor Red
            } else {
                Write-Host "  Copilot exited with error" -ForegroundColor Yellow
            }

            # ── Verification step ────────────────────────────────────────
            $metrics = $null
            if (-not $SkipVerification -and $result.Success) {
                Write-Host "  Running verification..." -ForegroundColor Magenta
                $vResult = Invoke-CopilotOnce -PromptText $script:VerificationPrompt `
                    -Label "$script:RunId-iter$i-verify" -RunDir $runDir -Timeout $TimeoutSeconds

                if ($vResult.Success) {
                    $metrics = Get-OperationSummaryMetrics -WorkspaceDir $runDir
                    if ($metrics -and $metrics.ViolationsFound -gt 0) {
                        Write-Host "  Violations: $($metrics.ViolationsFound)" -ForegroundColor Yellow
                    } else {
                        Write-Host "  No compliance violations" -ForegroundColor Green
                    }
                } else {
                    Write-Host "  Verification failed/timed out" -ForegroundColor Yellow
                }
            }

            $iterDuration = [math]::Round(((Get-Date) - $iterStart).TotalSeconds, 2)

            # ── Record metrics CSV row ───────────────────────────────────
            $v  = if ($metrics) { $metrics.ViolationsFound }  else { "" }
            $td = if ($metrics) { $metrics.TokensDelta }      else { "" }
            $tu = if ($metrics -and $metrics.ToolUsage) { "`"$($metrics.ToolUsage -replace '"','""')`"" } else { "" }

            # Parse session stats from the Copilot CLI stderr output
            $sessionStats = Parse-CopilotSessionStats -StderrContent $result.StderrOutput
            $tue = $sessionStats.TotalUsageEst
            $pre = $sessionStats.PremiumRequestsEst
            $ats = $sessionStats.APITimeSeconds
            $sts = $sessionStats.SessionTimeSeconds
            $cca = $sessionStats.CodeChangesAdded
            $ccr = $sessionStats.CodeChangesRemoved
            $mbd = if ($sessionStats.ModelBreakdown) { "`"$($sessionStats.ModelBreakdown -replace '"','""')`"" } else { "" }

            "$i,$iterDuration,$($result.Success),$($result.TimedOut),$promiseDetected,$v,$td,$tu,$tue,$pre,$ats,$sts,$cca,$ccr,$mbd" |
                Out-File -FilePath $csvFile -Append -Encoding UTF8

            # ── Check completion ─────────────────────────────────────────
            if ($promiseDetected) {
                Write-Host ""
                Write-Host "  Completion promise detected after $i iteration(s)!" -ForegroundColor Green
                $completed = $true
                break
            }

            if ($i -lt $MaxIterations) {
                Write-Host "  Waiting $DelayBetweenIterations s before next iteration..." -ForegroundColor Gray
                Start-Sleep -Seconds $DelayBetweenIterations
            }
        }

        # ── Summary ──────────────────────────────────────────────────────
        $meta = Get-Content $metadataFile -Raw | ConvertFrom-Json
        $meta | Add-Member -NotePropertyName "EndTime"   -NotePropertyValue (Get-Date).ToString("yyyy-MM-dd HH:mm:ss") -Force
        $meta | Add-Member -NotePropertyName "Completed" -NotePropertyValue $completed -Force
        $meta | Add-Member -NotePropertyName "Iterations" -NotePropertyValue ([math]::Min($i, $MaxIterations)) -Force
        $meta | ConvertTo-Json | Out-File -FilePath $metadataFile -Encoding UTF8

        Write-Host ""
        Write-Host "========================================" -ForegroundColor Cyan
        Write-Host "  Ralph Loop Complete" -ForegroundColor $(if ($completed) {"Green"} else {"Yellow"})
        Write-Host "========================================" -ForegroundColor Cyan
        Write-Host "  Iterations run : $([math]::Min($i, $MaxIterations))" -ForegroundColor White
        Write-Host "  Promise found  : $completed" -ForegroundColor White
        Write-Host "  Results        : $runDir" -ForegroundColor White
        Write-Host "  Metrics CSV    : $csvFile" -ForegroundColor White
        Write-Host "========================================" -ForegroundColor Cyan

        if (-not $completed) {
            Write-Host ""
            Write-Host "  The completion promise '$CompletionPromise' was NOT found after $MaxIterations iterations." -ForegroundColor Yellow
            Write-Host "  You can resume by re-running with -NoIsolation and pointing -WorkspacePath at $runDir." -ForegroundColor Yellow
        }
    }
}
catch {
    Write-Host "`nError: $_" -ForegroundColor Red
    Write-Host $_.ScriptStackTrace -ForegroundColor Red
    exit 1
}
