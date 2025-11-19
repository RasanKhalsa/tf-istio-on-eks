output "istio_namespace" {
  description = "Istio system namespace"
  value       = kubernetes_namespace.istio_system.metadata[0].name
}

output "sample_apps_namespace" {
  description = "Sample applications namespace with Istio injection enabled"
  value       = kubernetes_namespace.sample_apps.metadata[0].name
}

output "istio_ingress_hostname" {
  description = "Istio Ingress Gateway LoadBalancer hostname"
  value       = try(kubernetes_service.istio_ingressgateway.status[0].load_balancer[0].ingress[0].hostname, "pending")
}
