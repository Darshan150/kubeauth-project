output "namespace" {
  description = "KubeAuth system namespace"
  value       = kubernetes_namespace.kubeauth_system.metadata[0].name
}

output "api_service_name" {
  description = "KubeAuth API service name"
  value       = kubernetes_service.kubeauth_api.metadata[0].name
}

output "webhook_service_name" {
  description = "KubeAuth webhook service name"
  value       = kubernetes_service.kubeauth_webhook.metadata[0].name
}

output "cluster_role_name" {
  description = "KubeAuth cluster role name"
  value       = kubernetes_cluster_role.kubeauth_webhook.metadata[0].name
}
