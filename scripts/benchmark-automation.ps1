# Copilot Memory Benchmark - PowerShell Automation Script
# This script automates environment setup, prompt execution, and metric collection

param(
    [Parameter(Mandatory=$false)]
    [ValidateSet('without-memory', 'with-memory', 'both')]
    [string]$Mode = 'both',
    
    [Parameter(Mandatory=$false)]
    [string]$OutputDir = "Q:\benchmark-runs",
    
    [Parameter(Mandatory=$false)]
    [string]$RepoUrl = "https://github.com/LarryOsterman/community_template.git",
    
    [Parameter(Mandatory=$false)]
    [switch]$SkipCleanup
)

# Configuration
$ErrorActionPreference = "Stop"
$testRunId = Get-Date -Format "yyyyMMdd-HHmmss"

# Logging functions
function Write-BenchmarkLog {
    param([string]$Message, [string]$Level = "INFO")
    $timestamp = Get-Date -Format "yyyy-MM-dd HH:mm:ss"
    $logMessage = "[$timestamp] [$Level] $Message"
    Write-Host $logMessage
    Add-Content -Path "$global:logFile" -Value $logMessage
}

function Write-BenchmarkMetric {
    param(
        [string]$Phase,
        [string]$Step,
        [string]$Description,
        [hashtable]$Metrics
    )
    
    $csvLine = "$Phase,$Step,`"$Description`","
    $csvLine += "$($Metrics.TokensBefore),$($Metrics.TokensAfter),$($Metrics.TokensDelta),"
    $csvLine += "$($Metrics.FileReads),$($Metrics.GrepSearches),$($Metrics.SemanticSearches),"
    $csvLine += "$($Metrics.MCPToolCalls),$($Metrics.UserInteractions),$($Metrics.ViolationsFound),`"$($Metrics.Notes)`""
    
    Add-Content -Path "$global:metricsFile" -Value $csvLine
}

# Initialize test environment
function Initialize-TestEnvironment {
    param([string]$TestDir, [bool]$WithMemory)
    
    $memoryStatus = if ($WithMemory) { "with-memory" } else { "without-memory" }
    
    # Create test directory FIRST
    if (Test-Path $TestDir) {
        Write-Host "Test directory already exists, cleaning up..." -ForegroundColor Yellow
        Remove-Item -Path $TestDir -Recurse -Force
    }
    
    New-Item -ItemType Directory -Path $TestDir -Force | Out-Null
    
    # NOW we can log (directory exists)
    Write-BenchmarkLog "Initializing test environment: $memoryStatus" "INFO"
    Write-BenchmarkLog "Created test directory: $TestDir" "INFO"
    
    # Clone repository
    Write-BenchmarkLog "Cloning repository..." "INFO"
    
    # Clone to a temp directory first, then copy contents
    $tempCloneDir = Join-Path $env:TEMP "benchmark-clone-$(Get-Date -Format 'yyyyMMddHHmmss')"
    
    $gitOutput = git clone $RepoUrl $tempCloneDir 2>&1
    
    if ($LASTEXITCODE -ne 0) {
        Write-BenchmarkLog "Git clone failed: $gitOutput" "ERROR"
        throw "Failed to clone repository. Error: $gitOutput"
    }
    
    # Copy contents to test directory
    Get-ChildItem -Path $tempCloneDir -Force | Copy-Item -Destination $TestDir -Recurse -Force
    
    # Clean up temp clone
    Remove-Item -Path $tempCloneDir -Recurse -Force -ErrorAction SilentlyContinue
    
    # Change to test directory
    Set-Location $TestDir
    
    # Copy copilot-instructions.md into the cloned repo so GitHub Copilot picks it up
    $instructionsSrc = Join-Path $PSScriptRoot "..\.github\instructions\copilot-instructions.md"
    $instructionsDst = Join-Path $TestDir ".github" "copilot-instructions.md"
    $ghDir = Join-Path $TestDir ".github"
    if (-not (Test-Path $ghDir)) {
        New-Item -ItemType Directory -Path $ghDir -Force | Out-Null
    }
    Copy-Item -Path $instructionsSrc -Destination $instructionsDst -Force
    Write-BenchmarkLog "Copied copilot-instructions.md to $instructionsDst" "INFO"
    
    # Initialize metrics file (paths already set in Start-Benchmark)
    $csvHeader = "Phase,Step,Description,Tokens_Before,Tokens_After,Tokens_Delta,File_Reads,Grep_Searches,Semantic_Searches,MCP_Tool_Calls,User_Interactions,Violations_Found,Notes"
    Set-Content -Path $global:metricsFile -Value $csvHeader
    
    Write-BenchmarkLog "Test environment initialized" "INFO"
    
    # Open VS Code workspace
    Write-BenchmarkLog "Opening VS Code workspace..." "INFO"
    code $TestDir
    
    Start-Sleep -Seconds 5  # Wait for VS Code to initialize
    
    return $TestDir
}

# Configure Copilot memory setting
function Set-CopilotMemory {
    param([bool]$Enable)
    
    $status = if ($Enable) { "enabled" } else { "disabled" }
    Write-BenchmarkLog "Setting Copilot memory: $status" "INFO"
    
    # VS Code settings path
    $settingsPath = "$env:APPDATA\Code - Insiders\User\settings.json"
    
    if (-not (Test-Path $settingsPath)) {
        $settingsPath = "$env:APPDATA\Code\User\settings.json"
    }
    
    if (Test-Path $settingsPath) {
        $settings = Get-Content $settingsPath -Raw | ConvertFrom-Json
        
        # Add or update memory setting
        if ($Enable) {
            $settings | Add-Member -NotePropertyName "github.copilot.advanced.memory.enabled" -NotePropertyValue $true -Force
        } else {
            $settings | Add-Member -NotePropertyName "github.copilot.advanced.memory.enabled" -NotePropertyValue $false -Force
        }
        
        $settings | ConvertTo-Json -Depth 10 | Set-Content $settingsPath
        Write-BenchmarkLog "Copilot memory setting updated" "INFO"
    } else {
        Write-BenchmarkLog "VS Code settings file not found, please configure manually" "WARN"
        Write-Host "`nPlease manually set Copilot memory to: $status"
        Write-Host "Press Enter when ready to continue..."
        Read-Host
    }
}

# Load prompts from benchmark script with phase information
function Get-BenchmarkPrompts {
    $promptsFile = ".\.github\instructions\benchmark-execution-script.md"
    
    if (-not (Test-Path $promptsFile)) {
        throw "Benchmark prompts file not found: $promptsFile"
    }
    
    $content = Get-Content $promptsFile -Raw
    
    # Split content into sections to track phases and steps
    $sections = $content -split '(?=### Phase \d+:|#### Step \d+\.\d+:)'
    
    $prompts = @()
    $currentPhase = ""
    $currentPhaseTitle = ""
    $currentStep = ""
    $currentStepTitle = ""
    
    foreach ($section in $sections) {
        if ($section -match '^### Phase (\d+): (.+)') {
            $currentPhase = $matches[1]
            $currentPhaseTitle = $matches[2].Trim()
            continue
        }
        
        if ($section -match '^#### Step (\d+\.\d+): (.+)') {
            $currentStep = $matches[1]
            $currentStepTitle = $matches[2].Trim()
            
            # Look for **Your Prompt:** sections followed by code blocks
            $promptPattern = '\*\*Your Prompt:\*\*\s*```(?:text)?\s*([^`]+)```'
            $promptMatches = [regex]::Matches($section, $promptPattern, [System.Text.RegularExpressions.RegexOptions]::Singleline)
            
            foreach ($match in $promptMatches) {
                $prompts += @{
                    Phase = [int]$currentPhase
                    PhaseTitle = $currentPhaseTitle
                    Step = $currentStep
                    StepTitle = $currentStepTitle
                    Prompt = $match.Groups[1].Value.Trim()
                }
            }
        }
    }
    
    Write-BenchmarkLog "Loaded $($prompts.Count) prompts from benchmark script" "INFO"
    return $prompts
}

# Parse operation_summary.txt file for metrics
function Get-OperationSummaryMetrics {
    param(
        [string]$WorkspaceDir
    )
    
    # Look for operation_summary files (including numbered ones)
    $summaryFiles = Get-ChildItem -Path $WorkspaceDir -Filter "operation_summary*.txt" -ErrorAction SilentlyContinue | 
        Sort-Object LastWriteTime -Descending
    
    if ($summaryFiles.Count -eq 0) {
        Write-Host "WARNING: No operation_summary.txt file found!" -ForegroundColor Yellow
        Write-Host "Copilot should have created this file. Please check if it exists." -ForegroundColor Yellow
        return $null
    }
    
    # Use the most recently modified file
    $latestFile = $summaryFiles[0]
    Write-Host "Reading metrics from: $($latestFile.Name)" -ForegroundColor Cyan
    
    $content = Get-Content -Path $latestFile.FullName -Raw
    
    # Parse metrics using regex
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
    if ($content -match 'Tokens_Before:\s*(\d+)') { $metrics.TokensBefore = [int]$matches[1] }
    if ($content -match 'Tokens_After:\s*(\d+)') { $metrics.TokensAfter = [int]$matches[1] }
    if ($content -match 'Tokens_Delta:\s*(\d+)') { $metrics.TokensDelta = [int]$matches[1] }
    
    # Extract tool usage metrics from the new indented Tool_Usage section
    # The format is now:
    # Tool_Usage:
    #   tool_name: [number]
    #   another_tool: [number]
    
    # Match tool entries within the Tool_Usage section (handles indentation with spaces or tabs)
    if ($content -match '[\t ]+read_file:\s*(\d+)') { $metrics.FileReads = [int]$matches[1] }
    if ($content -match '[\t ]+grep_search:\s*(\d+)') { $metrics.GrepSearches = [int]$matches[1] }
    if ($content -match '[\t ]+semantic_search:\s*(\d+)') { $metrics.SemanticSearches = [int]$matches[1] }
    
    # Count MCP tool calls - look for any mcp_* prefixed tools in the Tool_Usage section
    $mcpMatches = [regex]::Matches($content, '[\t ]+mcp_[a-zA-Z0-9_]+:\s*(\d+)')
    $mcpTotal = 0
    foreach ($match in $mcpMatches) {
        $mcpTotal += [int]$match.Groups[1].Value
    }
    $metrics.MCPToolCalls = $mcpTotal
    
    # Extract additional metrics
    if ($content -match 'User_Interactions:\s*(\d+)') { $metrics.UserInteractions = [int]$matches[1] }
    
    # Extract compliance violations from INSTRUCTION COMPLIANCE section
    if ($content -match 'Violations_Found:\s*(\d+)') { $metrics.ViolationsFound = [int]$matches[1] }
    
    # Store additional tool details in notes - dynamically extract from Tool_Usage section
    $toolDetails = @()
    
    # Find the Tool_Usage section and extract all tools dynamically
    if ($content -match 'Tool_Usage:\s*(.*?)(?:\n\n|\n[A-Z]|\z)') {
        $toolUsageSection = $matches[1]
        
        # Match all indented tool entries (any tool name followed by colon and number)
        $allToolMatches = [regex]::Matches($toolUsageSection, '[\t ]+([a-zA-Z0-9_]+):\s*(\d+)')
        
        foreach ($match in $allToolMatches) {
            $toolName = $match.Groups[1].Value
            $toolCount = $match.Groups[2].Value
            
            # Skip the main metrics we already collect separately
            if ($toolName -notin @('read_file', 'grep_search', 'semantic_search')) {
                # Skip MCP tools as they're already counted in MCPToolCalls
                if (!$toolName.StartsWith('mcp_')) {
                    $toolDetails += "$toolName`:$toolCount"
                }
            }
        }
    }
    
    $metrics.Notes = $toolDetails -join '|'
    
    return $metrics
}

# Verification prompt template for instruction compliance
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

# Execute prompt via Copilot CLI
function Invoke-CopilotPrompt {
    param(
        [string]$Prompt,
        [string]$Phase,
        [string]$Step,
        [hashtable]$Metrics
    )
    
    Write-BenchmarkLog "Executing prompt for $Phase - $Step" "INFO"
    Write-Host "`n========================================" -ForegroundColor Cyan
    Write-Host "PHASE: $Phase" -ForegroundColor Yellow
    Write-Host "STEP: $Step" -ForegroundColor Yellow
    Write-Host "========================================" -ForegroundColor Cyan
    Write-Host "`nPROMPT:" -ForegroundColor Green
    Write-Host $Prompt -ForegroundColor White
    Write-Host "`n========================================" -ForegroundColor Cyan
    
    # Record start time
    $startTime = Get-Date
    
    # Create a temporary file with the prompt
    $promptFile = Join-Path $env:TEMP "copilot-prompt-$testRunId.txt"
    Set-Content -Path $promptFile -Value $Prompt
    
    Write-Host "`nPress Enter to execute this prompt in VS Code Copilot Chat..."
    Read-Host
    
    # Instructions for user
    Write-Host "`nInstructions:" -ForegroundColor Yellow
    Write-Host "1. Copy the prompt above to VS Code Copilot Chat" -ForegroundColor White
    Write-Host "2. Execute the prompt and wait for completion" -ForegroundColor White
    Write-Host "3. Copilot should create an operation_summary.txt file" -ForegroundColor White
    Write-Host "4. Return here when done" -ForegroundColor White
    Write-Host ""
    
    Read-Host "Press Enter when prompt execution is complete and operation_summary.txt has been created"
    
    # Now execute the verification prompt
    Write-Host "`n========================================" -ForegroundColor Magenta
    Write-Host "VERIFICATION STEP" -ForegroundColor Magenta
    Write-Host "========================================" -ForegroundColor Magenta
    Write-Host "`nVERIFICATION PROMPT:" -ForegroundColor Yellow
    Write-Host $script:VerificationPrompt -ForegroundColor White
    Write-Host "`n========================================" -ForegroundColor Magenta
    
    Write-Host "`nInstructions:" -ForegroundColor Yellow
    Write-Host "1. Copy the VERIFICATION PROMPT above to VS Code Copilot Chat" -ForegroundColor White
    Write-Host "2. Execute the prompt - Copilot will update operation_summary.txt with compliance info" -ForegroundColor White
    Write-Host "3. Return here when verification is complete" -ForegroundColor White
    Write-Host ""
    
    Read-Host "Press Enter when verification is complete and operation_summary.txt has been updated"
    
    # Record end time
    $endTime = Get-Date
    $duration = ($endTime - $startTime).TotalSeconds
    
    # Read metrics from operation_summary.txt file
    Write-Host "`n========================================" -ForegroundColor Cyan
    Write-Host "Reading Metrics from operation_summary.txt" -ForegroundColor Yellow
    Write-Host "========================================" -ForegroundColor Cyan
    
    $parsedMetrics = Get-OperationSummaryMetrics -WorkspaceDir (Get-Location)
    
    if ($null -eq $parsedMetrics) {
        Write-Host "`nFalling back to manual metric collection..." -ForegroundColor Yellow
        Write-Host "Note: Copilot should create operation_summary.txt automatically`n" -ForegroundColor Gray
        
        # Fallback to manual collection if file not found
        $tokenBefore = Read-Host "Tokens before (or press Enter to skip)"
        $Metrics.TokensBefore = if ([string]::IsNullOrWhiteSpace($tokenBefore)) { 0 } else { [int]$tokenBefore }
        
        $tokenAfter = Read-Host "Tokens after (or press Enter to skip)"
        $Metrics.TokensAfter = if ([string]::IsNullOrWhiteSpace($tokenAfter)) { 0 } else { [int]$tokenAfter }
        
        $Metrics.TokensDelta = $Metrics.TokensAfter - $Metrics.TokensBefore
        
        $fileReads = Read-Host "read_file calls"
        $Metrics.FileReads = if ([string]::IsNullOrWhiteSpace($fileReads) -or $fileReads -notmatch '^\d+$') { 0 } else { [int]$fileReads }
        
        $grepSearches = Read-Host "grep_search calls"
        $Metrics.GrepSearches = if ([string]::IsNullOrWhiteSpace($grepSearches) -or $grepSearches -notmatch '^\d+$') { 0 } else { [int]$grepSearches }
        
        $semanticSearches = Read-Host "semantic_search calls"
        $Metrics.SemanticSearches = if ([string]::IsNullOrWhiteSpace($semanticSearches) -or $semanticSearches -notmatch '^\d+$') { 0 } else { [int]$semanticSearches }
        
        $mcpCalls = Read-Host "MCP tool calls"
        $Metrics.MCPToolCalls = if ([string]::IsNullOrWhiteSpace($mcpCalls) -or $mcpCalls -notmatch '^\d+$') { 0 } else { [int]$mcpCalls }
        
        $userInteractions = Read-Host "User clarifications"
        $Metrics.UserInteractions = if ([string]::IsNullOrWhiteSpace($userInteractions) -or $userInteractions -notmatch '^\d+$') { 0 } else { [int]$userInteractions }
        
        $violations = Read-Host "Instruction violations"
        $Metrics.ViolationsFound = if ([string]::IsNullOrWhiteSpace($violations) -or $violations -notmatch '^\d+$') { 0 } else { [int]$violations }
        
        $Metrics.Notes = "Manual fallback - operation_summary.txt not found"
    } else {
        # Use metrics from operation_summary.txt
        $Metrics.TokensBefore = $parsedMetrics.TokensBefore
        $Metrics.TokensAfter = $parsedMetrics.TokensAfter
        $Metrics.TokensDelta = $parsedMetrics.TokensDelta
        $Metrics.FileReads = $parsedMetrics.FileReads
        $Metrics.GrepSearches = $parsedMetrics.GrepSearches
        $Metrics.SemanticSearches = $parsedMetrics.SemanticSearches
        $Metrics.MCPToolCalls = $parsedMetrics.MCPToolCalls
        $Metrics.UserInteractions = $parsedMetrics.UserInteractions
        $Metrics.ViolationsFound = $parsedMetrics.ViolationsFound
        $Metrics.Notes = $parsedMetrics.Notes
        
        Write-Host "✓ Metrics loaded successfully from operation_summary.txt" -ForegroundColor Green
        if ($Metrics.ViolationsFound -gt 0) {
            Write-Host "⚠ $($Metrics.ViolationsFound) instruction violation(s) detected" -ForegroundColor Yellow
        }
    }
    
    # Calculate total tool calls from parsed notes
    $totalTools = $Metrics.FileReads + $Metrics.GrepSearches + $Metrics.SemanticSearches + $Metrics.MCPToolCalls
    
    # Display summary
    Write-Host "`n========================================" -ForegroundColor Green
    Write-Host "Step Summary" -ForegroundColor Green
    Write-Host "========================================" -ForegroundColor Green
    Write-Host "Duration: $([Math]::Round($duration, 1))s"
    if ($Metrics.TokensDelta -gt 0) {
        Write-Host "Tokens: $($Metrics.TokensDelta)"
    }
    Write-Host "Total Tools: $totalTools"
    Write-Host "  - File reads: $($Metrics.FileReads)"
    Write-Host "  - Searches: $($Metrics.GrepSearches + $Metrics.SemanticSearches)"
    Write-Host "  - MCP calls: $($Metrics.MCPToolCalls)"
    Write-Host "User Interactions: $($Metrics.UserInteractions)"
    if ($Metrics.ViolationsFound -gt 0) {
        Write-Host "Instruction Violations: $($Metrics.ViolationsFound)" -ForegroundColor Yellow
    } else {
        Write-Host "Instruction Violations: 0" -ForegroundColor Green
    }
    Write-Host ""
    
    Write-BenchmarkMetric -Phase $Phase -Step $Step -Description $Prompt.Substring(0, [Math]::Min(50, $Prompt.Length)) -Metrics $Metrics
    
    Write-BenchmarkLog "Prompt execution completed in $duration seconds" "INFO"
    
    return $Metrics
}

# Execute full benchmark
function Start-Benchmark {
    param([string]$TestDir, [bool]$WithMemory)
    
    # Initialize log file path early
    $global:logFile = Join-Path $TestDir "benchmark-execution.log"
    $global:metricsFile = Join-Path $TestDir "benchmark-metrics.csv"
    
    $memoryStatus = if ($WithMemory) { "WITH MEMORY" } else { "WITHOUT MEMORY" }
    
    # Initialize environment first (creates directory)
    Initialize-TestEnvironment -TestDir $TestDir -WithMemory $WithMemory
    
    Write-BenchmarkLog "========================================" "INFO"
    Write-BenchmarkLog "Starting Benchmark: $memoryStatus" "INFO"
    Write-BenchmarkLog "========================================" "INFO"
    
    # Configure memory setting
    Set-CopilotMemory -Enable $WithMemory
    
    # Load prompts
    $prompts = Get-BenchmarkPrompts
    
    # Execute each phase manually (prompts loaded from markdown)
    # This is semi-automated - user executes in VS Code, script collects metrics
    
    Write-Host "`n" -ForegroundColor Cyan
    Write-Host "========================================" -ForegroundColor Cyan
    Write-Host "BENCHMARK EXECUTION" -ForegroundColor Yellow
    Write-Host "Mode: $memoryStatus" -ForegroundColor Yellow
    Write-Host "========================================" -ForegroundColor Cyan
    Write-Host "`nThis script will guide you through executing each benchmark step."
    Write-Host "You will execute prompts in VS Code Copilot Chat and record metrics here."
    Write-Host "`nPress Enter to begin..."
    Read-Host
    
    $totalMetrics = @{
        TotalTokens = 0
        TotalFileReads = 0
        TotalSearches = 0
        TotalMCPCalls = 0
        TotalInteractions = 0
        TotalViolations = 0
        TotalDuration = 0
        DeploymentAttempts = 0
        DeploymentFailures = 0
        ErrorCorrectionIterations = 0
        TestsPassed = 0
        TestsFailed = 0
        TimeToFirstDeployment = 0
        TimeToWorkingSolution = 0
    }
    
    # Execute prompts
    $promptIndex = 0
    $currentPhase = ""
    
    foreach ($promptData in $prompts) {
        $promptIndex++
        
        # Get actual phase and step from parsed data
        $phaseNum = $promptData.Phase
        $phaseName = "Phase$phaseNum"
        $stepNum = $promptData.Step
        $phaseTitle = $promptData.PhaseTitle
        $stepTitle = $promptData.StepTitle
        $prompt = $promptData.Prompt
        
        # Create metrics hashtable for this step
        $stepMetrics = @{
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
            Duration = 0
        }
        
        # Execute the prompt
        $result = Invoke-CopilotPrompt `
            -Prompt $prompt `
            -Phase $phaseName `
            -Step $stepNum `
            -Metrics $stepMetrics
        
        # Accumulate totals
        $totalMetrics.TotalTokens += $result.TokensDelta
        $totalMetrics.TotalFileReads += $result.FileReads
        $totalMetrics.TotalSearches += $result.GrepSearches + $result.SemanticSearches
        $totalMetrics.TotalMCPCalls += $result.MCPToolCalls
        $totalMetrics.TotalInteractions += $result.UserInteractions
        $totalMetrics.TotalViolations += $result.ViolationsFound
        $totalMetrics.TotalDuration += $result.Duration
        
        # Track deployment metrics dynamically based on phase/step content
        if ($phaseTitle -match "Deployment|Infrastructure" -and $stepTitle -match "Deploy to Azure|Deploy") {
            # First deployment attempt
            $totalMetrics.DeploymentAttempts++
            $totalMetrics.TimeToFirstDeployment = $totalMetrics.TotalDuration
        } elseif ($phaseTitle -match "Error Correction" -or $stepTitle -match "Fix.*Error|Error Correction") {
            # Error correction phase/step
            $totalMetrics.ErrorCorrectionIterations++
        }
        
        # Check if we completed a phase - prompt for VS Code restart
        if ($phaseName -ne $currentPhase -and $currentPhase -ne "") {
            # We just completed a phase
            Write-Host "`n========================================" -ForegroundColor Magenta
            Write-Host "PHASE BOUNDARY: $currentPhase Complete" -ForegroundColor Magenta
            Write-Host "========================================" -ForegroundColor Magenta
            Write-Host "`nTo ensure fair testing, please:" -ForegroundColor Yellow
            Write-Host "1. Save any important work" -ForegroundColor White
            Write-Host "2. Close VS Code completely" -ForegroundColor White
            Write-Host "3. Wait 5 seconds" -ForegroundColor White
            Write-Host "4. Reopen VS Code to this workspace:" -ForegroundColor White
            Write-Host "   $TestDir" -ForegroundColor Cyan
            Write-Host "5. Clear Copilot chat history (click trash icon)" -ForegroundColor White
            Write-Host "`nThis simulates starting a new work session." -ForegroundColor Gray
            Write-Host ""
            
            Write-Host "When VS Code is reopened and ready, press Enter to continue..." -ForegroundColor Yellow
            Read-Host
            
            Write-BenchmarkLog "Phase boundary: Restarted VS Code after $currentPhase" "INFO"
        }
        
        $currentPhase = $phaseName
    }
    
    # Check if solution is working
    Write-Host "`n========================================" -ForegroundColor Cyan
    Write-Host "Final Validation" -ForegroundColor Yellow
    Write-Host "========================================" -ForegroundColor Cyan
    
    $solutionWorking = Read-Host "Is the application fully deployed and working? (y/n)"
    if ($solutionWorking -eq 'y') {
        $totalMetrics.TimeToWorkingSolution = $totalMetrics.TotalDuration
        Write-Host "`n✓ Benchmark completed with working solution!" -ForegroundColor Green
    } else {
        Write-Host "`n⚠ Benchmark completed but solution needs more work" -ForegroundColor Yellow
        Write-Host "Note: Real benchmark should continue until fully working" -ForegroundColor Yellow
    }
    
    # Collect final deployment stats
    Write-Host "`nDeployment Statistics:" -ForegroundColor Cyan
    $deployFailures = Read-Host "Total deployment failures encountered"
    $totalMetrics.DeploymentFailures = if ([string]::IsNullOrWhiteSpace($deployFailures) -or $deployFailures -notmatch '^\d+$') { 0 } else { [int]$deployFailures }
    
    $testsPassed = Read-Host "Total tests passed"
    $totalMetrics.TestsPassed = if ([string]::IsNullOrWhiteSpace($testsPassed) -or $testsPassed -notmatch '^\d+$') { 0 } else { [int]$testsPassed }
    
    $testsFailed = Read-Host "Total tests failed"  
    $totalMetrics.TestsFailed = if ([string]::IsNullOrWhiteSpace($testsFailed) -or $testsFailed -notmatch '^\d+$') { 0 } else { [int]$testsFailed }
    
    Write-BenchmarkLog "========================================" "INFO"
    Write-BenchmarkLog "Benchmark execution completed" "INFO"
    Write-BenchmarkLog "Final Statistics:" "INFO"
    Write-BenchmarkLog "  Total Tokens: $($totalMetrics.TotalTokens)" "INFO"
    Write-BenchmarkLog "  Total Tool Calls: $($totalMetrics.TotalFileReads + $totalMetrics.TotalSearches + $totalMetrics.TotalMCPCalls)" "INFO"
    Write-BenchmarkLog "  Instruction Violations: $($totalMetrics.TotalViolations)" "INFO"
    Write-BenchmarkLog "  Deployment Attempts: $($totalMetrics.DeploymentAttempts)" "INFO"
    Write-BenchmarkLog "  Error Correction Iterations: $($totalMetrics.ErrorCorrectionIterations)" "INFO"
    Write-BenchmarkLog "  Tests Passed: $($totalMetrics.TestsPassed)" "INFO"
    Write-BenchmarkLog "  Tests Failed: $($totalMetrics.TestsFailed)" "INFO"
    Write-BenchmarkLog "  Time to Working Solution: $([Math]::Round($totalMetrics.TimeToWorkingSolution / 60, 1)) minutes" "INFO"
    Write-BenchmarkLog "========================================" "INFO"
    Write-BenchmarkLog "Metrics saved to: $global:metricsFile" "INFO"
    Write-BenchmarkLog "Logs saved to: $global:logFile" "INFO"
    
    return $totalMetrics
}

# Generate comparison report
function New-ComparisonReport {
    param(
        [string]$WithoutMemoryDir,
        [string]$WithMemoryDir,
        [string]$OutputPath
    )
    
    Write-BenchmarkLog "Generating comparison report..." "INFO"
    
    # Load metrics from both runs
    $metricsWithout = Import-Csv -Path "$WithoutMemoryDir\benchmark-metrics.csv"
    $metricsWith = Import-Csv -Path "$WithMemoryDir\benchmark-metrics.csv"
    
    # Calculate totals
    $totalWithout = @{
        Tokens = ($metricsWithout | Measure-Object -Property Tokens_Delta -Sum).Sum
        FileReads = ($metricsWithout | Measure-Object -Property File_Reads -Sum).Sum
        Searches = ($metricsWithout | Measure-Object -Property Grep_Searches -Sum).Sum + ($metricsWithout | Measure-Object -Property Semantic_Searches -Sum).Sum
        MCPCalls = ($metricsWithout | Measure-Object -Property MCP_Tool_Calls -Sum).Sum
        Interactions = ($metricsWithout | Measure-Object -Property User_Interactions -Sum).Sum
        Violations = ($metricsWithout | Measure-Object -Property Violations_Found -Sum).Sum
    }
    
    $totalWith = @{
        Tokens = ($metricsWith | Measure-Object -Property Tokens_Delta -Sum).Sum
        FileReads = ($metricsWith | Measure-Object -Property File_Reads -Sum).Sum
        Searches = ($metricsWith | Measure-Object -Property Grep_Searches -Sum).Sum + ($metricsWith | Measure-Object -Property Semantic_Searches -Sum).Sum
        MCPCalls = ($metricsWith | Measure-Object -Property MCP_Tool_Calls -Sum).Sum
        Interactions = ($metricsWith | Measure-Object -Property User_Interactions -Sum).Sum
        Violations = ($metricsWith | Measure-Object -Property Violations_Found -Sum).Sum
    }
    
    # Calculate improvements
    $improvements = @{
        Tokens = [Math]::Round((1 - ($totalWith.Tokens / $totalWithout.Tokens)) * 100, 2)
        FileReads = [Math]::Round((1 - ($totalWith.FileReads / $totalWithout.FileReads)) * 100, 2)
        Searches = [Math]::Round((1 - ($totalWith.Searches / $totalWithout.Searches)) * 100, 2)
        MCPCalls = [Math]::Round((1 - ($totalWith.MCPCalls / $totalWithout.MCPCalls)) * 100, 2)
        Interactions = [Math]::Round((1 - ($totalWith.Interactions / $totalWithout.Interactions)) * 100, 2)
        Violations = if ($totalWithout.Violations -gt 0) { [Math]::Round((1 - ($totalWith.Violations / $totalWithout.Violations)) * 100, 2) } else { 0 }
    }
    
    # Generate markdown report
    $report = @"
# Copilot Memory Tool Benchmark Results

## Test Configuration
- Test Date: $(Get-Date -Format "yyyy-MM-dd HH:mm:ss")
- Application: Community Bulletin Board
- Test Run ID (Without Memory): $WithoutMemoryDir
- Test Run ID (With Memory): $WithMemoryDir

## Token Consumption Comparison

| Metric | Without Memory | With Memory | Improvement |
|--------|----------------|-------------|-------------|
| Total Tokens | $($totalWithout.Tokens) | $($totalWith.Tokens) | $($improvements.Tokens)% |

## Tool Usage Comparison

| Tool Type | Without Memory | With Memory | Reduction |
|-----------|----------------|-------------|-----------|
| File Reads | $($totalWithout.FileReads) | $($totalWith.FileReads) | $($improvements.FileReads)% |
| Searches | $($totalWithout.Searches) | $($totalWith.Searches) | $($improvements.Searches)% |
| MCP Tool Calls | $($totalWithout.MCPCalls) | $($totalWith.MCPCalls) | $($improvements.MCPCalls)% |

## User Interaction Comparison

| Metric | Without Memory | With Memory | Improvement |
|--------|----------------|-------------|-------------|
| Total Interactions | $($totalWithout.Interactions) | $($totalWith.Interactions) | $($improvements.Interactions)% |

## Instruction Compliance Comparison

| Metric | Without Memory | With Memory | Improvement |
|--------|----------------|-------------|-------------|
| Total Violations | $($totalWithout.Violations) | $($totalWith.Violations) | $($improvements.Violations)% |

## Summary

The memory tool provided:
- **$($improvements.Tokens)%** reduction in token consumption
- **$($improvements.FileReads)%** reduction in file reads
- **$($improvements.Searches)%** reduction in searches
- **$($improvements.Interactions)%** reduction in user interactions
- **$($improvements.Violations)%** reduction in instruction violations

## Detailed Metrics

### Without Memory
See: $WithoutMemoryDir\benchmark-metrics.csv

### With Memory
See: $WithMemoryDir\benchmark-metrics.csv

---
Generated on: $(Get-Date -Format "yyyy-MM-dd HH:mm:ss")
"@
    
    Set-Content -Path $OutputPath -Value $report
    Write-BenchmarkLog "Comparison report generated: $OutputPath" "INFO"
    
    return $report
}

# Main execution
try {
    Write-Host "`n========================================" -ForegroundColor Cyan
    Write-Host "Copilot Memory Benchmark Automation" -ForegroundColor Yellow
    Write-Host "========================================`n" -ForegroundColor Cyan
    
    # Ensure output directory exists
    if (-not (Test-Path $OutputDir)) {
        New-Item -ItemType Directory -Path $OutputDir -Force | Out-Null
    }
    
    $withoutMemoryDir = $null
    $withMemoryDir = $null
    
    # Execute benchmarks based on mode
    if ($Mode -eq 'without-memory' -or $Mode -eq 'both') {
        $withoutMemoryDir = Join-Path $OutputDir "run-$testRunId-without-memory"
        Write-Host "Starting benchmark WITHOUT memory..." -ForegroundColor Yellow
        Start-Benchmark -TestDir $withoutMemoryDir -WithMemory $false
    }
    
    if ($Mode -eq 'with-memory' -or $Mode -eq 'both') {
        Start-Sleep -Seconds 5
        $withMemoryDir = Join-Path $OutputDir "run-$testRunId-with-memory"
        Write-Host "`nStarting benchmark WITH memory..." -ForegroundColor Yellow
        Start-Benchmark -TestDir $withMemoryDir -WithMemory $true
    }
    
    # Generate comparison report if both were run
    if ($Mode -eq 'both' -and $withoutMemoryDir -and $withMemoryDir) {
        $reportPath = Join-Path $OutputDir "comparison-report-$testRunId.md"
        $report = New-ComparisonReport -WithoutMemoryDir $withoutMemoryDir -WithMemoryDir $withMemoryDir -OutputPath $reportPath
        
        Write-Host "`n========================================" -ForegroundColor Cyan
        Write-Host "BENCHMARK COMPLETE" -ForegroundColor Green
        Write-Host "========================================" -ForegroundColor Cyan
        Write-Host "`nComparison report: $reportPath" -ForegroundColor Yellow
        Write-Host "`nOpening report..." -ForegroundColor Yellow
        code $reportPath
    }
    
    Write-Host "`nBenchmark automation completed successfully!" -ForegroundColor Green
}
catch {
    Write-Host "`nError: $_" -ForegroundColor Red
    Write-Host $_.ScriptStackTrace -ForegroundColor Red
    exit 1
}
