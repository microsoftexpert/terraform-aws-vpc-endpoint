###############################################################################
# Identity
###############################################################################

variable "name" {
 description = <<EOT
Logical name for the VPC endpoint. A VPC endpoint has no native `name` argument
in the AWS API, so this value is surfaced purely as the `Name` tag on the
endpoint (and takes precedence over any `Name` key supplied in var.tags). Leave
null to omit the Name tag entirely. This is the human-friendly identity used in
the console and in tag-based governance.
EOT
 type = string
 default = null
}

variable "vpc_id" {
 description = <<EOT
ID of the VPC the endpoint is created in. REQUIRED and FORCE-NEW — an endpoint
cannot move between VPCs, so changing this destroys and recreates the endpoint
(and all of its associations). Wire from tf_mod_aws_vpc (vpc_id). The VPC must
have enable_dns_support and enable_dns_hostnames enabled for Interface-endpoint
private DNS to function (both are set by tf_mod_aws_vpc).
EOT
 type = string

 validation {
 condition = can(regex("^vpc-[0-9a-f]{8,}$", var.vpc_id))
 error_message = "vpc_id must be a valid VPC id (e.g. vpc-0123456789abcdef0)."
 }
}

variable "service_name" {
 description = <<EOT
Name of the service to connect to. REQUIRED and FORCE-NEW — changing the target
service destroys and recreates the endpoint. For AWS services this is usually of
the form com.amazonaws.<region>.<service> (e.g. com.amazonaws.us-east-1.s3),
except the SageMaker Notebook service which uses aws.sagemaker.<region>.notebook.
For a partner or self-hosted PrivateLink service this is the provider-published
service name (e.g. com.amazonaws.vpce.<region>.vpce-svc-0123...). Resolve the
exact name via the aws_vpc_endpoint_service data source.
EOT
 type = string

 validation {
 condition = length(trimspace(var.service_name)) > 0
 error_message = "service_name must be a non-empty service name (e.g. com.amazonaws.us-east-1.s3)."
 }
}

###############################################################################
# Endpoint type and core configuration
#
# vpc_endpoint_type gates which inputs apply:
# Interface -> subnet_ids + security_group_ids + private_dns_enabled
# Gateway -> route_table_ids (S3 / DynamoDB only)
# GatewayLoadBalancer -> subnet_ids (no security groups, no private DNS)
# Cross-field validations on the association variables enforce the correct
# combination per type.
###############################################################################

variable "vpc_endpoint_type" {
 description = <<EOT
The endpoint type. FORCE-NEW — switching type (e.g. Interface <-> Gateway)
destroys and recreates the endpoint. One of:

 - "Interface": ENI-backed PrivateLink endpoint for most AWS
 services and partner/self PrivateLink services.
 Uses subnet_ids + security_group_ids; supports
 private_dns_enabled.
 - "Gateway": route-table-backed endpoint, available ONLY for S3
 and DynamoDB. Uses route_table_ids; free of charge.
 - "GatewayLoadBalancer": forwards traffic to a Gateway Load Balancer for
 inline security appliances. Uses subnet_ids.

Defaults to "Interface" (the most common PrivateLink shape).
EOT
 type = string
 default = "Interface"

 validation {
 condition = contains(["Interface", "Gateway", "GatewayLoadBalancer"], var.vpc_endpoint_type)
 error_message = "vpc_endpoint_type must be one of \"Interface\", \"Gateway\", or \"GatewayLoadBalancer\"."
 }
}

variable "private_dns_enabled" {
 description = <<EOT
Whether to associate a private hosted zone with the VPC so callers inside the
VPC automatically resolve the service's default public DNS name to the private
endpoint. Defaults to true (secure baseline — keeps service traffic on the
endpoint without client reconfiguration). Applicable ONLY to Interface
endpoints; the module passes null for Gateway / GatewayLoadBalancer endpoints,
so this value is ignored for those types. FORCE-NEW for non-Interface types.
EOT
 type = bool
 default = true
}

variable "ip_address_type" {
 description = <<EOT
IP address type for the endpoint network interfaces. One of "ipv4", "dualstack",
or "ipv6". Null (the default) lets AWS choose based on the subnets and service.
Applicable to Interface and GatewayLoadBalancer endpoints.
EOT
 type = string
 default = null

 validation {
 condition = var.ip_address_type == null || contains(["ipv4", "dualstack", "ipv6"], coalesce(var.ip_address_type, "ipv4"))
 error_message = "ip_address_type must be one of \"ipv4\", \"dualstack\", or \"ipv6\" when set."
 }
}

variable "auto_accept" {
 description = <<EOT
Whether to automatically accept the endpoint when connecting to a PrivateLink
service that requires acceptance and lives in the SAME AWS account. Null (the
default) leaves the provider default in place. Has no effect for AWS gateway /
interface services that do not require acceptance.
EOT
 type = bool
 default = null
}

variable "service_region" {
 description = <<EOT
AWS Region of the target VPC endpoint service for a cross-Region Interface
endpoint (AWS provider v6 multi-Region support). Null (the default) connects to
the service in the endpoint's own Region. Applicable only to Interface endpoints.
This is NOT the module's deployment Region (that is provider-inherited) — it is
the Region the *service* lives in.
EOT
 type = string
 default = null
}

variable "dns_options" {
 description = <<EOT
DNS options for an Interface endpoint. Null (the default) uses AWS defaults.
Ignored for Gateway / GatewayLoadBalancer endpoints.

 - dns_record_ip_type: DNS records created for the endpoint. One of "ipv4",
 "dualstack", "ipv6", or "service-defined".
 - private_dns_only_for_inbound_resolver_endpoint: route only on-premises
 (inbound resolver) traffic to the interface endpoint
 while VPC traffic uses a gateway endpoint for the same
 service. Requires private_dns_enabled = true and a
 pre-existing gateway endpoint for the service.

 dns_options = {
 dns_record_ip_type = "ipv4"
 }
EOT
 type = object({
 dns_record_ip_type = optional(string)
 private_dns_only_for_inbound_resolver_endpoint = optional(bool)
 })
 default = null

 validation {
 condition = var.dns_options == null || try(var.dns_options.dns_record_ip_type, null) == null || contains(["ipv4", "dualstack", "ipv6", "service-defined"], try(var.dns_options.dns_record_ip_type, "ipv4"))
 error_message = "dns_options.dns_record_ip_type must be one of \"ipv4\", \"dualstack\", \"ipv6\", or \"service-defined\" when set."
 }
}

variable "subnet_configuration" {
 description = <<EOT
Optional per-subnet IP address selection for an Interface / GatewayLoadBalancer
endpoint, letting the caller pin specific IPv4/IPv6 addresses to the endpoint's
network interface in each subnet (rendered as one subnet_configuration block per
entry). Keyed by a stable caller-chosen label. Empty (the default) lets AWS
assign addresses automatically. The subnet_id of each entry must also appear in
var.subnet_ids.

 - subnet_id: the subnet to pin addresses in. (required)
 - ipv4: the IPv4 address to assign in that subnet.
 - ipv6: the IPv6 address to assign in that subnet.

 subnet_configuration = {
 a = { subnet_id = "subnet-0aaa", ipv4 = "10.0.1.10" }
 }
EOT
 type = map(object({
 subnet_id = string
 ipv4 = optional(string)
 ipv6 = optional(string)
 }))
 default = {}
}

###############################################################################
# Access policy (secure-by-default)
#
# SECURE DEFAULT: leaving policy null attaches the AWS *default* full-access
# policy. For PII-bearing paths expects a least-privilege resource policy
# (scope to the buckets / tables / actions actually required). Supplying a broad
# policy is the documented opt-out and should be flagged in review. Gateway and
# Interface endpoints support policies; GatewayLoadBalancer endpoints do NOT —
# leave policy null for that type.
###############################################################################

variable "policy" {
 description = <<EOT
JSON IAM resource policy controlling access through the endpoint, attached via a
separate aws_vpc_endpoint_policy resource (the module does NOT set the inline
policy argument, to avoid the provider's ownership conflict). Null (the default)
leaves the AWS full-access default policy in place — for PII workloads supply a
least-privilege policy scoping principals, actions and target resource ARNs.
Build it with jsonencode(...) or aws_iam_policy_document. Not supported on
GatewayLoadBalancer endpoints (leave null).
EOT
 type = string
 default = null
}

###############################################################################
# Associations (child collections — for_each over maps keyed by a stable label)
#
# These use the SEPARATE association resources, not the inline subnet_ids /
# route_table_ids / security_group_ids arguments on aws_vpc_endpoint — mixing
# the two forms makes the provider fight over ownership. Keys are caller-chosen
# labels (not the resource ids) so for_each stays stable when the underlying ids
# are not known until apply (the common case when wiring from tf_mod_aws_vpc in
# the same configuration) and a single association can be re-pointed without
# re-keying the rest of the map.
###############################################################################

variable "subnet_ids" {
 description = <<EOT
Map of subnet associations keyed by a stable caller-chosen label, value being
the subnet id to place an endpoint network interface in. Each entry renders one
aws_vpc_endpoint_subnet_association. Applicable to Interface and
GatewayLoadBalancer endpoints (which cannot function without at least one
subnet); leave empty for Gateway endpoints. Target the PRIVATE subnet tier — an
Interface endpoint should never sit in a public subnet. Wire from tf_mod_aws_vpc.

 subnet_ids = {
 app-a = module.vpc.private_subnet_ids["a"]
 app-b = module.vpc.private_subnet_ids["b"]
 }
EOT
 type = map(string)
 default = {}

 validation {
 condition = length(var.subnet_ids) == 0 || contains(["Interface", "GatewayLoadBalancer"], var.vpc_endpoint_type)
 error_message = "subnet_ids apply only to Interface and GatewayLoadBalancer endpoints; for a Gateway endpoint use route_table_ids instead."
 }
}

variable "security_group_ids" {
 description = <<EOT
Map of security-group associations keyed by a stable caller-chosen label, value
being the security group id to associate with the endpoint's network interfaces.
Each entry renders one aws_vpc_endpoint_security_group_association. Applicable
ONLY to Interface endpoints. Wire from tf_mod_aws_security_group; the group(s)
should allow inbound 443 from the consuming subnets.

NOTE: if this map is empty, AWS associates the VPC's DEFAULT security group with
the endpoint — for a regulated FI you should supply an explicit, least-privilege
security group rather than relying on the default.

 security_group_ids = {
 https = module.endpoint_sg.id
 }
EOT
 type = map(string)
 default = {}

 validation {
 condition = length(var.security_group_ids) == 0 || var.vpc_endpoint_type == "Interface"
 error_message = "security_group_ids apply only to Interface endpoints."
 }
}

variable "route_table_ids" {
 description = <<EOT
Map of route-table associations keyed by a stable caller-chosen label, value
being the route table id to propagate the gateway endpoint's managed prefix-list
route into. Each entry renders one aws_vpc_endpoint_route_table_association.
Applicable ONLY to Gateway endpoints (S3 / DynamoDB); leave empty for Interface
and GatewayLoadBalancer endpoints. Wire from tf_mod_aws_vpc.

 route_table_ids = {
 private = module.vpc.private_route_table_id
 }
EOT
 type = map(string)
 default = {}

 validation {
 condition = length(var.route_table_ids) == 0 || var.vpc_endpoint_type == "Gateway"
 error_message = "route_table_ids apply only to Gateway endpoints; for an Interface endpoint use subnet_ids + security_group_ids instead."
 }
}

###############################################################################
# Universal tail
###############################################################################

variable "tags" {
 description = <<EOT
Map of tags to assign to the VPC endpoint (the only taggable resource in this
module — the subnet / route-table / security-group association resources and the
endpoint policy resource are not taggable). These merge with provider-level
default_tags; resource tags win on key conflict. When var.name is set it is
applied as the Name tag and overrides any Name key supplied here. The computed
tags_all output reflects the fully merged set.
EOT
 type = map(string)
 default = {}
}

variable "timeouts" {
 description = <<EOT
Optional Terraform operation timeouts for the VPC endpoint (e.g. "10m"). Unset
fields use the provider defaults.
EOT
 type = object({
 create = optional(string)
 update = optional(string)
 delete = optional(string)
 })
 default = {}
}
