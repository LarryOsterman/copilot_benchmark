# GitHub Copilot Memory Retriever Suite

A comprehensive suite of PowerShell applications for retrieving, analyzing, and managing GitHub Copilot's experimental memory feature data from GitHub repositories using REST APIs.

## 📋 Overview

This suite consists of three main applications:

1. **`github-memory-retriever.ps1`** - Retrieves memory data from GitHub repositories
2. **`github-memory-analyzer.ps1`** - Analyzes and reports on retrieved memory data
3. **`memory-suite-runner.ps1`** - Combines both applications for streamlined operation

## 🚀 Quick Start

### One-Command Analysis
```powershell
# Run complete analysis with default settings
.\scripts\memory-suite-runner.ps1

# Run with GitHub token for higher API limits
.\scripts\memory-suite-runner.ps1 -GitHubToken "your_github_token"

# Interactive analysis with detailed exploration
.\scripts\memory-suite-runner.ps1 -InteractiveAnalysis -IncludeMetrics
```

### Step-by-Step Usage
```powershell
# 1. Retrieve memory data from repository
.\scripts\github-memory-retriever.ps1 -GitHubToken "your_token" -Verbose

# 2. Analyze the retrieved data
.\scripts\github-memory-analyzer.ps1 -ShowDetailedAnalysis -ExportCSV

# 3. Interactive exploration
.\scripts\github-memory-analyzer.ps1 -InteractiveMode
```

## 🔧 Applications Reference

### 1. github-memory-retriever.ps1

Retrieves GitHub Copilot experimental memory feature data from repositories using GitHub REST APIs.

#### Parameters

| Parameter | Type | Default | Description |
|-----------|------|---------|-------------|
| `GitHubToken` | String | `$env:GITHUB_TOKEN` | GitHub Personal Access Token |
| `Owner` | String | `LarryOsterman` | Repository owner |
| `Repository` | String | `copilot_benchmark` | Repository name |
| `OutputPath` | String | `.\memory-data-export.json` | Output file path |
| `IncludeMetrics` | Switch | `false` | Include repository metrics |
| `Verbose` | Switch | `false` | Enable detailed logging |

#### Examples

```powershell
# Basic retrieval
.\scripts\github-memory-retriever.ps1

# With authentication and metrics
.\scripts\github-memory-retriever.ps1 `
    -GitHubToken "ghp_xxxxxxxxxxxx" `
    -IncludeMetrics `
    -Verbose

# Different repository
.\scripts\github-memory-retriever.ps1 `
    -Owner "microsoft" `
    -Repository "vscode" `
    -OutputPath ".\vscode-memory-data.json"
```

#### What It Does

- 🔍 Searches for memory-related files using GitHub Search API
- 📄 Downloads content of memory configuration files
- ⚙️ Extracts memory settings from PowerShell, JSON, and Markdown files
- 📊 Collects repository metrics and commit history (optional)
- 💾 Exports structured JSON data for analysis

#### Detected Memory Elements

- **PowerShell Scripts**: Memory management functions and settings
- **JSON Configuration**: VS Code and Copilot memory settings
- **Markdown Documentation**: Memory feature references and instructions
- **Repository Metrics**: Commits, branches, and metadata related to memory

### 2. github-memory-analyzer.ps1

Analyzes retrieved memory data and generates comprehensive reports.

#### Parameters

| Parameter | Type | Default | Description |
|-----------|------|---------|-------------|
| `InputPath` | String | `.\memory-data-export.json` | Input JSON file |
| `OutputReport` | String | `.\memory-analysis-report.md` | Output report path |
| `ShowDetailedAnalysis` | Switch | `false` | Include detailed file analysis |
| `ExportCSV` | Switch | `false` | Export data to CSV |
| `InteractiveMode` | Switch | `false` | Start interactive analysis |

#### Examples

```powershell
# Basic analysis
.\scripts\github-memory-analyzer.ps1

# Detailed analysis with CSV export
.\scripts\github-memory-analyzer.ps1 `
    -ShowDetailedAnalysis `
    -ExportCSV

# Interactive mode for exploration
.\scripts\github-memory-analyzer.ps1 -InteractiveMode

# Custom input/output paths
.\scripts\github-memory-analyzer.ps1 `
    -InputPath ".\custom-data.json" `
    -OutputReport ".\custom-report.md"
```

#### Features

- 📊 **Statistical Analysis**: File counts, configuration summaries
- 📋 **Detailed Reports**: Markdown reports with tables and analysis
- 📈 **CSV Export**: Spreadsheet-compatible data export
- 🎯 **Interactive Mode**: Menu-driven exploration and analysis
- 🔍 **Configuration Detection**: Identifies memory settings and functions

#### Interactive Mode Menu

1. **Show Summary** - Quick overview statistics
2. **Show Detailed File Analysis** - File-by-file breakdown
3. **Show Memory Settings** - All detected memory configurations
4. **Show Functions List** - Memory-related functions found
5. **Show Memory References** - Documentation references to memory
6. **Generate Full Report** - Create comprehensive Markdown report
7. **Export to CSV** - Generate CSV for spreadsheet analysis
8. **Exit** - Close interactive session

### 3. memory-suite-runner.ps1

Combines retrieval and analysis into a single streamlined workflow.

#### Parameters

| Parameter | Type | Default | Description |
|-----------|------|---------|-------------|
| `GitHubToken` | String | `$env:GITHUB_TOKEN` | GitHub Personal Access Token |
| `Owner` | String | `LarryOsterman` | Repository owner |
| `Repository` | String | `copilot_benchmark` | Repository name |
| `OutputDir` | String | `.\memory-analysis-[timestamp]` | Output directory |
| `IncludeMetrics` | Switch | `false` | Include repository metrics |
| `InteractiveAnalysis` | Switch | `false` | Run interactive analysis |
| `SkipRetrieval` | Switch | `false` | Skip data retrieval step |
| `Verbose` | Switch | `false` | Enable detailed logging |

#### Examples

```powershell
# Complete analysis workflow
.\scripts\memory-suite-runner.ps1

# With authentication and interactive analysis
.\scripts\memory-suite-runner.ps1 `
    -GitHubToken "ghp_xxxxxxxxxxxx" `
    -InteractiveAnalysis `
    -IncludeMetrics

# Analysis only (skip retrieval)
.\scripts\memory-suite-runner.ps1 `
    -SkipRetrieval `
    -OutputDir ".\existing-analysis"

# Different repository
.\scripts\memory-suite-runner.ps1 `
    -Owner "microsoft" `
    -Repository "copilot" `
    -Verbose
```

## 📊 Output Files

Each analysis generates multiple output files:

### JSON Data Export (`memory-data-export.json`)
```json
{
  "metadata": {
    "retrieved_at": "2024-02-13T15:30:00Z",
    "repository": "LarryOsterman/copilot_benchmark",
    "token_used": true
  },
  "memory_files": [
    {
      "name": "clear-copilot-memory.ps1",
      "path": "scripts/clear-copilot-memory.ps1", 
      "size": 15432,
      "memory_configuration": {
        "copilot_memory_setting": "$true",
        "memory_functions": ["Clear-CopilotMemoryViaCLI", "Clear-CopilotMemoryViaVSCode"]
      }
    }
  ],
  "memory_configurations": { /* ... */ },
  "repository_metrics": { /* ... */ }
}
```

### Analysis Report (`memory-analysis-report.md`)
Comprehensive Markdown report including:
- 📊 Summary statistics
- 📁 File type distribution
- ⚙️ Memory settings found
- 🔧 Memory-related functions
- 📚 Documentation references
- 🔄 Related commits (if metrics included)

### CSV Export (`memory-data-export.csv`)
Spreadsheet-compatible format with columns:
- FileName, FilePath, FileSize
- HasMemoryConfig, FileType
- MemorySettings, Functions, References

### Summary (`summary.txt`)
Quick overview with:
- Generation details
- Files produced
- Configuration status
- Next steps

## 🔑 Authentication

### GitHub Token Setup

1. **Create Personal Access Token**
   - Go to GitHub Settings → Developer Settings → Personal Access Tokens
   - Generate new token (classic) with `repo` scope
   - Copy the token (starts with `ghp_`)

2. **Set Environment Variable**
   ```powershell
   $env:GITHUB_TOKEN = "ghp_xxxxxxxxxxxx"
   
   # Or permanently:
   [Environment]::SetEnvironmentVariable("GITHUB_TOKEN", "ghp_xxxxxxxxxxxx", "User")
   ```

3. **Pass as Parameter**
   ```powershell
   .\scripts\memory-suite-runner.ps1 -GitHubToken "ghp_xxxxxxxxxxxx"
   ```

### Rate Limits

| Authentication | Requests/Hour |
|----------------|---------------|
| No Token | 60 |
| With Token | 5,000 |

## 🎯 Use Cases

### 1. Memory Feature Audit
```powershell
# Audit memory configurations across repository
.\scripts\memory-suite-runner.ps1 -IncludeMetrics -Verbose
```

### 2. Benchmarking Analysis
```powershell
# Analyze multiple repositories for comparison
foreach ($repo in @("repo1", "repo2", "repo3")) {
    .\scripts\memory-suite-runner.ps1 -Repository $repo -OutputDir "analysis-$repo"
}
```

### 3. Documentation Generation
```powershell
# Generate documentation for memory features
.\scripts\github-memory-analyzer.ps1 -ShowDetailedAnalysis -OutputReport "memory-docs.md"
```

### 4. Configuration Management
```powershell
# Export configurations for management
.\scripts\github-memory-retriever.ps1 -Verbose
.\scripts\github-memory-analyzer.ps1 -ExportCSV
```

## 📈 Advanced Usage

### Batch Analysis
```powershell
# Analyze multiple repositories
$repos = @(
    @{Owner="microsoft"; Repo="vscode"},
    @{Owner="github"; Repo="copilot-docs"},
    @{Owner="LarryOsterman"; Repo="copilot_benchmark"}
)

foreach ($r in $repos) {
    $outputDir = "analysis-$($r.Owner)-$($r.Repo)"
    .\scripts\memory-suite-runner.ps1 -Owner $r.Owner -Repository $r.Repo -OutputDir $outputDir
}
```

### Automated Reporting
```powershell
# Daily memory configuration check
$date = Get-Date -Format "yyyy-MM-dd"
.\scripts\memory-suite-runner.ps1 -OutputDir "daily-report-$date" -IncludeMetrics
```

### Custom Analysis Pipeline
```powershell
# 1. Retrieve data
.\scripts\github-memory-retriever.ps1 -IncludeMetrics -OutputPath "raw-data.json"

# 2. Multiple analysis formats
.\scripts\github-memory-analyzer.ps1 -InputPath "raw-data.json" -ExportCSV
.\scripts\github-memory-analyzer.ps1 -InputPath "raw-data.json" -ShowDetailedAnalysis

# 3. Custom processing
$data = Get-Content "raw-data.json" | ConvertFrom-Json
# ... custom analysis logic ...
```

## 🔍 Troubleshooting

### Common Issues

#### API Rate Limits
```powershell
# Error: API rate limit exceeded
# Solution: Use GitHub token
$env:GITHUB_TOKEN = "your_token_here"
.\scripts\memory-suite-runner.ps1
```

#### No Memory Data Found
```powershell
# Warning: No memory-related files found
# Check: Repository might not have Copilot memory features
.\scripts\github-memory-retriever.ps1 -Verbose
# Review the search patterns and repository structure
```

#### Permission Errors
```powershell
# Error: Access denied
# Solution: Check repository visibility and token permissions
.\scripts\github-memory-retriever.ps1 -Owner "public-owner" -Repository "public-repo"
```

### Debug Mode
```powershell
# Enable maximum verbosity
.\scripts\memory-suite-runner.ps1 -Verbose -InteractiveAnalysis
```

## 🔮 Future Enhancements

- 🌐 Web-based dashboard for analysis
- 📧 Automated email reports
- 🔄 Git integration for tracking changes
- 📱 Mobile-friendly reports
- 🤖 AI-powered insights
- ☁️ Cloud deployment options

## 📄 License

This memory retriever suite is part of the Copilot Benchmark project. See the main repository for license information.

## 🤝 Contributing

1. Fork the repository
2. Create feature branch
3. Add tests for new functionality
4. Submit pull request

## 📞 Support

For issues and questions:
- 🐛 Bug reports: Create GitHub issue
- 💡 Feature requests: Create GitHub discussion
- 📖 Documentation: Check repository wiki

---

**Last Updated:** February 13, 2026  
**Version:** 1.0.0  
**Maintainer:** Larry Osterman (@LarryOsterman)