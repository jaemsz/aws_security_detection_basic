# GuardDuty findings (works when GuardDuty is enabled separately)
resource "aws_cloudwatch_event_rule" "guardduty_findings" {
  name        = "guardduty-findings"
  description = "Capture GuardDuty findings"

  event_pattern = jsonencode({
    source      = ["aws.guardduty"]
    detail-type = ["GuardDuty Finding"]
  })
}

resource "aws_cloudwatch_event_target" "guardduty_sns" {
  rule      = aws_cloudwatch_event_rule.guardduty_findings.name
  target_id = "guardduty-to-sns"
  arn       = aws_sns_topic.security_alerts.arn
}

# Root login events
resource "aws_cloudwatch_event_rule" "root_login" {
  name        = "root-console-login"
  description = "Capture root account console logins"

  event_pattern = jsonencode({
    source      = ["aws.signin"]
    detail-type = ["AWS Console Sign In via CloudTrail"]
    detail = {
      userIdentity = {
        type = ["Root"]
      }
    }
  })
}

resource "aws_cloudwatch_event_target" "root_login_sns" {
  rule      = aws_cloudwatch_event_rule.root_login.name
  target_id = "root-login-to-sns"
  arn       = aws_sns_topic.security_alerts.arn
}

# Console sign-in failures
resource "aws_cloudwatch_event_rule" "signin_failure" {
  name        = "console-signin-failure"
  description = "Capture failed console sign-in attempts"

  event_pattern = jsonencode({
    source      = ["aws.signin"]
    detail-type = ["AWS Console Sign In via CloudTrail"]
    detail = {
      responseElements = {
        ConsoleLogin = ["Failure"]
      }
    }
  })
}

resource "aws_cloudwatch_event_target" "signin_failure_sns" {
  rule      = aws_cloudwatch_event_rule.signin_failure.name
  target_id = "signin-failure-to-sns"
  arn       = aws_sns_topic.security_alerts.arn
}
