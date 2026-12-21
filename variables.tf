##############################################################################
# Input Variables
##############################################################################

variable "resource_group_id" {
  type        = string
  description = "The resource group ID where the MongoDB instance will be created."
}

variable "name" {
  type        = string
  description = "The name to give the MongoDB instance."
}

variable "mongodb_version" {
  type        = string
  description = "The version of the MongoDB to provision. If no value passed, the current ICD preferred version is used. For our version policy, see https://cloud.ibm.com/docs/cloud-databases?topic=cloud-databases-versioning-policy for more details"
  default     = null
}

variable "region" {
  type        = string
  description = "The region where you want to deploy your instance."
  default     = "us-south"
}

variable "plan" {
  type        = string
  description = "The name of the service plan that you choose for your MongoDB instance"
  default     = "standard"

  validation {
    condition = anytrue([
      var.plan == "standard",
      var.plan == "standard-gen2",
      var.plan == "enterprise",
      var.plan == "enterprise-sharding",
      var.plan == "enterprise-sharding-gen2",
    ])
    error_message = "Only supported plans are standard, standard-gen2, enterprise, enterprise-sharding and enterprise-sharding-gen2"
  }
}

##############################################################################
# ICD hosting model properties
##############################################################################

variable "shards" {
  type        = number
  description = "The number of shards allocated for the MongoDB Enterprise Edition Server (EES) Gen2 instance. Supported only for `enterprise-sharding-gen2` plan. Default is 1. Supported range is 1–3. Shard count can be increased post-provisioning but cannot be decreased."
  default     = null

  validation {
    condition     = var.shards == null || try(var.shards >= 1 && var.shards <= 3, false)
    error_message = "`shards` must be between 1 and 3 (inclusive)."
  }

  validation {
    condition     = var.shards == null || var.plan == "enterprise-sharding-gen2"
    error_message = "`shards` is only supported for the `enterprise-sharding-gen2` plan."
  }
}

variable "members" {
  type        = number
  description = "The number of members that are allocated. [Learn more](https://cloud.ibm.com/docs/databases-for-mongodb?topic=databases-for-mongodb-resources-scaling)"
  default     = 3
  # Validation is done in terraform plan phase by IBM provider, so no need to add any extra validation here
}

variable "member_zones" {
  type        = list(string)
  description = "The availability zone of the single member, for example `[\"eu-de-1\"]`. Only supported for the `enterprise-sharding-gen2` plan with `members` set to 1, `shards` set to 1 and exactly one zone. Cannot be changed after provisioning. [Learn more](https://cloud.ibm.com/docs/cloud-databases-gen2?topic=cloud-databases-gen2-single-node)."
  default     = null

  validation {
    condition     = var.member_zones == null ? true : (var.plan == "enterprise-sharding-gen2" && (var.shards == null || var.shards == 1) && var.members == 1 && length(var.member_zones) == 1)
    error_message = "`member_zones` is only supported for the `enterprise-sharding-gen2` plan with `members` set to 1, `shards` set to 1 and exactly one zone. Remove `member_zones`, or use that plan with `members` set to 1 and one zone."
  }
}

variable "cpu_count" {
  type        = number
  description = "Allocated dedicated CPU per member. For shared CPU, set to 0. [Learn more](https://cloud.ibm.com/docs/databases-for-mongodb?topic=databases-for-mongodb-pricing#mongodb-scale-member)"
  default     = 0
  # Validation is done in the Terraform plan phase by the IBM provider, so no need to add extra validation here.
}

variable "disk_mb" {
  type        = number
  description = "The disk that is allocated per member. [Learn more](https://cloud.ibm.com/docs/databases-for-mongodb?topic=databases-for-mongodb-pricing#mongodb-scale-member)"
  default     = 10240
  # Validation is done in the Terraform plan phase by the IBM provider, so no need to add extra validation here.
}

variable "member_host_flavor" {
  type        = string
  description = "Allocated host flavor per member. [Learn more](https://registry.terraform.io/providers/IBM-Cloud/ibm/latest/docs/resources/database#host_flavor)."
  default     = null
  # Validation is done in the Terraform plan phase by the IBM provider, so no need to add extra validation here.
}

variable "memory_mb" {
  type        = number
  description = "Allocated memory per member. [Learn more](https://cloud.ibm.com/docs/databases-for-mongodb?topic=databases-for-mongodb-pricing#mongodb-scale-member)"
  default     = 4096
  # Validation is done in the Terraform plan phase by the IBM provider, so no need to add extra validation here.
}

variable "admin_pass" {
  type        = string
  description = "The password for the database administrator. If the admin password is null then the admin user ID cannot be accessed. More users can be specified in a user block."
  default     = null
  sensitive   = true

  validation {
    condition     = local.is_classic || (local.is_gen2 && var.admin_pass == null)
    error_message = "`admin_pass` is only supported for classic instances, remove `admin_pass` or select a classic `plan`."
  }
}

variable "users" {
  type = list(object({
    name     = string
    password = string # pragma: allowlist secret
    type     = optional(string)
    role     = optional(string)
  }))
  description = "A list of users that you want to create on the database. Multiple blocks are allowed. The user password must be in the range of 10-32 characters. Be warned that in most case using IAM service credentials (via the var.service_credential_names) is sufficient to control access to the MongoDB instance. This blocks creates native MongoDB database users, more info on that can be found here https://cloud.ibm.com/docs/databases-for-mongodb?topic=databases-for-mongodb-user-management&interface=ui"
  default     = []
  sensitive   = true

  validation {
    condition     = local.is_classic || (local.is_gen2 && length(var.users) == 0)
    error_message = "`users` is only supported for classic instances, remove `users` or select a classic `plan`."
  }
}

variable "service_credential_names" {
  type = list(object({
    name     = string
    role     = optional(string, "Viewer")
    endpoint = optional(string, "private")
  }))
  description = "List of service credentials to create for the database, including name and optionally role and endpoint type. For classic instances, valid roles are `Administrator`, `Operator`, `Viewer` and `Editor`. For Gen2 instances, valid roles are `Manager`, `Writer` and `Reader`."
  default     = []

  validation {
    condition     = local.is_classic || (local.is_gen2 && alltrue([for credential in var.service_credential_names : contains(["Manager", "Writer", "Reader"], credential.role)]))
    error_message = "`service_credential_names` role must be one of the following: `Manager`, `Writer` or `Reader` for Gen2 instances."
  }

  validation {
    condition     = local.is_gen2 || (local.is_classic && alltrue([for credential in var.service_credential_names : contains(["Administrator", "Operator", "Viewer", "Editor"], credential.role)]))
    error_message = "`service_credential_names` role must be one of the following: `Administrator`, `Operator`, `Viewer` or `Editor` for classic instances."
  }

  validation {
    condition     = alltrue([for credential in var.service_credential_names : contains(["public", "private"], credential.endpoint)])
    error_message = "`service_credential_names` endpoint must be `public` or `private`."
  }

  validation {
    condition = !(
      var.service_endpoints == "private" &&
      anytrue([for credential in var.service_credential_names : credential.endpoint == "public"])
    )
    error_message = "When `service_endpoints` is set to `private`, `service_credential_names.endpoint` value cannot be `public`."
  }

  validation {
    condition = !(
      var.service_endpoints == "public" &&
      anytrue([for credential in var.service_credential_names : credential.endpoint == "private"])
    )
    error_message = "When `service_endpoints` is set to `public`, `service_credential_names.endpoint` value cannot be `private`."
  }
}

# mongodb does not support public-and-private
variable "service_endpoints" {
  type        = string
  description = "Specify whether you want to enable the public or private endpoints on the instance. Supported values are 'public' or 'private'."
  default     = "private"

  validation {
    condition     = can(regex("^(public|private)$", var.service_endpoints))
    error_message = "Valid values for service_endpoints are 'public' and 'private'"
  }
}

variable "resource_tags" {
  type        = list(string)
  description = "Add user resource tags to the MongoDB instance to organize, track, and manage costs. [Learn more](https://cloud.ibm.com/docs/account?topic=account-tag&interface=ui#tag-types)."
  default     = []
  validation {
    condition     = alltrue([for tag in var.resource_tags : can(regex("^[A-Za-z0-9 _\\-.:]{1,128}$", tag))])
    error_message = "Each resource tag must be 128 characters or less and may contain only A-Z, a-z, 0-9, spaces, underscore (_), hyphen (-), period (.), and colon (:)."
  }
}

variable "access_tags" {
  type        = list(string)
  description = "Add access management tags to the MongoDB instance to control access. [Learn more](https://cloud.ibm.com/docs/account?topic=account-tag&interface=ui#create-access-console)."
  default     = []

  validation {
    condition = alltrue([
      for tag in var.access_tags : can(regex("[\\w\\-_\\.]+:[\\w\\-_\\.]+", tag)) && length(tag) <= 128
    ])
    error_message = "Tags must match the regular expression \"[\\w\\-_\\.]+:[\\w\\-_\\.]+\", see https://cloud.ibm.com/docs/account?topic=account-tag&interface=ui#limits for more details"
  }
}

variable "version_upgrade_skip_backup" {
  type        = bool
  description = "Whether to skip taking a backup before upgrading the database version. Attention: Skipping a backup is not recommended. Skipping a backup before a version upgrade is dangerous and may result in data loss if the upgrade fails at any stage — there will be no immediate backup to restore from."
  default     = false
}

variable "deletion_protection" {
  type        = bool
  description = "Enable deletion protection within terraform. This is not a property of the resource and does not prevent deletion outside of terraform. The database can not be deleted by terraform when this value is set to 'true'. In order to delete with terraform the value must be set to 'false' and a terraform apply performed before the destroy is performed. The default is 'true'."
  default     = true
}

variable "update_timeout" {
  type        = string
  description = "A database update may require a longer timeout for the update to complete. The default is 120 minutes. Set this variable to change the `update` value in the `timeouts` block. [Learn more](https://developer.hashicorp.com/terraform/language/resources/syntax#operation-timeouts)."
  default     = "120m"
}

variable "create_timeout" {
  type        = string
  description = "A database creation may require a longer timeout for the creation to complete. The default is 120 minutes. Set this variable to change the `create` value in the `timeouts` block. [Learn more](https://developer.hashicorp.com/terraform/language/resources/syntax#operation-timeouts)."
  default     = "120m"
}

variable "delete_timeout" {
  type        = string
  description = "A database deletion may require a longer timeout for the deletion to complete. The default is 15 minutes. Set this variable to change the `delete` value in the `timeouts` block. [Learn more](https://developer.hashicorp.com/terraform/language/resources/syntax#operation-timeouts)."
  default     = "15m"
}

##############################################################
# Auto Scaling
##############################################################

variable "auto_scaling" {
  type = object({
    disk = object({
      capacity_enabled             = optional(bool, false)
      free_space_less_than_percent = optional(number, 10)
      io_above_percent             = optional(number, 90)
      io_enabled                   = optional(bool, false)
      io_over_period               = optional(string, "15m")
      rate_increase_percent        = optional(number, 10)
      rate_limit_mb_per_member     = optional(number, 3670016)
      rate_period_seconds          = optional(number, 900)
      rate_units                   = optional(string, "mb")
    })
    memory = object({
      io_above_percent         = optional(number, 90)
      io_enabled               = optional(bool, false)
      io_over_period           = optional(string, "15m")
      rate_increase_percent    = optional(number, 10)
      rate_limit_mb_per_member = optional(number, 114688)
      rate_period_seconds      = optional(number, 900)
      rate_units               = optional(string, "mb")
    })
  })
  description = "Optional rules to allow the database to increase resources in response to usage. Only a single autoscaling block is allowed. Make sure you understand the effects of autoscaling, especially for production environments. See https://cloud.ibm.com/docs/databases-for-mongodb?topic=databases-for-mongodb-autoscaling&interface=cli#autoscaling-considerations in the IBM Cloud Docs."
  default     = null

  validation {
    condition     = local.is_classic || (local.is_gen2 && var.auto_scaling == null)
    error_message = "`auto_scaling` is only supported for classic instances, remove `auto_scaling` or select a classic `plan`."
  }
}

##############################################################
# Encryption
##############################################################

variable "use_ibm_owned_encryption_key" {
  type        = bool
  description = "IBM Cloud Databases will secure your deployment's data at rest automatically with an encryption key that IBM hold. Alternatively, you may select your own Key Management System instance and encryption key (Key Protect) by setting this to false. If setting to false, a value must be passed for the `kms_key_crn` input."
  default     = true

  validation {
    condition = !(
      var.use_ibm_owned_encryption_key == true &&
      (var.kms_key_crn != null || var.backup_encryption_key_crn != null)
    )
    error_message = "When 'use_ibm_owned_encryption_key' is true, 'kms_key_crn' and 'backup_encryption_key_crn' must both be null."
  }

  validation {
    condition     = var.use_ibm_owned_encryption_key || var.kms_key_crn != null
    error_message = "When setting 'use_ibm_owned_encryption_key' to false, a value must be passed for 'kms_key_crn'."
  }

  validation {
    condition = (
      var.use_ibm_owned_encryption_key ||
      var.backup_encryption_key_crn == null ||
      (!var.use_default_backup_encryption_key && !var.use_same_kms_key_for_backups)
    )
    error_message = "When passing a value for 'backup_encryption_key_crn' you cannot set 'use_default_backup_encryption_key' to true or 'use_ibm_owned_encryption_key' to false."
  }

  validation {
    condition = (
      local.is_gen2 ||
      local.is_classic && (
        var.use_ibm_owned_encryption_key ||
        var.backup_encryption_key_crn != null ||
        var.use_same_kms_key_for_backups
      )
    )
    error_message = "When 'use_same_kms_key_for_backups' is set to false, a value needs to be passed for 'backup_encryption_key_crn'."
  }
}

variable "use_default_backup_encryption_key" {
  type        = bool
  description = "When `use_ibm_owned_encryption_key` is set to false, backups will be encrypted with either the key specified in `kms_key_crn`, or in `backup_encryption_key_crn` if a value is passed. If you do not want to use your own key for backups encryption, you can set this to `true` to use the IBM Cloud Databases default encryption for backups. Alternatively set `use_ibm_owned_encryption_key` to true to use the default encryption for both backups and deployment data."
  default     = false
}

variable "kms_key_crn" {
  type        = string
  description = "The CRN of a Key Protect encryption key to encrypt your data. Applies only if `use_ibm_owned_encryption_key` is false. By default this key is used for both deployment data and backups, but this behaviour can be altered using the `use_same_kms_key_for_backups` and `backup_encryption_key_crn` inputs. Bear in mind that backups encryption is only available in certain regions. See [Bring your own key for backups](https://cloud.ibm.com/docs/cloud-databases?topic=cloud-databases-key-protect&interface=ui#key-byok)."
  default     = null

  validation {
    condition = anytrue([
      var.kms_key_crn == null,
      can(regex(".*kms.*", var.kms_key_crn)),
      can(regex(".*hs-crypto.*", var.kms_key_crn)),
    ])
    error_message = "Value must be the KMS key CRN from a Key Protect instance."
  }
}

variable "use_same_kms_key_for_backups" {
  type        = bool
  description = "Set this to false if you wan't to use a different key that you own to encrypt backups. When set to false, a value is required for the `backup_encryption_key_crn` input. Alternatively set `use_default_backup_encryption_key` to true to use the IBM Cloud Databases default encryption. Applies only if `use_ibm_owned_encryption_key` is false. Bear in mind that backups encryption is only available in certain regions. See [Bring your own key for backups](https://cloud.ibm.com/docs/cloud-databases?topic=cloud-databases-key-protect&interface=ui#key-byok)."
  default     = true
}

variable "backup_encryption_key_crn" {
  type        = string
  description = "The CRN of a Key Protect encryption key that you want to use for encrypting the disk that holds deployment backups. Applies only if `use_ibm_owned_encryption_key` is false and `use_same_kms_key_for_backups` is false. If no value is passed, and `use_same_kms_key_for_backups` is true, the value of `kms_key_crn` is used. Alternatively set `use_default_backup_encryption_key` to true to use the IBM Cloud Databases default encryption. Bear in mind that backups encryption is only available in certain regions. See [Bring your own key for backups](https://cloud.ibm.com/docs/cloud-databases?topic=cloud-databases-key-protect&interface=ui#key-byok)."
  default     = null

  validation {
    condition = anytrue([
      var.backup_encryption_key_crn == null,
      can(regex(".*kms.*", var.backup_encryption_key_crn)),
      can(regex(".*hs-crypto.*", var.backup_encryption_key_crn)),
    ])
    error_message = "Value must be the KMS key CRN from a Key Protect instance in one of the supported backup regions."
  }

  validation {
    condition     = local.is_classic || (local.is_gen2 && var.backup_encryption_key_crn == null)
    error_message = "`backup_encryption_key_crn` is only supported for classic instances, remove `backup_encryption_key_crn` or select a classic `plan`."
  }
}

variable "skip_iam_authorization_policy" {
  type        = bool
  description = "Set to true to skip the creation of IAM authorization policies. When set to false (default), a policy that permits all Databases for MongoDB instances in the given resource group 'Reader' access to the Key Protect encryption key provided in the `kms_key_crn` and `backup_encryption_key_crn` inputs (required for KMS encryption) will be created. Skip only if one already exists in your account; no policy is created if `use_ibm_owned_encryption_key` is true."
  default     = false
}

variable "skip_independent_backup_auth_policies" {
  type        = bool
  description = "Set to true to skip the creation of independent backup authorization policies. When set to false (default). The following 2 policies will be created - (1) a policy that permits Databases for MongoDB instances in the given resource group 'Editor' access to the independent backups service (`gen2_independent_backups_policy`), (2) a policy that permits Databases for MongoDB instances in the given resource group 'Viewer' access to the resource group (`gen2_resource_group_policy`)."
  default     = false
}

##############################################################
# Context-based restriction (CBR)
##############################################################

variable "cbr_rules" {
  type = list(object({
    description = string
    account_id  = string
    rule_contexts = list(object({
      attributes = optional(list(object({
        name  = string
        value = string
    }))) }))
    enforcement_mode = string
    tags = optional(list(object({
      name  = string
      value = string
    })))
    operations = optional(list(object({
      api_types = list(object({
        api_type_id = string
      }))
    })))
  }))
  description = "The context-based restrictions rule to create. Only one rule is allowed."
  default     = []
  # Validation happens in the rule module
  validation {
    condition     = length(var.cbr_rules) <= 1
    error_message = "Only one CBR rule is allowed."
  }
}

##############################################################
# Backup
##############################################################

variable "backup_crn" {
  type        = string
  description = "The CRN of a backup resource to restore from. The backup is created by a database deployment with the same service ID. The backup is loaded after provisioning and the new deployment starts up that uses that data. Supports classic backup CRNs in the format crn:v1:<…>:backup: and Gen2 independent backup CRNs in the format crn:v1:<…>:databases-independent-backups:<…>. If omitted, the database is provisioned empty."
  default     = null

  validation {
    condition = anytrue([
      var.backup_crn == null,
      can(regex("^crn:.*:backup:", var.backup_crn)),
      can(regex("^crn:.*:databases-independent-backups:", var.backup_crn))
    ])
    error_message = "backup_crn must be null, OR a classic backup CRN containing ':backup:', OR a Gen2 independent backup CRN containing ':databases-independent-backups:'"
  }

  validation {
    condition = anytrue([
      var.backup_crn == null,
      !can(regex("^crn:.*:databases-independent-backups:", var.backup_crn)),
      can(regex("-gen2$", var.plan))
    ])
    error_message = "A Gen2 independent backup CRN (containing ':databases-independent-backups:') can only be used with a Gen2 plan (plan must end with '-gen2')."
  }

  validation {
    condition = anytrue([
      var.backup_crn == null,
      !can(regex("^crn:.*:backup:", var.backup_crn)),
      !can(regex("-gen2$", var.plan))
    ])
    error_message = "A classic backup CRN (containing ':backup:') cannot be used with a Gen2 plan."
  }
}

##############################################################
# Point-In-Time Recovery (PITR)
##############################################################

variable "pitr_id" {
  type        = string
  description = "(Optional) The ID of the source deployment MongoDB instance that you want to recover back to. The MongoDB instance is expected to be in an up and in running state."
  default     = null

  validation {
    condition     = var.pitr_id != null ? true : var.pitr_time == null
    error_message = "To use Point-In-Time Recovery (PITR), a value for var.pitr_id needs to be set when var.pitr_time is specified. Otherwise, unset var.pitr_time."
  }

  validation {
    condition     = var.pitr_id == null ? true : var.pitr_time != null
    error_message = "To use Point-In-Time Recovery (PITR), a value for var.pitr_time needs to be set when var.pitr_id is specified. Otherwise, unset var.pitr_id."
  }

  validation {
    condition     = local.is_classic || (local.is_gen2 && var.pitr_id == null)
    error_message = "`pitr_id` is only supported for classic instances, either remove `pitr_id` or select a classic `plan`."
  }
}

variable "pitr_time" {
  type        = string
  description = "(Optional) The timestamp in UTC format (%Y-%m-%dT%H:%M:%SZ) for any time in the last 7 days that you want to restore to. If empty string (\"\") is passed, earliest_point_in_time_recovery_time will be used as pitr_time. To retrieve the timestamp, run the command (ibmcloud cdb mongodb-enterprise earliest-pitr-timestamp <deployment name or CRN>). For more info on Point-in-time Recovery, see https://cloud.ibm.com/docs/databases-for-mongodb?topic=databases-for-mongodb-pitr&interface=ui"
  default     = null

  validation {
    condition     = local.is_classic || (local.is_gen2 && var.pitr_time == null)
    error_message = "`pitr_time` is only supported for classic instances, remove `pitr_time` or select a classic `plan`."
  }
}
