# AWS OpenSearch Deployment Guide

This guide will help you deploy the AWS OpenSearch instance from your local machine.

## Prerequisites

1. **AWS Account**: You need an active AWS account with appropriate permissions
2. **AWS CLI**: Install and configure AWS CLI
3. **Terraform**: Ensure Terraform is installed (>= 1.5.0)
4. **AWS Credentials**: Configure AWS credentials on your local machine

## Step 1: Configure AWS Credentials

Your configuration uses AWS SSO with the profile `dev-us-east-1`. Follow these steps:

### AWS SSO Authentication (Your Setup)

Since you're using AWS SSO, you need to authenticate first:

```bash
# Login to AWS SSO
aws sso login --profile dev-us-east-1
```

This will:
1. Open your browser to the SSO login page (`https://xfabric.awsapps.com/start/`)
2. Authenticate you through your organization's SSO
3. Cache credentials locally for the session

**Note**: SSO sessions typically last 8-12 hours. You'll need to re-authenticate when the session expires.

### Verify SSO Authentication

After logging in, verify your access:

```bash
# Test with your profile
aws sts get-caller-identity --profile dev-us-east-1
```

You should see output like:
```json
{
    "UserId": "AIDA...",
    "Account": "127214159096",
    "Arn": "arn:aws:sts::127214159096:assumed-role/Developer/..."
}
```

### Alternative: Using Environment Variables

If you prefer not to use the profile, you can set environment variables:

```bash
export AWS_PROFILE=dev-us-east-1
export AWS_DEFAULT_REGION=us-east-1
```

Or authenticate and export temporary credentials:

```bash
# After SSO login, get temporary credentials
aws configure export-credentials --profile dev-us-east-1 --format env
# Then copy and export the variables shown
```

## Step 2: Verify AWS Access

Test your AWS credentials with your SSO profile:

```bash
aws sts get-caller-identity --profile dev-us-east-1
```

You should see output like:
```json
{
    "UserId": "AIDA...",
    "Account": "127214159096",
    "Arn": "arn:aws:sts::127214159096:assumed-role/Developer/..."
}
```

**Important**: If you get an error about expired credentials, run:
```bash
aws sso login --profile dev-us-east-1
```

## Step 3: Required AWS Permissions

Ensure your AWS user/role has the following permissions:

- `es:CreateDomain`
- `es:DescribeDomain`
- `es:UpdateDomain`
- `es:DeleteDomain`
- `es:ListDomainNames`
- `es:DescribeElasticsearchDomain` (for OpenSearch)
- `es:AddTags`
- `es:RemoveTags`
- `iam:PassRole` (if using service-linked roles)
- `kms:DescribeKey` (if using KMS encryption)
- `ec2:DescribeVpcs` (if using VPC configuration)
- `ec2:DescribeSubnets` (if using VPC configuration)
- `ec2:DescribeSecurityGroups` (if using VPC configuration)

You can attach the managed policy `AmazonOpenSearchServiceFullAccess` for full access.

## Step 4: Navigate to Terraform Directory

```bash
cd terraform/environments/staging
```

## Step 5: Authenticate with AWS SSO (If Not Already Done)

Before initializing Terraform, ensure you're authenticated:

```bash
# Login to AWS SSO
aws sso login --profile dev-us-east-1
```

This opens your browser for authentication. Wait for the "Successfully logged into Start URL" message.

## Step 6: Initialize Terraform

```bash
terraform init
```

This will download the AWS provider and initialize the backend. Terraform will automatically use the `dev-us-east-1` profile configured in `terraform.tfvars`.

## Step 7: Review the Configuration

The OpenSearch instance is already configured in `terraform.tfvars` with minimal settings:

- **Domain Name**: `rca-e2e-staging-opensearch`
- **Instance Type**: `t3.small.search` (minimal cost)
- **Instance Count**: 1
- **Storage**: 20GB gp3 EBS volume
- **Encryption**: Enabled (at rest and node-to-node)
- **HTTPS**: Enforced
- **Public Access**: Enabled (no VPC configuration)
- **Access Policy**: Open (allows all AWS principals)

## Step 8: Plan the Deployment

Review what Terraform will create:

```bash
terraform plan
```

**Note**: If you get an "ExpiredToken" or authentication error, re-authenticate:
```bash
aws sso login --profile dev-us-east-1
```

This will show you:
- The OpenSearch domain that will be created
- Estimated costs (OpenSearch charges per hour)
- All configuration details

**Note**: OpenSearch instances are billed hourly. A `t3.small.search` instance costs approximately $0.036/hour (~$26/month).

## Step 9: Deploy OpenSearch

Apply the Terraform configuration:

```bash
terraform apply
```

Terraform will prompt you to confirm. Type `yes` to proceed.

**Important**: 
- OpenSearch domain creation takes approximately **15-20 minutes**. Be patient!
- If your SSO session expires during deployment, you may need to re-authenticate:
  ```bash
  aws sso login --profile dev-us-east-1
  ```

## Step 10: Verify Deployment

After the deployment completes, you'll see outputs like:

```
module.opensearch[0].domain_endpoint = "search-rca-e2e-staging-opensearch-xxxxx.us-east-1.es.amazonaws.com"
module.opensearch[0].kibana_endpoint = "search-rca-e2e-staging-opensearch-xxxxx.us-east-1.es.amazonaws.com/_plugin/kibana/"
```

### Test the Connection

You can test the OpenSearch endpoint:

```bash
# Get the domain endpoint from Terraform outputs
OPENSEARCH_ENDPOINT=$(terraform output -raw opensearch_domain_endpoint)

# Test with curl
curl -X GET "https://${OPENSEARCH_ENDPOINT}"

# Check cluster health
curl -X GET "https://${OPENSEARCH_ENDPOINT}/_cluster/health?pretty"
```

Or access Kibana dashboard:
```bash
# Get Kibana URL
KIBANA_URL=$(terraform output -raw opensearch_kibana_endpoint)

# Open in browser (macOS)
open "https://${KIBANA_URL}"

# Or manually copy the URL from terraform output
terraform output opensearch_kibana_endpoint
```

## Step 11: Access OpenSearch

### Public Endpoint

The OpenSearch instance is publicly accessible via HTTPS. The endpoint will be in the format:
```
https://search-{domain-name}-{hash}.{region}.es.amazonaws.com
```

### Access Policy

The default access policy allows all AWS principals. For production, you should restrict this by:

1. Updating the `access_policies` in `opensearch_config` in `terraform.tfvars`
2. Or using fine-grained access control (advanced security)

## Troubleshooting

### Error: "ExpiredToken" or "Token has expired"

**Solution**: Your SSO session has expired. Re-authenticate:
```bash
aws sso login --profile dev-us-east-1
```

### Error: "User is not authorized to perform: es:CreateDomain"

**Solution**: Ensure your AWS SSO role (`Developer`) has the required permissions. Contact your AWS administrator to attach the `AmazonOpenSearchServiceFullAccess` policy to your role.

### Error: "InvalidParameterValueException: Instance type t3.small.search is not supported"

**Solution**: Some regions don't support all instance types. Try a different instance type like `t3.medium.search` or check AWS documentation for supported types in your region.

### Error: "ResourceConflictException: Domain already exists"

**Solution**: The domain name must be unique. Either:
- Delete the existing domain from AWS Console
- Change the domain name in `terraform.tfvars` (update `name_prefix` in `locals.tf`)

### Domain Creation Takes Too Long

**Normal**: OpenSearch domain creation takes 15-20 minutes. This is expected behavior.

### Cannot Access OpenSearch Endpoint

**Check**:
1. Domain status is "Active" (not "Processing")
2. Access policy allows your AWS account
3. HTTPS is enforced (use `https://` not `http://`)
4. No firewall blocking port 443

## Cost Management

### Estimated Monthly Cost

- **t3.small.search**: ~$26/month (1 instance)
- **EBS Storage (20GB gp3)**: ~$1.60/month
- **Data Transfer**: Varies based on usage

**Total**: Approximately **$27-30/month** for minimal setup

### Cost Optimization Tips

1. **Delete when not in use**: OpenSearch charges hourly, so delete the domain when not needed
2. **Use smaller instance types**: `t3.small.search` is the smallest available
3. **Monitor usage**: Use AWS Cost Explorer to track spending
4. **Set up billing alerts**: Configure CloudWatch alarms for cost monitoring

## Cleanup

To delete the OpenSearch instance:

```bash
# Option 1: Delete just OpenSearch
terraform destroy -target=module.opensearch[0]

# Option 2: Delete everything (be careful!)
terraform destroy
```

**Note**: If `deletion_protection` is enabled, you'll need to disable it first or set it to `false` in the configuration.

## Next Steps

1. **Configure Fine-Grained Access Control**: Enable advanced security for production use
2. **Set Up VPC**: Move to VPC for better security (requires VPC, subnets, security groups)
3. **Configure Index Templates**: Set up index templates for your use case
4. **Set Up Monitoring**: Configure CloudWatch alarms for domain health
5. **Backup Strategy**: Configure automated snapshots

## Additional Resources

- [AWS OpenSearch Service Documentation](https://docs.aws.amazon.com/opensearch-service/)
- [Terraform AWS OpenSearch Provider](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/opensearch_domain)
- [OpenSearch Pricing](https://aws.amazon.com/opensearch-service/pricing/)

