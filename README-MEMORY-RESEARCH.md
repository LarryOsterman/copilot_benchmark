# GitHub Copilot Memory Retriever Suite

**⚠️ IMPORTANT UPDATE:** After extensive research into GitHub's official documentation and comprehensive API testing, we've discovered that **GitHub Copilot Memory data is NOT accessible via REST API endpoints**. 

This repository now contains two complementary tools:
1. **REST API Research Tool** - Documents our API endpoint testing (no actual memory data)
2. **Web Scraper Tool** - Extracts memory data from GitHub's web interface (actual memory extraction)

## 🔍 Research Findings

### What We Discovered:
- **No Public APIs**: GitHub provides no REST or GraphQL endpoints for Copilot Memory access
- **Web UI Only**: Memory data is only accessible through `https://github.com/{owner}/{repo}/settings/copilot/memory`
- **Intentional Design**: This appears to be a deliberate security/privacy decision by GitHub
- **Memory Feature Status**: Currently in public preview and subject to change

### Official GitHub Documentation:
- [About agentic memory for GitHub Copilot](https://docs.github.com/en/copilot/concepts/agents/copilot-memory)
- [Enabling and curating Copilot Memory](https://docs.github.com/en/copilot/how-tos/use-copilot-agents/copilot-memory)
- [GitHub REST API for Copilot](https://docs.github.com/en/rest/copilot) - Only covers user management and metrics

## 🛠️ Available Tools

### 1. Web Scraper (For Actual Memory Extraction)
**File:** `github-memory-web-scraper.ps1`

Scrapes GitHub's web interface to extract Copilot Memory data.

#### Usage:
```powershell
# Basic usage
.\github-memory-web-scraper.ps1 -Owner "LarryOsterman" -Repository "ralph-loop-20260213-102052" -Token $env:GITHUB_TOKEN

# With custom output file
.\github-memory-web-scraper.ps1 -Owner "microsoft" -Repository "copilot" -Token "ghp_xxxx" -OutputFile "copilot-memories.json" -Verbose
```

#### Features:
- ✅ **Actual Memory Extraction** - Retrieves real memory data from web UI
- ✅ **GitHub Authentication** - Uses Personal Access Tokens
- ✅ **Web Session Management** - Maintains authentication state  
- ✅ **HTML Parsing** - Extracts structured memory data
- ✅ **Alternative Discovery** - Finds Copilot-related files and commits
- ✅ **Error Handling** - Graceful fallbacks and detailed diagnostics

#### Output Example:
```json
{
  "repository": "LarryOsterman/ralph-loop-20260213-102052",
  "scraped_at": "2026-02-13T10:30:45Z",
  "scraping_method": "web_interface", 
  "status": "success",
  "memory_count": 8,
  "memories": [
    {
      "id": "mem_abc123",
      "subject": "Database Connection Pattern", 
      "fact": "Repository uses connection pooling with async/await pattern",
      "created_at": "2026-02-10T14:20:30Z",
      "citations": ["src/database.js:45-60"]
    }
  ]
}
```

### 2. REST API Research Tool (For Documentation)  
**File:** `github-memory-retriever.ps1`

Comprehensive testing of all possible GitHub API endpoints to document what's available.

#### Usage:
```powershell
# Test all endpoints (research purposes)
.\github-memory-retriever.ps1 -Owner "LarryOsterman" -Repository "ralph-loop-20260213-102052" -TryAllEndpoints

# Include repository context
.\github-memory-retriever.ps1 -IncludeRepositoryContext
```

#### What It Tests:
- ✅ **19 Memory-Related Endpoints** - `/copilot/memories`, `/repos/{owner}/{repo}/copilot/memory`, etc.
- ✅ **GraphQL Queries** - Memory-focused queries and mutations  
- ✅ **Experimental APIs** - Beta endpoints with special headers
- ✅ **User Management APIs** - `/orgs/{org}/copilot/billing` (these work!)
- ✅ **Metrics APIs** - `/orgs/{org}/copilot/metrics` (these work!)

#### Research Value:
- 📚 **Documents API Landscape** - Shows what Copilot APIs exist
- 🔍 **Endpoint Discovery** - Finds valid vs invalid endpoints
- 📊 **Response Analysis** - Categorizes API responses and data structures
- 🧪 **Future-Proofing** - Will detect if memory APIs are added later

## 📋 Prerequisites

### For Web Scraper:
```powershell
# Required: GitHub Personal Access Token with appropriate repository access
$env:GITHUB_TOKEN = "ghp_your_token_here"

# PowerShell 5.1+ (built-in web request capabilities)
$PSVersionTable.PSVersion  # Should be 5.1+
```

### For REST API Tool:
```powershell  
# GitHub Personal Access Token (optional but recommended)
$env:GITHUB_TOKEN = "ghp_your_token_here" 

# PowerShell 5.1+ with Invoke-RestMethod support
```

### Token Permissions:
For accessing private repositories or organization settings:
- **Public repositories**: No special permissions required
- **Private repositories**: `repo` scope
- **Organization memory data**: `read:org` or admin permissions
- **Repository settings**: Repository admin or owner access

## 🚀 Quick Start

### Get Memory Data (Web Scraper):
```powershell
# Clone or download the scripts
git clone https://github.com/yourusername/copilot-memory-tools.git
cd copilot-memory-tools

# Set your GitHub token
$env:GITHUB_TOKEN = "ghp_your_personal_access_token"

# Extract memory data from a repository
.\github-memory-web-scraper.ps1 -Owner "LarryOsterman" -Repository "ralph-loop-20260213-102052"

# Check the results
cat copilot-memory-export.json | ConvertFrom-Json
```

### Research API Endpoints:
```powershell
# Test all possible memory API endpoints
.\github-memory-retriever.ps1 -TryAllEndpoints -Verbose

# Check what Copilot APIs actually work
cat copilot-memory-export.json | ConvertFrom-Json | Select-Object -ExpandProperty api_discovery
```

## 📊 Expected Results

### Web Scraper Results:
- **Success (8 memories found)**: Repository has accessible memory data
- **Empty (0 memories)**: Repository has no memories or memory feature disabled
- **Access Denied**: Token lacks permissions or repository is private
- **Alternative Sources**: Found Copilot-related files/commits but no direct memory access

### REST API Results:
- **User Management APIs**: ✅ Work (billing, seat assignments)  
- **Metrics APIs**: ✅ Work (usage statistics)
- **Memory APIs**: ❌ All return 404 Not Found
- **Total Endpoints Tested**: ~25 different API paths
- **Successful Memory Responses**: 0 (confirms no API access)

## 🔧 Advanced Usage

### Custom Web Scraping:
```powershell
# Enable verbose logging
.\github-memory-web-scraper.ps1 -Owner "microsoft" -Repository "copilot" -Verbose

# Custom output location  
.\github-memory-web-scraper.ps1 -OutputFile "C:\Temp\memories.json"

# Test multiple repositories
@("repo1", "repo2", "repo3") | ForEach-Object {
    .\github-memory-web-scraper.ps1 -Owner "myorg" -Repository $_ -OutputFile "memories-$_.json"
}
```

### Comprehensive API Research:
```powershell
# Test with experimental headers
.\github-memory-retriever.ps1 -TryAllEndpoints -IncludeRepositoryContext

# Analyze API discovery results
$results = Get-Content "copilot-memory-export.json" | ConvertFrom-Json
$results.api_discovery | Where-Object { $_.success -eq $true }
```

## ⚠️ Limitations & Considerations

### Web Scraper Limitations:
- **Rate Limiting**: GitHub may throttle web requests
- **Authentication**: Requires valid GitHub login/token
- **Page Changes**: GitHub UI changes could break parsing  
- **JavaScript**: May miss dynamically loaded content
- **Privacy**: Only accesses data you can see in the web UI

### REST API Limitations:
- **No Memory Data**: Cannot extract actual memories
- **Research Only**: Useful for documentation, not data extraction
- **API Evolution**: GitHub might add endpoints in the future

### Memory Feature Limitations:
- **Repository Scope**: Memories are isolated per repository
- **28-Day Expiration**: Memories auto-delete after 28 days
- **Public Preview**: Feature is subject to change
- **Access Control**: Requires repository owner or admin access

## 🛡️ Security & Best Practices

### Token Security:
```powershell
# Use environment variables (secure)
$env:GITHUB_TOKEN = "ghp_your_token"

# Avoid hardcoding tokens in scripts
# DON'T: -Token "ghp_hardcoded_token"  
# DO: -Token $env:GITHUB_TOKEN
```

### Access Permissions:
- **Principle of Least Privilege**: Use tokens with minimal required scopes
- **Repository Access**: Only access repositories you own or have permission for
- **Audit Trails**: GitHub logs API and web access for security

### Data Handling:
```powershell
# Secure output file permissions
.\github-memory-web-scraper.ps1 -OutputFile "memories.json"
$acl = Get-Acl "memories.json"
# Review and restrict file permissions as needed
```

## 🐛 Troubleshooting

### Common Issues:

#### Web Scraper Issues:
```powershell
# Issue: "Access Denied" or 403 errors
# Solution: Check token permissions and repository access

# Issue: "No memories found" but you expect data  
# Solution: Verify repository has Copilot Memory enabled in settings

# Issue: Parsing errors
# Solution: GitHub may have changed their web UI structure
```

#### REST API Issues:
```powershell
# Issue: All endpoints return 404
# Expected: This confirms no memory APIs exist

# Issue: Rate limiting
# Solution: Add delays between requests or use authenticated calls
```

### Debugging:
```powershell
# Enable verbose output for both tools
-Verbose

# Check GitHub authentication
curl -H "Authorization: token $env:GITHUB_TOKEN" https://api.github.com/user

# Verify repository access
curl -H "Authorization: token $env:GITHUB_TOKEN" https://api.github.com/repos/owner/repo
```

## 📈 Future Enhancements

### Potential Improvements:
- **Browser Automation**: Use Selenium for more robust web scraping
- **GraphQL Exploration**: Monitor for new GraphQL schema additions
- **Batch Processing**: Handle multiple repositories efficiently  
- **Memory Analytics**: Analyze memory patterns and content
- **Export Formats**: Support for CSV, XML, or other formats

### Monitoring GitHub Changes:
- **API Monitoring**: Watch for new Copilot endpoints
- **Documentation Tracking**: Monitor GitHub docs for API announcements
- **Schema Evolution**: Track GraphQL schema changes for memory support

## 📚 Additional Resources

### GitHub Copilot Memory Documentation:
- [Copilot Memory Concept](https://docs.github.com/en/copilot/concepts/agents/copilot-memory)
- [Enabling Memory Features](https://docs.github.com/en/copilot/how-tos/use-copilot-agents/copilot-memory)

### GitHub APIs That DO Work:
- [Copilot User Management](https://docs.github.com/en/rest/copilot/copilot-user-management) 
- [Copilot Metrics](https://docs.github.com/en/rest/copilot/copilot-metrics)
- [GitHub REST API](https://docs.github.com/en/rest)

### Community & Support:
- [GitHub Community Discussions](https://github.com/orgs/community/discussions)
- [GitHub Support](https://support.github.com/)
- [Copilot Feedback](https://github.com/github-copilot-resources/copilot-metrics-viewer)

---

## 📝 License & Contributing

This project is for educational and research purposes. Please respect GitHub's Terms of Service and rate limits when using these tools.

**Contributing**: Pull requests welcome! Especially for:
- Improved web scraping techniques
- New API endpoint discoveries  
- Enhanced error handling
- Additional export formats