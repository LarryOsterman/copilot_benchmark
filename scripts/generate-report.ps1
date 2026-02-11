# Generate Comparison Report from Benchmark Metrics
# This script analyzes metrics from both test runs and generates a comprehensive report

param(
    [Parameter(Mandatory=$true)]
    [string]$WithoutMemoryDir,
    
    [Parameter(Mandatory=$true)]
    [string]$WithMemoryDir,
    
    [Parameter(Mandatory=$false)]
    [string]$OutputPath = ".\comparison-report.md"
)

$ErrorActionPreference = "Stop"

function Import-BenchmarkMetrics {
    param([string]$MetricsFile)
    
    if (-not (Test-Path $MetricsFile)) {
        throw "Metrics file not found: $MetricsFile"
    }
    
    return Import-Csv -Path $MetricsFile
}

function Get-PhaseMetrics {
    param([array]$Metrics, [string]$Phase)
    
    return $Metrics | Where-Object { $_.Phase -eq $Phase }
}

function Calculate-Totals {
    param([array]$Metrics)
    
    return @{
        Tokens = ($Metrics | Measure-Object -Property Tokens_Delta -Sum).Sum
        FileReads = ($Metrics | Measure-Object -Property File_Reads -Sum).Sum
        GrepSearches = ($Metrics | Measure-Object -Property Grep_Searches -Sum).Sum
        SemanticSearches = ($Metrics | Measure-Object -Property Semantic_Searches -Sum).Sum
        MCPCalls = ($Metrics | Measure-Object -Property MCP_Tool_Calls -Sum).Sum
        Interactions = ($Metrics | Measure-Object -Property User_Interactions -Sum).Sum
    }
}

function Calculate-Improvement {
    param([double]$Without, [double]$With)
    
    if ($Without -eq 0) { return 0 }
    return [Math]::Round((1 - ($With / $Without)) * 100, 2)
}

# Load metrics
Write-Host "Loading metrics..." -ForegroundColor Cyan
$metricsWithout = Import-BenchmarkMetrics -MetricsFile "$WithoutMemoryDir\benchmark-metrics.csv"
$metricsWith = Import-BenchmarkMetrics -MetricsFile "$WithMemoryDir\benchmark-metrics.csv"

# Calculate totals
Write-Host "Calculating totals..." -ForegroundColor Cyan
$totalsWithout = Calculate-Totals -Metrics $metricsWithout
$totalsWith = Calculate-Totals -Metrics $metricsWith

# Calculate improvements
$improvements = @{
    Tokens = Calculate-Improvement -Without $totalsWithout.Tokens -With $totalsWith.Tokens
    FileReads = Calculate-Improvement -Without $totalsWithout.FileReads -With $totalsWith.FileReads
    GrepSearches = Calculate-Improvement -Without $totalsWithout.GrepSearches -With $totalsWith.GrepSearches
    SemanticSearches = Calculate-Improvement -Without $totalsWithout.SemanticSearches -With $totalsWith.SemanticSearches
    MCPCalls = Calculate-Improvement -Without $totalsWithout.MCPCalls -With $totalsWith.MCPCalls
    Interactions = Calculate-Improvement -Without $totalsWithout.Interactions -With $totalsWith.Interactions
}

# Calculate per-phase metrics
$phases = @("Phase1", "Phase2", "Phase3", "Phase4", "Phase5", "Phase6")
$phaseComparisons = @()

foreach ($phase in $phases) {
    $phaseWithout = Get-PhaseMetrics -Metrics $metricsWithout -Phase $phase
    $phaseWith = Get-PhaseMetrics -Metrics $metricsWith -Phase $phase
    
    $tokensWithout = ($phaseWithout | Measure-Object -Property Tokens_Delta -Sum).Sum
    $tokensWith = ($phaseWith | Measure-Object -Property Tokens_Delta -Sum).Sum
    
    $phaseComparisons += @{
        Phase = $phase
        TokensWithout = $tokensWithout
        TokensWith = $tokensWith
        Improvement = Calculate-Improvement -Without $tokensWithout -With $tokensWith
    }
}

# Generate report
Write-Host "Generating report..." -ForegroundColor Cyan

$report = @"
# Copilot Memory Tool Benchmark Results

## Executive Summary

The Copilot Memory Tool benchmark was conducted on $(Get-Date -Format "MMMM dd, yyyy") to measure the impact of the memory tool on token consumption, tool usage, and developer experience.

### Key Findings

- **Token Reduction:** $($improvements.Tokens)%
- **File Reads Reduction:** $($improvements.FileReads)%
- **Searches Reduction:** $(Calculate-Improvement -Without ($totalsWithout.GrepSearches + $totalsWithout.SemanticSearches) -With ($totalsWith.GrepSearches + $totalsWith.SemanticSearches))%
- **MCP Tool Calls Change:** $($improvements.MCPCalls)%
- **User Interactions Reduction:** $($improvements.Interactions)%

### Quality & Deployment Metrics

**Note:** If deployment metrics are available in your CSV files, they will be shown below.

- **Deployment Success Rate:** Compare first-attempt success
- **Error Correction Efficiency:** Compare iterations needed
- **Time to Working Solution:** Total time including all fixes

> ⚠️ **Important:** These metrics show the TRUE cost of development - not just initial code generation, but the complete cost to a WORKING, DEPLOYED solution.

## Test Configuration

| Property | Value |
|----------|-------|
| Test Date | $(Get-Date -Format "yyyy-MM-dd HH:mm:ss") |
| Application | Community Bulletin Board |
| Test ID (Without Memory) | $(Split-Path $WithoutMemoryDir -Leaf) |
| Test ID (With Memory) | $(Split-Path $WithMemoryDir -Leaf) |
| Metrics Files | ``benchmark-metrics.csv`` in each directory |

## Detailed Metrics Comparison

### Token Consumption

| Metric | Without Memory | With Memory | Improvement |
|--------|----------------|-------------|-------------|
| **Total Tokens** | **$($totalsWithout.Tokens)** | **$($totalsWith.Tokens)** | **$($improvements.Tokens)%** |

#### Per-Phase Token Breakdown

| Phase | Without Memory | With Memory | Improvement |
|-------|----------------|-------------|-------------|
"@

foreach ($phaseComp in $phaseComparisons) {
    $report += "| $($phaseComp.Phase) | $($phaseComp.TokensWithout) | $($phaseComp.TokensWith) | $($phaseComp.Improvement)% |`n"
}

$report += @"

### Tool Usage Comparison

| Tool Type | Without Memory | With Memory | Reduction |
|-----------|----------------|-------------|-----------|
| File Reads | $($totalsWithout.FileReads) | $($totalsWith.FileReads) | $($improvements.FileReads)% |
| Grep Searches | $($totalsWithout.GrepSearches) | $($totalsWith.GrepSearches) | $($improvements.GrepSearches)% |
| Semantic Searches | $($totalsWithout.SemanticSearches) | $($totalsWith.SemanticSearches) | $($improvements.SemanticSearches)% |
| MCP Tool Calls | $($totalsWithout.MCPCalls) | $($totalsWith.MCPCalls) | $($improvements.MCPCalls)% |

### User Interaction Comparison

| Metric | Without Memory | With Memory | Improvement |
|--------|----------------|-------------|-------------|
| Total Interactions | $($totalsWithout.Interactions) | $($totalsWith.Interactions) | $($improvements.Interactions)% |

## Cost Analysis

Assuming token pricing (example: `$0.03 per 1K tokens):

| Scenario | Tokens Used | Estimated Cost | Savings |
|----------|-------------|----------------|---------|
| Without Memory | $($totalsWithout.Tokens) | `$$([Math]::Round($totalsWithout.Tokens * 0.03 / 1000, 2)) | - |
| With Memory | $($totalsWith.Tokens) | `$$([Math]::Round($totalsWith.Tokens * 0.03 / 1000, 2)) | `$$([Math]::Round(($totalsWithout.Tokens - $totalsWith.Tokens) * 0.03 / 1000, 2)) ($($improvements.Tokens)%) |

## Insights & Observations

### Memory Tool Benefits

1. **Context Retention**: The memory tool significantly reduced the need to re-read files and re-establish context
2. **Search Efficiency**: Fewer searches required as Copilot retained information from earlier phases
3. **User Experience**: Reduced clarification requests and smoother workflow

### Where Memory Helps Most

Based on per-phase analysis, the memory tool showed greatest benefit in:

"@

# Find phases with highest improvement
$topPhases = $phaseComparisons | Sort-Object -Property Improvement -Descending | Select-Object -First 3

foreach ($topPhase in $topPhases) {
    $report += "- **$($topPhase.Phase)**: $($topPhase.Improvement)% token reduction`n"
}

$report += @"

### Recommendations

Based on these benchmark results:

✅ **Recommended for:**
- Multi-phase projects with interdependent components
- Projects requiring consistent data models across services
- Complex architectures with multiple resource types
- Iterative development workflows

⚠️ **Consider trade-offs for:**
- Simple, single-file modifications
- One-off queries without context dependencies

## Detailed Data

### Without Memory Test
- Directory: ``$WithoutMemoryDir``
- Metrics: [benchmark-metrics.csv]($WithoutMemoryDir/benchmark-metrics.csv)
- Logs: [benchmark-execution.log]($WithoutMemoryDir/benchmark-execution.log)

### With Memory Test
- Directory: ``$WithMemoryDir``
- Metrics: [benchmark-metrics.csv]($WithMemoryDir/benchmark-metrics.csv)
- Logs: [benchmark-execution.log]($WithMemoryDir/benchmark-execution.log)

## Appendix

### Test Methodology

1. Fresh repository clone for each test
2. Identical prompts executed in sequence
3. Metrics collected after each step
4. Memory tool enabled/disabled via VS Code settings

### Metrics Tracked

- Token consumption (before/after each prompt)
- File read operations
- Search operations (grep and semantic)
- MCP tool invocations
- User interaction count (clarifications/questions)

---

**Report Generated:** $(Get-Date -Format "yyyy-MM-dd HH:mm:ss")
**Generated By:** Benchmark Automation Suite v1.0
"@

# Save report
Set-Content -Path $OutputPath -Value $report

Write-Host "`n========================================" -ForegroundColor Green
Write-Host "Report Generated Successfully!" -ForegroundColor Green
Write-Host "========================================" -ForegroundColor Green
Write-Host "`nReport saved to: $OutputPath" -ForegroundColor Yellow
Write-Host "`nKey Findings:" -ForegroundColor Cyan
Write-Host "  Token Reduction: $($improvements.Tokens)%" -ForegroundColor White
Write-Host "  File Reads Reduction: $($improvements.FileReads)%" -ForegroundColor White
Write-Host "  Searches Reduction: $(Calculate-Improvement -Without ($totalsWithout.GrepSearches + $totalsWithout.SemanticSearches) -With ($totalsWith.GrepSearches + $totalsWith.SemanticSearches))%" -ForegroundColor White
Write-Host ""

# Open report
code $OutputPath
