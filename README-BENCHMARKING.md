# Copilot Memory Tool Benchmark Suite

Complete automation suite for measuring the impact of GitHub Copilot's memory tool on token consumption, tool usage, and developer productivity.

## 📋 Overview

This benchmark suite provides three levels of automation:

1. **PowerShell Automation** - Environment setup and metric collection
2. **GitHub Copilot CLI Integration** - Programmatic prompt execution
3. **VS Code Tasks** - Semi-automated workflow with manual checkpoints

## 🚀 Quick Start

### Option 1: Run Full Automated Benchmark

```powershell
# Run both tests (with and without memory)
.\scripts\benchmark-automation.ps1 -Mode both

# Or run individually
.\scripts\benchmark-automation.ps1 -Mode without-memory
.\scripts\benchmark-automation.ps1 -Mode with-memory
```

### Option 2: Use VS Code Tasks

1. Press `Ctrl+Shift+P` (Windows/Linux) or `Cmd+Shift+P` (Mac)
2. Type "Tasks: Run Task"
3. Select one of:

   - `Benchmark: Run Full Suite (Both Tests)`
   - `Benchmark: Setup Environment (Without Memory)`
   - `Benchmark: Setup Environment (With Memory)`

### Option 3: Interactive Dashboard

```powershell
.\scripts\metrics-dashboard.ps1
```powershell
```

## 📁 Project Structure

```text
communityboard_template/
├── .github/
│   └── instructions/
│       ├── benchmark-execution-script.md    # Manual step-by-step guide
│       └── copilot-instructions.md          # Copilot configuration
├── .vscode/
│   └── tasks.json                           # VS Code task definitions
├── scripts/
│   ├── benchmark-automation.ps1             # Main automation script
│   ├── copilot-cli-runner.ps1              # CLI prompt executor
│   ├── generate-report.ps1                  # Comparison report generator
│   └── metrics-dashboard.ps1                # Interactive metrics viewer
└── README-BENCHMARKING.md                   # This file
```

## 🔧 Scripts Reference

### 1. benchmark-automation.ps1

Main automation script for environment setup and metric collection.

**Parameters:**

- `-Mode` - Test mode: `without-memory`, `with-memory`, or `both`
- `-OutputDir` - Output directory (default: `Q:\benchmark-runs`)
- `-RepoUrl` - Repository URL to clone
- `-SkipCleanup` - Keep test directories after completion
- `-Verbose` - Enable verbose logging

**Example:**

```powershell
.\scripts\benchmark-automation.ps1 `
    -Mode both `
    -OutputDir "Q:\benchmark-runs" `
    -Verbose
```

**What it does:**

- ✅ Creates fresh test environment
- ✅ Clones repository
- ✅ Configures Copilot memory settings
- ✅ Guides through prompt execution
- ✅ Collects metrics after each step
- ✅ Generates logs and CSV data

### 2. copilot-cli-runner.ps1

Executes prompts using GitHub Copilot CLI (experimental).

**Parameters:**

- `-PromptsFile` - Path to benchmark script with prompts
- `-OutputDir` - Output directory for results
- `-CaptureMetrics` - Enable metric capture
- `-DelayBetweenPrompts` - Seconds to wait between prompts

**Example:**

```powershell
.\scripts\copilot-cli-runner.ps1 `
    -PromptsFile ".\.github\instructions\benchmark-execution-script.md" `
    -OutputDir ".\benchmark-output" `
    -DelayBetweenPrompts 5
```

**Note:** GitHub Copilot CLI is primarily for terminal/shell suggestions. For chat-based prompts, this provides structured guidance for manual execution.

### 3. generate-report.ps1

Generates comprehensive comparison report from two test runs.

**Parameters:**

- `-WithoutMemoryDir` - Path to test WITHOUT memory
- `-WithMemoryDir` - Path to test WITH memory
- `-OutputPath` - Output report path (default: `.\comparison-report.md`)

**Example:**

```powershell
.\scripts\generate-report.ps1 `
    -WithoutMemoryDir "Q:\benchmark-runs\run-20260126-123000-without-memory" `
    -WithMemoryDir "Q:\benchmark-runs\run-20260126-130000-with-memory" `
    -OutputPath "Q:\benchmark-runs\report.md"
```

**What it generates:**

- 📊 Token consumption comparison
- 📈 Tool usage statistics
- 💰 Cost analysis
- 📉 Per-phase breakdowns
- 💡 Insights and recommendations

### 4. metrics-dashboard.ps1

Interactive dashboard for viewing and comparing benchmark results.

**Features:**

- List all benchmark runs
- Compare two runs side-by-side
- View detailed run metrics
- Analyze trends across multiple runs
- Generate comparison reports
- Clean old runs

**Example:**

```powershell
.\scripts\metrics-dashboard.ps1
```

### 5. clear-copilot-memory.ps1

Clears GitHub Copilot's memory feature to ensure clean state for benchmarking.

**Parameters:**

- `-Confirm` - Skip confirmation prompt
- `-Verbose` - Enable detailed logging
- `-WhatIf` - Preview what would be cleared without making changes

**Features:**

- ✅ Clears memory via Copilot CLI (if available)  
- ✅ Clears memory via VS Code commands
- ✅ Clears memory via GitHub CLI
- ✅ Removes local memory/cache files
- ✅ Safe execution with confirmation prompts
- ✅ Preview mode to see what would be cleared

**Example:**

```powershell
# Preview what would be cleared
.\scripts\clear-copilot-memory.ps1 -WhatIf

# Clear with verbose logging
.\scripts\clear-copilot-memory.ps1 -Verbose

# Clear without confirmation prompt
.\scripts\clear-copilot-memory.ps1 -Confirm
```

**VS Code Tasks:**

- `Copilot: Clear Memory (Preview)` - Shows what would be cleared
- `Copilot: Clear Memory` - Actually clears the memory

**Use Cases:**

- Ensure clean state before "without memory" benchmarks
- Reset memory between test runs for consistent results
- Troubleshoot memory-related issues
- Prepare environment for controlled testing

## 📊 Understanding the Metrics

### Collected Metrics

Each benchmark step tracks:

| Metric | Description |
| -------- | ------------- |
| **Tokens_Before** | Token count before prompt execution |
| **Tokens_After** | Token count after prompt execution |
| **Tokens_Delta** | Tokens consumed in this step |
| **File_Reads** | Number of file read operations |
| **Grep_Searches** | Number of grep/text searches |
| **Semantic_Searches** | Number of semantic searches |
| **MCP_Tool_Calls** | Number of MCP tool invocations |
| **User_Interactions** | Number of clarifications/questions |

### Output Files

Each test run produces:

```text
Q:\benchmark-runs\run-[timestamp]-[mode]/
├── benchmark-metrics.csv      # Detailed metrics per step
├── benchmark-execution.log    # Execution logs
└── [application files]        # Generated code
```

## 🎯 Benchmark Phases

The benchmark consists of **8 phases** (including deployment):

1. **Phase 1: Data Architecture** - Design Cosmos DB schemas
2. **Phase 2: Backend API** - Implement Azure Functions endpoints
3. **Phase 3: Security** - Configure Key Vault and managed identity
4. **Phase 4: Frontend** - Build Static Web App
5. **Phase 5: Infrastructure** - Create Bicep templates and azd config
6. **Phase 6: Testing** - Create comprehensive tests
7. **Phase 7: Deployment & Validation** - Deploy to Azure and verify ⭐ NEW
8. **Phase 8: Error Correction Loop** - Fix issues until working ⭐ NEW

### Why Phases 7-8 Are Critical

**Without deployment phases, you're only measuring GENERATION cost, not REAL cost.**

Real development includes:

- Deploying the code
- Finding integration issues
- Fixing errors
- Re-deploying
- Validating it actually works

**Memory tool impact is BIGGEST in error correction:**

- Without memory: Must rediscover context each fix iteration (expensive)
- With memory: Immediately knows what to fix (much cheaper)

## 📈 Expected Results

### Token Reduction with Memory: 50-70% (Including Deployment)

| Phase | Expected Savings |
| ------- | ----------------- |
| Phase 1 | ~10% (establishing context) |
| Phase 2 | ~35% (recalls data model) |
| Phase 3 | ~45% (recalls architecture) |
| Phase 4 | ~55% (recalls APIs + data) |
| Phase 5 | ~65% (recalls all resources) |
| Phase 6 | ~55% (recalls entire codebase) |
| **Phase 7** | **~50% (recalls deployment config)** |
| **Phase 8** | **~75% (recalls architecture for faster fixes)** |

### Other Improvements

- **File Reads:** 50-70% reduction
- **Searches:** 60-80% reduction
- **Time:** 30-50% faster completion
- **User Interactions:** 40-60% fewer clarifications
- **Error Correction:** 70-80% faster (memory's biggest win) ⭐
- **Deployment Iterations:** 40-60% fewer attempts ⭐

## 🔬 Running a Complete Benchmark

### Step 1: Prepare Environment

```powershell
# Ensure Q: drive is accessible
Test-Path Q:\

# Ensure scripts are executable
Set-ExecutionPolicy -Scope Process -ExecutionPolicy Bypass
```

### Step 2: Run Benchmark

```powershell
# Option A: Fully automated (with prompts)
.\scripts\benchmark-automation.ps1 -Mode both

# Option B: Via VS Code
# Press Ctrl+Shift+P → Tasks: Run Task → Benchmark: Run Full Suite
```

### Step 3: Monitor Progress

The script will:

1. Create test directory
2. Clone repository
3. Configure Copilot settings
4. Display each prompt for manual execution
5. Collect metrics after each step
6. Generate logs and CSV

### Step 4: Generate Report

```powershell
# Automatically generated if running both tests
# Or manually:
.\scripts\generate-report.ps1 `
    -WithoutMemoryDir "Q:\benchmark-runs\run-[id]-without-memory" `
    -WithMemoryDir "Q:\benchmark-runs\run-[id]-with-memory"
```

### Step 5: View Results

```powershell
# Interactive dashboard
.\scripts\metrics-dashboard.ps1

# Or open the comparison report
code Q:\benchmark-runs\comparison-report-[timestamp].md
```

## 🛠️ VS Code Tasks

Available tasks (Ctrl+Shift+P → Tasks: Run Task):

| Task | Description |
| ------ | ------------- |
| `Benchmark: Setup Environment (Without Memory)` | Initialize test without memory |
| `Benchmark: Setup Environment (With Memory)` | Initialize test with memory |
| `Benchmark: Run Full Suite (Both Tests)` | Run both tests sequentially |
| `Benchmark: Execute Prompts via CLI` | CLI-based prompt execution |
| `Benchmark: Generate Comparison Report` | Create comparison report |
| `Benchmark: Clean Old Runs` | Delete old benchmark runs |
| `Benchmark: Open Latest Results` | Open most recent run |
| `Benchmark: View Metrics Dashboard` | Launch interactive dashboard |

## 📝 Manual Execution

For full control, follow the step-by-step guide in:
`.github/instructions/benchmark-execution-script.md`

This provides detailed prompts for each phase with metric tracking templates.

## 🧹 Maintenance

### Clean Old Runs

```powershell
# Via VS Code Task
# Ctrl+Shift+P → Tasks: Run Task → Benchmark: Clean Old Runs

# Or manually
Get-ChildItem Q:\benchmark-runs -Directory | 
    Where-Object { $_.CreationTime -lt (Get-Date).AddDays(-7) } | 
    Remove-Item -Recurse -Force
```

### View Metrics

```powershell
# Import metrics
$metrics = Import-Csv "Q:\benchmark-runs\run-[id]\benchmark-metrics.csv"

# View by phase
$metrics | Group-Object Phase | 
    Select-Object Name, Count, @{N='TotalTokens'; E={($_.Group | Measure-Object Tokens_Delta -Sum).Sum}}
```

## 💡 Tips for Accurate Benchmarking

### Before Starting

- ✅ Close all VS Code windows
- ✅ Clear Copilot chat history
- ✅ Use identical prompts for both runs
- ✅ Don't provide context hints to Copilot

### During Execution

- ✅ Track metrics immediately after each step
- ✅ Note any unusual behaviors
- ✅ Let Copilot search/read as it chooses
- ✅ Don't help if Copilot asks questions
- ✅ **Restart VS Code at phase boundaries** (script will prompt)

### Phase Boundary Restarts ⚡

**Critical for fair testing:**

The script will prompt you to restart VS Code after completing each phase (1-8).

**Why?**

- Tests memory tool's **cross-session** value (its main purpose)
- Simulates realistic work pattern: work → break → return
- Clears in-session cache, forcing reliance on memory vs. session state

**Without Memory:**

- Must rediscover context after each restart
- Re-reads files to understand previous work
- Asks questions already answered

**With Memory:**

- Seamlessly picks up where you left off
- Recalls decisions and architecture
- No re-discovery needed

**When to restart:**

- ✅ After Phase 1, 2, 3, 4, 5, 6, 7 complete
- ❌ NOT between steps within a phase

The script automates this with clear prompts.

### After Completion

- ✅ Document any anomalies
- ✅ Save all generated code
- ✅ Export token usage data
- ✅ Compare outputs for quality

## 🔍 Troubleshooting

### Issue: Scripts won't run

**Solution:**

```powershell
Set-ExecutionPolicy -Scope Process -ExecutionPolicy Bypass
```

### Issue: Q: drive not accessible

**Solution:**
Update `-OutputDir` parameter to use different drive:

```powershell
.\scripts\benchmark-automation.ps1 -OutputDir "C:\benchmark-runs"
```

### Issue: Copilot memory setting not changing

**Solution:**
Manually configure in VS Code:

1. File → Preferences → Settings
2. Search: "copilot memory"
3. Toggle: `GitHub Copilot: Memory Enabled`

### Issue: Token counts not visible

**Solution:**
Check Copilot UI for token display. If not available, estimate based on response size or manually track via API.

## 📚 Additional Resources

- [Benchmark Execution Script](.github/instructions/benchmark-execution-script.md)
- [Copilot Instructions](.github/instructions/copilot-instructions.md)
- [VS Code Tasks](.vscode/tasks.json)

## 🤝 Contributing

To improve the benchmark suite:

1. Test with different project types
2. Add new metrics collection
3. Improve automation scripts
4. Enhance report generation

## 📄 License

This benchmark suite is part of the Community Template project.

---

**Last Updated:** January 26, 2026
**Version:** 1.0.0
