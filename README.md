# AWS Security Monitoring & Alerting

Terraform configuration that sets up foundational security monitoring for a single AWS account using CloudTrail, CloudWatch, EventBridge, SNS email alerting, and Athena for ad-hoc log querying.

## Architecture

```
CloudTrail --> CloudWatch Logs --> Metric Filters --> CloudWatch Alarms --> SNS --> Email
                                                                            ^
CloudTrail --> EventBridge Rules ------------------------------------------|

CloudTrail --> S3 Bucket --> Glue Catalog --> Athena
```

## What Gets Monitored

### CloudWatch Metric Filter Alarms
| Alert | Description |
|---|---|
| Unauthorized API Calls | `AccessDenied` or `UnauthorizedAccess` errors |
| Console Sign-In Without MFA | IAM user console logins without MFA |
| Root Account Usage | Any API call made by the root user |
| IAM Policy Changes | Create/delete/attach/detach policies |
| CloudTrail Config Changes | StopLogging, DeleteTrail, UpdateTrail, etc. |
| Security Group Changes | Ingress/egress rule or group modifications |
| NACL Changes | Network ACL create/delete/replace operations |
| S3 Bucket Policy Changes | Bucket policy, ACL, CORS, lifecycle modifications |

### EventBridge Rules
| Rule | Description |
|---|---|
| GuardDuty Findings | Forwards GuardDuty findings (when GuardDuty is enabled) |
| Root Console Login | Real-time alert on root account console sign-in |
| Console Sign-In Failures | Failed console login attempts |

## Prerequisites

- [Terraform](https://developer.hashicorp.com/terraform/install) >= 1.0
- AWS credentials configured (`aws configure`, environment variables, or IAM role)
- An email address to receive alert notifications

## Usage

### 1. Initialize

```bash
terraform init
```

### 2. Create a `terraform.tfvars` file

```hcl
alert_email      = "your-email@example.com"
# Optional overrides:
# aws_region       = "us-east-1"
# trail_name       = "security-monitoring-trail"
# s3_bucket_prefix = "cloudtrail-logs"
```

### 3. Review the plan

```bash
terraform plan
```

### 4. Deploy

```bash
terraform apply
```

After applying, check your email and **confirm the SNS subscription** — you won't receive alerts until the subscription is confirmed.

### 5. Destroy (when no longer needed)

```bash
terraform destroy
```

> **Note:** The S3 buckets (`cloudtrail` and `athena_results`) have `prevent_destroy = true` and will **not** be deleted by `terraform destroy`. To remove them manually, first run `terraform state rm aws_s3_bucket.cloudtrail aws_s3_bucket.athena_results`, then empty and delete the buckets via the AWS CLI or console.

## Querying CloudTrail Logs with Athena

The Athena table name is derived directly from the S3 bucket name: hyphens are replaced with underscores and the Glue database name (`cloudtrail_logs`) is prepended. For example, if the S3 bucket is `cloudtrail-logs-123456789012`, the Athena table is `cloudtrail_logs.cloudtrail_logs_123456789012`.

After deploying, create the Athena table manually using the DDL below.

### Create the Athena table

Run the following CLI command to create the CloudTrail table with a full schema:

```bash
TABLE=$(terraform output -raw athena_table_name)   # e.g. cloudtrail_logs.cloudtrail_logs_123456789012
TABLE_NAME=${TABLE#*.}                              # strip the database prefix
DB_NAME=${TABLE%.*}
S3_BUCKET=$(terraform output -raw s3_bucket_name)

aws athena start-query-execution \
  --query-string "CREATE EXTERNAL TABLE ${TABLE_NAME} (
    eventVersion STRING,
    userIdentity STRUCT<
        type: STRING,
        principalId: STRING,
        arn: STRING,
        accountId: STRING,
        invokedBy: STRING,
        accessKeyId: STRING,
        userName: STRING,
        sessionContext: STRUCT<
            attributes: STRUCT<
                mfaAuthenticated: STRING,
                creationDate: STRING>,
            sessionIssuer: STRUCT<
                type: STRING,
                principalId: STRING,
                arn: STRING,
                accountId: STRING,
                username: STRING>,
            ec2RoleDelivery: STRING,
            webIdFederationData: STRUCT<
               federatedProvider: STRING,
               attributes: MAP<STRING,STRING>>>>,
    eventTime STRING,
    eventSource STRING,
    eventName STRING,
    awsRegion STRING,
    sourceIpAddress STRING,
    userAgent STRING,
    errorCode STRING,
    errorMessage STRING,
    requestParameters STRING,
    responseElements STRING,
    additionalEventData STRING,
    requestId STRING,
    eventId STRING,
    resources ARRAY<STRUCT<
        arn: STRING,
        accountId: STRING,
        type: STRING>>,
    eventType STRING,
    apiVersion STRING,
    readOnly STRING,
    recipientAccountId STRING,
    serviceEventDetails STRING,
    sharedEventID STRING,
    vpcEndpointId STRING,
    tlsDetails STRUCT<
        tlsVersion: STRING,
        cipherSuite: STRING,
        clientProvidedHostHeader: STRING>
)
PARTITIONED BY (region STRING, year STRING, month STRING, day STRING)
ROW FORMAT SERDE 'org.apache.hive.hcatalog.data.JsonSerDe'
STORED AS INPUTFORMAT 'com.amazon.emr.cloudtrail.CloudTrailInputFormat'
OUTPUTFORMAT 'org.apache.hadoop.hive.ql.io.HiveIgnoreKeyTextOutputFormat'
LOCATION 's3://${S3_BUCKET}/AWSLogs/$(aws sts get-caller-identity --query Account --output text)/CloudTrail/'
TBLPROPERTIES (
  'classification' = 'cloudtrail',
  'projection.enabled' = 'true',
  'projection.region.type' = 'enum',
  'projection.region.values' = 'us-east-1,us-east-2,us-west-1,us-west-2,eu-west-1,eu-central-1,ap-southeast-1',
  'projection.year.type' = 'integer',
  'projection.year.range' = '2020,2030',
  'projection.year.digits' = '4',
  'projection.month.type' = 'integer',
  'projection.month.range' = '1,12',
  'projection.month.digits' = '2',
  'projection.day.type' = 'integer',
  'projection.day.range' = '1,31',
  'projection.day.digits' = '2',
  'storage.location.template' = 's3://${S3_BUCKET}/AWSLogs/123456789012/CloudTrail/${region}/${year}/${month}/${day}'
);" \
  --query-execution-context Database=${DB_NAME} \
  --work-group "$(terraform output -raw athena_workgroup_name)" \
  --result-configuration OutputLocation=s3://athena-results-$(aws sts get-caller-identity --query Account --output text)/query-results/
```

Check the query status:

```bash
aws athena get-query-execution --query-execution-id <QueryExecutionId from above>
```

### Query with Athena

Use the `cloudtrail-analysis` workgroup in the Athena console, or query via CLI:

```bash
TABLE=$(terraform output -raw athena_table_name)

aws athena start-query-execution \
  --query-string "SELECT * FROM ${TABLE} LIMIT 10;" \
  --work-group cloudtrail-analysis
```

### Example Queries

> In all queries below, replace `<table>` with `$(terraform output -raw athena_table_name)`.

**Recent root account activity:**
```sql
SELECT eventtime, eventname, sourceipaddress, useragent
FROM <table>
WHERE useridentity.type = 'Root'
ORDER BY eventtime DESC
LIMIT 50;
```

**Failed console logins in the last 24 hours:**
```sql
SELECT eventtime, useridentity.principalid, sourceipaddress, errormessage
FROM <table>
WHERE eventname = 'ConsoleLogin'
  AND responseelements LIKE '%Failure%'
  AND eventtime > date_format(current_timestamp - interval '1' day, '%Y-%m-%dT%H:%i:%sZ')
ORDER BY eventtime DESC;
```

**IAM policy changes:**
```sql
SELECT eventtime, eventname, useridentity.arn, requestparameters
FROM <table>
WHERE eventname IN ('CreatePolicy', 'DeletePolicy', 'AttachRolePolicy',
                     'DetachRolePolicy', 'PutRolePolicy', 'DeleteRolePolicy')
ORDER BY eventtime DESC
LIMIT 100;
```

**Security group modifications:**
```sql
SELECT eventtime, eventname, useridentity.arn, requestparameters, sourceipaddress
FROM <table>
WHERE eventname IN ('AuthorizeSecurityGroupIngress', 'AuthorizeSecurityGroupEgress',
                     'RevokeSecurityGroupIngress', 'RevokeSecurityGroupEgress',
                     'CreateSecurityGroup', 'DeleteSecurityGroup')
ORDER BY eventtime DESC;
```

**Access denied errors by user:**
```sql
SELECT useridentity.arn, COUNT(*) as denied_count
FROM <table>
WHERE errorcode IN ('AccessDenied', 'UnauthorizedAccess')
GROUP BY useridentity.arn
ORDER BY denied_count DESC
LIMIT 20;
```

## Variables

| Name | Description | Default |
|---|---|---|
| `alert_email` | Email for SNS notifications | *(required)* |
| `aws_region` | AWS region | `us-east-1` |
| `trail_name` | CloudTrail trail name | `security-monitoring-trail` |
| `s3_bucket_prefix` | Prefix for CloudTrail S3 bucket | `cloudtrail-logs` |

## Outputs

| Name | Description |
|---|---|
| `sns_topic_arn` | ARN of the security alerts SNS topic |
| `cloudtrail_arn` | ARN of the CloudTrail trail |
| `s3_bucket_name` | Name of the CloudTrail S3 bucket |
| `cloudwatch_log_group_name` | CloudWatch log group for CloudTrail |
| `glue_database_name` | Glue catalog database for CloudTrail logs |
| `athena_workgroup_name` | Athena workgroup for querying CloudTrail |
| `athena_table_name` | Fully-qualified Athena table name (`database.table`), derived from the S3 bucket name (hyphens → underscores) |
