# Clear GitHub Copilot Memory
# Wipes the contents of GitHub Copilot's memory feature to ensure clean state
# for benchmarking scenarios comparing "with memory" vs "without memory" performance.

param(
    [Parameter(Mandatory=$false)]
    [switch]$Confirm,

    [Parameter(Mandatory=$false)]
    [switch]$WhatIf
)

$ErrorActionPreference = "Stop"

function Write-Status {
    param($Message, $Color = "White")
    Write-Host "  $Message" -ForegroundColor $Color
}

function Clear-CopilotMemoryViaCLI {
    # Try using GitHub Copilot CLI to clear memory
    try {
        $copilotExe = Get-Command copilot -ErrorAction SilentlyContinue
        if (-not $copilotExe) {
            Write-Status "GitHub Copilot CLI not found" "Yellow"
            return $false
        }

        Write-Status "Checking Copilot CLI memory commands..." "Gray"
        
        # Check if memory commands are available
        $helpOutput = & copilot --help 2>&1 | Out-String
        
        if ($helpOutput -match "memory") {
            Write-Status "Found memory commands in Copilot CLI" "Green"
            
            if ($WhatIf) {
                Write-Status "Would run: copilot memory clear" "Cyan"
                return $true
            }
            
            # Try to clear memory
            Write-Status "Clearing Copilot memory..." "Yellow"
            $result = & copilot memory clear 2>&1
            
            if ($LASTEXITCODE -eq 0) {
                Write-Status "Successfully cleared Copilot memory via CLI" "Green"
                return $true
            } else {
                Write-Status "Failed to clear memory via CLI: $result" "Red"
                return $false
            }
        } else {
            Write-Status "No memory commands found in Copilot CLI" "Yellow"
            return $false
        }
    }
    catch {
        Write-Status "Error accessing Copilot CLI: $_" "Red"
        return $false
    }
}

function Clear-CopilotMemoryViaVSCode {
    # Try using VS Code commands to clear memory
    try {
        $codeExe = Get-Command code -ErrorAction SilentlyContinue
        if (-not $codeExe) {
            Write-Status "VS Code CLI not found" "Yellow"
            return $false
        }

        Write-Status "Attempting to clear memory via VS Code commands..." "Gray"
        
        if ($WhatIf) {
            Write-Status "Would run VS Code commands to clear Copilot memory" "Cyan"
            return $true
        }

        # Try common VS Code commands for clearing Copilot memory
        $commands = @(
            "github.copilot.clearMemory",
            "github.copilot.memory.clear",
            "copilot.clearMemory"
        )

        $success = $false
        foreach ($cmd in $commands) {
            try {
                Write-Status "Trying command: $cmd" "Gray"
                $result = & code --command $cmd 2>&1 | Out-String
                
                # Check both exit code AND output for signs of failure
                if ($LASTEXITCODE -eq 0 -and $result -notmatch "error|failed|not found|unknown command|invalid") {
                    Write-Status "Successfully executed: $cmd" "Green"
                    $success = $true
                    break
                } else {
                    Write-Status "Command failed: $cmd" "Gray"
                    if ($result.Trim()) {
                        Write-Status "  Output: $($result.Trim())" "Gray"
                    }
                }
            }
            catch {
                Write-Status "Command failed: $cmd" "Gray"
            }
        }

        if ($success) {
            Write-Status "Memory cleared via VS Code commands" "Green"
            return $true
        } else {
            Write-Status "No VS Code memory clear commands succeeded" "Yellow"
            return $false
        }
    }
    catch {
        Write-Status "Error accessing VS Code CLI: $_" "Red"
        return $false
    }
}

function Clear-CopilotMemoryViaGitHubCLI {
    # Try using GitHub CLI to manage Copilot memory
    try {
        $ghExe = Get-Command gh -ErrorAction SilentlyContinue
        if (-not $ghExe) {
            Write-Status "GitHub CLI not found" "Yellow"
            return $false
        }

        Write-Status "Checking GitHub CLI for Copilot memory management..." "Gray"
        
        # Check if GitHub CLI has Copilot memory management
        $extensionsOutput = & gh extension list 2>&1 | Out-String
        
        if ($WhatIf) {
            Write-Status "Would check for GitHub CLI Copilot memory commands" "Cyan"
            return $true
        }

        # Try potential GitHub CLI commands for memory management
        $commands = @(
            @("copilot", "memory", "clear"),
            @("copilot", "clear-memory")
        )

        $success = $false
        foreach ($cmdParts in $commands) {
            try {
                $cmdString = $cmdParts -join " "
                Write-Status "Trying: gh $cmdString" "Gray"
                
                $result = & gh @cmdParts 2>&1 | Out-String
                
                # Check both exit code AND output content for actual success
                if ($LASTEXITCODE -eq 0 -and $result -notmatch "error:|Invalid command|not found|unknown command") {
                    Write-Status "Successfully executed: gh $cmdString" "Green"
                    $success = $true
                    break
                } else {
                    Write-Status "Command failed: gh $cmdString" "Gray"
                    if ($result -match "error:|Invalid command") {
                        Write-Status "  Output: $($result.Trim())" "Gray"
                    }
                }
            }
            catch {
                Write-Status "Command not available: gh $cmdString" "Gray"
            }
        }

        return $success
    }
    catch {
        Write-Status "Error accessing GitHub CLI: $_" "Red"
        return $false
    }
}

function Clear-CopilotMemoryFiles {
    # Try to clear local Copilot memory files/cache
    try {
        Write-Status "Checking for local Copilot memory/cache files..." "Gray"
        
        # Common locations where Copilot might store memory data
        $possiblePaths = @(
            "$env:USERPROFILE\.copilot",
            "$env:USERPROFILE\.github-copilot",
            "$env:APPDATA\GitHub Copilot",
            "$env:LOCALAPPDATA\GitHub Copilot",
            "$env:USERPROFILE\.vscode\extensions\github.copilot*\memory",
            "$env:USERPROFILE\.vscode-insiders\extensions\github.copilot*\memory"
        )

        $clearedPaths = @()
        
        foreach ($path in $possiblePaths) {
            $expandedPaths = @()
            
            # Handle wildcards
            if ($path -like "*`**") {
                try {
                    $expandedPaths = Get-ChildItem -Path $path -ErrorAction SilentlyContinue | Where-Object { $_.PSIsContainer }
                }
                catch { continue }
            } else {
                if (Test-Path $path -ErrorAction SilentlyContinue) {
                    $expandedPaths = @(Get-Item $path)
                }
            }

            foreach ($expandedPath in $expandedPaths) {
                $fullPath = $expandedPath.FullName
                
                if ($WhatIf) {
                    Write-Status "Would clear: $fullPath" "Cyan"
                    $clearedPaths += $fullPath
                    continue
                }

                # Look for memory-related files
                $memoryFiles = @()
                if (Test-Path $fullPath) {
                    $memoryFiles = Get-ChildItem -Path $fullPath -Recurse -File -ErrorAction SilentlyContinue |
                        Where-Object { $_.Name -match "(memory|cache|storage)" -or $_.Extension -in @(".json", ".db", ".sqlite") }
                }

                if ($memoryFiles.Count -gt 0) {
                    Write-Status "Found $($memoryFiles.Count) potential memory files in: $fullPath" "Yellow"
                    
                    foreach ($file in $memoryFiles) {
                        try {
                            if ($VerbosePreference -eq 'Continue') {
                                Write-Status "Removing: $($file.FullName)" "Gray"
                            }
                            Remove-Item $file.FullName -Force
                        }
                        catch {
                            Write-Status "Could not remove: $($file.FullName) - $_" "Red"
                        }
                    }
                    $clearedPaths += $fullPath
                }
            }
        }

        if ($clearedPaths.Count -gt 0) {
            Write-Status "Cleared memory files from $($clearedPaths.Count) locations" "Green"
            if ($VerbosePreference -eq 'Continue') {
                foreach ($path in $clearedPaths) {
                    Write-Status "  - $path" "Gray"
                }
            }
            return $true
        } else {
            Write-Status "No local memory files found to clear" "Yellow"
            return $false
        }
    }
    catch {
        Write-Status "Error clearing local memory files: $_" "Red"
        return $false
    }
}

# ── Main execution ───────────────────────────────────────────────────────────

try {
    Write-Host ""
    Write-Host "========================================" -ForegroundColor Cyan
    Write-Host "  Clear GitHub Copilot Memory" -ForegroundColor Yellow
    Write-Host "========================================" -ForegroundColor Cyan

    if ($WhatIf) {
        Write-Status "WhatIf mode - showing what would be done" "Cyan"
        Write-Host ""
    }

    if (-not $Confirm -and -not $WhatIf) {
        $response = Read-Host "This will clear all GitHub Copilot memory. Continue? (y/N)"
        if ($response -ne "y" -and $response -ne "Y" -and $response -ne "yes") {
            Write-Status "Operation cancelled" "Yellow"
            exit 0
        }
    }

    Write-Host ""
    Write-Status "Starting Copilot memory cleanup..." "White"
    Write-Host ""

    $methodsResults = @{
        "CLI"      = Clear-CopilotMemoryViaCLI
        "VSCode"   = Clear-CopilotMemoryViaVSCode
        "GitHub"   = Clear-CopilotMemoryViaGitHubCLI
        "Files"    = Clear-CopilotMemoryFiles
    }

    $successCount = 0
    $totalMethods = $methodsResults.Count

    Write-Host ""
    foreach ($method in $methodsResults.Keys) {
        $result = $methodsResults[$method]
        if ($result) {
            $successCount++
        }
    }

    Write-Host ""
    Write-Host "========================================" -ForegroundColor Cyan
    Write-Host "  Memory Clear Complete" -ForegroundColor $(if ($successCount -gt 0) {"Green"} else {"Yellow"})
    Write-Host "========================================" -ForegroundColor Cyan
    Write-Status "Methods successful: $successCount / $totalMethods" "White"
    
    if ($successCount -eq 0) {
        Write-Status "No memory was cleared - Copilot may not have memory features enabled" "Yellow"
        Write-Status "or memory may already be empty" "Yellow"
    } elseif ($successCount -eq $totalMethods) {
        Write-Status "All available memory clearing methods succeeded" "Green"
    } else {
        Write-Status "Some memory clearing methods succeeded - memory should be cleared" "Green"
    }
    
    Write-Host "========================================" -ForegroundColor Cyan
    Write-Host ""

    if ($WhatIf) {
        Write-Status "WhatIf completed - no actual changes made" "Cyan"
    } else {
        Write-Status "Copilot memory cleanup completed" "Green"
        Write-Status "You may want to restart VS Code or Copilot CLI to ensure changes take effect" "Gray"
    }

}
catch {
    Write-Host ""
    Write-Host "Error: $_" -ForegroundColor Red
    Write-Host $_.ScriptStackTrace -ForegroundColor Red
    exit 1
}