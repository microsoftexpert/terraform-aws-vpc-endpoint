# terraform-aws-vpc-endpoint — SCOPE

Composite module for an AWS PrivateLink VPC endpoint — Interface (ENI-backed),
Gateway (S3/DynamoDB), or Gateway Load Balancer type. It owns the endpoint plus
its subnet, route-table, and security-group associations and an optional access
policy, so traffic to AWS services stays on the AWS network rather than
traversing the public internet — a strong posture for a regulated FI.

- **Module type:** Composite
- **Primary resource (keystone):** `aws_vpc_endpoint.this`

## In-scope resources

The module manages **all** of the following (allow-list):

- `aws_vpc_endpoint` — keystone (Interface / Gateway / GatewayLoadBalancer)
- `aws_vpc_endpoint_subnet_association` — Interface endpoint ENIs per subnet
- `aws_vpc_endpoint_route_table_association` — Gateway endpoint route propagation
- `aws_vpc_endpoint_security_group_association` — Interface endpoint SGs
- `aws_vpc_endpoint_policy` — endpoint access policy (least-privilege)

## Out-of-scope resources (consumed by reference)

Referenced by `id`/`arn`, never created here:

- VPC — `vpc_id` (from `terraform-aws-vpc`)
- Subnets (Interface) — `subnet_ids` (from `terraform-aws-vpc`, private tier)
- Route tables (Gateway) — `route_table_ids` (from `terraform-aws-vpc`)
- Security groups (Interface) — `security_group_ids` (from `terraform-aws-security-group`)
- Target service — `service_name` (AWS service or a partner/self PrivateLink service)

## Consumes

| Input | Type | Source module |
|---|---|---|
| `vpc_id` | `string` (VPC id) | `terraform-aws-vpc` |
| `subnet_ids` | `map(string)` (private subnet ids, caller-labeled) | `terraform-aws-vpc` |
| `route_table_ids` | `map(string)` (route table ids, caller-labeled) | `terraform-aws-vpc` |
| `security_group_ids` | `map(string)` (SG ids, caller-labeled) | `terraform-aws-security-group` |
| `service_name` | `string` (e.g. `com.amazonaws.<region>.s3`) | AWS service / PrivateLink provider |
| `policy` | `string` (JSON resource policy) | inline `jsonencode(...)` / `aws_iam_policy_document` |

## Required IAM permissions

| Action | Required for |
|---|---|
| `ec2:CreateVpcEndpoint`, `ec2:DeleteVpcEndpoints`, `ec2:DescribeVpcEndpoints`, `ec2:ModifyVpcEndpoint` | Endpoint lifecycle |
| `ec2:DescribeVpcEndpointServices` | Resolve `service_name` |
| `ec2:DescribePrefixLists` | Gateway endpoint managed prefix list |
| `ec2:CreateTags`, `ec2:DeleteTags` | Tagging (endpoint only; scope to `ec2:CreateAction = CreateVpcEndpoint`) |
| `ec2:CreateNetworkInterface`, `ec2:DeleteNetworkInterface`, `ec2:DescribeNetworkInterfaces` | Interface endpoint ENIs |
| `route53:AssociateVPCWithHostedZone` | Private DNS (Interface, only when `private_dns_enabled = true`) |

No `iam:PassRole` and no service-linked role required. The endpoint `policy` is a
**resource** policy attached via `aws_vpc_endpoint_policy` (covered by
`ec2:ModifyVpcEndpoint`) — it grants nothing to the execution identity. Scope the
EC2 actions with a condition on `ec2:Vpc` (target VPC ARN) for least privilege.

## AWS Prerequisites

- **No service-linked role** required for endpoints.
- **VPC + subnets/route tables** must exist (`terraform-aws-vpc`). Interface
  endpoints place an ENI in each provided subnet and should target the **private**
  tier; private DNS requires `enable_dns_support` + `enable_dns_hostnames` on the
  VPC (both set by the VPC module).
- **Security groups** (Interface) wire from `terraform-aws-security-group`; allow
  inbound 443 from the consuming subnets.
- **Service availability:** the target `service_name` must be offered in the
  Region (Interface) — most AWS services are; Gateway endpoints exist only for
  S3 and DynamoDB.
- **Quotas (adjustable via Service Quotas):** 20 Gateway endpoints per VPC; 50
  Interface + Gateway Load Balancer endpoints per VPC; 255 endpoints per VPC
  overall. Interface endpoints also consume ENIs-per-Region and per-AZ subnet IPs.

## Emits

| Output | Description | Consumed by |
|---|---|---|
| `id` / `vpc_endpoint_id` | Endpoint id (`vpce-…`) | apps needing private connectivity |
| `arn` | Endpoint ARN (`arn:aws:ec2:<region>:<account>:vpc-endpoint/<id>`) | IAM/policy references |
| `dns_entry` / `dns_names` | Interface endpoint private DNS entries / names | service clients, Route 53 alias targets |
| `network_interface_ids` | Interface endpoint ENI ids | troubleshooting / destroy-ordering |
| `prefix_list_id` / `cidr_blocks` | Gateway endpoint managed prefix list id / service CIDRs | SG egress rules / route design |
| `state` | Endpoint state (`available` / `pendingAcceptance`) | acceptance / wiring checks |
| `subnet_association_ids` / `security_group_association_ids` / `route_table_association_ids` | Association id maps | audit / drift inspection |
| `policy_id` | Endpoint policy resource id, or null (AWS default policy) | governance / audit |
| `tags_all` | All tags incl. provider `default_tags` | governance/audit |

## Provider gotchas

- **`vpc_endpoint_type`, `service_name`, and `vpc_id` are FORCE-NEW.** Switching
  type (Interface ↔ Gateway) or target service recreates the endpoint.
- **Inline associations vs separate resources:** the module uses the **separate**
  association resources (`*_subnet_association`, `*_route_table_association`,
  `*_security_group_association`) rather than the inline `subnet_ids` /
  `route_table_ids` / `security_group_ids` arguments on `aws_vpc_endpoint`, to
  avoid the documented conflict — do not set both.
- **Gateway vs Interface shape differs:** Gateway uses `route_table_ids`;
  Interface uses `subnet_ids` + `security_group_ids` + `private_dns_enabled`.
  Validation enforces the correct combination per type.
- **Destroy ordering:** Interface ENIs must be removed before the subnet/VPC can
  be deleted (eventual consistency); this module deletes the endpoint, freeing
  the ENIs, before the VPC module can tear down subnets.
- **`tags` vs `tags_all`.** `var.tags` → endpoint `tags`; `tags_all` merges over
  provider `default_tags` (resource tags win). `default_tags` is the caller's
  concern.
- **`arn` is the cross-resource reference type.**

## Secure-by-default decisions

| Posture | Default | Opt-out |
|---|---|---|
| Endpoint access policy | **least-privilege** policy required for Gateway/Interface (not full-access) | supply a broader `policy` (flag in review) |
| Private DNS (Interface) | `private_dns_enabled = true` | set `false` |
| Subnet placement | private tier (no public exposure) | caller-supplied subnets |
| Transport | PrivateLink keeps traffic on the AWS backbone (no internet) | n/a — this is the point |

## Design decisions

- One composite owns the endpoint and all of its association/policy
  sub-resources so a private path to an AWS service is described in one call.
- Separate association resources (not inline arguments) give stable, granular
  diffs and avoid the provider's mutual-exclusivity conflict.
- A single module supports all three endpoint types via a validated
  `vpc_endpoint_type`; the variable schema gates which association inputs apply.
