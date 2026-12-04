terraform {
  required_version = ">= 1.5.0"

  required_providers {
    vultr = {
      source  = "vultr/vultr"
      version = "~> 2.21"
    }
  }
}

# API key is read from the VULTR_API_KEY environment variable.
provider "vultr" {
  rate_limit  = 100
  retry_limit = 3
}
