# Interactive Metrics Dashboard
# This script provides a visual dashboard for benchmark results

param(
    [Parameter(Mandatory=$false)]
    [string]$BenchmarkDir = "Q:\benchmark-runs"
)

$ErrorActionPreference = "Stop"

function Show-MainMenu {
    Clear-Host
    Write-Host "========================================" -ForegroundColor Cyan
    Write-Host "   Benchmark Metrics Dashboard" -ForegroundColor Yellow
    Write-Host "========================================`n" -ForegroundColor Cyan
    
    Write-Host "1. List All Benchmark Runs" -ForegroundColor White
    Write-Host "2. Compare Two Runs" -ForegroundColor White
    Write-Host "3. View Run Details" -ForegroundColor White
    Write-Host "4. Generate Comparison Report" -ForegroundColor White
    Write-Host "5. View Trends (All Runs)" -ForegroundColor White
    Write-Host "6. Export Data to CSV" -ForegroundColor White
    Write-Host "7. Clean Old Runs" -ForegroundColor White
    Write-Host "Q. Quit`n" -ForegroundColor White
    
    $choice = Read-Host "Select an option"
    return $choice
}

function Get-BenchmarkRuns {
    if (-not (Test-Path $BenchmarkDir)) {
        Write-Host "No benchmark runs found in: $BenchmarkDir" -ForegroundColor Yellow
        return @()
    }
    
    $runs = Get-ChildItem -Path $BenchmarkDir -Directory | 
            Sort-Object CreationTime -Descending |
            ForEach-Object {
                $metricsFile = Join-Path $_.FullName "benchmark-metrics.csv"
                $hasMemory = $_.Name -match "with-memory"
                
                [PSCustomObject]@{
                    Name = $_.Name
                    Path = $_.FullName
                    Created = $_.CreationTime
                    HasMemory = $hasMemory
                    HasMetrics = Test-Path $metricsFile
                }
            }
    
    return $runs
}

function Show-BenchmarkRuns {
    $runs = Get-BenchmarkRuns
    
    if ($runs.Count -eq 0) {
        Write-Host "`nNo benchmark runs found." -ForegroundColor Yellow
        return
    }
    
    Write-Host "`nBenchmark Runs:" -ForegroundColor Cyan
    Write-Host ("=" * 100) -ForegroundColor Cyan
    
    $index = 1
    foreach ($run in $runs) {
        $memoryStatus = if ($run.HasMemory) { "[WITH MEM]" } else { "[NO MEM]" }
        $metricsStatus = if ($run.HasMetrics) { "✓" } else { "✗" }
        
        $color = if ($run.HasMemory) { "Green" } else { "Yellow" }
        
        Write-Host "$index. " -NoNewline
        Write-Host "$memoryStatus " -ForegroundColor $color -NoNewline
        Write-Host "$($run.Name) " -NoNewline
        Write-Host "[$metricsStatus] " -ForegroundColor $(if ($run.HasMetrics) { "Green" } else { "Red" }) -NoNewline
        Write-Host "- $($run.Created.ToString('yyyy-MM-dd HH:mm'))"
        
        $index++
    }
    
    Write-Host ""
}

function Compare-TwoRuns {
    Show-BenchmarkRuns
    
    $runs = Get-BenchmarkRuns
    if ($runs.Count -lt 2) {
        Write-Host "Need at least 2 runs to compare." -ForegroundColor Yellow
        Read-Host "Press Enter to continue"
        return
    }
    
    Write-Host "`nSelect two runs to compare:" -ForegroundColor Cyan
    $run1Index = [int](Read-Host "First run #") - 1
    $run2Index = [int](Read-Host "Second run #") - 1
    
    if ($run1Index -lt 0 -or $run1Index -ge $runs.Count -or 
        $run2Index -lt 0 -or $run2Index -ge $runs.Count) {
        Write-Host "Invalid selection." -ForegroundColor Red
        Read-Host "Press Enter to continue"
        return
    }
    
    $run1 = $runs[$run1Index]
    $run2 = $runs[$run2Index]
    
    # Load metrics
    $metrics1 = Import-Csv -Path (Join-Path $run1.Path "benchmark-metrics.csv")
    $metrics2 = Import-Csv -Path (Join-Path $run2.Path "benchmark-metrics.csv")
    
    # Calculate totals
    $tokens1 = ($metrics1 | Measure-Object -Property Tokens_Delta -Sum).Sum
    $tokens2 = ($metrics2 | Measure-Object -Property Tokens_Delta -Sum).Sum
    
    $fileReads1 = ($metrics1 | Measure-Object -Property File_Reads -Sum).Sum
    $fileReads2 = ($metrics2 | Measure-Object -Property File_Reads -Sum).Sum
    
    # Display comparison
    Write-Host "`n========================================" -ForegroundColor Cyan
    Write-Host "Comparison Results" -ForegroundColor Yellow
    Write-Host "========================================`n" -ForegroundColor Cyan
    
    Write-Host "Run 1: $($run1.Name)" -ForegroundColor White
    Write-Host "Run 2: $($run2.Name)" -ForegroundColor White
    Write-Host ""
    
    $improvement = [Math]::Round((1 - ($tokens2 / $tokens1)) * 100, 2)
    
    Write-Host "Tokens:" -ForegroundColor Cyan
    Write-Host "  Run 1: $tokens1"
    Write-Host "  Run 2: $tokens2"
    Write-Host "  Change: $improvement%" -ForegroundColor $(if ($improvement -gt 0) { "Green" } else { "Red" })
    Write-Host ""
    
    $fileImprovement = [Math]::Round((1 - ($fileReads2 / $fileReads1)) * 100, 2)
    
    Write-Host "File Reads:" -ForegroundColor Cyan
    Write-Host "  Run 1: $fileReads1"
    Write-Host "  Run 2: $fileReads2"
    Write-Host "  Change: $fileImprovement%" -ForegroundColor $(if ($fileImprovement -gt 0) { "Green" } else { "Red" })
    Write-Host ""
    
    Read-Host "Press Enter to continue"
}

function View-RunDetails {
    Show-BenchmarkRuns
    
    $runs = Get-BenchmarkRuns
    if ($runs.Count -eq 0) {
        Read-Host "Press Enter to continue"
        return
    }
    
    $runIndex = [int](Read-Host "`nSelect run #") - 1
    
    if ($runIndex -lt 0 -or $runIndex -ge $runs.Count) {
        Write-Host "Invalid selection." -ForegroundColor Red
        Read-Host "Press Enter to continue"
        return
    }
    
    $run = $runs[$runIndex]
    $metricsFile = Join-Path $run.Path "benchmark-metrics.csv"
    
    if (-not (Test-Path $metricsFile)) {
        Write-Host "No metrics found for this run." -ForegroundColor Yellow
        Read-Host "Press Enter to continue"
        return
    }
    
    $metrics = Import-Csv -Path $metricsFile
    
    Write-Host "`n========================================" -ForegroundColor Cyan
    Write-Host "Run Details: $($run.Name)" -ForegroundColor Yellow
    Write-Host "========================================`n" -ForegroundColor Cyan
    
    Write-Host "Created: $($run.Created)" -ForegroundColor White
    Write-Host "Path: $($run.Path)" -ForegroundColor White
    Write-Host "Memory: $(if ($run.HasMemory) { 'Enabled' } else { 'Disabled' })" -ForegroundColor White
    Write-Host ""
    
    # Display metrics by phase
    $phases = $metrics | Select-Object -ExpandProperty Phase -Unique
    
    foreach ($phase in $phases) {
        $phaseMetrics = $metrics | Where-Object { $_.Phase -eq $phase }
        $phaseTokens = ($phaseMetrics | Measure-Object -Property Tokens_Delta -Sum).Sum
        
        Write-Host "$phase - Tokens: $phaseTokens" -ForegroundColor Cyan
        
        foreach ($step in $phaseMetrics) {
            Write-Host "  Step $($step.Step): $($step.Tokens_Delta) tokens" -ForegroundColor Gray
        }
        Write-Host ""
    }
    
    Read-Host "Press Enter to continue"
}

function Show-Trends {
    $runs = Get-BenchmarkRuns
    
    if ($runs.Count -eq 0) {
        Write-Host "No runs to analyze." -ForegroundColor Yellow
        Read-Host "Press Enter to continue"
        return
    }
    
    Write-Host "`n========================================" -ForegroundColor Cyan
    Write-Host "Benchmark Trends" -ForegroundColor Yellow
    Write-Host "========================================`n" -ForegroundColor Cyan
    
    # Group by with/without memory
    $withMemory = $runs | Where-Object { $_.HasMemory -and $_.HasMetrics }
    $withoutMemory = $runs | Where-Object { -not $_.HasMemory -and $_.HasMetrics }
    
    Write-Host "Runs WITHOUT Memory: $($withoutMemory.Count)" -ForegroundColor Yellow
    Write-Host "Runs WITH Memory: $($withMemory.Count)" -ForegroundColor Green
    Write-Host ""
    
    if ($withMemory.Count -gt 0) {
        $avgTokensWith = ($withMemory | ForEach-Object {
            $metrics = Import-Csv -Path (Join-Path $_.Path "benchmark-metrics.csv")
            ($metrics | Measure-Object -Property Tokens_Delta -Sum).Sum
        } | Measure-Object -Average).Average
        
        Write-Host "Average Tokens (With Memory): $([Math]::Round($avgTokensWith, 0))" -ForegroundColor Green
    }
    
    if ($withoutMemory.Count -gt 0) {
        $avgTokensWithout = ($withoutMemory | ForEach-Object {
            $metrics = Import-Csv -Path (Join-Path $_.Path "benchmark-metrics.csv")
            ($metrics | Measure-Object -Property Tokens_Delta -Sum).Sum
        } | Measure-Object -Average).Average
        
        Write-Host "Average Tokens (Without Memory): $([Math]::Round($avgTokensWithout, 0))" -ForegroundColor Yellow
    }
    
    if ($withMemory.Count -gt 0 -and $withoutMemory.Count -gt 0) {
        $avgImprovement = [Math]::Round((1 - ($avgTokensWith / $avgTokensWithout)) * 100, 2)
        Write-Host "`nAverage Improvement: $avgImprovement%" -ForegroundColor Cyan
    }
    
    Write-Host ""
    Read-Host "Press Enter to continue"
}

# Main loop
while ($true) {
    $choice = Show-MainMenu
    
    switch ($choice.ToUpper()) {
        "1" {
            Show-BenchmarkRuns
            Read-Host "`nPress Enter to continue"
        }
        "2" {
            Compare-TwoRuns
        }
        "3" {
            View-RunDetails
        }
        "4" {
            Show-BenchmarkRuns
            $runs = Get-BenchmarkRuns
            if ($runs.Count -ge 2) {
                Write-Host "`nGenerate report for:" -ForegroundColor Cyan
                $withoutIdx = [int](Read-Host "Run WITHOUT memory #") - 1
                $withIdx = [int](Read-Host "Run WITH memory #") - 1
                
                if ($withoutIdx -ge 0 -and $withIdx -ge 0) {
                    & "$PSScriptRoot\generate-report.ps1" `
                        -WithoutMemoryDir $runs[$withoutIdx].Path `
                        -WithMemoryDir $runs[$withIdx].Path `
                        -OutputPath "Q:\benchmark-runs\comparison-report-$(Get-Date -Format 'yyyyMMddHHmmss').md"
                }
            }
        }
        "5" {
            Show-Trends
        }
        "Q" {
            Write-Host "`nGoodbye!" -ForegroundColor Green
            exit 0
        }
        default {
            Write-Host "Invalid option." -ForegroundColor Red
            Start-Sleep -Seconds 1
        }
    }
}
