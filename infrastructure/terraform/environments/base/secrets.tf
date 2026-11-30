
# Craete an empty Secrets Manager entry. The value is manually set
# via `aws secretmanager put-secret-value`, so it never lands in Git
# or Terraform state.
resource "aws_secretsmanager_secret" "stripe_secret_key" {
  name = "quickbite/account-service/STRIPE_SECRET_KEY"
  # force delete when destory
  recovery_window_in_days = 0
}
