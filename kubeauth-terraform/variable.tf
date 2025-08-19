variable "environment" {
  description = "Environment name (e.g., development, staging, prod)."
  type        = string
  default     = "development"
}

variable "api_server_url" {
  description = "KubeAuth API server URL."
  type        = string
  default     = "http://localhost:3001"
  validation {
    condition     = can(regex("^http[s]?://", var.api_server_url))
    error_message = "The api_server_url must start with http:// or https://."
  }
}

variable "blockchain_url" {
  description = "Blockchain RPC URL (Ganache or Ethereum node)."
  type        = string
  default     = "http://127.0.0.1:8545"
  validation {
    condition     = can(regex("^http[s]?://", var.blockchain_url))
    error_message = "The blockchain_url must start with http:// or https://."
  }
}

variable "contract_address" {
  description = "Smart contract address."
  type        = string
  validation {
    condition     = can(regex("^0x[a-fA-F0-9]{40}$", var.contract_address))
    error_message = "The contract_address must be a valid Ethereum address starting with 0x."
  }
}

variable "blockchain_private_key" {
  description = "Private key for blockchain transactions (with 0x prefix)."
  type        = string
  sensitive   = true
  validation {
    condition     = can(regex("^0x[a-fA-F0-9]{64}$", var.blockchain_private_key))
    error_message = "The blockchain_private_key must be a 66-character hex string starting with 0x."
  }
}

variable "jwt_secret" {
  description = "JWT secret for authentication."
  type        = string
  sensitive   = true
  default     = "your-super-secret-jwt-key"
}

variable "log_level" {
  description = "Logging level (debug, info, warn, error)."
  type        = string
  default     = "info"
  validation {
    condition     = contains(["debug", "info", "warn", "error"], var.log_level)
    error_message = "The log_level must be one of: debug, info, warn, or error."
  }
}

variable "api_replicas" {
  description = "Number of API server replicas."
  type        = number
  default     = 2
  validation {
    condition     = var.api_replicas >= 1
    error_message = "The api_replicas value must be at least 1."
  }
}

variable "api_server_image" {
  description = "KubeAuth API server Docker image."
  type        = string
  default     = "kubeauth/api-server:latest"
}

variable "webhook_image" {
  description = "KubeAuth webhook Docker image."
  type        = string
  default     = "kubeauth/webhook:latest"
}

