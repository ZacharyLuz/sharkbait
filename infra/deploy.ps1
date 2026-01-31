# Deploy Azure OpenAI for Sharkbait
# Run this script from the infra directory
#
# This script deploys Azure OpenAI with Azure AD authentication (recommended)
# API keys are disabled by default for better security
#
# Usage:
#   .\deploy.ps1 -ResourceGroup "my-rg" -Location "eastus"

param(
    [string]$ResourceGroup = "sharkbait-rg",
    [string]$Location = "eastus"
)

$ErrorActionPreference = "Stop"

Write-Host ""
Write-Host "========================================" -ForegroundColor Cyan
Write-Host "Sharkbait Azure OpenAI Deployment" -ForegroundColor Cyan
Write-Host "========================================" -ForegroundColor Cyan
Write-Host ""

# Check if logged in
Write-Host "Checking Azure CLI login status..." -ForegroundColor Yellow
$account = az account show 2>$null | ConvertFrom-Json
if (-not $account) {
    Write-Host "Not logged in. Running 'az login'..." -ForegroundColor Yellow
    az login
    $account = az account show | ConvertFrom-Json
}

Write-Host "Logged in as: $($account.user.name)" -ForegroundColor Green
Write-Host "Subscription: $($account.name)" -ForegroundColor Green
Write-Host ""

# Get current user's principal ID for role assignment
Write-Host "Getting current user principal ID..." -ForegroundColor Yellow
$signedInUser = az ad signed-in-user show --query id -o tsv
if (-not $signedInUser) {
    Write-Host "Warning: Could not get principal ID. Role will not be assigned automatically." -ForegroundColor Yellow
    $signedInUser = ""
}

# Create resource group if it doesn't exist
Write-Host "Creating resource group: $ResourceGroup in $Location" -ForegroundColor Yellow
az group create --name $ResourceGroup --location $Location --output none

# Deploy the Bicep template with principal ID for role assignment
Write-Host "Deploying Azure OpenAI (this may take 2-5 minutes)..." -ForegroundColor Yellow

$deployParams = @(
    "--resource-group", $ResourceGroup
    "--template-file", "main.bicep"
    "--parameters", "main.bicepparam"
)

# Add principal ID if available
if ($signedInUser) {
    $deployParams += "--parameters"
    $deployParams += "principalId=$signedInUser"
}

$deployment = az deployment group create @deployParams `
    --query "properties.outputs" `
    --output json | ConvertFrom-Json

if ($LASTEXITCODE -ne 0) {
    Write-Host "Deployment failed!" -ForegroundColor Red
    exit 1
}

# Extract outputs
$endpoint = $deployment.endpoint.value
$resourceId = $deployment.resourceId.value
$deploymentName = $deployment.deploymentName.value
$apiVersion = $deployment.apiVersion.value

# Get resource name from resource ID
$resourceName = ($resourceId -split '/')[-1]

# Check if API keys are available (some subscriptions disable this)
Write-Host "Checking API key availability..." -ForegroundColor Yellow
$apiKey = $null
try {
    $apiKey = az cognitiveservices account keys list `
        --resource-group $ResourceGroup `
        --name $resourceName `
        --query "key1" `
        --output tsv 2>$null
} catch {
    $apiKey = $null
}

$useAzureAD = [string]::IsNullOrEmpty($apiKey)

# If no API key and no role assigned yet, assign the role
if ($useAzureAD -and $signedInUser) {
    Write-Host "API keys disabled. Verifying Azure AD role assignment..." -ForegroundColor Yellow
    
    # Check if role already assigned
    $roleExists = az role assignment list `
        --assignee $signedInUser `
        --role "Cognitive Services OpenAI User" `
        --scope $resourceId `
        --query "[0].id" -o tsv 2>$null

    if (-not $roleExists) {
        Write-Host "Assigning 'Cognitive Services OpenAI User' role..." -ForegroundColor Yellow
        az role assignment create `
            --assignee $signedInUser `
            --role "Cognitive Services OpenAI User" `
            --scope $resourceId `
            --output none 2>$null
        
        Write-Host ""
        Write-Host "IMPORTANT: Role assignment may take 5-15 minutes to propagate!" -ForegroundColor Magenta
        Write-Host "If you get 403 errors, wait and try again." -ForegroundColor Magenta
        Write-Host ""
    }
}

# Create .env file in parent directory
$envPath = Join-Path (Split-Path $PSScriptRoot) ".env"

if ($useAzureAD) {
    # Azure AD authentication (no API key)
    $envContent = @"
# Azure OpenAI Configuration (auto-generated)
# Authentication: Azure AD (DefaultAzureCredential)
# Run 'az login' before using Sharkbait

AZURE_OPENAI_ENDPOINT=$endpoint
AZURE_OPENAI_DEPLOYMENT=$deploymentName
AZURE_OPENAI_API_VERSION=$apiVersion

# No API key - using Azure AD authentication
# AZURE_OPENAI_API_KEY=

# Logging Configuration
SHARKBAIT_LOG_LEVEL=info
SHARKBAIT_LOG_FILE=false
SHARKBAIT_LOG_JSON=false

# Telemetry (opt-in)
SHARKBAIT_TELEMETRY=false

# Safety
SHARKBAIT_CONFIRM_DESTRUCTIVE=true
"@
} else {
    # API key authentication
    $envContent = @"
# Azure OpenAI Configuration (auto-generated)
# Authentication: API Key

AZURE_OPENAI_ENDPOINT=$endpoint
AZURE_OPENAI_API_KEY=$apiKey
AZURE_OPENAI_DEPLOYMENT=$deploymentName
AZURE_OPENAI_API_VERSION=$apiVersion

# Logging Configuration
SHARKBAIT_LOG_LEVEL=info
SHARKBAIT_LOG_FILE=false
SHARKBAIT_LOG_JSON=false

# Telemetry (opt-in)
SHARKBAIT_TELEMETRY=false

# Safety
SHARKBAIT_CONFIRM_DESTRUCTIVE=true
"@
}

Set-Content -Path $envPath -Value $envContent

# Display results
Write-Host ""
Write-Host "========================================" -ForegroundColor Green
Write-Host "Deployment Complete!" -ForegroundColor Green
Write-Host "========================================" -ForegroundColor Green
Write-Host ""
Write-Host "Resource Details:" -ForegroundColor Cyan
Write-Host "  Endpoint:    $endpoint"
Write-Host "  Deployment:  $deploymentName"
Write-Host "  API Version: $apiVersion"
Write-Host "  Auth Method: $(if ($useAzureAD) { 'Azure AD' } else { 'API Key' })"
Write-Host ""
Write-Host ".env file created at:" -ForegroundColor Yellow
Write-Host "  $envPath"
Write-Host ""

if ($useAzureAD) {
    Write-Host "Azure AD Authentication Notes:" -ForegroundColor Magenta
    Write-Host "  - You must be logged in with 'az login' before running Sharkbait"
    Write-Host "  - Set the API version env var before running:"
    Write-Host ""
    Write-Host '  $env:AZURE_OPENAI_API_VERSION="2025-03-01-preview"' -ForegroundColor White
    Write-Host ""
}

Write-Host "To run Sharkbait:" -ForegroundColor Green
Write-Host "  cd $((Split-Path $PSScriptRoot))"

if ($useAzureAD) {
    Write-Host '  $env:AZURE_OPENAI_API_VERSION="2025-03-01-preview"' -ForegroundColor White
}

Write-Host "  bun run src/cli.ts" -ForegroundColor White
Write-Host ""
