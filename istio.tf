# Create istio-system namespace
resource "kubernetes_namespace" "istio_system" {
  metadata {
    name = "istio-system"
    labels = {
      "istio-injection" = "disabled"
    }
  }
}

# Install Istio base (CRDs and cluster-wide resources)
resource "helm_release" "istio_base" {
  name       = "istio-base"
  repository = "https://istio-release.storage.googleapis.com/charts"
  chart      = "base"
  version    = var.istio_version
  namespace  = kubernetes_namespace.istio_system.metadata[0].name

  set {
    name  = "global.istioNamespace"
    value = kubernetes_namespace.istio_system.metadata[0].name
  }
}

# Install Istiod (control plane)
resource "helm_release" "istiod" {
  name       = "istiod"
  repository = "https://istio-release.storage.googleapis.com/charts"
  chart      = "istiod"
  version    = var.istio_version
  namespace  = kubernetes_namespace.istio_system.metadata[0].name

  depends_on = [helm_release.istio_base]

  set {
    name  = "global.istioNamespace"
    value = kubernetes_namespace.istio_system.metadata[0].name
  }

  set {
    name  = "meshConfig.accessLogFile"
    value = "/dev/stdout"
  }

  set {
    name  = "meshConfig.enableTracing"
    value = var.enable_tracing
  }

  # Enable automatic sidecar injection
  set {
    name  = "sidecarInjectorWebhook.enableNamespacesByDefault"
    value = "false"
  }

  # Resource limits for production
  set {
    name  = "pilot.resources.requests.cpu"
    value = "500m"
  }

  set {
    name  = "pilot.resources.requests.memory"
    value = "2048Mi"
  }

  set {
    name  = "pilot.autoscaleEnabled"
    value = "true"
  }

  set {
    name  = "pilot.autoscaleMin"
    value = "2"
  }

  set {
    name  = "pilot.autoscaleMax"
    value = "5"
  }
}

# Install Istio Ingress Gateway
# Using native Kubernetes resources instead of kubernetes_manifest

# Service Account
resource "kubernetes_service_account" "istio_ingressgateway" {
  metadata {
    name      = "istio-ingressgateway"
    namespace = kubernetes_namespace.istio_system.metadata[0].name
    labels = {
      app   = "istio-ingressgateway"
      istio = "ingressgateway"
    }
  }

  depends_on = [helm_release.istiod]
}

# RBAC Role
resource "kubernetes_role" "istio_ingressgateway" {
  metadata {
    name      = "istio-ingressgateway"
    namespace = kubernetes_namespace.istio_system.metadata[0].name
  }

  rule {
    api_groups = [""]
    resources  = ["secrets"]
    verbs      = ["get", "watch", "list"]
  }

  depends_on = [helm_release.istiod]
}

# RBAC Role Binding
resource "kubernetes_role_binding" "istio_ingressgateway" {
  metadata {
    name      = "istio-ingressgateway"
    namespace = kubernetes_namespace.istio_system.metadata[0].name
  }

  role_ref {
    api_group = "rbac.authorization.k8s.io"
    kind      = "Role"
    name      = kubernetes_role.istio_ingressgateway.metadata[0].name
  }

  subject {
    kind      = "ServiceAccount"
    name      = kubernetes_service_account.istio_ingressgateway.metadata[0].name
    namespace = kubernetes_namespace.istio_system.metadata[0].name
  }
}

# Service (LoadBalancer)
resource "kubernetes_service" "istio_ingressgateway" {
  metadata {
    name      = "istio-ingressgateway"
    namespace = kubernetes_namespace.istio_system.metadata[0].name
    labels = {
      app   = "istio-ingressgateway"
      istio = "ingressgateway"
    }
    annotations = {
      "service.beta.kubernetes.io/aws-load-balancer-type"   = "nlb"
      "service.beta.kubernetes.io/aws-load-balancer-scheme" = "internet-facing"
    }
  }

  spec {
    type = "LoadBalancer"

    selector = {
      app   = "istio-ingressgateway"
      istio = "ingressgateway"
    }

    port {
      name        = "status-port"
      port        = 15021
      target_port = 15021
      protocol    = "TCP"
    }

    port {
      name        = "http2"
      port        = 80
      target_port = 8080
      protocol    = "TCP"
    }

    port {
      name        = "https"
      port        = 443
      target_port = 8443
      protocol    = "TCP"
    }
  }

  depends_on = [helm_release.istiod]
}

# Deployment
resource "kubernetes_deployment" "istio_ingressgateway" {
  metadata {
    name      = "istio-ingressgateway"
    namespace = kubernetes_namespace.istio_system.metadata[0].name
    labels = {
      app   = "istio-ingressgateway"
      istio = "ingressgateway"
    }
  }

  spec {
    replicas = 2

    selector {
      match_labels = {
        app   = "istio-ingressgateway"
        istio = "ingressgateway"
      }
    }

    template {
      metadata {
        labels = {
          app                         = "istio-ingressgateway"
          istio                       = "ingressgateway"
          "sidecar.istio.io/inject"   = "false"
        }
        annotations = {
          "prometheus.io/port"   = "15020"
          "prometheus.io/scrape" = "true"
          "prometheus.io/path"   = "/stats/prometheus"
        }
      }

      spec {
        service_account_name = kubernetes_service_account.istio_ingressgateway.metadata[0].name

        container {
          name  = "istio-proxy"
          image = "docker.io/istio/proxyv2:${var.istio_version}"

          args = [
            "proxy",
            "router",
            "--domain",
            "$(POD_NAMESPACE).svc.cluster.local",
            "--proxyLogLevel=warning",
            "--proxyComponentLogLevel=misc:error",
            "--log_output_level=default:info"
          ]

          port {
            container_port = 15021
            protocol       = "TCP"
          }

          port {
            container_port = 8080
            protocol       = "TCP"
          }

          port {
            container_port = 8443
            protocol       = "TCP"
          }

          port {
            container_port = 15090
            protocol       = "TCP"
            name           = "http-envoy-prom"
          }

          env {
            name  = "JWT_POLICY"
            value = "third-party-jwt"
          }

          env {
            name  = "PILOT_CERT_PROVIDER"
            value = "istiod"
          }

          env {
            name  = "CA_ADDR"
            value = "istiod.istio-system.svc:15012"
          }

          env {
            name = "NODE_NAME"
            value_from {
              field_ref {
                field_path = "spec.nodeName"
              }
            }
          }

          env {
            name = "POD_NAME"
            value_from {
              field_ref {
                field_path = "metadata.name"
              }
            }
          }

          env {
            name = "POD_NAMESPACE"
            value_from {
              field_ref {
                field_path = "metadata.namespace"
              }
            }
          }

          env {
            name = "INSTANCE_IP"
            value_from {
              field_ref {
                field_path = "status.podIP"
              }
            }
          }

          env {
            name = "HOST_IP"
            value_from {
              field_ref {
                field_path = "status.hostIP"
              }
            }
          }

          env {
            name = "SERVICE_ACCOUNT"
            value_from {
              field_ref {
                field_path = "spec.serviceAccountName"
              }
            }
          }

          env {
            name  = "ISTIO_META_WORKLOAD_NAME"
            value = "istio-ingressgateway"
          }

          env {
            name  = "ISTIO_META_OWNER"
            value = "kubernetes://apis/apps/v1/namespaces/istio-system/deployments/istio-ingressgateway"
          }

          env {
            name  = "ISTIO_META_MESH_ID"
            value = "cluster.local"
          }

          env {
            name  = "TRUST_DOMAIN"
            value = "cluster.local"
          }

          env {
            name  = "ISTIO_META_UNPRIVILEGED_POD"
            value = "true"
          }

          env {
            name  = "ISTIO_META_CLUSTER_ID"
            value = "Kubernetes"
          }

          resources {
            requests = {
              cpu    = "100m"
              memory = "128Mi"
            }
            limits = {
              cpu    = "2000m"
              memory = "1024Mi"
            }
          }

          readiness_probe {
            http_get {
              path   = "/healthz/ready"
              port   = 15021
              scheme = "HTTP"
            }
            initial_delay_seconds = 1
            period_seconds        = 2
            timeout_seconds       = 1
            success_threshold     = 1
            failure_threshold     = 30
          }

          volume_mount {
            name       = "workload-socket"
            mount_path = "/var/run/secrets/workload-spiffe-uds"
          }

          volume_mount {
            name       = "credential-socket"
            mount_path = "/var/run/secrets/credential-uds"
          }

          volume_mount {
            name       = "workload-certs"
            mount_path = "/var/run/secrets/workload-spiffe-credentials"
          }

          volume_mount {
            name       = "istio-envoy"
            mount_path = "/etc/istio/proxy"
          }

          volume_mount {
            name       = "config-volume"
            mount_path = "/etc/istio/config"
          }

          volume_mount {
            name       = "istiod-ca-cert"
            mount_path = "/var/run/secrets/istio"
          }

          volume_mount {
            name       = "istio-token"
            mount_path = "/var/run/secrets/tokens"
            read_only  = true
          }

          volume_mount {
            name       = "istio-data"
            mount_path = "/var/lib/istio/data"
          }

          volume_mount {
            name       = "podinfo"
            mount_path = "/etc/istio/pod"
          }
        }

        volume {
          name = "workload-socket"
          empty_dir {}
        }

        volume {
          name = "credential-socket"
          empty_dir {}
        }

        volume {
          name = "workload-certs"
          empty_dir {}
        }

        volume {
          name = "istio-envoy"
          empty_dir {
            medium = "Memory"
          }
        }

        volume {
          name = "istiod-ca-cert"
          config_map {
            name = "istio-ca-root-cert"
          }
        }

        volume {
          name = "podinfo"
          downward_api {
            items {
              path = "labels"
              field_ref {
                field_path = "metadata.labels"
              }
            }
            items {
              path = "annotations"
              field_ref {
                field_path = "metadata.annotations"
              }
            }
          }
        }

        volume {
          name = "istio-data"
          empty_dir {}
        }

        volume {
          name = "istio-token"
          projected {
            sources {
              service_account_token {
                audience           = "istio-ca"
                expiration_seconds = 43200
                path               = "istio-token"
              }
            }
          }
        }

        volume {
          name = "config-volume"
          config_map {
            name     = "istio"
            optional = true
          }
        }
      }
    }
  }

  depends_on = [
    helm_release.istiod,
    kubernetes_service_account.istio_ingressgateway
  ]
}

# Optional: Install Istio CNI
resource "helm_release" "istio_cni" {
  count      = var.enable_istio_cni ? 1 : 0
  name       = "istio-cni"
  repository = "https://istio-release.storage.googleapis.com/charts"
  chart      = "cni"
  version    = var.istio_version
  namespace  = "kube-system"

  depends_on = [helm_release.istio_base]

  set {
    name  = "global.istioNamespace"
    value = kubernetes_namespace.istio_system.metadata[0].name
  }
}

# Create namespace for sample applications
resource "kubernetes_namespace" "sample_apps" {
  metadata {
    name = "sample-apps"
    labels = {
      "istio-injection" = "enabled"
    }
  }

  depends_on = [helm_release.istiod]
}
