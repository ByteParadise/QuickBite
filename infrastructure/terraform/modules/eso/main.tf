# Install ESO chart into the cluster via Helm
resource "helm_release" "external_secrets" {
  # Helm records this release as a Secret in your specified namespace
  name             = "external-secrets"
  # Host
  repository       = "https://charts.external-secrets.io"
  # Which package to install from the host
  chart            = "external-secrets"
  version          = var.chart_version
  # Namespace for this release to be installed
  namespace        = var.namespace
  create_namespace = true
  # Default 300s isn't enough for this chart's uninstall
  timeout          = 600 

  # ServiceAccount name for core controller
  set {
    name  = "serviceAccount.name"
    value = var.service_account
  }
}

# Create ClusterSecretStore object and configures it for AWS Secrets Manager
resource "kubectl_manifest" "cluster_secret_store" {
  yaml_body = yamlencode({
    apiVersion = "external-secrets.io/v1"
    kind       = "ClusterSecretStore"
    metadata   = { name = "cluster-secret-store" }
    spec = {
      provider = {
        aws = {
          service = "SecretsManager"
          region  = var.aws_region
        }
      }
    }
  })

  depends_on = [helm_release.external_secrets]
}

# Trust policy for core controller pod to assume
data "aws_iam_policy_document" "pod_identity_assume" {
  statement {
    actions = ["sts:AssumeRole", "sts:TagSession"]
    principals {
      type        = "Service"
      identifiers = ["pods.eks.amazonaws.com"]
    }
  }
}

# IAM role for core controller
resource "aws_iam_role" "eso" {
  name               = "quickbite-external-secrets-operator"
  assume_role_policy = data.aws_iam_policy_document.pod_identity_assume.json
}

# Permissions for core controller to access Secret Manager
data "aws_iam_policy_document" "eso_secrets_access" {
  statement {
    actions   = ["secretsmanager:GetSecretValue", "secretsmanager:DescribeSecret"]
    # Secrets registered in Secrets Manager
    resources = var.secret_arns
  }
}

# Associate the role and permissions
resource "aws_iam_role_policy" "eso_secrets_access" {
  role   = aws_iam_role.eso.id
  policy = data.aws_iam_policy_document.eso_secrets_access.json
}

# Any pod using var.service_account in var.namespace gets this role
resource "aws_eks_pod_identity_association" "eso" {
  cluster_name    = var.cluster_name
  namespace       = var.namespace
  service_account = var.service_account
  role_arn        = aws_iam_role.eso.arn
}
