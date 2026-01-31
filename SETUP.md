# Sharkbait Setup Guide

Complete setup guide for Sharkbait CLI with Azure OpenAI.

## Table of Contents
- [Prerequisites](#prerequisites)
- [Installation](#installation)
- [Azure Infrastructure](#azure-infrastructure)
- [Configuration](#configuration)
- [Running Sharkbait](#running-sharkbait)
- [Troubleshooting](#troubleshooting)

---

## Prerequisites

| Requirement | Version | Installation |
|-------------|---------|--------------|
| **Bun** | >= 1.0.0 | `npm install -g bun` or `irm bun.sh/install.ps1 \| iex` |
| **Git** | >= 2.30 | https://git-scm.com/downloads |
| **Azure CLI** | >= 2.50 | `winget install Microsoft.AzureCLI` |
| **Node.js** | >= 18 | https://nodejs.org (for npm fallback) |

### Azure Requirements
- Azure subscription with Azure OpenAI access
- Permissions to create resources and assign roles
- Note: If your subscription enforces `disableLocalAuth=true`, you'll use Azure AD auth (no API keys)

---

## Installation

### Step 1: Clone and Install

```powershell
# Clone the repository
git clone https://github.com/shyamsridhar123/sharkbait.git
cd sharkbait

# Install dependencies with Bun
bun install

# If Bun has permission issues on Windows, use npm:
npm install --legacy-peer-deps

# Install Azure Identity for Azure AD authentication
npm install @azure/identity --save --legacy-peer-deps
```

### Step 2: Verify Installation

```powershell
bun run src/cli.ts --version
# Expected output: 1.0.0
```

---

## Azure Infrastructure

### Option A: Deploy via Script (Recommended)

```powershell
cd infra
.\deploy.ps1 -ResourceGroup "sharkbait-rg" -Location "eastus"
```

### Option B: Deploy Manually with Azure CLI

```powershell
# 1. Login to Azure
az login

# 2. Create resource group
az group create --name sharkbait-rg --location eastus

# 3. Deploy Azure OpenAI with Bicep
cd infra
az deployment group create `
  --resource-group sharkbait-rg `
  --template-file main.bicep `
  --parameters main.bicepparam

# 4. Get the endpoint (note this for later)
az cognitiveservices account show -g sharkbait-rg -n sharkbait-openai-x7k9m2 --query properties.endpoint -o tsv
# Output: https://sharkbait-x7k9m2.openai.azure.com/

# 5. Assign yourself the OpenAI User role (REQUIRED for Azure AD auth)
az role assignment create `
  --assignee "<your-email@domain.com>" `
  --role "Cognitive Services OpenAI User" `
  --scope "/subscriptions/<subscription-id>/resourceGroups/sharkbait-rg/providers/Microsoft.CognitiveServices/accounts/sharkbait-openai-x7k9m2"
```

### Wait for Role Propagation
Role assignments take **5-15 minutes** to propagate. If you get 401 errors, wait and retry.

---

## Configuration

### Environment Variables

Create a `.env` file in the sharkbait root directory:

```env
# Azure OpenAI Configuration
AZURE_OPENAI_ENDPOINT=https://sharkbait-x7k9m2.openai.azure.com/
AZURE_OPENAI_DEPLOYMENT=gpt-4o
AZURE_OPENAI_API_VERSION=2025-03-01-preview

# No API key needed - uses Azure AD authentication
# Requires: az login (before running sharkbait)

# Optional Settings
SHARKBAIT_LOG_LEVEL=info
SHARKBAIT_CONFIRM_DESTRUCTIVE=true
```

### Important: Set Environment Variables in PowerShell

The `.env` file may not auto-load. Set variables explicitly:

```powershell
$env:AZURE_OPENAI_ENDPOINT="https://sharkbait-x7k9m2.openai.azure.com/"
$env:AZURE_OPENAI_DEPLOYMENT="gpt-4o"
$env:AZURE_OPENAI_API_VERSION="2025-03-01-preview"
```

Or add to your PowerShell profile (`$PROFILE`):
```powershell
notepad $PROFILE
# Add the lines above, save, and restart terminal
```

---

## Running Sharkbait

### Quick Start

```powershell
cd C:\Users\zaluz\sharkbait

# Ensure you're logged into Azure
az login

# Set environment variables (if not in profile)
$env:AZURE_OPENAI_API_VERSION="2025-03-01-preview"

# Start interactive chat
bun run src/cli.ts

# Or ask a one-off question
bun run src/cli.ts ask "How do I refactor this function?"

# Run autonomous task
bun run src/cli.ts run "Add input validation to all API endpoints"
```

### Available Commands

| Command | Description |
|---------|-------------|
| `bun run src/cli.ts` | Start interactive chat |
| `bun run src/cli.ts chat` | Start interactive chat (explicit) |
| `bun run src/cli.ts ask "<question>"` | Ask a single question |
| `bun run src/cli.ts run "<task>"` | Run an autonomous task |
| `bun run src/cli.ts --version` | Show version |
| `bun run src/cli.ts --help` | Show help |

---

## Troubleshooting

### Error: 401 Unauthorized - lacks data action

**Cause**: Missing role assignment or role hasn't propagated yet.

**Fix**:
```powershell
# Assign the role
az role assignment create `
  --assignee "<your-email>" `
  --role "Cognitive Services OpenAI User" `
  --scope "/subscriptions/<sub-id>/resourceGroups/sharkbait-rg/providers/Microsoft.CognitiveServices/accounts/sharkbait-openai-x7k9m2"

# Wait 5-15 minutes, then re-login
az logout
az login
```

### Error: 400 Responses API requires api-version 2025-03-01-preview

**Cause**: Wrong API version.

**Fix**:
```powershell
$env:AZURE_OPENAI_API_VERSION="2025-03-01-preview"
```

### Error: 404 Resource not found

**Cause**: API version too old for Responses API.

**Fix**: Use `2025-03-01-preview` or later.

### Error: disableLocalAuth - cannot get API keys

**Cause**: Your subscription has a policy disabling API key authentication.

**Fix**: This is expected! Sharkbait has been modified to use Azure AD authentication. Just ensure:
1. You're logged in via `az login`
2. You have the "Cognitive Services OpenAI User" role

### Bun install permission errors (EPERM on Windows)

**Cause**: Bun has known cache locking issues on Windows.

**Fix**:
```powershell
# Use npm instead for problematic packages
npm install @azure/identity --save --legacy-peer-deps
```

---

## Architecture Overview

```
┌─────────────────────────────────────────────────────────────┐
│                    Your Terminal                            │
│  bun run src/cli.ts                                         │
└─────────────────────┬───────────────────────────────────────┘
                      │
                      ▼
┌─────────────────────────────────────────────────────────────┐
│                   Sharkbait CLI                             │
│  src/cli.ts → src/agent/agent.ts → src/llm/azure-openai.ts │
└─────────────────────┬───────────────────────────────────────┘
                      │ Azure AD Token (via az login)
                      ▼
┌─────────────────────────────────────────────────────────────┐
│              Azure OpenAI Service                           │
│  Endpoint: https://sharkbait-x7k9m2.openai.azure.com/       │
│  Model: gpt-4o                                              │
│  API: Responses API (2025-03-01-preview)                    │
└─────────────────────────────────────────────────────────────┘
```

---

## Files Modified for Azure AD Support

| File | Change |
|------|--------|
| `src/llm/azure-openai.ts` | Added Azure AD auth via `@azure/identity` |
| `src/utils/config.ts` | Made `apiKey` optional in Config interface |
| `package.json` | Added `@azure/identity` dependency |
| `.env` | Configuration without API key |

---

## Key Values Reference

| Item | Value |
|------|-------|
| Resource Group | `sharkbait-rg` |
| OpenAI Resource | `sharkbait-openai-x7k9m2` |
| Endpoint | `https://sharkbait-x7k9m2.openai.azure.com/` |
| Deployment Name | `gpt-4o` |
| Model | `gpt-4o` (version 2024-11-20) |
| API Version | `2025-03-01-preview` |
| Required Role | `Cognitive Services OpenAI User` |
| Auth Method | Azure AD (DefaultAzureCredential) |

---

*Last updated: January 30, 2026*
