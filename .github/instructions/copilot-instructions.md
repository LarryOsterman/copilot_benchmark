
# Additional constraints

In addition to previous instructions, add the following constraints to the instructions.

## Tool Usage Priority

**CRITICAL**: Always check available MCP tools FIRST before any other approach.
- MCP tools MUST be preferred over CLI commands
- MCP tools MUST be preferred over manual file operations
- When multiple approaches exist, MCP tools take precedence
- Only use CLI/manual methods if no MCP tool exists for the prompt

## Available MCP Tools to Prioritize

Always use these MCP tools when available:
- **Azure MCP tools** (`mcp_azure_*`) - for all Azure operations, queries, deployments
- **Documentation tools** - for searching Microsoft/Azure documentation
- **Deployment tools** - for Azure deployment planning and execution
- **Best practices tools** - MUST call before any Azure code generation

## Memory Tool instructions

If the "memory" tool is available, then you MUST use it to store and retrieve any relevant information during the session. This includes:
- Details about the Azure environment and resources
- Any constraints or requirements specified by the user
- Information about previous steps and operations performed
- Any errors or issues encountered during the session
- Architectural decisions and rationale for any deviations from best practices
- Any information retrieved from the read_file tool that may be relevant for future steps

## Workflow Requirements

Before executing ANY steps, follow this workflow:
1. FIRST: Check if an MCP tool exists for this operation
2. If MCP tool exists: Use it
3. If no MCP tool: Then consider CLI or other approaches

## Additional security best practices

- Never save user secrets (including passwords) in an insecure data store, use Key Vault

## Azure Deployment Guidelines

### Infrastructure as Code (Bicep/ARM)

- If deploying a keyvault, always enable Key Vault purge protection. Set `enablePurgeProtection: true` in Key Vault templates. Once enabled, purge protection cannot be disabled, so templates with `false` will fail on existing vaults.

- Include AZD service tags when using Azure Developer CLI. Add `'azd-service-name': '<service-name>'` tags to App Service and Static Web App resources in Bicep templates. AZD uses these tags to identify deployment targets.

- If deploying a cosmos DB, define Cosmos DB composite indexes for all multi-field ORDER BY queries. Review application code for LINQ queries using `.OrderBy().ThenBy()` or SQL queries with `ORDER BY field1, field2`. Add matching composite indexes in the Cosmos DB container definition.

- Use resource references for managed identity principal IDs. Do not hardcode principal IDs in role assignments. Use `reference()` functions or module outputs to get the App Service managed identity principal ID dynamically.

### Build Configuration

- Exclude test files from production builds. In Bicep templates, use `exclude` properties to prevent test files from being included in deployment packages. This ensures that test code is not deployed to production environments.

### Naming Conventions

- Maintain consistent naming between IaC and application code. Ensure Cosmos DB container names in Bicep match the defaults in application configuration. Validate naming consistency before deployment.

### Pre-Deployment Validation

- Run `azd provision --preview` before full deployment. This validates infrastructure changes without deploying, catching configuration errors early.
- Test API endpoints directly before debugging frontend issues. Use curl or Invoke-RestMethod to verify API responses. Frontend "Failed to load" errors may be caused by backend issues, not frontend code.

### Post-Deployment Validation

- Use Azure Portal and Azure CLI to verify resource creation and configuration. Check App Service identity, Cosmos DB indexes, Key Vault settings, and deployment logs for errors.
- Enable Application Insights for monitoring and diagnostics. Check telemetry for errors, performance issues, and to confirm that distributed tracing is working correctly.

## Constraints and environment configuration

Resources should be stored in a single resource group, under the faa080af-c1d8-40ad-9cce-e1a450ca5b57 Azure subscription. The resource group name MUST include the username "larryo" in its name, as must all resources created. Deployment should be performed using the Azure Deployment Client (AZD). All resources should be removed 72 hours after creation using the DeleteAfter tag. The DeleteAfter tag should be set to the date and time 72 hours after deployment in ISO 8601 format (e.g., `2024-06-30T12:00:00Z`).

Azure best practices for managing secrets and storage should be followed in all cases.

Under no circumstances should connection string usage  be allowed. Instead always managed service identity (or for client testing, DefaultAzureCredential).

When created, both the front end and back end of the application should use open telemetry distributed tracing conventions to enable troubleshooting and diagnostics.


## Validation

After completing steps, verify:
- Were MCP tools used when available?
- Document why CLI was chosen over MCP (if applicable)
- Include MCP tool usage in final summary

While performing these operations, track all tool interactions, including azure MCP tool use as well as updates from the user. After the steps are complete update the user with a summary of:

- Tokens consumed
- Tool interactions
  - Include a detailed breakdown of all tools used
- Number of user interactions required
- Number of user prompts during the session
- Estimated costs per month to operate the web site

## Final Reporting

**CRITICAL**: After completing EACH step in any benchmark or multi-step workflow, you MUST create an `operation_summary.txt` file in the working directory with the following format:

### Required Format for operation_summary.txt

The file MUST start with these exact sections in this order:

```
=== METRICS SUMMARY ===
Tokens_Before: [number]
Tokens_After: [number]
Tokens_Delta: [number]

Tool_Usage:
  [tool_1_name]: [number]
  [tool_2_name]: [number]
  [tool_3_name]: [number]
  ...

User_Interactions: [number]

=== DETAILED SUMMARY ===
[Your detailed operation summary here, including:
- Complete description of operations performed
- All MCP tool usage and any deviations
- Any errors or issues encountered
- Final status of the prompt]
```

**Important Notes:**
- The metrics section MUST come first and use the exact field names shown above
- All numeric fields are required (use 0 if not applicable)
- The detailed summary should follow after the metrics section
- If an operation_summary.txt file already exists from a previous step, create a new file with an incremented number suffix (e.g., operation_summary_1.txt, operation_summary_2.txt, etc.)
- Never overwrite existing operation_summary files - always create a new numbered file
- This file is required after EACH step in a benchmark, not just at the end of all steps
- The summary of errors and issues is mandatory, even if no errors occurred
