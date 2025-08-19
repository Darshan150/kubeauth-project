terraform {
  required_version = ">= 1.0"
  required_providers {
    kubernetes = {
      source  = "hashicorp/kubernetes"
      version = "~> 2.23"
    }
    helm = {
      source  = "hashicorp/helm"
      version = "~> 2.11"
    }
    tls = {
      source  = "hashicorp/tls"
      version = "~> 4.0"
    }
  }
}

provider "kubernetes" {
  config_path = "~/.kube/config"
}

provider "helm" {
  kubernetes {
    config_path = "~/.kube/config"
  }
}

locals {
  cluster_name = "kubeauth-cluster"
  namespace    = "kubeauth-system"
  common_labels = {
    project     = "kubeauth"
    environment = var.environment
    managed_by  = "terraform"
  }
}

# -------------------------------------------------------------------
# TLS CERT GENERATION FOR WEBHOOK
# -------------------------------------------------------------------
resource "tls_private_key" "webhook" {
  algorithm = "RSA"
  rsa_bits  = 2048
}

resource "tls_self_signed_cert" "webhook" {
  private_key_pem = tls_private_key.webhook.private_key_pem

  subject {
    common_name  = "kubeauth-webhook-service.${local.namespace}.svc"
    organization = "KubeAuth"
  }

  validity_period_hours = 8760
  early_renewal_hours   = 720
  allowed_uses = [
    "key_encipherment",
    "digital_signature",
    "server_auth"
  ]

  dns_names = [
    "kubeauth-webhook-service.${local.namespace}.svc",
    "kubeauth-webhook-service.${local.namespace}.svc.cluster.local"
  ]
}

resource "kubernetes_secret" "kubeauth_webhook_certs" {
  metadata {
    name      = "kubeauth-webhook-certs"
    namespace = local.namespace
  }
  type = "Opaque"
  data = {
    "tls.crt" = base64encode(tls_self_signed_cert.webhook.cert_pem)
    "tls.key" = base64encode(tls_private_key.webhook.private_key_pem)
    "ca.crt"  = base64encode(tls_self_signed_cert.webhook.cert_pem)
  }
}

# -------------------------------------------------------------------
# Namespace
# -------------------------------------------------------------------
resource "kubernetes_namespace" "kubeauth_system" {
  metadata {
    name   = local.namespace
    labels = local.common_labels
  }
}

# ConfigMap
resource "kubernetes_config_map" "kubeauth_config" {
  metadata {
    name      = "kubeauth-config"
    namespace = kubernetes_namespace.kubeauth_system.metadata[0].name
    labels    = local.common_labels
  }
  data = {
    "api_server_url"   = var.api_server_url
    "blockchain_url"   = var.blockchain_url
    "contract_address" = var.contract_address
    "log_level"        = var.log_level
  }
}

# Main Secrets
resource "kubernetes_secret" "kubeauth_secrets" {
  metadata {
    name      = "kubeauth-secrets"
    namespace = kubernetes_namespace.kubeauth_system.metadata[0].name
    labels    = local.common_labels
  }
  type = "Opaque"
  data = {
    "private_key" = var.blockchain_private_key
    "jwt_secret"  = var.jwt_secret
  }
}

# Service Account
resource "kubernetes_service_account" "kubeauth_sa" {
  metadata {
    name      = "kubeauth-service-account"
    namespace = kubernetes_namespace.kubeauth_system.metadata[0].name
    labels    = local.common_labels
  }
}

# Cluster Role
resource "kubernetes_cluster_role" "kubeauth_webhook" {
  metadata {
    name   = "kubeauth-webhook"
    labels = local.common_labels
  }
  rule {
    api_groups = [""]
    resources  = ["users", "groups", "serviceaccounts"]
    verbs      = ["get", "list", "watch"]
  }
  rule {
    api_groups = ["rbac.authorization.k8s.io"]
    resources  = ["roles", "rolebindings", "clusterroles", "clusterrolebindings"]
    verbs      = ["get", "list", "watch", "create", "update", "patch"]
  }
  rule {
    api_groups = ["authorization.k8s.io"]
    resources  = ["subjectaccessreviews"]
    verbs      = ["create"]
  }
}

# Cluster Role Binding
resource "kubernetes_cluster_role_binding" "kubeauth_webhook" {
  metadata {
    name   = "kubeauth-webhook"
    labels = local.common_labels
  }
  role_ref {
    api_group = "rbac.authorization.k8s.io"
    kind      = "ClusterRole"
    name      = kubernetes_cluster_role.kubeauth_webhook.metadata[0].name
  }
  subject {
    kind      = "ServiceAccount"
    name      = kubernetes_service_account.kubeauth_sa.metadata[0].name
    namespace = kubernetes_namespace.kubeauth_system.metadata[0].name
  }
}

# API Server Deployment
resource "kubernetes_deployment" "kubeauth_api" {
  metadata {
    name      = "kubeauth-api"
    namespace = kubernetes_namespace.kubeauth_system.metadata[0].name
    labels    = merge(local.common_labels, { component = "api-server" })
  }
  spec {
    replicas = var.api_replicas
    selector {
      match_labels = {
        app       = "kubeauth-api"
        component = "api-server"
      }
    }
    template {
      metadata {
        labels = merge(local.common_labels, {
          app       = "kubeauth-api"
          component = "api-server"
        })
      }
      spec {
        service_account_name = kubernetes_service_account.kubeauth_sa.metadata[0].name
        container {
          name  = "api-server"
          image = var.api_server_image
          port {
            container_port = 3001
            name           = "http"
          }
          env {
            name  = "PORT"
            value = "3001"
          }
          env {
            name = "GANACHE_URL"
            value_from {
              config_map_key_ref {
                name = kubernetes_config_map.kubeauth_config.metadata[0].name
                key  = "blockchain_url"
              }
            }
          }
          env {
            name = "CONTRACT_ADDRESS"
            value_from {
              config_map_key_ref {
                name = kubernetes_config_map.kubeauth_config.metadata[0].name
                key  = "contract_address"
              }
            }
          }
          env {
            name = "PRIVATE_KEY"
            value_from {
              secret_key_ref {
                name = kubernetes_secret.kubeauth_secrets.metadata[0].name
                key  = "private_key"
              }
            }
          }
          env {
            name = "JWT_SECRET"
            value_from {
              secret_key_ref {
                name = kubernetes_secret.kubeauth_secrets.metadata[0].name
                key  = "jwt_secret"
              }
            }
          }
        }
      }
    }
  }
}

# API Server Service
resource "kubernetes_service" "kubeauth_api" {
  metadata {
    name      = "kubeauth-api-service"
    namespace = kubernetes_namespace.kubeauth_system.metadata[0].name
    labels    = merge(local.common_labels, { component = "api-server" })
  }
  spec {
    selector = {
      app       = "kubeauth-api"
      component = "api-server"
    }
    port {
      name        = "http"
      port        = 80
      target_port = 3001
      protocol    = "TCP"
    }
    type = "ClusterIP"
  }
}

# Webhook Deployment
resource "kubernetes_deployment" "kubeauth_webhook" {
  metadata {
    name      = "kubeauth-webhook"
    namespace = kubernetes_namespace.kubeauth_system.metadata[0].name
    labels    = merge(local.common_labels, { component = "webhook" })
  }
  spec {
    replicas = 2
    selector {
      match_labels = {
        app       = "kubeauth-webhook"
        component = "webhook"
      }
    }
    template {
      metadata {
        labels = merge(local.common_labels, {
          app       = "kubeauth-webhook"
          component = "webhook"
        })
      }
      spec {
        service_account_name = kubernetes_service_account.kubeauth_sa.metadata[0].name
        container {
          name  = "webhook"
          image = var.webhook_image
          port {
            container_port = 8443
            name           = "webhook"
          }
          env {
            name  = "TLS_CERT_FILE"
            value = "/etc/webhook/certs/tls.crt"
          }
          env {
            name  = "TLS_PRIVATE_KEY_FILE"
            value = "/etc/webhook/certs/tls.key"
          }
          env {
            name  = "KUBEAUTH_API_URL"
            value = "http://kubeauth-api-service.kubeauth-system.svc.cluster.local"
          }
          volume_mount {
            name       = "webhook-certs"
            mount_path = "/etc/webhook/certs"
            read_only  = true
          }
        }
        volume {
          name = "webhook-certs"
          secret {
            secret_name = "kubeauth-webhook-certs"
          }
        }
      }
    }
  }
}

# Webhook Service
resource "kubernetes_service" "kubeauth_webhook" {
  metadata {
    name      = "kubeauth-webhook-service"
    namespace = kubernetes_namespace.kubeauth_system.metadata[0].name
    labels    = merge(local.common_labels, { component = "webhook" })
  }
  spec {
    selector = {
      app       = "kubeauth-webhook"
      component = "webhook"
    }
    port {
      name        = "webhook"
      port        = 443
      target_port = 8443
      protocol    = "TCP"
    }
    type = "ClusterIP"
  }
}

# COMMENTED OUT: Validating Webhook Configuration
# Uncomment this after the deployments are created and running
# resource "kubernetes_validating_webhook_configuration_v1" "kubeauth" {
#   metadata {
#     name   = "kubeauth-webhook"
#     labels = local.common_labels
#   }
#   webhook {
#     name = "kubeauth.admission.webhook"
#     client_config {
#       service {
#         name      = kubernetes_service.kubeauth_webhook.metadata[0].name
#         namespace = kubernetes_service.kubeauth_webhook.metadata.namespace
#         path      = "/validate"
#         port      = 443
#       }
#       ca_bundle = base64decode(kubernetes_secret.kubeauth_webhook_certs.data["ca.crt"])
#     }
#     rule {
#       operations   = ["CREATE", "UPDATE"]
#       api_groups   = [""]
#       api_versions = ["v1"]
#       resources    = ["pods", "services"]
#     }
#     rule {
#       operations   = ["CREATE", "UPDATE", "DELETE"]
#       api_groups   = ["apps"]
#       api_versions = ["v1"]
#       resources    = ["deployments", "replicasets"]
#     }
#     admission_review_versions = ["v1", "v1beta1"]
#     side_effects              = "None"
#     failure_policy            = "Fail"
#   }
# }

