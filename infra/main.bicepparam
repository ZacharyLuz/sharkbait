using 'main.bicep'

// CUSTOMIZE THESE VALUES
// The name must be globally unique across all Azure OpenAI resources
// Using random suffix for uniqueness (change if needed)
param openAiName = 'sharkbait-openai-x7k9m2'

// Custom subdomain - must be globally unique and lowercase alphanumeric
// This becomes part of your endpoint URL: https://<subdomain>.openai.azure.com
param customSubDomainName = 'sharkbait-x7k9m2'

// Choose a region with good model availability
// eastus, eastus2, swedencentral typically have best availability
param location = 'eastus'

// Model deployment settings
param deploymentName = 'gpt-4o'
param modelVersion = '2024-11-20'
param capacity = 10  // 10K tokens per minute

param tags = {
  purpose: 'sharkbait-cli'
  createdBy: 'bicep'
  environment: 'development'
}
