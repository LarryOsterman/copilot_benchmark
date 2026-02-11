# GitHub Copilot CLI/VS Code Integration for Benchmark Automation
# This script uses GitHub Copilot CLI or VS Code to execute prompts programmatically

param(
    [Parameter(Mandatory=$true)]
    [string]$PromptsFile,
    
    [Parameter(Mandatory=$false)]
    [string]$OutputDir = "Q:/benchmark-runs",
    
    [Parameter(Mandatory=$false)]
    [switch]$CaptureMetrics,
    
    [Parameter(Mandatory=$false)]
    [int]$DelayBetweenPrompts = 5,
    
    [Parameter(Mandatory=$false)]
    [ValidateSet("cli", "vscode", "interactive")]
    [string]$Mode = "interactive",
    
    [Parameter(Mandatory=$false)]
    [string]$WorkspacePath = ".",
    
    [Parameter(Mandatory=$false)]
    [string]$RunName = "",
    
    [Parameter(Mandatory=$false)]
    [switch]$NoIsolation,
    
    [Parameter(Mandatory=$false)]
    [string]$CopilotModel = "",
    
    [Parameter(Mandatory=$false)]
    [switch]$AllowAllTools,
    
    [Parameter(Mandatory=$false)]
    [switch]$Interactive,
    
    [Parameter(Mandatory=$false)]
    [int]$TimeoutSeconds = 300
)

$ErrorActionPreference = "Stop"

# Generate unique run ID for isolation
$script:RunId = Get-Date -Format "yyyyMMdd-HHmmss"
$script:RunDir = $null

# Initialize isolated run directory
function Initialize-RunDirectory {
    param(
        [string]$BaseOutputDir,
        [string]$RunName,
        [string]$Mode,
        [string]$WorkspacePath
    )
    
    # Create base output directory if needed
    if (-not (Test-Path $BaseOutputDir)) {
        New-Item -ItemType Directory -Path $BaseOutputDir -Force | Out-Null
    }
    
    # Generate run directory name
    $runDirName = if ([string]::IsNullOrWhiteSpace($RunName)) {
        "run-$script:RunId-$Mode"
    } else {
        "run-$script:RunId-$RunName"
    }
    
    $runDir = Join-Path $BaseOutputDir $runDirName
    
    # Create run directory
    New-Item -ItemType Directory -Path $runDir -Force | Out-Null
    
    Write-Host "✓ Created isolated run directory: $runDir" -ForegroundColor Green
    
    # Create run metadata file
    $metadata = @{
        RunId = $script:RunId
        RunName = $RunName
        Mode = $Mode
        StartTime = (Get-Date).ToString("yyyy-MM-dd HH:mm:ss")
        PromptsFile = $PromptsFile
        WorkspacePath = $WorkspacePath
        CopilotModel = $CopilotModel
        AllowAllTools = $AllowAllTools
        Interactive = $Interactive
    }
    
    $metadataFile = Join-Path $runDir "run-metadata.json"
    $metadata | ConvertTo-Json | Out-File -FilePath $metadataFile -Encoding UTF8
    
    # Copy .github/instructions/ into the run directory so copilot can resolve
    # relative paths like ".github/instructions/copilot-instructions.md" from CWD.
    # This allows CWD to be the run directory (keeping generated files isolated)
    # while still finding the instruction files the prompts reference.
    if ($WorkspacePath -and (Test-Path (Join-Path $WorkspacePath ".github/instructions"))) {
        $destInstructions = Join-Path $runDir ".github/instructions"
        New-Item -ItemType Directory -Path $destInstructions -Force | Out-Null
        Copy-Item -Path (Join-Path $WorkspacePath ".github/instructions/*") -Destination $destInstructions -Recurse -Force
        Write-Host "  Copied .github/instructions/ into run directory" -ForegroundColor Gray
    }
    
    return $runDir
}

# Verification prompt template for instruction compliance (matches benchmark-automation.ps1)
$script:VerificationPrompt = @"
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

Update the operation_summary.txt file to append a new section:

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
"@

# Parse operation_summary.txt file for metrics (matches benchmark-automation.ps1)
function Get-OperationSummaryMetrics {
    param(
        [string]$WorkspaceDir
    )
    
    # Look for operation_summary files (including numbered ones)
    $summaryFiles = Get-ChildItem -Path $WorkspaceDir -Filter "operation_summary*.txt" -ErrorAction SilentlyContinue | 
        Sort-Object LastWriteTime -Descending
    
    if ($summaryFiles.Count -eq 0) {
        Write-Host "  No operation_summary.txt found in $WorkspaceDir" -ForegroundColor Yellow
        return $null
    }
    
    # Use the most recently modified file
    $latestFile = $summaryFiles[0]
    Write-Host "  Reading metrics from: $($latestFile.Name)" -ForegroundColor Cyan
    
    $content = Get-Content -Path $latestFile.FullName -Raw
    
    $metrics = @{
        TokensBefore = 0
        TokensAfter = 0
        TokensDelta = 0
        FileReads = 0
        GrepSearches = 0
        SemanticSearches = 0
        MCPToolCalls = 0
        UserInteractions = 0
        ViolationsFound = 0
        Notes = ""
    }
    
    # Extract token metrics
    if ($content -match 'Tokens_Before:\s*(\d+)') { $metrics.TokensBefore = [int]$Matches[1] }
    if ($content -match 'Tokens_After:\s*(\d+)') { $metrics.TokensAfter = [int]$Matches[1] }
    if ($content -match 'Tokens_Delta:\s*(\d+)') { $metrics.TokensDelta = [int]$Matches[1] }
    
    # Extract tool usage metrics from indented Tool_Usage section
    if ($content -match '[\t ]+read_file:\s*(\d+)') { $metrics.FileReads = [int]$Matches[1] }
    if ($content -match '[\t ]+grep_search:\s*(\d+)') { $metrics.GrepSearches = [int]$Matches[1] }
    if ($content -match '[\t ]+semantic_search:\s*(\d+)') { $metrics.SemanticSearches = [int]$Matches[1] }
    
    # Count MCP tool calls
    $mcpMatches = [regex]::Matches($content, '[\t ]+mcp_[a-zA-Z0-9_]+:\s*(\d+)')
    $mcpTotal = 0
    foreach ($match in $mcpMatches) {
        $mcpTotal += [int]$match.Groups[1].Value
    }
    $metrics.MCPToolCalls = $mcpTotal
    
    # Extract additional metrics
    if ($content -match 'User_Interactions:\s*(\d+)') { $metrics.UserInteractions = [int]$Matches[1] }
    if ($content -match 'Violations_Found:\s*(\d+)') { $metrics.ViolationsFound = [int]$Matches[1] }
    
    # Store tool details in notes
    $toolDetails = @()
    if ($content -match 'Tool_Usage:\s*(.*?)(?:\n\n|\n[A-Z]|\z)') {
        $toolUsageSection = $Matches[1]
        $allToolMatches = [regex]::Matches($toolUsageSection, '[\t ]+([a-zA-Z0-9_]+):\s*(\d+)')
        foreach ($match in $allToolMatches) {
            $toolName = $match.Groups[1].Value
            $toolCount = $match.Groups[2].Value
            if ($toolName -notin @('read_file', 'grep_search', 'semantic_search') -and !$toolName.StartsWith('mcp_')) {
                $toolDetails += "$toolName`:$toolCount"
            }
        }
    }
    $metrics.Notes = $toolDetails -join '|'
    
    return $metrics
}

# Check if GitHub CLI is installed
function Test-GitHubCLI {
    try {
        $version = gh --version 2>&1
        if ($LASTEXITCODE -eq 0) {
            Write-Host "✓ GitHub CLI detected: $($version[0])" -ForegroundColor Green
            return $true
        }
    }
    catch {
        Write-Host "✗ GitHub CLI not found" -ForegroundColor Red
        Write-Host "Please install GitHub CLI: https://cli.github.com/" -ForegroundColor Yellow
        return $false
    }
    return $false
}

# Check if new Copilot CLI is installed (standalone, not gh extension)
function Test-CopilotCLI {
    try {
        $result = copilot --version 2>&1
        if ($LASTEXITCODE -eq 0) {
            Write-Host "✓ GitHub Copilot CLI detected: $result" -ForegroundColor Green
            return $true
        }
    }
    catch {
        # Copilot CLI not found
    }
    
    Write-Host "✗ GitHub Copilot CLI not found" -ForegroundColor Red
    Write-Host "Install from: https://github.com/github/copilot-cli" -ForegroundColor Yellow
    Write-Host "Note: The old 'gh copilot' extension has been deprecated." -ForegroundColor Yellow
    return $false
}

# Check if VS Code is installed and get the executable
function Get-VSCodeExecutable {
    # Try VS Code Insiders first, then stable
    $candidates = @("code-insiders", "code")
    
    foreach ($cmd in $candidates) {
        if (Get-Command $cmd -ErrorAction SilentlyContinue) {
            Write-Host "✓ VS Code detected: $cmd" -ForegroundColor Green
            return $cmd
        }
    }
    
    Write-Host "✗ VS Code not found in PATH" -ForegroundColor Red
    Write-Host "Please ensure 'code' or 'code-insiders' is available in PATH" -ForegroundColor Yellow
    return $null
}

# Check if VS Code Copilot extension is installed
function Test-VSCodeCopilot {
    param([string]$CodeCmd)
    
    try {
        $extensions = & $CodeCmd --list-extensions 2>&1
        if ($extensions -match "GitHub.copilot") {
            Write-Host "✓ GitHub Copilot VS Code extension detected" -ForegroundColor Green
            return $true
        }
        else {
            Write-Host "✗ GitHub Copilot VS Code extension not found" -ForegroundColor Red
            Write-Host "Install from VS Code marketplace: GitHub Copilot" -ForegroundColor Yellow
            return $false
        }
    }
    catch {
        Write-Host "✗ Could not check VS Code extensions: $_" -ForegroundColor Red
        return $false
    }
}

# Parse prompts from benchmark script
function Get-PromptsFromFile {
    param([string]$FilePath)
    
    if (-not (Test-Path $FilePath)) {
        throw "Prompts file not found: $FilePath"
    }
    
    $content = Get-Content $FilePath -Raw
    
    # Extract prompts using regex
    $promptPattern = '\*\*Your Prompt:\*\*\s*```(?:\w+)?\s*([^`]+)```'
    $promptMatches = [regex]::Matches($content, $promptPattern, [System.Text.RegularExpressions.RegexOptions]::Singleline)
    
    $prompts = @()
    $promptNumber = 1
    
    foreach ($match in $promptMatches) {
        $promptText = $match.Groups[1].Value.Trim()
        
        # Try to extract phase/step information from context
        $beforePrompt = $content.Substring(0, $match.Index)
        $phaseMatch = [regex]::Match($beforePrompt, '### Phase (\d+):', [System.Text.RegularExpressions.RegexOptions]::RightToLeft)
        $stepMatch = [regex]::Match($beforePrompt, '#### Step ([\d.]+):', [System.Text.RegularExpressions.RegexOptions]::RightToLeft)
        
        $phase = if ($phaseMatch.Success) { $phaseMatch.Groups[1].Value } else { "Unknown" }
        $step = if ($stepMatch.Success) { $stepMatch.Groups[1].Value } else { $promptNumber }
        
        $prompts += [PSCustomObject]@{
            Number = $promptNumber
            Phase = $phase
            Step = $step
            Text = $promptText
        }
        
        $promptNumber++
    }
    
    Write-Host "✓ Loaded $($prompts.Count) prompts from file" -ForegroundColor Green
    return $prompts
}

# Execute prompt using GitHub Copilot CLI (New standalone CLI)
function Invoke-CopilotCLIPrompt {
    param(
        [string]$Prompt,
        [string]$OutputFile,
        [string]$OutputDir,
        [string]$PromptNumber = "0",
        [string]$Model = "",
        [switch]$AllowAll,
        [switch]$InteractiveMode,
        [int]$TimeoutSeconds = 300,
        [string]$WorkspacePath = "."
    )
    
    Write-Host "`n========================================" -ForegroundColor Cyan
    Write-Host "Copilot CLI - Prompt #$PromptNumber" -ForegroundColor Yellow
    Write-Host "========================================" -ForegroundColor Cyan
    
    Write-Host "`nPrompt:" -ForegroundColor Yellow
    Write-Host "----------------------------------------" -ForegroundColor Gray
    # Truncate long prompts for display
    $displayPrompt = if ($Prompt.Length -gt 500) { $Prompt.Substring(0, 500) + "..." } else { $Prompt }
    Write-Host $displayPrompt -ForegroundColor White
    Write-Host "----------------------------------------" -ForegroundColor Gray
    
    # Capture start time
    $startTime = Get-Date
    $output = ""
    $success = $false
    
    # Build command arguments
    $sessionFile = if ($OutputDir) { 
        Join-Path $OutputDir "copilot-session-$PromptNumber.md" 
    } else { 
        $null 
    }
    
    if ($InteractiveMode) {
        # Interactive mode: launch with -i flag and let user interact
        Write-Host "`n========================================" -ForegroundColor Magenta
        Write-Host "INTERACTIVE MODE" -ForegroundColor Magenta
        Write-Host "========================================" -ForegroundColor Magenta
        
        # Copy prompt to clipboard
        $Prompt | Set-Clipboard
        Write-Host "`n✓ Prompt copied to clipboard (Ctrl+V to paste)" -ForegroundColor Green
        
        # Build interactive command
        $cmdArgs = @("-i", "`"$($Prompt.Replace('"', '\"').Substring(0, [Math]::Min(200, $Prompt.Length)))`"")
        if ($Model) { $cmdArgs += @("--model", $Model) }
        if ($AllowAll) { $cmdArgs += "--allow-all" }
        if ($sessionFile) { $cmdArgs += @("--share", "`"$sessionFile`"") }
        
        $cliCommand = "copilot $($cmdArgs -join ' ')"
        
        Write-Host "`nLaunching: $cliCommand" -ForegroundColor Gray
        Write-Host ""
        Write-Host "Instructions:" -ForegroundColor Cyan
        Write-Host "1. Copilot CLI will open interactively" -ForegroundColor White
        Write-Host "2. If the prompt was truncated, paste full prompt from clipboard" -ForegroundColor White
        Write-Host "3. Interact with Copilot as needed" -ForegroundColor White
        Write-Host "4. Type 'exit' or Ctrl+C when done" -ForegroundColor White
        Write-Host ""
        
        $launchChoice = Read-Host "Press ENTER to launch, or 's' to skip"
        
        if ($launchChoice -ne 's') {
            try {
                # Launch in new terminal for interactive mode
                $scriptBlock = @"
Write-Host '========================================' -ForegroundColor Cyan
Write-Host 'GitHub Copilot CLI Session' -ForegroundColor Yellow
Write-Host '========================================' -ForegroundColor Cyan
Write-Host ''
$cliCommand
Write-Host ''
Write-Host 'Session complete.' -ForegroundColor Green
"@
                $tempScript = Join-Path $env:TEMP "copilot-cli-session-$(Get-Date -Format 'yyyyMMddHHmmss').ps1"
                Set-Content -Path $tempScript -Value $scriptBlock
                
                # Set working directory to output dir so copilot doesn't pollute the repo
                $interactiveWorkDir = if ($OutputDir -and (Test-Path $OutputDir)) { $OutputDir } else { $env:TEMP }
                Start-Process powershell -ArgumentList "-ExecutionPolicy Bypass -File `"$tempScript`"" -WorkingDirectory $interactiveWorkDir -Wait
                $success = $true
            }
            catch {
                Write-Host "Error launching Copilot CLI: $_" -ForegroundColor Red
            }
        }
        
        $userResponse = Read-Host "`nEnter any notes about this session (or press ENTER)"
        if (-not [string]::IsNullOrWhiteSpace($userResponse)) {
            $output = $userResponse
        }
    }
    else {
        # Non-interactive mode: use -p flag for automated execution
        Write-Host "`n✓ Non-interactive mode (automated)" -ForegroundColor Green
        
        # Build argument string for copilot CLI
        # Use System.Diagnostics.Process for stdin closure + timeout control
        $copilotExe = (Get-Command copilot -ErrorAction SilentlyContinue).Source
        if (-not $copilotExe) {
            Write-Host "✗ Cannot find copilot executable" -ForegroundColor Red
            $output = "copilot executable not found"
        }
        else {
            # Write prompt to temp file to avoid argument-escaping issues with long/complex prompts
            $promptTempFile = Join-Path $env:TEMP "copilot-prompt-$PromptNumber-$(Get-Date -Format 'HHmmss').txt"
            Set-Content -Path $promptTempFile -Value $Prompt -Encoding UTF8 -NoNewline
            
            # Build a wrapper script that reads the prompt from file and calls copilot
            # This avoids all argument-escaping issues with quotes, newlines, special chars
            $wrapperScript = Join-Path $env:TEMP "copilot-wrapper-$PromptNumber.ps1"
            $wrapperArgs = @()
            $wrapperArgs += "--allow-all-tools"
            if ($Model) { $wrapperArgs += "--model `"$Model`"" }
            if ($sessionFile) { $wrapperArgs += "--share `"$sessionFile`"" }
            
            # Direct copilot logs into the run's output directory instead of CWD
            $logDir = if ($OutputDir) { Join-Path $OutputDir "copilot-logs" } else { $null }
            if ($logDir -and -not (Test-Path $logDir)) {
                New-Item -ItemType Directory -Path $logDir -Force | Out-Null
            }
            
            $wrapperContent = @"
`$promptText = Get-Content -Path '$($promptTempFile.Replace("'","''"))' -Raw
`$cmdArgs = @('-p', `$promptText, '--allow-all-tools', '--no-ask-user', '-s')
$(if ($Model) { "`$cmdArgs += @('--model', '$Model')" })
$(if ($sessionFile) { "`$cmdArgs += @('--share', '$($sessionFile.Replace("'","''"))')" })
$(if ($logDir) { "`$cmdArgs += @('--log-dir', '$($logDir.Replace("'","''"))')" })
$(if ($WorkspacePath) { "`$cmdArgs += @('--add-dir', '$($WorkspacePath.Replace("'","''"))')" })
& '$($copilotExe.Replace("'","''"))' @cmdArgs
exit `$LASTEXITCODE
"@
            Set-Content -Path $wrapperScript -Value $wrapperContent -Encoding UTF8
            
            Write-Host "Running: copilot -p <prompt> --allow-all-tools" -ForegroundColor Gray
            Write-Host "  Timeout: $TimeoutSeconds seconds" -ForegroundColor Gray
            Write-Host "  Prompt length: $($Prompt.Length) chars" -ForegroundColor Gray
            if ($Model) { Write-Host "  Model: $Model" -ForegroundColor Gray }
            if ($sessionFile) { Write-Host "  Session file: $sessionFile" -ForegroundColor Gray }
            Write-Host ""
            
            # Temp files for stdout/stderr capture
            $stdoutFile = Join-Path $env:TEMP "copilot-stdout-$PromptNumber.txt"
            $stderrFile = Join-Path $env:TEMP "copilot-stderr-$PromptNumber.txt"
            $stdinFile = Join-Path $env:TEMP "copilot-stdin-$PromptNumber.txt"
            Set-Content -Path $stdinFile -Value "" -NoNewline  # Empty file = no stdin input
            
            try {
                # Use Start-Process with output redirection and stdin from empty file
                # Executes a wrapper script that reads the prompt from a temp file,
                # avoiding all argument-escaping issues with long/complex prompt text
                # Set working directory to OUTPUT dir so generated files stay isolated from the repo.
                # Workspace is added via --add-dir for read access to source files.
                # .github/instructions/ was copied into the output dir by Initialize-RunDirectory.
                $workDir = if ($OutputDir -and (Test-Path $OutputDir)) { $OutputDir } else { $env:TEMP }
                
                $proc = Start-Process -FilePath "powershell.exe" `
                    -ArgumentList "-ExecutionPolicy Bypass -NoProfile -File `"$wrapperScript`"" `
                    -WorkingDirectory $workDir `
                    -RedirectStandardOutput $stdoutFile `
                    -RedirectStandardError $stderrFile `
                    -RedirectStandardInput $stdinFile `
                    -NoNewWindow -PassThru
                
                # Show a progress indicator while waiting
                $elapsed = 0
                $pollInterval = 5
                $timedOut = $false
                
                while (-not $proc.HasExited) {
                    Start-Sleep -Seconds $pollInterval
                    $elapsed += $pollInterval
                    
                    # Show progress every 30 seconds
                    if ($elapsed % 30 -eq 0) {
                        Write-Host "  ... still running ($elapsed seconds elapsed)" -ForegroundColor Gray
                    }
                    
                    if ($elapsed -ge $TimeoutSeconds) {
                        Write-Host "`n✗ TIMEOUT: Copilot CLI exceeded $TimeoutSeconds seconds - killing process" -ForegroundColor Red
                        try { 
                            $proc.Kill()
                            $proc.WaitForExit(5000)  # Wait up to 5s for clean exit after kill
                        } catch { }
                        $timedOut = $true
                        break
                    }
                }
                
                # Read captured output
                $output = if (Test-Path $stdoutFile) { Get-Content $stdoutFile -Raw -ErrorAction SilentlyContinue } else { "" }
                $errOutput = if (Test-Path $stderrFile) { Get-Content $stderrFile -Raw -ErrorAction SilentlyContinue } else { "" }
                
                if ($timedOut) {
                    $output = "TIMEOUT after $TimeoutSeconds seconds. Partial output:`n$output`nStderr:`n$errOutput"
                }
                elseif ($proc.ExitCode -eq 0) {
                    $success = $true
                    Write-Host "`n✓ Copilot completed successfully" -ForegroundColor Green
                    
                    # Display truncated output
                    $outputStr = if ($output) { $output } else { "(no output)" }
                    if ($outputStr.Length -gt 1000) {
                        Write-Host ($outputStr.Substring(0, 1000) + "`n... (truncated)") -ForegroundColor White
                    } else {
                        Write-Host $outputStr -ForegroundColor White
                    }
                }
                else {
                    Write-Host "`n✗ Copilot CLI returned exit code: $($proc.ExitCode)" -ForegroundColor Yellow
                    $combinedOutput = @($output, $errOutput) | Where-Object { $_ } | ForEach-Object { $_.Trim() }
                    Write-Host ($combinedOutput -join "`n") -ForegroundColor Yellow
                    $output = $combinedOutput -join "`n"
                }
            }
            catch {
                Write-Host "`nError executing Copilot CLI: $_" -ForegroundColor Red
                $output = $_.Exception.Message
            }
            finally {
                # Cleanup temp files
                Remove-Item $stdoutFile, $stderrFile, $stdinFile, $promptTempFile, $wrapperScript -Force -ErrorAction SilentlyContinue
            }
        }
    }
    
    # Calculate duration
    $endTime = Get-Date
    $duration = ($endTime - $startTime).TotalSeconds
    
    $result = @{
        Success = $success
        Output = if ($output -is [array]) { $output -join "`n" } else { $output }
        Duration = $duration
        Prompt = $Prompt
        SessionFile = $sessionFile
    }
    
    # Save result to JSON
    if ($OutputFile) {
        $resultData = @{
            Timestamp = $startTime.ToString("yyyy-MM-dd HH:mm:ss")
            PromptNumber = $PromptNumber
            Duration = $duration
            Prompt = $Prompt
            Success = $success
            Output = $result.Output
            SessionFile = $sessionFile
            Mode = if ($InteractiveMode) { "interactive" } else { "non-interactive" }
        }
        
        $resultData | ConvertTo-Json -Depth 10 | Out-File -FilePath $OutputFile -Append
    }
    
    return $result
}

# Get token count (placeholder - would need actual Copilot API)
function Get-RandomTokenCount {
    # This is a placeholder
    # In production, you'd integrate with Copilot API or telemetry
    return Get-Random -Minimum 1000 -Maximum 5000
}

# Execute VS Code command via CLI
function Invoke-VSCodeCommand {
    param(
        [string]$Command,
        [string]$WorkspacePath,
        [string]$CodeCmd = "code"
    )
    
    Write-Host "Executing VS Code command: $Command" -ForegroundColor Cyan
    
    & $CodeCmd --folder-uri $WorkspacePath --command $Command
}

# Open VS Code with a prompt file for manual Copilot chat execution
function Start-VSCodeWithPrompt {
    param(
        [string]$Prompt,
        [string]$PromptNumber,
        [string]$WorkspacePath,
        [string]$OutputDir,
        [string]$CodeCmd = "code"
    )
    
    # Create a temporary prompt file that user can copy from
    $promptFile = Join-Path $OutputDir "prompt-$PromptNumber.md"
    
    $promptContent = @"
# Prompt $PromptNumber

Copy the following prompt into GitHub Copilot Chat:

---

$Prompt

---

## Instructions:
1. Open GitHub Copilot Chat (Ctrl+Shift+I or Cmd+Shift+I)
2. Copy the prompt above and paste into Copilot Chat
3. Wait for Copilot to complete
4. Note any metrics (token usage, file reads, etc.)
5. Close this file when done and proceed to next prompt

"@
    
    Set-Content -Path $promptFile -Value $promptContent -Encoding UTF8
    
    # Open VS Code with the workspace and prompt file
    Write-Host "Opening VS Code with prompt file..." -ForegroundColor Cyan
    & $CodeCmd $WorkspacePath $promptFile
    
    return $promptFile
}

# Execute prompt using VS Code Copilot Chat via clipboard automation
function Invoke-VSCodeCopilotPrompt {
    param(
        [string]$Prompt,
        [string]$PromptNumber,
        [string]$WorkspacePath,
        [string]$OutputDir,
        [string]$CodeCmd = "code"
    )
    
    Write-Host "`nPreparing VS Code for prompt #$PromptNumber..." -ForegroundColor Cyan
    
    $startTime = Get-Date
    
    # Copy prompt to clipboard for easy pasting
    $Prompt | Set-Clipboard
    Write-Host "✓ Prompt copied to clipboard" -ForegroundColor Green
    
    # Create prompt file for reference
    $promptFile = Start-VSCodeWithPrompt -Prompt $Prompt -PromptNumber $PromptNumber `
        -WorkspacePath $WorkspacePath -OutputDir $OutputDir -CodeCmd $CodeCmd
    
    Write-Host "`n========================================" -ForegroundColor Yellow
    Write-Host "MANUAL ACTION REQUIRED:" -ForegroundColor Yellow
    Write-Host "========================================" -ForegroundColor Yellow
    Write-Host "1. VS Code should now be open with the prompt file"
    Write-Host "2. Open Copilot Chat (Ctrl+Shift+I)"
    Write-Host "3. Paste the prompt from clipboard (Ctrl+V)"
    Write-Host "4. Wait for Copilot to complete"
    Write-Host "5. Press ENTER here when done to continue..."
    Write-Host "   (or type 'skip' to skip this prompt)"
    Write-Host "   (or type 'quit' to end the benchmark)"
    Write-Host "========================================`n" -ForegroundColor Yellow
    
    $userInput = Read-Host "Press ENTER when done, or type 'skip'/'quit'"
    
    $endTime = Get-Date
    $duration = ($endTime - $startTime).TotalSeconds
    
    $result = @{
        Success = ($userInput -ne "quit")
        Skipped = ($userInput -eq "skip")
        Quit = ($userInput -eq "quit")
        Duration = $duration
        PromptFile = $promptFile
    }
    
    return $result
}

# Main benchmark execution using CLI
function Start-CLIBenchmark {
    param(
        [array]$Prompts,
        [string]$OutputDir,
        [int]$DelaySeconds,
        [string]$Model = "",
        [switch]$AllowAll,
        [switch]$InteractiveMode,
        [int]$TimeoutSeconds = 300,
        [string]$WorkspacePath = "."
    )
    
    Write-Host "`n========================================" -ForegroundColor Cyan
    Write-Host "CLI Benchmark Execution" -ForegroundColor Yellow
    Write-Host "========================================" -ForegroundColor Cyan
    Write-Host "Mode: $(if ($InteractiveMode) { 'Interactive' } else { 'Non-interactive (automated)' })" -ForegroundColor Cyan
    if ($Model) { Write-Host "Model: $Model" -ForegroundColor Cyan }
    Write-Host "Allow All Tools: $($AllowAll -or (-not $InteractiveMode))" -ForegroundColor Cyan
    Write-Host "Timeout per prompt: $TimeoutSeconds seconds" -ForegroundColor Cyan
    Write-Host "Workspace: $WorkspacePath" -ForegroundColor Cyan
    Write-Host "Output: $OutputDir" -ForegroundColor Cyan
    Write-Host "========================================`n" -ForegroundColor Cyan
    
    $resultsFile = Join-Path $OutputDir "cli-execution-results.json"
    $metricsFile = Join-Path $OutputDir "cli-metrics.csv"
    
    # Initialize results file (JSON array start)
    Set-Content -Path $resultsFile -Value "" -Encoding UTF8
    
    # Initialize metrics file (includes compliance verification columns)
    $csvHeader = "Prompt_Number,Phase,Step,Duration_Seconds,Success,Mode,SessionFile,Violations_Found,Tokens_Delta,File_Reads,Grep_Searches,Semantic_Searches,MCP_Tool_Calls,Verification_Duration"
    Set-Content -Path $metricsFile -Value $csvHeader
    
    $totalPrompts = $Prompts.Count
    $completedPrompts = 0
    
    foreach ($prompt in $Prompts) {
        $completedPrompts++
        Write-Host "`n========================================" -ForegroundColor Cyan
        Write-Host "Prompt $completedPrompts of $totalPrompts" -ForegroundColor Yellow
        Write-Host "Phase $($prompt.Phase) - Step $($prompt.Step)" -ForegroundColor Yellow
        Write-Host "========================================" -ForegroundColor Cyan
        
        # Execute prompt with new Copilot CLI
        $result = Invoke-CopilotCLIPrompt `
            -Prompt $prompt.Text `
            -OutputFile $resultsFile `
            -OutputDir $OutputDir `
            -PromptNumber $prompt.Number `
            -Model $Model `
            -AllowAll:$AllowAll `
            -InteractiveMode:$InteractiveMode `
            -TimeoutSeconds $TimeoutSeconds `
            -WorkspacePath $WorkspacePath
        
        # Record metrics
        $mode = if ($InteractiveMode) { "interactive" } else { "non-interactive" }
        $sessionFile = if ($result.SessionFile) { $result.SessionFile } else { "" }
        
        # Run verification prompt for instruction compliance (skip in interactive mode)
        $verificationDuration = 0
        $metrics = $null
        if (-not $InteractiveMode -and $result.Success) {
            Write-Host "`n  Running instruction compliance verification..." -ForegroundColor Magenta
            $verifyStart = Get-Date
            
            $verifyResultFile = Join-Path $OutputDir "verification-results.json"
            $verifyResult = Invoke-CopilotCLIPrompt `
                -Prompt $script:VerificationPrompt `
                -OutputFile $verifyResultFile `
                -OutputDir $OutputDir `
                -PromptNumber "$($prompt.Number)-verify" `
                -Model $Model `
                -AllowAll:$true `
                -InteractiveMode:$false `
                -TimeoutSeconds $TimeoutSeconds `
                -WorkspacePath $WorkspacePath
            
            $verificationDuration = [math]::Round(((Get-Date) - $verifyStart).TotalSeconds, 2)
            
            if ($verifyResult.Success) {
                Write-Host "  ✓ Verification completed in $verificationDuration seconds" -ForegroundColor Green
                
                # Parse operation_summary.txt for compliance metrics
                # Copilot's CWD is the output dir, so that's where it creates the file
                $metrics = Get-OperationSummaryMetrics -WorkspaceDir $OutputDir
                if ($metrics) {
                    $violations = $metrics.ViolationsFound
                    if ($violations -gt 0) {
                        Write-Host "  ⚠ Violations found: $violations" -ForegroundColor Yellow
                    } else {
                        Write-Host "  ✓ No compliance violations" -ForegroundColor Green
                    }
                }
            } else {
                Write-Host "  ✗ Verification prompt failed or timed out" -ForegroundColor Yellow
            }
        }
        
        # Build CSV line with compliance metrics
        $violationsFound = if ($metrics) { $metrics.ViolationsFound } else { "" }
        $tokensDelta = if ($metrics) { $metrics.TokensDelta } else { "" }
        $fileReads = if ($metrics) { $metrics.FileReads } else { "" }
        $grepSearches = if ($metrics) { $metrics.GrepSearches } else { "" }
        $semanticSearches = if ($metrics) { $metrics.SemanticSearches } else { "" }
        $mcpToolCalls = if ($metrics) { $metrics.MCPToolCalls } else { "" }
        
        $csvLine = "$($prompt.Number),$($prompt.Phase),$($prompt.Step),$($result.Duration),$($result.Success),$mode,`"$sessionFile`",$violationsFound,$tokensDelta,$fileReads,$grepSearches,$semanticSearches,$mcpToolCalls,$verificationDuration"
        Add-Content -Path $metricsFile -Value $csvLine
        
        # Delay between prompts (skip in non-interactive mode if prompt failed)
        if ($DelaySeconds -gt 0 -and ($InteractiveMode -or $result.Success)) {
            Write-Host "`nWaiting $DelaySeconds seconds before next prompt..." -ForegroundColor Gray
            Start-Sleep -Seconds $DelaySeconds
        }
    }
    
    Write-Host "`n========================================" -ForegroundColor Green
    Write-Host "CLI Benchmark Complete" -ForegroundColor Green
    Write-Host "========================================" -ForegroundColor Green
    Write-Host "Completed: $completedPrompts / $totalPrompts prompts" -ForegroundColor Yellow
    Write-Host "Results: $resultsFile" -ForegroundColor Yellow
    Write-Host "Metrics: $metricsFile" -ForegroundColor Yellow
    Write-Host "Session files: $OutputDir/copilot-session-*.md" -ForegroundColor Yellow
}

# Main benchmark execution using VS Code
function Start-VSCodeBenchmark {
    param(
        [array]$Prompts,
        [string]$OutputDir,
        [string]$WorkspacePath,
        [string]$CodeCmd,
        [int]$DelaySeconds
    )
    
    Write-Host "`n========================================" -ForegroundColor Cyan
    Write-Host "VS Code Benchmark Execution" -ForegroundColor Yellow
    Write-Host "========================================`n" -ForegroundColor Cyan
    
    $resultsFile = Join-Path $OutputDir "vscode-execution-results.json"
    $metricsFile = Join-Path $OutputDir "vscode-metrics.csv"
    
    # Initialize metrics file
    $csvHeader = "Prompt_Number,Phase,Step,Duration_Seconds,Success,Skipped,Notes"
    Set-Content -Path $metricsFile -Value $csvHeader
    
    $allResults = @()
    
    foreach ($prompt in $Prompts) {
        Write-Host "`n========================================" -ForegroundColor Cyan
        Write-Host "Prompt #$($prompt.Number) - Phase $($prompt.Phase) - Step $($prompt.Step)" -ForegroundColor Yellow
        Write-Host "========================================" -ForegroundColor Cyan
        
        # Execute prompt via VS Code
        $result = Invoke-VSCodeCopilotPrompt -Prompt $prompt.Text -PromptNumber $prompt.Number `
            -WorkspacePath $WorkspacePath -OutputDir $OutputDir -CodeCmd $CodeCmd
        
        if ($result.Quit) {
            Write-Host "`nBenchmark terminated by user." -ForegroundColor Yellow
            break
        }
        
        # Record metrics
        $csvLine = "$($prompt.Number),$($prompt.Phase),$($prompt.Step),$($result.Duration),$($result.Success),$($result.Skipped),`"`""
        Add-Content -Path $metricsFile -Value $csvLine
        
        # Store result for JSON output
        $allResults += [PSCustomObject]@{
            PromptNumber = $prompt.Number
            Phase = $prompt.Phase
            Step = $prompt.Step
            Duration = $result.Duration
            Success = $result.Success
            Skipped = $result.Skipped
            Timestamp = (Get-Date).ToString("yyyy-MM-dd HH:mm:ss")
        }
        
        # Delay between prompts (if not skipped)
        if (-not $result.Skipped -and $DelaySeconds -gt 0) {
            Write-Host "`nWaiting $DelaySeconds seconds before next prompt..." -ForegroundColor Gray
            Start-Sleep -Seconds $DelaySeconds
        }
    }
    
    # Save all results to JSON
    $allResults | ConvertTo-Json -Depth 10 | Out-File -FilePath $resultsFile -Encoding UTF8
    
    Write-Host "`n========================================" -ForegroundColor Green
    Write-Host "VS Code Benchmark Complete" -ForegroundColor Green
    Write-Host "========================================" -ForegroundColor Green
    Write-Host "`nResults: $resultsFile" -ForegroundColor Yellow
    Write-Host "Metrics: $metricsFile" -ForegroundColor Yellow
    Write-Host "Prompt files saved in: $OutputDir" -ForegroundColor Yellow
}

# Interactive mode - let user choose CLI or VS Code
function Start-InteractiveBenchmark {
    param(
        [array]$Prompts,
        [string]$OutputDir,
        [string]$WorkspacePath,
        [int]$DelaySeconds
    )
    
    Write-Host "`n========================================" -ForegroundColor Cyan
    Write-Host "Benchmark Mode Selection" -ForegroundColor Yellow
    Write-Host "========================================`n" -ForegroundColor Cyan
    
    Write-Host "Available modes:" -ForegroundColor White
    Write-Host "  [1] GitHub Copilot CLI (gh copilot)" -ForegroundColor Cyan
    Write-Host "      - Uses 'gh copilot suggest' for shell commands" -ForegroundColor Gray
    Write-Host "      - Best for terminal/shell-related prompts" -ForegroundColor Gray
    Write-Host ""
    Write-Host "  [2] VS Code with Copilot Chat" -ForegroundColor Cyan
    Write-Host "      - Opens VS Code with prompts for manual execution" -ForegroundColor Gray
    Write-Host "      - Best for code generation and chat-based prompts" -ForegroundColor Gray
    Write-Host "      - Copies prompts to clipboard automatically" -ForegroundColor Gray
    Write-Host ""
    
    $choice = Read-Host "Select mode [1/2]"
    
    switch ($choice) {
        "1" {
            if (-not (Test-CopilotCLI)) { exit 1 }
            Start-CLIBenchmark -Prompts $Prompts -OutputDir $OutputDir -DelaySeconds $DelaySeconds `
                -Model $script:CopilotModel -AllowAll:$script:AllowAllTools -InteractiveMode:$script:Interactive `
                -TimeoutSeconds $script:TimeoutSeconds -WorkspacePath $WorkspacePath
        }
        "2" {
            $codeCmd = Get-VSCodeExecutable
            if (-not $codeCmd) { exit 1 }
            Start-VSCodeBenchmark -Prompts $Prompts -OutputDir $OutputDir `
                -WorkspacePath $WorkspacePath -CodeCmd $codeCmd -DelaySeconds $DelaySeconds
        }
        default {
            Write-Host "Invalid choice. Defaulting to VS Code mode..." -ForegroundColor Yellow
            $codeCmd = Get-VSCodeExecutable
            if (-not $codeCmd) { exit 1 }
            Start-VSCodeBenchmark -Prompts $Prompts -OutputDir $OutputDir `
                -WorkspacePath $WorkspacePath -CodeCmd $codeCmd -DelaySeconds $DelaySeconds
        }
    }
}

# Main execution
try {
    Write-Host "`n========================================" -ForegroundColor Cyan
    Write-Host "GitHub Copilot Benchmark Runner" -ForegroundColor Yellow
    Write-Host "Run ID: $script:RunId" -ForegroundColor Cyan
    Write-Host "========================================`n" -ForegroundColor Cyan
    
    Write-Host "Mode: $Mode" -ForegroundColor Cyan
    Write-Host "Prompts File: $PromptsFile" -ForegroundColor Cyan
    Write-Host "Output Directory: $OutputDir" -ForegroundColor Cyan
    Write-Host "Workspace Path: $WorkspacePath" -ForegroundColor Cyan
    Write-Host "Run Isolation: $(-not $NoIsolation)" -ForegroundColor Cyan
    if ($CopilotModel) { Write-Host "Copilot Model: $CopilotModel" -ForegroundColor Cyan }
    Write-Host "Allow All Tools: $AllowAllTools" -ForegroundColor Cyan
    Write-Host "Interactive CLI: $Interactive`n" -ForegroundColor Cyan
    
    # Resolve workspace path
    $resolvedWorkspace = Resolve-Path $WorkspacePath -ErrorAction SilentlyContinue
    if (-not $resolvedWorkspace) {
        $resolvedWorkspace = Get-Location
    }
    
    # Load prompts
    $prompts = Get-PromptsFromFile -FilePath $PromptsFile
    
    if ($prompts.Count -eq 0) {
        Write-Host "No prompts found in file. Exiting." -ForegroundColor Red
        exit 1
    }
    
    # Determine effective output directory (isolated or direct)
    $effectiveOutputDir = $OutputDir
    if (-not $NoIsolation) {
        $effectiveOutputDir = Initialize-RunDirectory -BaseOutputDir $OutputDir -RunName $RunName -Mode $Mode -WorkspacePath $resolvedWorkspace
        $script:RunDir = $effectiveOutputDir
    } else {
        # Create base output directory if needed
        if (-not (Test-Path $OutputDir)) {
            New-Item -ItemType Directory -Path $OutputDir -Force | Out-Null
            Write-Host "✓ Created output directory: $OutputDir" -ForegroundColor Green
        }
    }
    
    # Execute based on mode
    switch ($Mode) {
        "cli" {
            Write-Host "`n✓ CLI Mode Selected" -ForegroundColor Green
            Write-Host "Using GitHub Copilot CLI for automated prompt execution." -ForegroundColor Cyan
            if ($Interactive) {
                Write-Host "Interactive mode: Will launch Copilot CLI for each prompt." -ForegroundColor Cyan
            } else {
                Write-Host "Non-interactive mode: Copilot will execute prompts automatically." -ForegroundColor Cyan
            }
            Write-Host ""
            
            if (-not (Test-CopilotCLI)) { exit 1 }
            Start-CLIBenchmark -Prompts $prompts -OutputDir $effectiveOutputDir -DelaySeconds $DelayBetweenPrompts `
                -Model $CopilotModel -AllowAll:$AllowAllTools -InteractiveMode:$Interactive `
                -TimeoutSeconds $TimeoutSeconds -WorkspacePath $resolvedWorkspace
        }
        
        "vscode" {
            Write-Host "`n✓ VS Code Mode Selected" -ForegroundColor Green
            Write-Host "Prompts will be prepared for VS Code Copilot Chat execution.`n" -ForegroundColor Cyan
            
            $codeCmd = Get-VSCodeExecutable
            if (-not $codeCmd) { exit 1 }
            
            # Optionally check for Copilot extension
            Test-VSCodeCopilot -CodeCmd $codeCmd | Out-Null
            
            Start-VSCodeBenchmark -Prompts $prompts -OutputDir $effectiveOutputDir `
                -WorkspacePath $resolvedWorkspace -CodeCmd $codeCmd -DelaySeconds $DelayBetweenPrompts
        }
        
        "interactive" {
            Start-InteractiveBenchmark -Prompts $prompts -OutputDir $effectiveOutputDir `
                -WorkspacePath $resolvedWorkspace -DelaySeconds $DelayBetweenPrompts
        }
        
        default {
            Write-Host "Unknown mode: $Mode. Use 'cli', 'vscode', or 'interactive'." -ForegroundColor Red
            exit 1
        }
    }
    
    # Update run metadata with completion info
    if (-not $NoIsolation -and $script:RunDir) {
        $metadataFile = Join-Path $script:RunDir "run-metadata.json"
        if (Test-Path $metadataFile) {
            $metadata = Get-Content $metadataFile -Raw | ConvertFrom-Json
            $metadata | Add-Member -NotePropertyName "EndTime" -NotePropertyValue (Get-Date).ToString("yyyy-MM-dd HH:mm:ss") -Force
            $metadata | Add-Member -NotePropertyName "Status" -NotePropertyValue "Completed" -Force
            $metadata | Add-Member -NotePropertyName "PromptsExecuted" -NotePropertyValue $prompts.Count -Force
            $metadata | ConvertTo-Json | Out-File -FilePath $metadataFile -Encoding UTF8
        }
    }
    
    Write-Host "`n========================================" -ForegroundColor Green
    Write-Host "Benchmark runner completed successfully!" -ForegroundColor Green
    Write-Host "========================================" -ForegroundColor Green
    if (-not $NoIsolation) {
        Write-Host "Results saved to: $effectiveOutputDir" -ForegroundColor Yellow
    }
}
catch {
    # Update run metadata with error info
    if (-not $NoIsolation -and $script:RunDir) {
        $metadataFile = Join-Path $script:RunDir "run-metadata.json"
        if (Test-Path $metadataFile) {
            $metadata = Get-Content $metadataFile -Raw | ConvertFrom-Json
            $metadata | Add-Member -NotePropertyName "EndTime" -NotePropertyValue (Get-Date).ToString("yyyy-MM-dd HH:mm:ss") -Force
            $metadata | Add-Member -NotePropertyName "Status" -NotePropertyValue "Failed" -Force
            $metadata | Add-Member -NotePropertyName "Error" -NotePropertyValue $_.Exception.Message -Force
            $metadata | ConvertTo-Json | Out-File -FilePath $metadataFile -Encoding UTF8
        }
    }
    
    Write-Host "`nError: $_" -ForegroundColor Red
    Write-Host $_.ScriptStackTrace -ForegroundColor Red
    exit 1
}
