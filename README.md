# 🟧 AWS **VPC Endpoint** Terraform Module

> **Provisions an AWS PrivateLink VPC endpoint — Interface (ENI-backed), Gateway (S3/DynamoDB), or Gateway Load Balancer — together with its subnet, security-group and route-table associations and an optional least-privilege access policy, so traffic to AWS services stays on the AWS backbone instead of the public internet.** Built for the AWS provider **v6.x**.

[![Terraform](https://img.shields.io/badge/Terraform-%3E%3D1.12-7B42BC)](https://www.terraform.io)
[![aws](https://img.shields.io/badge/aws-6.x-FF9900)](https://registry.terraform.io/providers/hashicorp/aws/latest)
[![module](https://img.shields.io/badge/module-v1.0.0-1F6FEB)](#)
[![type](https://img.shields.io/badge/type-composite-8957E5)](#)
[![resources](https://img.shields.io/badge/resources-5-2E7D32)](#)

---

## 🧩 Overview

- 🔒 **One endpoint, fully wired.** Creates `aws_vpc_endpoint` plus everything that is meaningless without it: its `aws_vpc_endpoint_subnet_association`, `aws_vpc_endpoint_security_group_association`, `aws_vpc_endpoint_route_table_association`, and an optional `aws_vpc_endpoint_policy`.
- 🧭 **All three endpoint types, one schema.** `vpc_endpoint_type` selects **Interface** (PrivateLink ENIs for most AWS / partner services), **Gateway** (route-table-backed, S3 & DynamoDB only, free of charge), or **GatewayLoadBalancer** (forwards to inline security appliances). Cross-field validations gate which inputs apply per type.
- 🌐 **Traffic never leaves the AWS network.** A VPC endpoint keeps service calls on PrivateLink / the AWS backbone — no internet gateway, NAT, or public IP in the data path. That is the entire point for an FI handling PII.
- 🧱 **Separate association resources, keyed `for_each`.** Subnets, security groups and route tables arrive as maps keyed by stable caller labels; the module never sets the conflicting inline `subnet_ids` / `route_table_ids` / `security_group_ids` arguments on the endpoint, so re-pointing one association never churns the others.
- 📛 **Private DNS on by default.** Interface endpoints default `private_dns_enabled = true` so callers resolve the service's public name to the private endpoint with **no client reconfiguration**.
- 🛡️ **Least-privilege policy expected.** `policy` is rendered as a standalone resource; leaving it null keeps the AWS full-access default — for PII-bearing paths supply a scoped resource policy (the documented opt-out is supplying a broad one).
- 🏷️ **Tags on the endpoint.** `var.tags` flows to the endpoint and merges with provider `default_tags`; the merged set is surfaced as `tags_all`. (The association and policy sub-resources are not taggable in the AWS API.)
- 🗺️ **Regional, VPC-scoped.** No `region` variable — the endpoint is created in the same Region/VPC as the `vpc_id` / `subnet_ids` / `route_table_ids` you wire in.

> 💡 **Why it matters:** For a regulated FI, the difference between an unencrypted hop across the public internet and a private PrivateLink path to S3 is the difference between an audit finding and a clean control. VPC endpoints make "no PII traffic on the internet" an enforceable network fact, not a hope.

---

## ❤️ Support this project

If these Terraform modules have been helpful to you or your organization, I'd appreciate your support in any of the following ways:

- ⭐ **Star this repository** to help others discover this Terraform module.
- 🤝 **Connect with me on LinkedIn:** [linkedin.com/in/microsoftexpert](https://www.linkedin.com/in/microsoftexpert)
- ☕ **Buy me a coffee:** [buymeacoffee.com/microsoftexpert](https://buymeacoffee.com/microsoftexpert)

Whether it's a star, a professional connection, or a coffee, every gesture helps keep these modules actively maintained and continually improving. Thank you for being part of the community!

---

## 🗺️ Where this fits in the family

`terraform-aws-vpc-endpoint` sits in the **networking** layer. It consumes `vpc_id`, `subnet_ids` and `route_table_ids` from `terraform-aws-vpc` and (for Interface endpoints) `security_group_ids` from `terraform-aws-security-group`, then provides a private path to AWS services such as those fronted by `terraform-aws-s3-bucket` and `terraform-aws-dynamodb`, or any partner/self-hosted PrivateLink service.

```mermaid
flowchart LR
 vpc["terraform-aws-vpc<br/>vpc_id + subnet_ids + route_table_ids"]
 sg["terraform-aws-security-group<br/>(Interface 443 ingress)"]
 vpce["terraform-aws-vpc-endpoint<br/>(PrivateLink: Interface / Gateway / GWLB)"]
 s3["terraform-aws-s3-bucket"]
 ddb["terraform-aws-dynamodb"]
 svc["AWS service / partner PrivateLink<br/>(service_name)"]

 vpc -->|"vpc_id / subnet_ids / route_table_ids"| vpce
 sg -->|"security_group_ids"| vpce
 vpce -.->|"Gateway: private route to"| s3
 vpce -.->|"Gateway: private route to"| ddb
 vpce -.->|"Interface: private DNS to"| svc

 style vpce fill:#FF9900,color:#fff,stroke:#cc7a00,stroke-width:2px
```

---

## 🧬 What this module builds

```mermaid
flowchart TD
 subgraph mod["terraform-aws-vpc-endpoint"]
 ep["aws_vpc_endpoint.this<br/>(keystone)<br/>vpc_id + service_name + type + Name tag"]
 sub["aws_vpc_endpoint_subnet_association.this<br/>for_each subnet_ids (Interface / GWLB)"]
 sga["aws_vpc_endpoint_security_group_association.this<br/>for_each security_group_ids (Interface)"]
 rta["aws_vpc_endpoint_route_table_association.this<br/>for_each route_table_ids (Gateway)"]
 pol["aws_vpc_endpoint_policy.this<br/>for_each (0..1) policy"]
 end

 ep --> sub
 ep --> sga
 ep --> rta
 ep --> pol

 style ep fill:#FF9900,color:#fff,stroke:#cc7a00,stroke-width:2px
```

| Resource | Count | Created when |
|---|---|---|
| `aws_vpc_endpoint.this` | 1 | always (keystone) |
| `aws_vpc_endpoint_subnet_association.this` | 0..N | one per `subnet_ids` entry (Interface / GWLB) |
| `aws_vpc_endpoint_security_group_association.this` | 0..N | one per `security_group_ids` entry (Interface) |
| `aws_vpc_endpoint_route_table_association.this` | 0..N | one per `route_table_ids` entry (Gateway) |
| `aws_vpc_endpoint_policy.this` | 0..1 | when `policy` is supplied (Interface / Gateway) |

> ℹ️ The module deliberately uses the **standalone** association resources, never the inline `subnet_ids` / `route_table_ids` / `security_group_ids` arguments on `aws_vpc_endpoint`. Mixing the two forms makes the provider fight over ownership of the same associations.

---

## ✅ Provider / Versions

| Requirement | Version |
|---|---|
| Terraform | `>= 1.12.0` |
| `hashicorp/aws` | `>= 6.0, < 7.0` |

The module declares only a `required_providers` block (`providers.tf`) and inherits the configured provider. There is **no `provider {}` block** and **no credential variable** — credentials resolve through the standard AWS chain at the root/pipeline level (env vars → SSO/shared credentials → `assume_role` → instance profile / IRSA → OIDC web identity).

---

## 🔑 Required IAM Permissions

Least-privilege actions the **Terraform execution identity** needs to manage this module.

| Action | Required for | Notes |
|---|---|---|
| `ec2:CreateVpcEndpoint` | Endpoint creation | Core create of `aws_vpc_endpoint`; creates ENIs for Interface endpoints |
| `ec2:DeleteVpcEndpoints` | Endpoint destroy | Frees the Interface ENIs as it deletes |
| `ec2:ModifyVpcEndpoint` | Updates & associations | Subnet / SG / route-table / policy / private-DNS changes |
| `ec2:DescribeVpcEndpoints` | Read / refresh | Plan & state refresh |
| `ec2:DescribeVpcEndpointServices` | Resolve `service_name` | Validates the target service is offered in the Region |
| `ec2:DescribePrefixLists` | Gateway endpoints | Reads the service's managed prefix list (`prefix_list_id` output) |
| `ec2:CreateNetworkInterface`, `ec2:DeleteNetworkInterface`, `ec2:DescribeNetworkInterfaces` | Interface endpoint ENIs | One ENI per associated subnet |
| `ec2:CreateTags`, `ec2:DeleteTags` | Tagging | On `aws_vpc_endpoint` only; scope with `ec2:CreateAction = CreateVpcEndpoint` |
| `route53:AssociateVPCWithHostedZone` | Private DNS (Interface) | Only when `private_dns_enabled = true`; AWS manages the private hosted zone |

> ⚠️ **No `iam:PassRole`, no service-linked role.** VPC endpoints require neither. The endpoint policy (`policy`) is a *resource* policy attached to the endpoint — it grants nothing to the execution identity and needs no extra IAM action beyond `ec2:ModifyVpcEndpoint`.

> 🔒 Scope these actions with a condition on `ec2:Vpc` (the target VPC ARN) so the execution identity can only manage endpoints inside the VPCs it owns.

---

## 📋 AWS Prerequisites

- **No service-linked role** is required for VPC endpoints.
- **No account opt-in** is required for AWS-owned services. For a **partner / self-hosted PrivateLink** service, the endpoint may enter `pendingAcceptance` until the service owner (or `auto_accept` for same-account services) accepts the connection — watch the `state` output.
- **VPC + subnets / route tables must exist** (`terraform-aws-vpc`). The endpoint is **regional and VPC-scoped** — it must be created in the same Region as the VPC, subnets, route tables and security groups it wires into, and the target `service_name` must be offered in that Region.
- **Private DNS requires `enable_dns_support` + `enable_dns_hostnames`** on the VPC (both set by `terraform-aws-vpc`). Without them, `private_dns_enabled = true` will fail for an Interface endpoint.
- **Security groups (Interface)** wire from `terraform-aws-security-group` and should allow inbound **443** from the consuming subnets. If `security_group_ids` is empty, AWS associates the VPC **default** security group — supply an explicit, least-privilege group instead.
- **Service shape:** Gateway endpoints exist **only** for **S3 and DynamoDB**; everything else is an Interface (or, for inline-appliance forwarding, GatewayLoadBalancer) endpoint.
- **Region.** Do **not** set a `region` variable; the caller's provider configuration selects the Region. There is **no `us-east-1` global-resource constraint** for VPC endpoints — they are not a CloudFront/WAF/ACM-class global resource.
- **Quotas** (per [Amazon VPC quotas](https://docs.aws.amazon.com/vpc/latest/userguide/amazon-vpc-limits.html), all adjustable via Service Quotas):
 - **Gateway VPC endpoints per VPC: 20.**
 - **Interface and Gateway Load Balancer endpoints per VPC: 50.**
 - **VPC endpoints per VPC (all types): 255.**
 - Interface endpoints also consume **ENIs per Region** and per-AZ IP capacity in each associated subnet.

---

## 📁 Module Structure

```
terraform-aws-vpc-endpoint/
├── providers.tf # required_providers (aws >= 6.0, < 7.0); no provider block; region/wiring notes
├── variables.tf # name → vpc_id → service_name → vpc_endpoint_type → config → policy → associations → tags → timeouts
├── main.tf # aws_vpc_endpoint.this + subnet/SG/route-table associations (for_each) + policy (for_each)
├── outputs.tf # id + arn + vpc_endpoint_id + dns_entry/dns_names + prefix_list_id + association maps + tags_all
├── README.md # this file
└── SCOPE.md # in/out-of-scope, IAM permissions, prerequisites, gotchas, secure defaults
```

---

## ⚙️ Quick Start

Smallest working call — an **Interface** endpoint to Secrets Manager, wired from `terraform-aws-vpc` and `terraform-aws-security-group`:

```hcl
module "secretsmanager_endpoint" {
  source = "git::https://github.com/microsoftexpert/terraform-aws-vpc-endpoint?ref=v1.0.0"

  name              = "casey-secretsmanager"
  vpc_id            = module.vpc.vpc_id
  service_name      = "com.amazonaws.us-east-1.secretsmanager"
  vpc_endpoint_type = "Interface"
  # private_dns_enabled defaults to true

  subnet_ids = {
    app-a = module.vpc.private_subnet_ids["a"]
    app-b = module.vpc.private_subnet_ids["b"]
  }

  security_group_ids = {
    https = module.endpoint_sg.id # allow 443 inbound from the app subnets
  }

  tags = {
    Environment = "prod"
    DataClass   = "internal"
  }
}
```

---

## 🔌 Cross-Module Contract

### Consumes

| Input | Type | Source module |
|---|---|---|
| `vpc_id` | `string` (VPC id) | `terraform-aws-vpc` |
| `subnet_ids` | `map(string)` (private subnet ids, caller-labeled) | `terraform-aws-vpc` |
| `route_table_ids` | `map(string)` (route table ids, caller-labeled) | `terraform-aws-vpc` |
| `security_group_ids` | `map(string)` (SG ids, caller-labeled) | `terraform-aws-security-group` |
| `service_name` | `string` (e.g. `com.amazonaws.<region>.s3`) | AWS service / PrivateLink provider |
| `policy` | `string` (JSON) | inline `jsonencode(...)` or `aws_iam_policy_document` |

### Emits

| Output | Description | Consumed by |
|---|---|---|
| `id` / `vpc_endpoint_id` | Endpoint id (`vpce-…`) | apps needing private connectivity; references / audit |
| `arn` | Endpoint ARN `arn:aws:ec2:<region>:<account>:vpc-endpoint/<id>` — the cross-resource reference type | IAM / SCP policy resource references |
| `vpc_id` | The VPC the endpoint belongs to | inventory / audit |
| `service_name` | Service the endpoint connects to | audit |
| `vpc_endpoint_type` | `Interface` / `Gateway` / `GatewayLoadBalancer` | wiring logic / audit |
| `state` | Endpoint state (`available` / `pendingAcceptance`) | acceptance checks on partner PrivateLink |
| `owner_id` | AWS account id that owns the endpoint | audit |
| `requester_managed` | Whether the endpoint is service-managed | audit |
| `dns_entry` | Interface private DNS entries `[{ dns_name, hosted_zone_id }]` | service clients (when private DNS off) |
| `dns_names` | Convenience list of just the private DNS names | service clients / Route 53 alias targets |
| `network_interface_ids` | Interface ENI ids (one per subnet) | troubleshooting / destroy-ordering |
| `prefix_list_id` | Gateway managed prefix-list id | SG egress rules / route design |
| `cidr_blocks` | Gateway service CIDR blocks | SG / routing design |
| `subnet_association_ids` | Map label → subnet association id | audit / drift inspection |
| `security_group_association_ids` | Map label → SG association id | audit / drift inspection |
| `route_table_association_ids` | Map label → route-table association id | audit / drift inspection |
| `policy_id` | Endpoint policy resource id, or `null` (AWS default policy in effect) | governance / audit |
| `tags_all` | All tags incl. provider `default_tags` (resource tags win) | governance / audit |

---

## 📚 Example Library

<details>
<summary><strong>1 · Minimal — Gateway endpoint to S3 (free, route-table-backed)</strong></summary>

```hcl
module "s3_endpoint" {
  source = "git::https://github.com/microsoftexpert/terraform-aws-vpc-endpoint?ref=v1.0.0"

  name              = "casey-s3-gw"
  vpc_id            = module.vpc.vpc_id
  service_name      = "com.amazonaws.us-east-1.s3"
  vpc_endpoint_type = "Gateway"

  # Gateway endpoints use route tables, not subnets / security groups.
  route_table_ids = {
    private = module.vpc.private_route_table_id
  }
}
```
</details>

<details>
<summary><strong>2 · Interface endpoint with explicit security group + private DNS</strong></summary>

```hcl
module "ecr_api_endpoint" {
  source = "git::https://github.com/microsoftexpert/terraform-aws-vpc-endpoint?ref=v1.0.0"

  name              = "casey-ecr-api"
  vpc_id            = module.vpc.vpc_id
  service_name      = "com.amazonaws.us-east-1.ecr.api"
  vpc_endpoint_type = "Interface"
  # private_dns_enabled = true (default) — pods/EC2 resolve the public ECR name to the endpoint

  subnet_ids = {
    app-a = module.vpc.private_subnet_ids["a"]
    app-b = module.vpc.private_subnet_ids["b"]
  }

  security_group_ids = {
    https = module.endpoint_sg.id
  }
}
```
</details>

<details>
<summary><strong>3 · Tags (merge with provider <code>default_tags</code>)</strong></summary>

```hcl
# Caller's provider block owns default_tags; the module never sets it.
provider "aws" {
  default_tags { tags = { Owner = "platform", ManagedBy = "terraform" } }
}

module "tagged_endpoint" {
  source = "git::https://github.com/microsoftexpert/terraform-aws-vpc-endpoint?ref=v1.0.0"

  name              = "casey-tagged" # applied as the Name tag; wins over any Name key in var.tags
  vpc_id            = module.vpc.vpc_id
  service_name      = "com.amazonaws.us-east-1.kms"
  vpc_endpoint_type = "Interface"

  subnet_ids         = { a = module.vpc.private_subnet_ids["a"] }
  security_group_ids = { https = module.endpoint_sg.id }

  tags = {
    Environment = "prod" # resource tag — wins over default_tags on key conflict
    DataClass   = "confidential"
  }
}

# module.tagged_endpoint.tags_all == { Owner, ManagedBy, Environment, DataClass, Name = "casey-tagged" }
```
</details>

<details>
<summary><strong>4 · Least-privilege access policy on a Gateway S3 endpoint (secure pattern)</strong></summary>

```hcl
module "s3_endpoint_scoped" {
  source = "git::https://github.com/microsoftexpert/terraform-aws-vpc-endpoint?ref=v1.0.0"

  name              = "casey-s3-scoped"
  vpc_id            = module.vpc.vpc_id
  service_name      = "com.amazonaws.us-east-1.s3"
  vpc_endpoint_type = "Gateway"
  route_table_ids   = { private = module.vpc.private_route_table_id }

  # Restrict the endpoint to a single bucket — not the AWS full-access default.
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Sid       = "AllowAppBucketOnly"
      Effect    = "Allow"
      Principal = "*"
      Action    = ["s3:GetObject", "s3:PutObject"]
      Resource  = ["${module.app_bucket.arn}/*"]
    }]
  })
}
```
</details>

<details>
<summary><strong>5 · Policy built from <code>aws_iam_policy_document</code></strong></summary>

```hcl
data "aws_iam_policy_document" "ddb_endpoint" {
  statement {
    sid       = "AppTableOnly"
    effect    = "Allow"
    actions   = ["dynamodb:GetItem", "dynamodb:PutItem", "dynamodb:Query"]
    resources = [module.app_table.arn]
    principals {
      type        = "AWS"
      identifiers = ["*"]
    }
  }
}

module "dynamodb_endpoint" {
  source = "git::https://github.com/microsoftexpert/terraform-aws-vpc-endpoint?ref=v1.0.0"

  name              = "casey-ddb-gw"
  vpc_id            = module.vpc.vpc_id
  service_name      = "com.amazonaws.us-east-1.dynamodb"
  vpc_endpoint_type = "Gateway"
  route_table_ids   = { private = module.vpc.private_route_table_id }
  policy            = data.aws_iam_policy_document.ddb_endpoint.json
}
```
</details>

<details>
<summary><strong>6 · Multiple route tables on one Gateway endpoint</strong></summary>

```hcl
module "s3_endpoint_multi_rt" {
  source = "git::https://github.com/microsoftexpert/terraform-aws-vpc-endpoint?ref=v1.0.0"

  name              = "casey-s3-allrt"
  vpc_id            = module.vpc.vpc_id
  service_name      = "com.amazonaws.us-east-1.s3"
  vpc_endpoint_type = "Gateway"

  # Stable caller labels — re-pointing one route table never churns the others.
  route_table_ids = {
    private-a = module.vpc.private_route_table_ids["a"]
    private-b = module.vpc.private_route_table_ids["b"]
    data      = module.vpc.database_route_table_id
  }
}
```
</details>

<details>
<summary><strong>7 · Pinned subnet IP addresses (<code>subnet_configuration</code>)</strong></summary>

```hcl
module "interface_pinned_ip" {
  source = "git::https://github.com/microsoftexpert/terraform-aws-vpc-endpoint?ref=v1.0.0"

  name              = "casey-sts-pinned"
  vpc_id            = module.vpc.vpc_id
  service_name      = "com.amazonaws.us-east-1.sts"
  vpc_endpoint_type = "Interface"

  subnet_ids         = { a = module.vpc.private_subnet_ids["a"] }
  security_group_ids = { https = module.endpoint_sg.id }

  # Pin a stable IPv4 on the endpoint's ENI (subnet_id must also appear in subnet_ids).
  subnet_configuration = {
    a = { subnet_id = module.vpc.private_subnet_ids["a"], ipv4 = "10.0.1.10" }
  }
}
```
</details>

<details>
<summary><strong>8 · DNS options — dual-stack records</strong></summary>

```hcl
module "interface_dualstack" {
  source = "git::https://github.com/microsoftexpert/terraform-aws-vpc-endpoint?ref=v1.0.0"

  name              = "casey-logs-dualstack"
  vpc_id            = module.vpc.vpc_id
  service_name      = "com.amazonaws.us-east-1.logs"
  vpc_endpoint_type = "Interface"
  ip_address_type   = "dualstack"

  dns_options = {
    dns_record_ip_type = "dualstack"
  }

  subnet_ids         = { a = module.vpc.private_subnet_ids["a"] }
  security_group_ids = { https = module.endpoint_sg.id }
}
```
</details>

<details>
<summary><strong>9 · <code>private_dns_only_for_inbound_resolver_endpoint</code> (hybrid DNS split)</strong></summary>

```hcl
# Route only on-premises (inbound resolver) traffic to this Interface endpoint while
# VPC traffic uses a Gateway endpoint for the same service. Requires private DNS on
# AND a pre-existing gateway endpoint for the service.
module "s3_interface_for_onprem" {
  source = "git::https://github.com/microsoftexpert/terraform-aws-vpc-endpoint?ref=v1.0.0"

  name                = "casey-s3-onprem"
  vpc_id              = module.vpc.vpc_id
  service_name        = "com.amazonaws.us-east-1.s3"
  vpc_endpoint_type   = "Interface"
  private_dns_enabled = true

  dns_options = {
    private_dns_only_for_inbound_resolver_endpoint = true
  }

  subnet_ids         = { a = module.vpc.private_subnet_ids["a"] }
  security_group_ids = { https = module.endpoint_sg.id }
}
```
</details>

<details>
<summary><strong>10 · Partner / self-hosted PrivateLink service with <code>auto_accept</code></strong></summary>

```hcl
module "partner_endpoint" {
  source = "git::https://github.com/microsoftexpert/terraform-aws-vpc-endpoint?ref=v1.0.0"

  name              = "casey-vendor-api"
  vpc_id            = module.vpc.vpc_id
  service_name      = "com.amazonaws.vpce.us-east-1.vpce-svc-0123456789abcdef0"
  vpc_endpoint_type = "Interface"
  auto_accept       = true # same-account services that require acceptance

  subnet_ids         = { a = module.vpc.private_subnet_ids["a"] }
  security_group_ids = { https = module.endpoint_sg.id }
}
# Watch module.partner_endpoint.state — "pendingAcceptance" until accepted.
```
</details>

<details>
<summary><strong>11 · Cross-Region Interface endpoint (<code>service_region</code>, AWS provider v6)</strong></summary>

```hcl
# Deploy the endpoint in the caller's Region but connect to the service in another.
# service_region is the SERVICE's Region, NOT the module's deployment Region
# (which stays provider-inherited).
module "cross_region_endpoint" {
  source = "git::https://github.com/microsoftexpert/terraform-aws-vpc-endpoint?ref=v1.0.0"

  name              = "casey-xregion-sqs"
  vpc_id            = module.vpc.vpc_id # in, say, us-east-1
  service_name      = "com.amazonaws.us-west-2.sqs"
  vpc_endpoint_type = "Interface"
  service_region    = "us-west-2"

  subnet_ids         = { a = module.vpc.private_subnet_ids["a"] }
  security_group_ids = { https = module.endpoint_sg.id }
}
```
</details>

<details>
<summary><strong>12 · Gateway Load Balancer endpoint (inline security appliance)</strong></summary>

```hcl
module "gwlb_endpoint" {
  source = "git::https://github.com/microsoftexpert/terraform-aws-vpc-endpoint?ref=v1.0.0"

  name              = "casey-inspection"
  vpc_id            = module.vpc.vpc_id
  service_name      = "com.amazonaws.vpce.us-east-1.vpce-svc-0fw1rewall0appliance"
  vpc_endpoint_type = "GatewayLoadBalancer"

  # GWLB endpoints use subnets; no security groups, no private DNS, no policy.
  subnet_ids = { inspect-a = module.vpc.inspection_subnet_ids["a"] }
}
```
</details>

<details>
<summary><strong>13 · Multi-Region via provider alias (endpoint follows its VPC's Region)</strong></summary>

```hcl
# A VPC endpoint must live in the same Region as its VPC. There is NO us-east-1 global
# constraint here — pass whichever provider points at the VPC's Region.
module "eu_s3_endpoint" {
  source    = "git::https://github.com/microsoftexpert/terraform-aws-vpc-endpoint?ref=v1.0.0"
  providers = { aws = aws.eu_west_1 }

  name              = "casey-eu-s3"
  vpc_id            = module.eu_vpc.vpc_id # eu_vpc also built with aws.eu_west_1
  service_name      = "com.amazonaws.eu-west-1.s3"
  vpc_endpoint_type = "Gateway"
  route_table_ids   = { private = module.eu_vpc.private_route_table_id }
}
```
</details>

<details>
<summary><strong>14 · Secure-by-default opt-out — broad access policy (exception, use with care)</strong></summary>

```hcl
# The secure expectation is a least-privilege policy on PII paths. Leaving policy null
# keeps the AWS full-access default; an EXPLICIT broad policy below is the documented
# opt-out — flag it in review and justify it in your root module.
module "open_s3_endpoint" {
  source = "git::https://github.com/microsoftexpert/terraform-aws-vpc-endpoint?ref=v1.0.0"

  name              = "casey-s3-open" # non-prod / lab only
  vpc_id            = module.vpc.vpc_id
  service_name      = "com.amazonaws.us-east-1.s3"
  vpc_endpoint_type = "Gateway"
  route_table_ids   = { private = module.vpc.private_route_table_id }

  policy = jsonencode({
    Version   = "2012-10-17"
    Statement = [{ Effect = "Allow", Principal = "*", Action = "*", Resource = "*" }]
  })
}
```
</details>

<details>
<summary><strong>15 · End-to-end composition — VPC + SG + S3 (Gateway) + Secrets Manager (Interface)</strong></summary>

```hcl
# Networking foundation
module "vpc" {
  source = "git::https://github.com/microsoftexpert/terraform-aws-vpc?ref=v1.0.0"
  name   = "casey-core"
  cidr   = "10.0.0.0/16"
  #... private subnets, route tables, flow logs; enable_dns_support + enable_dns_hostnames on
}

# Least-privilege SG for Interface endpoints — 443 inbound from the app subnets
module "endpoint_sg" {
  source = "git::https://github.com/microsoftexpert/terraform-aws-security-group?ref=v1.0.0"
  name   = "casey-vpce-https"
  vpc_id = module.vpc.vpc_id

  ingress_rules = {
    https-from-app = { protocol = "tcp", from_port = 443, to_port = 443, cidr_blocks = ["10.0.0.0/16"] }
  }
}

# Free, route-backed Gateway endpoint to S3, scoped to one bucket
module "s3_endpoint" {
  source = "git::https://github.com/microsoftexpert/terraform-aws-vpc-endpoint?ref=v1.0.0"

  name              = "casey-s3-gw"
  vpc_id            = module.vpc.vpc_id
  service_name      = "com.amazonaws.us-east-1.s3"
  vpc_endpoint_type = "Gateway"
  route_table_ids   = { private = module.vpc.private_route_table_id }

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect   = "Allow", Principal = "*",
      Action   = ["s3:GetObject", "s3:PutObject"],
      Resource = ["${module.app_bucket.arn}/*"]
    }]
  })

  tags = { Environment = "prod", DataClass = "confidential" }
}

# ENI-backed Interface endpoint to Secrets Manager with private DNS
module "secretsmanager_endpoint" {
  source = "git::https://github.com/microsoftexpert/terraform-aws-vpc-endpoint?ref=v1.0.0"

  name              = "casey-secretsmanager"
  vpc_id            = module.vpc.vpc_id
  service_name      = "com.amazonaws.us-east-1.secretsmanager"
  vpc_endpoint_type = "Interface"

  subnet_ids = {
    app-a = module.vpc.private_subnet_ids["a"]
    app-b = module.vpc.private_subnet_ids["b"]
  }
  security_group_ids = { https = module.endpoint_sg.id }

  tags = { Environment = "prod", DataClass = "confidential" }
}
# Result: app traffic to S3, DynamoDB and Secrets Manager stays entirely on the AWS backbone.
```
</details>

---

## 📥 Inputs

| Name | Type | Default | Description |
|---|---|---|---|
| `name` | `string` | `null` | Logical name, surfaced as the `Name` tag (endpoints have no native name). Overrides any `Name` key in `tags`. |
| `vpc_id` | `string` | — **required** | VPC the endpoint is created in. **FORCE-NEW.** |
| `service_name` | `string` | — **required** | Target service (e.g. `com.amazonaws.<region>.s3`). **FORCE-NEW.** |
| `vpc_endpoint_type` | `string` | `"Interface"` | `Interface` / `Gateway` / `GatewayLoadBalancer`. **FORCE-NEW.** |
| `private_dns_enabled` | `bool` | `true` | Associate the service's private DNS (Interface only). **FORCE-NEW for non-Interface types.** |
| `ip_address_type` | `string` | `null` | `ipv4` / `dualstack` / `ipv6` (Interface / GWLB); null lets AWS choose. |
| `auto_accept` | `bool` | `null` | Auto-accept same-account PrivateLink services requiring acceptance. |
| `service_region` | `string` | `null` | Region of the *target service* for a cross-Region Interface endpoint (not the deployment Region). |
| `dns_options` | `object({...})` | `null` | `dns_record_ip_type` + `private_dns_only_for_inbound_resolver_endpoint` (Interface only). |
| `subnet_configuration` | `map(object({...}))` | `{}` | Per-subnet pinned IPv4/IPv6 on the endpoint ENIs (Interface / GWLB). |
| `policy` | `string` | `null` | JSON resource policy via standalone `aws_vpc_endpoint_policy` (Interface / Gateway). Null = AWS full-access default. |
| `subnet_ids` | `map(string)` | `{}` | Subnet associations keyed by stable label (Interface / GWLB). |
| `security_group_ids` | `map(string)` | `{}` | SG associations keyed by stable label (Interface only). |
| `route_table_ids` | `map(string)` | `{}` | Route-table associations keyed by stable label (Gateway only). |
| `tags` | `map(string)` | `{}` | Tags for the endpoint (merge with `default_tags`; resource tags win). |
| `timeouts` | `object({...})` | `{}` | `create` / `update` / `delete` operation timeouts. |

> ℹ️ Cross-field validations enforce the type↔association combination: `subnet_ids` are Interface/GWLB-only, `security_group_ids` Interface-only, `route_table_ids` Gateway-only. See `variables.tf` for full heredoc schemas.

---

## 🧾 Outputs

| Name | Description |
|---|---|
| `id` / `vpc_endpoint_id` | Endpoint id (`vpce-…`). |
| `arn` | Endpoint ARN (cross-resource reference type). |
| `vpc_id` | VPC the endpoint belongs to. |
| `service_name` | Service the endpoint connects to. |
| `vpc_endpoint_type` | `Interface` / `Gateway` / `GatewayLoadBalancer`. |
| `state` | Endpoint lifecycle state (`available` / `pendingAcceptance`). |
| `owner_id` | AWS account id that owns the endpoint. |
| `requester_managed` | Whether the endpoint is service-managed. |
| `dns_entry` | Interface DNS entries `[{ dns_name, hosted_zone_id }]` (empty for Gateway). |
| `dns_names` | Convenience list of just the private DNS names. |
| `network_interface_ids` | Interface ENI ids (empty for Gateway). |
| `prefix_list_id` | Gateway managed prefix-list id (empty for Interface). |
| `cidr_blocks` | Gateway service CIDR blocks (empty for Interface). |
| `subnet_association_ids` | Map label → subnet association id. |
| `security_group_association_ids` | Map label → SG association id. |
| `route_table_association_ids` | Map label → route-table association id. |
| `policy_id` | Endpoint policy resource id, or `null` when no policy supplied. |
| `tags_all` | All tags incl. provider `default_tags`. |

> No outputs are marked `sensitive` — a VPC endpoint emits no secrets. Conditionally-present attributes (`dns_entry`/`network_interface_ids` on Gateway, `prefix_list_id`/`cidr_blocks` on Interface) are empty rather than null for the inapplicable type; `policy_id` is `null` when no policy is supplied.

---

## 🧠 Architecture Notes

- **ARN format:** `arn:aws:ec2:<region>:<account-id>:vpc-endpoint/<endpoint-id>`. This is a **regional** resource — the ARN carries a region segment. It is the cross-resource reference type used in IAM/SCP `Resource` blocks that scope actions to this endpoint.
- **ID format:** the `id` is the endpoint id `vpce-0123456789abcdef0`. Subnet/SG/route-table association resources have their own ids surfaced as the `*_association_ids` maps; the policy resource id is `policy_id`.
- **Force-new fields:** `vpc_id`, `service_name` and `vpc_endpoint_type` are **force-new** — changing any of them destroys and recreates the endpoint **and all of its associations**. `private_dns_enabled` is force-new for non-Interface types. Plan carefully before re-typing an in-use endpoint.
- **Inline vs standalone associations.** The module sets **only** the endpoint itself on `aws_vpc_endpoint.this` and manages subnets, security groups, route tables and the policy as **separate** resources. Never also set the inline `subnet_ids` / `route_table_ids` / `security_group_ids` / `policy` arguments — the provider treats them as authoritative and fights the standalone resources over ownership, producing perpetual diffs.
- **Type-gated knobs.** `private_dns_enabled`, `service_region` and `dns_options` are passed only for **Interface** endpoints; the module forces them to null for Gateway / GWLB so Interface-oriented caller defaults never leak onto the wrong type.
- **`tags` ↔ `tags_all` ↔ `default_tags`:** `var.tags` is applied to the endpoint; `tags_all` is the provider-computed merge of resource tags over provider `default_tags`, with **resource tags winning** on key conflict. `default_tags` is configured in the caller's provider block — **never** inside this module. The association and policy sub-resources are **not taggable**.
- **`var.name` → `Name` tag.** An endpoint has no native name argument; `var.name`, when set, is merged in as the `Name` tag and **overrides** any `Name` key supplied in `var.tags`.
- **Eventual consistency.** EC2 control-plane changes can lag briefly — a freshly created endpoint, ENI, or prefix-list route may not be immediately visible to a separate Describe call. In-graph dependencies make this transparent within a single apply, but a partner endpoint may legitimately sit in `pendingAcceptance` until accepted.
- **Destroy ordering (ENIs).** An Interface endpoint owns one ENI per associated subnet. Those ENIs must be released before the subnets/VPC can be deleted; deleting the endpoint frees them. The resource graph deletes associations and policy first, then the endpoint, so `terraform-aws-vpc` can subsequently tear down its subnets — but an **out-of-band** dependency (a leftover ENI, a route still referencing the prefix list) can produce a `DependencyViolation`.
- **Gateway prefix list.** A Gateway endpoint exposes a **managed prefix list** (`prefix_list_id`) and service `cidr_blocks`; reference the prefix list in security-group egress rules rather than hard-coding S3/DynamoDB CIDRs.
- **us-east-1 globals:** N/A. VPC endpoints are regional and VPC-scoped — **no** region-pinned provider alias is ever required, unlike CloudFront / WAFv2-CLOUDFRONT / ACM-for-CloudFront.

---

## 🧱 Design Principles

Secure-by-default posture and every opt-out, explicitly:

| Posture | Default | Opt-out |
|---|---|---|
| Transport | PrivateLink keeps traffic on the AWS backbone — no internet hop | n/a — this is the point |
| Endpoint access policy | least-privilege resource policy expected for Interface/Gateway on PII paths | leave `policy` null (AWS full-access default) or supply a broad policy (flag in review — Example 14) |
| Private DNS (Interface) | `private_dns_enabled = true` — clients use the private endpoint with no reconfiguration | set `private_dns_enabled = false` |
| Subnet placement | private tier (caller-supplied; an Interface endpoint should never sit in a public subnet) | supply public subnet ids (discouraged) |
| Security group (Interface) | explicit, least-privilege group expected | omit `security_group_ids` → AWS attaches the VPC default SG (discouraged) |
| Region | none (provider-inherited; same Region as the VPC) | pass a provider alias for another Region |

> A VPC endpoint holds **no data at rest**, so encryption-at-rest defaults are N/A — the security posture here is the **private network path** plus the **least-privilege endpoint policy** and **explicit security group**. Document each opt-out (especially the broad policy in Example 14) in your root module so reviewers can see what was loosened.

Other principles:
- **One composite, one keystone.** The endpoint owns only what is meaningless without it — its associations and its policy. The VPC, subnets, route tables and security groups it references are authored by `terraform-aws-vpc` / `terraform-aws-security-group`.
- **`for_each`, never `count`,** for every association and the policy — keyed by stable caller labels so re-pointing one association (or adding the policy) never churns the rest of the plan.
- **Standalone association resources**, not inline arguments — stable, granular diffs and no provider ownership conflict.
- **One module, three endpoint types** via a validated `vpc_endpoint_type`; the variable schema gates which association inputs apply.
- **Primary outputs `id` + `arn`**, plus `vpc_endpoint_id`, the DNS / prefix-list / association maps, and `tags_all`.

---

## 🚀 Runbook

```powershell
# Validate without backend or credentials
terraform init -backend=false
terraform validate
terraform fmt -check
```

> `plan` / `apply` require valid AWS credentials (profile / SSO / OIDC) resolved through the standard provider chain, plus the EC2 actions listed above and a configured Region. Always pin the module with `?ref=v1.0.0` — never a branch.

---

## 🧪 Testing

- `terraform init -backend=false && terraform validate` — schema + reference integrity.
- `terraform fmt -check` — canonical formatting.
- `terraform plan` against a sandbox VPC to confirm the endpoint, its associations, and the optional policy materialize for the chosen `vpc_endpoint_type`.
- Assert `module.<name>.arn`, `id`, the `*_association_ids` maps, `policy_id`, and `tags_all` in your root-module test harness.
- Validation coverage: an invalid `vpc_endpoint_type`, a bad `ip_address_type` / `dns_record_ip_type`, a malformed `vpc_id`, an empty `service_name`, and a type↔association mismatch (`subnet_ids` on a Gateway endpoint, `route_table_ids` on an Interface endpoint, `security_group_ids` on a non-Interface endpoint) are all caught at `plan` time by `variables.tf` validations.

---

## 💬 Example Output

```text
module.s3_endpoint.aws_vpc_endpoint.this: Creation complete after 4s [id=vpce-0a1b2c3d4e5f60718]
module.s3_endpoint.aws_vpc_endpoint_route_table_association.this["private"]: Creation complete [id=vpce-rtassoc-0abc123...]
module.s3_endpoint.aws_vpc_endpoint_policy.this["this"]: Creation complete [id=vpce-0a1b2c3d4e5f60718]

Outputs:
arn = "arn:aws:ec2:us-east-1:123456789012:vpc-endpoint/vpce-0a1b2c3d4e5f60718"
id = "vpce-0a1b2c3d4e5f60718"
vpc_endpoint_id = "vpce-0a1b2c3d4e5f60718"
prefix_list_id = "pl-63a5400a"
state = "available"
tags_all = { "DataClass" = "confidential", "Environment" = "prod", "Name" = "casey-s3-gw" }
```

---

## 🔍 Troubleshooting

| Symptom | Likely cause | Fix |
|---|---|---|
| Endpoint stuck in `pendingAcceptance` | Partner/self PrivateLink service requires acceptance | Have the service owner accept it, or set `auto_accept = true` for same-account services |
| Private DNS not resolving to the endpoint | VPC missing `enable_dns_support` / `enable_dns_hostnames`, or `private_dns_enabled = false` | Enable both on the VPC (`terraform-aws-vpc` sets them); confirm `private_dns_enabled = true` |
| `InvalidServiceName` / service not found | `service_name` not offered in this Region, or wrong type (e.g. Gateway for a non-S3/DynamoDB service) | Resolve the exact name via the `aws_vpc_endpoint_service` data source; Gateway is S3/DynamoDB only |
| Perpetual diff on subnets / SGs / route tables | Inline arguments set on `aws_vpc_endpoint` *and* the standalone associations | Use only the module's association maps; never the inline arguments |
| Connections work but access is unexpectedly denied | Endpoint `policy` is more restrictive than the caller's IAM | Widen the endpoint policy or confirm both IAM and the endpoint policy allow the action |
| Endpoint resolves but is unreachable on 443 | Interface SG lacks inbound 443 from the consuming subnets | Add the 443 ingress rule on the `security_group_ids` group |
| Validation error: "subnet_ids apply only to Interface and GatewayLoadBalancer" | Passed `subnet_ids` on a Gateway endpoint | Use `route_table_ids` for Gateway endpoints |
| `DependencyViolation` deleting the VPC/subnet | Interface endpoint ENIs not yet released | Destroy this module (frees ENIs) before the VPC tears down subnets; check for out-of-band ENIs |
| Tag drift on every plan | A tag also set by provider `default_tags` with a different value | Let resource tags win, or remove the overlap from `default_tags` |
| `AccessDenied: ec2:CreateVpcEndpoint` | Execution identity lacks endpoint permissions | Grant the EC2 actions in the Required IAM Permissions table, scoped to the VPC |
| Hit the endpoint quota | 20 Gateway / 50 Interface+GWLB / 255 total per VPC reached | Request an increase via Service Quotas, or consolidate endpoints |

---

## 🔗 Related Docs

- [What is AWS PrivateLink?](https://docs.aws.amazon.com/vpc/latest/privatelink/what-is-privatelink.html)
- [Gateway VPC endpoints](https://docs.aws.amazon.com/vpc/latest/privatelink/gateway-endpoints.html)
- [Interface VPC endpoints (PrivateLink)](https://docs.aws.amazon.com/vpc/latest/privatelink/create-interface-endpoint.html)
- [Control access to VPC endpoints with endpoint policies](https://docs.aws.amazon.com/vpc/latest/privatelink/vpc-endpoints-access.html)
- [Amazon VPC quotas](https://docs.aws.amazon.com/vpc/latest/userguide/amazon-vpc-limits.html)
- Terraform: [`aws_vpc_endpoint`](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/vpc_endpoint) · [`aws_vpc_endpoint_subnet_association`](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/vpc_endpoint_subnet_association) · [`aws_vpc_endpoint_security_group_association`](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/vpc_endpoint_security_group_association) · [`aws_vpc_endpoint_route_table_association`](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/vpc_endpoint_route_table_association) · [`aws_vpc_endpoint_policy`](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/vpc_endpoint_policy)
- Sibling modules: `terraform-aws-vpc`, `terraform-aws-security-group`, `terraform-aws-s3-bucket`, `terraform-aws-dynamodb`, `terraform-aws-route53-resolver`
- Module internals: `SCOPE.md`

---

> 🧡 *"Infrastructure as Code should be standardized, consistent, and secure."*
