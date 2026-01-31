// Azure OpenAI deployment for Sharkbait CLI
// Deploy with: az deployment group create -g <resource-group> -f main.bicep -p main.bicepparam
// 
// IMPORTANT: This template uses Azure AD authentication (not API keys)
// After deployment, users need the "Cognitive Services OpenAI User" role
// API Version required: 2025-03-01-preview (for Responses API)

targetScope = 'resourceGroup'

@description('Name of the Azure OpenAI resource')
param openAiName string

@description('Custom subdomain name for the OpenAI endpoint (must be globally unique)')
param customSubDomainName string

@description('Azure region for deployment')
@allowed([
  'eastus'
  'eastus2'
  'swedencentral'
  'westus'
  'westus3'
  'northcentralus'
  'southcentralus'
])
param location string = 'eastus'

@description('Name of the GPT model deployment')
param deploymentName string = 'gpt-4o'

@description('GPT model version')
param modelVersion string = '2024-11-20'

@description('Capacity (tokens per minute in thousands)')
@minValue(1)
@maxValue(100)
param capacity int = 10

@description('Principal ID of the user/service principal to grant OpenAI access (leave empty to skip role assignment)')
param principalId string = ''

@description('Principal type for role assignment')
@allowed(['User', 'ServicePrincipal', 'Group'])
param principalType string = 'User'

@description('Tags for the resources')
param tags object = {
  purpose: 'sharkbait-cli'
  createdBy: 'bicep'
}

// Cognitive Services OpenAI User role definition ID
var cognitiveServicesOpenAIUserRoleId = '5e0bd9bd-7b93-4f28-af87-19fc36ad61bd'

// Deploy Azure OpenAI using Azure Verified Module
module openAi 'br/public:avm/res/cognitive-services/account:0.10.1' = {
  name: 'openai-deployment'
  params: {
    name: openAiName
    kind: 'OpenAI'
    customSubDomainName: customSubDomainName
    location: location
    sku: 'S0'
    tags: tags
    
    // Deploy GPT-4o model
    deployments: [
      {
        name: deploymentName
        model: {
          format: 'OpenAI'
          name: 'gpt-4o'
          version: modelVersion
        }
        sku: {
          name: 'Standard'
          capacity: capacity
        }
      }
    ]
    
    // Enable public access (required for CLI usage)
    publicNetworkAccess: 'Enabled'
    
    // Azure AD authentication only (more secure, required by some subscriptions)
    // If your subscription allows API keys, set to false
    disableLocalAuth: true
  }
}

// Role assignment for Azure AD authentication
resource roleAssignment 'Microsoft.Authorization/roleAssignments@2022-04-01' = if (!empty(principalId)) {
  name: guid(openAi.outputs.resourceId, principalId, cognitiveServicesOpenAIUserRoleId)
  scope: resourceGroup()
  properties: {
    roleDefinitionId: subscriptionResourceId('Microsoft.Authorization/roleDefinitions', cognitiveServicesOpenAIUserRoleId)
    principalId: principalId
    principalType: principalType
  }
}

// Outputs needed for Sharkbait configuration
@description('Azure OpenAI endpoint URL')
output endpoint string = openAi.outputs.endpoint

@description('Resource ID of the OpenAI account')
output resourceId string = openAi.outputs.resourceId

@description('Name of the deployed model')
output deploymentName string = deploymentName

@description('API version required for Responses API')
output apiVersion string = '2025-03-01-preview'

@description('Environment variables to set for Sharkbait')
output envVars object = {
  AZURE_OPENAI_ENDPOINT: openAi.outputs.endpoint
  AZURE_OPENAI_DEPLOYMENT: deploymentName
  AZURE_OPENAI_API_VERSION: '2025-03-01-preview'
}
