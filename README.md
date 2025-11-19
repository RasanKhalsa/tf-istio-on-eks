# Istio Service Mesh on EKS 1.32

This repository contains Terraform code to deploy Istio service mesh on an existing EKS cluster and sample applications for testing.

## Prerequisites

- EKS Cluster 1.32 with managed node groups
- kubectl configured to access your cluster
- Terraform >= 1.0
- AWS CLI configured

## Installation Steps

### 1. Deploy Istio with Terraform

```bash
# Copy and edit variables
cp terraform.tfvars.example terraform.tfvars
# Edit terraform.tfvars with your cluster name and region

# Initialize Terraform
terraform init

# Review the plan
terraform plan

# Apply the configuration
terraform apply
```

This will install:
- Istio base (CRDs)
- Istiod (control plane)
- Istio Ingress Gateway
- Istio CNI (optional)
- Sample apps namespace with injection enabled

### 2. Verify Istio Installation

```bash
# Check Istio pods
kubectl get pods -n istio-system

# Verify Istio injection is enabled
kubectl get namespace sample-apps --show-labels

```

### 3. Deploy Sample Applications

```bash
# Deploy frontend application
kubectl apply -f sample-app-1.yaml

# Deploy backend application (v1 and v2)
kubectl apply -f sample-app-2.yaml


# Verify sidecar injection
kubectl get pods -n sample-apps
# You should see 2/2 containers per pod (app + envoy sidecar)
```

### 4. Apply Istio Configuration

```bash
# Apply Gateway, VirtualServices, and DestinationRules
kubectl apply -f istio-testing.yaml

# Verify configuration
kubectl get gateway,virtualservice,destinationrule -n sample-apps
```


### 5: Istio status (you need istioctl installed)

```bash
# Check Istio proxy status
istioctl proxy-status

# Analyze configuration
istioctl analyze -n sample-apps
```

## Monitoring with Kiali (Optional)

```bash
# Install Kiali dashboard
kubectl apply -f https://raw.githubusercontent.com/istio/istio/release-1.23/samples/addons/kiali.yaml

# Port forward to access dashboard
kubectl port-forward -n istio-system svc/kiali 20001:20001

# Open browser: http://localhost:20001
```

## Troubleshooting

```bash
# Check Istio configuration issues
istioctl analyze -A

# View sidecar injection status
kubectl get namespace -L istio-injection

```

## Cleanup

```bash
# Delete sample apps
kubectl delete -f istio-testing.yaml
kubectl delete -f sample-app-2.yaml
kubectl delete -f sample-app-1.yaml

# Destroy Istio with Terraform
terraform destroy
```

## What You've Gained

- **Zero-trust security**: All service-to-service communication is encrypted with mTLS
- **Traffic management**: Canary deployments without changing application code
- **Observability**: Automatic metrics, logs, and traces for all services
- **Resilience**: Circuit breaking and outlier detection protect your services
- **Policy enforcement**: Centralized authorization policies

## Next Steps

- Integrate with Prometheus and Grafana for metrics
- Set up Jaeger for distributed tracing
- Implement rate limiting with EnvoyFilter
- Configure egress gateway for external services
- Set up multi-cluster mesh
