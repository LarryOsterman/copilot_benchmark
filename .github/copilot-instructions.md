# Copilot Instructions

## Project Overview

This is a **benchmarking and research suite** for measuring GitHub Copilot's memory tool impact on token consumption, tool usage, and developer productivity. It is not an application—it contains PowerShell automation scripts and markdown-based benchmark prompts.

The benchmark workflow clones a separate template repo, then uses Copilot to build a Community Bulletin Board app across 8 phases (data model → backend → security → frontend → infra → tests → deploy → error correction), measuring metrics with and without Copilot's memory feature enabled.

## Architecture

- **`scripts/`** — PowerShell automation scripts (the core tooling):
  - `benchmark-automation.ps1` — Main entry point. Sets up environment, guides prompt execution, collects metrics. Run with `-Mode both|with-memory|without-memory`.
  - `ralph-loop.ps1` — Iterative Copilot CLI runner inspired by the Claude Code "Ralph Loop". Supports single-prompt and benchmark-file modes with `--resume` session management across phases.
  - `copilot-cli-runner.ps1` — Executes benchmark prompts via Copilot CLI.
  - `generate-report.ps1` — Compares two benchmark runs and generates a markdown report.
  - `metrics-dashboard.ps1` — Interactive metrics viewer.
  - `clear-copilot-memory.ps1` — Clears Copilot memory state for clean benchmarking.

- **`.github/instructions/`** — Benchmark prompt files and constraint documents (not repo-level instructions):
  - `copilot-instructions.md` — Azure deployment constraints injected into benchmark target repos. Contains MCP tool priority rules, security requirements, and Azure resource conventions.
  - `benchmark-execution-script.md` — Step-by-step prompts for each benchmark phase.
  - `Community BBS.md` / `Community BBS 2.md` — Task descriptions for the benchmark target app.

- **`README-*.md`** files — Research documentation: benchmarking guide, memory research findings, memory retriever tool docs, and iteration notes.

## Running Benchmarks

```powershell
# Set execution policy if needed
Set-ExecutionPolicy -Scope Process -ExecutionPolicy Bypass

# Run full benchmark (both with-memory and without-memory)
.\scripts\benchmark-automation.ps1 -Mode both -OutputDir "Q:\benchmark-runs"

# Run ralph-loop with a benchmark file
.\scripts\ralph-loop.ps1 -BenchmarkFile ".\.github\instructions\benchmark-execution-script.md" -OutputDir "Q:\benchmark-runs"

# Generate comparison report from two runs
.\scripts\generate-report.ps1 -WithoutMemoryDir "Q:\benchmark-runs\run-XXX-without-memory" -WithMemoryDir "Q:\benchmark-runs\run-XXX-with-memory"

# Interactive dashboard
.\scripts\metrics-dashboard.ps1
```

Benchmark output goes to `Q:\benchmark-runs\` by default (configurable via `-OutputDir`).

## Conventions

### PowerShell Scripts

- All scripts use `param()` blocks with `[Parameter()]` attributes and `[ValidateSet()]` where appropriate.
- Error handling: `$ErrorActionPreference = "Stop"` at script scope.
- Timestamps use `Get-Date -Format "yyyyMMdd-HHmmss"` for run IDs.
- Scripts produce structured output: CSV metrics files, execution logs, and JSON exports.

### Benchmark Metrics Tracking

Each benchmark step must produce an `operation_summary.txt` (or `operation_summary_N.txt`) with this exact format:

```
=== METRICS SUMMARY ===
Tokens_Before: [number]
Tokens_After: [number]
Tokens_Delta: [number]

Tool_Usage:
  [tool_name]: [count]; [parameters]

User_Interactions: [number]

=== DETAILED SUMMARY ===
[Description of operations, MCP tool usage, errors, and status]
```

Never overwrite existing summary files—always increment the suffix.

### Azure Deployment Rules (for benchmark targets)

When the benchmark generates Azure resources, these constraints apply (from `.github/instructions/copilot-instructions.md`):

- **No connection strings** — always use managed identity (`DefaultAzureCredential`).
- **Key Vault purge protection** must be enabled (`enablePurgeProtection: true`).
- **AZD service tags** required on App Service and Static Web App Bicep resources.
- **Cosmos DB composite indexes** must be defined for all multi-field `ORDER BY` queries.
- Resources must include a `DeleteAfter` tag set to 72 hours post-deployment in ISO 8601 format.
- Resource names and resource group must include the username "larryo".
- Target subscription: `faa080af-c1d8-40ad-9cce-e1a450ca5b57`.
- Use OpenTelemetry distributed tracing on both frontend and backend.
