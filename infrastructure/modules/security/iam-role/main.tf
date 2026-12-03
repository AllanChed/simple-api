# IAM Role
resource "aws_iam_role" "this" {
  name               = var.role_name
  assume_role_policy = var.assume_role_policy_json
  tags               = var.tags
}

# Policy inline customizada (opcional — pode ser omitida passando policy_json = null)
resource "aws_iam_policy" "inline" {
  count = var.policy_json != null ? 1 : 0

  name        = "${var.role_name}-policy"
  description = "Policy customizada para ${var.role_name}"
  policy      = var.policy_json
}

resource "aws_iam_role_policy_attachment" "inline" {
  count = var.policy_json != null ? 1 : 0

  role       = aws_iam_role.this.name
  policy_arn = aws_iam_policy.inline[0].arn
}

# Policies gerenciadas AWS (ex: AmazonECSTaskExecutionRolePolicy)
resource "aws_iam_role_policy_attachment" "managed" {
  for_each = toset(var.managed_policy_arns)

  role       = aws_iam_role.this.name
  policy_arn = each.value
}
