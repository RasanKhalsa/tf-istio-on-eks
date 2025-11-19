variable "aws_region" {
  description = "AWS region"
  type        = string
  default     = "us-east-1"
}

variable "cluster_name" {
  description = "EKS cluster name"
  type        = string
}

variable "istio_version" {
  description = "Istio version to install"
  type        = string
  default     = "1.28.0"
}

variable "enable_istio_cni" {
  description = "Enable Istio CNI plugin"
  type        = bool
  default     = true
}

variable "enable_tracing" {
  description = "Enable distributed tracing"
  type        = bool
  default     = true
}
