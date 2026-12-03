# =============================
# Required Variables
# =============================
variable "aks_default_node_pool" {
  description = "(Required) Configuration for the default node pool in the AKS cluster."
  type = object({
    name            = optional(string, "default")
    vm_size         = string
    node_count      = optional(number, 1)
    zones           = optional(list(string), ["1", "2", "3"])
    max_pods        = optional(number, 120)
    labels          = optional(map(string), {})
    os_disk_size_gb = optional(number, null)
    os_disk_type    = optional(string, "Ephemeral")
    # WAF - Security: AzureLinux (Mariner) — minimale attack surface, CIS-hardened
    os_sku = optional(string, "AzureLinux")
    # WAF - Security: versleuteling op host-niveau voor alle node-data
    host_encryption_enabled        = optional(bool, true)
    cluster_auto_scaling_enabled   = optional(bool, false)
    cluster_auto_scaling_min_count = optional(number, null)
    cluster_auto_scaling_max_count = optional(number, null)
    node_public_ip_enabled         = optional(bool, false)
    # WAF - Reliability: alleen kritieke addons op system node pool
    only_critical_addons_enabled = optional(bool, true)
    upgrade_settings = optional(object({
      drain_timeout_in_minutes = number
      max_surge                = string
      }), {
      drain_timeout_in_minutes = 5
      max_surge                = "33%"
    })
  })
}

variable "kubernetes_version" {
  description = "(Required) The Kubernetes version to use for the AKS cluster. Value is effectively ignored if automatic_upgrade_channel is set to 'patch', 'stable', or 'rapid'."
  type        = string
}

variable "location" {
  description = "(Required) Azure region where resources will be created."
  type        = string
}

variable "name" {
  description = "(Required) The name of the AKS cluster."
  type        = string
}

variable "identity_type" {
  description = "(Optional) Control-plane identity type: UserAssigned or SystemAssigned, independent of private_cluster_enabled. Custom private DNS zones require UserAssigned."
  type        = string
  default     = "UserAssigned"
  nullable    = false

  validation {
    condition     = contains(["UserAssigned", "SystemAssigned"], var.identity_type)
    error_message = "identity_type must be UserAssigned or SystemAssigned."
  }

  validation {
    condition     = var.identity_type != "SystemAssigned" || var.user_assigned_identity == null
    error_message = "user_assigned_identity cannot be supplied when identity_type is SystemAssigned."
  }

  validation {
    condition     = var.identity_type != "SystemAssigned" || !(var.private_cluster_enabled && var.private_dns_zone_id != null)
    error_message = "A private cluster with a custom private DNS zone requires identity_type = UserAssigned."
  }
}

variable "identity_name" {
  description = "(Optional) Override for the user-assigned managed identity name. Defaults to `id-<name>` per Azure CAF naming conventions. Ignored when identity_type is SystemAssigned or user_assigned_identity is set."
  type        = string
  default     = null
}

variable "user_assigned_identity" {
  description = "(Optional) Existing user-assigned managed identity used as the cluster identity. Requires identity_type = UserAssigned. When null, the module creates one if identity_type is UserAssigned."
  type = object({
    id           = string
    principal_id = string
  })
  default = null
}

variable "resource_group_name" {
  description = "(Required) Name of the resource group where resources will be created."
  type        = string
}

variable "virtual_network" {
  description = "(Required) Virtual network configuration for the AKS cluster. If is_existing is true, id must be provided."
  type = object({
    is_existing         = optional(bool, false)
    id                  = optional(string)
    name                = string
    resource_group_name = string
    address_space       = optional(list(string), [])
    peerings            = optional(list(string), [])
    subnet = optional(object({
      is_existing       = optional(bool, false)
      name              = string
      address_prefixes  = optional(list(string), [])
      service_endpoints = optional(list(string), ["Microsoft.Storage", "Microsoft.KeyVault", "Microsoft.ContainerRegistry"])
    }))
  })
  validation {
    condition = (
      (try(var.virtual_network.is_existing, false) == false) ||
      (try(var.virtual_network.is_existing, false) == true && try(var.virtual_network.id, "") != "")
    )
    error_message = "When 'virtual_network.is_existing' is true, 'virtual_network.id' must be provided."
  }
}

# =============================
# Optional Variables
# =============================
variable "aks_additional_node_pools" {
  description = "(Optional) Map of additional node pools to create for the AKS cluster."
  type = map(object({
    vm_size                     = string
    node_count                  = optional(number, 1)
    zones                       = optional(list(string), ["1", "3"])
    mode                        = optional(string, "System")
    max_pods                    = optional(number, 120)
    labels                      = optional(map(string), {})
    taints                      = optional(list(string), [])
    spot_node                   = optional(bool, false)
    spot_max_price              = optional(number, null)
    eviction_policy             = optional(string, null)
    os_disk_size_gb             = optional(number, null)
    os_disk_type                = optional(string, "Ephemeral")
    temporary_name_for_rotation = optional(string, null)
    # WAF - Security: AzureLinux (Mariner) — minimale attack surface, CIS-hardened
    os_sku = optional(string, "AzureLinux")
    # WAF - Security: versleuteling op host-niveau voor alle node-data
    host_encryption_enabled        = optional(bool, true)
    cluster_auto_scaling_enabled   = optional(bool, false)
    cluster_auto_scaling_min_count = optional(number, null)
    cluster_auto_scaling_max_count = optional(number, null)
    node_public_ip_enabled         = optional(bool, false)
    upgrade_settings = optional(object({
      drain_timeout_in_minutes = number
      max_surge                = string
      }), {
      drain_timeout_in_minutes = 5
      max_surge                = "33%"
    })
  }))
  default = {}
}

variable "aks_authorized_ip_ranges" {
  description = "(Optional) List of authorized IP ranges for API server access. For security compliance, specify your organization's IP ranges."
  type        = list(string)
  default     = ["10.0.0.0/8", "172.16.0.0/12", "192.168.0.0/16"]
  validation {
    condition = length(var.aks_authorized_ip_ranges) == 0 || alltrue([
      for cidr in var.aks_authorized_ip_ranges : can(cidrhost(cidr, 0))
    ])
    error_message = "All IP ranges must be valid CIDR blocks."
  }
}

variable "aks_audit_categories" {
  description = "(Optional) List of audit categories to enable for the AKS cluster. This is recommended for security compliance."
  type        = list(string)
  default     = ["kube-apiserver", "kube-audit", "kube-audit-admin", "kube-controller-manager", "kube-scheduler", "cluster-autoscaler", "guard", "csi-azuredisk-controller", "csi-azurefile-controller", "csi-snapshot-controller"]
}

variable "aks_azure_active_directory_role_based_access_control" {
  description = "(Optional) Azure Active Directory integration for RBAC. Required when local_account_disabled is true."
  type = object({
    admin_group_object_ids = list(string)
    azure_rbac_enabled     = bool
    tenant_id              = optional(string)
  })
  default = null
}

variable "azure_policy_enabled" {
  description = "(Optional) Should the Azure Policy Add-On be enabled? For more details please visit Understand Azure Policy for Azure Kubernetes Service. Defaults to true."
  type        = bool
  default     = true
}

variable "disk_encryption_set_id" {
  description = "(Optional) The ID of the Disk Encryption Set which should be used for the Nodes and Volumes. More information can be found in the documentation."
  type        = string
  default     = null
}

variable "enable_audit_logs" {
  description = "(Optional) Enable audit logs for security compliance. This is recommended for production clusters."
  type        = bool
  default     = true
}

variable "key_vault_secrets_provider" {
  description = "(Optional) Key Vault Secrets Provider configuration for enhanced secret management."
  type = object({
    secret_rotation_enabled  = bool
    secret_rotation_interval = string
  })
  default = {
    secret_rotation_enabled  = true
    secret_rotation_interval = "2m"
  }
}

variable "automatic_upgrade_channel" {
  description = "(Optional) The automatic upgrade channel for the AKS cluster. Use 'none' to ensure the version (including patch versions) are fully managed by code. Using patch, stable or rapid will likely cause drift, because AKS auto-upgrade policy can conflict with the version pinned in code. "
  type        = string
  default     = "none"
  validation {
    condition     = contains(["none", "patch", "rapid", "node-image", "stable"], var.automatic_upgrade_channel)
    error_message = "The upgrade channel type is invalid. Valid values: none, patch, rapid, node-image, stable."
  }
}

variable "dns_prefix" {
  description = "(Optional) The DNS prefix for the AKS cluster. This will be used to create the DNS records."
  type        = string
  default     = null
}

variable "microsoft_defender_enabled" {
  description = "(Optional) Enable Microsoft Defender for Containers"
  type        = bool
  default     = false
}

variable "microsoft_defender_log_analytics_workspace_id" {
  description = "(Optional) Dedicated Defender workspace ID. Defaults to the AKS monitoring workspace when omitted."
  type        = string
  default     = null
  validation {
    condition     = var.microsoft_defender_log_analytics_workspace_id == null || can(regex("(?i)^/subscriptions/[^/]+/resourcegroups/[^/]+/providers/microsoft.operationalinsights/workspaces/[^/]+$", var.microsoft_defender_log_analytics_workspace_id))
    error_message = "Provide a Log Analytics workspace resource ID or null."
  }
}

variable "oms_agent_enabled" {
  description = "(Optional) Enable the OMS agent (Container Insights) for container log collection. Disable when using an alternative log collector such as Grafana Alloy."
  type        = bool
  default     = true
}

variable "existing_log_analytics_workspace_id" {
  description = "(Optional) ID of existing Log Analytics workspace to use for AKS monitoring. If not provided, a new workspace will be created."
  type        = string
  default     = null
}

variable "log_analytics_destination_type" {
  description = "(Optional) Possible values are AzureDiagnostics and Dedicated. When set to Dedicated, logs sent to a Log Analytics workspace will go into resource specific tables, instead of the legacy AzureDiagnostics table."
  type        = string
  default     = "Dedicated"
}

variable "image_cleaner_enabled" {
  description = "(Optional) Enable image cleaner to remove unused images from the AKS cluster."
  type        = bool
  default     = true
}

variable "image_cleaner_interval_hours" {
  description = "(Optional) Interval in hours for the image cleaner to run."
  type        = number
  default     = 48
}

variable "loadbalancer_ips" {
  description = "(Optional) The loadbalancer IP address(es) of the public ingress controller. If not provided, an azurerm_public_ip will be created."
  type        = list(string)
  default     = []
}

variable "local_account_disabled" {
  description = "(Optional) Disable local accounts for security compliance. Defaults to true (WAF - Security: geen lokale admin accounts)."
  type        = bool
  # WAF - Security: lokale accounts uitschakelen, Azure AD RBAC gebruiken
  default = true

  validation {
    condition = (
      var.local_account_disabled == false ||
      (var.local_account_disabled == true &&
        var.aks_azure_active_directory_role_based_access_control != null &&
      length(var.aks_azure_active_directory_role_based_access_control.admin_group_object_ids) > 0)
    )
    error_message = "When 'local_account_disabled' is true, 'aks_azure_active_directory_role_based_access_control' must be configured with valid 'admin_group_object_ids'."
  }
}

variable "network_profile" {
  description = "(Optional) Network configuration for the AKS cluster."
  type = object({
    network_plugin = optional(string, "azure")
    # network_plugin_mode: 'overlay' voor Azure CNI Overlay, null voor klassieke Azure CNI of BYO CNI.
    # Wordt automatisch genegeerd bij BYO CNI (network_plugin = "none").
    network_plugin_mode = optional(string, null)
    # network_data_plane: 'azure' (default) of 'cilium' voor eBPF-gebaseerd dataplane.
    # WAF - Security: Cilium biedt network policy enforcement op kernel-niveau via eBPF.
    network_data_plane = optional(string, "azure")
    # network_policy: wordt automatisch null bij BYO CNI (network_plugin = "none").
    network_policy    = optional(string, "calico")
    load_balancer_sku = optional(string, "standard")
    ip_versions       = optional(list(string), ["IPv4"])
    outbound_type     = optional(string, "loadBalancer")
    dns_service_ip    = optional(string, null)
    service_cidr      = optional(string, null)
    # pod_cidr: verplicht bij Azure CNI Overlay of kubenet. Wordt genegeerd bij BYO CNI.
    pod_cidr = optional(string, null)
    # advanced_networking: alleen beschikbaar wanneer network_plugin = 'azure' en network_data_plane = 'cilium'.
    # WAF - Security: schakel observability en security in voor diepgaand netwerk-inzicht.
    advanced_networking = optional(object({
      observability_enabled = optional(bool, false)
      security_enabled      = optional(bool, false)
    }), null)
  })
  default = {
    network_plugin      = "azure"
    network_plugin_mode = null
    network_data_plane  = "azure"
    network_policy      = "calico"
    load_balancer_sku   = "standard"
    ip_versions         = ["IPv4"]
    outbound_type       = "loadBalancer"
    dns_service_ip      = null
    service_cidr        = null
    pod_cidr            = null
    advanced_networking = null
  }
  validation {
    condition = (
      var.network_profile.network_data_plane != "cilium" ||
      var.network_profile.network_plugin == "azure"
    )
    error_message = "When 'network_data_plane' is 'cilium', 'network_plugin' must be 'azure'."
  }
  validation {
    condition = (
      var.network_profile.network_policy != "cilium" ||
      var.network_profile.network_data_plane == "cilium"
    )
    error_message = "When 'network_policy' is 'cilium', 'network_data_plane' must also be set to 'cilium'."
  }
  validation {
    condition = (
      var.network_profile.network_plugin_mode == null ||
      var.network_profile.network_plugin_mode == "overlay"
    )
    error_message = "The only valid value for 'network_plugin_mode' is 'overlay'."
  }
  validation {
    condition = (
      var.network_profile.advanced_networking == null ||
      (var.network_profile.network_plugin == "azure" && var.network_profile.network_data_plane == "cilium")
    )
    error_message = "'advanced_networking' can only be configured when 'network_plugin' is 'azure' and 'network_data_plane' is 'cilium'."
  }
  validation {
    condition = (
      var.network_profile.pod_cidr == null ||
      var.network_profile.network_plugin_mode == "overlay"
    )
    error_message = "'pod_cidr' can only be set when 'network_plugin_mode' is 'overlay'. Without overlay mode, pod IPs are allocated from the node subnet."
  }
  validation {
    condition     = contains(["azure", "cilium"], var.network_profile.network_data_plane)
    error_message = "'network_data_plane' must be either 'azure' or 'cilium'."
  }
  validation {
    condition     = contains(["azure", "kubenet", "none"], var.network_profile.network_plugin)
    error_message = "'network_plugin' must be one of: 'azure', 'kubenet', 'none'."
  }
  validation {
    condition     = contains(["standard", "basic"], var.network_profile.load_balancer_sku)
    error_message = "'load_balancer_sku' must be either 'standard' or 'basic'. WAF recommends 'standard'."
  }
  validation {
    condition = contains(
      ["loadBalancer", "userDefinedRouting", "managedNATGateway", "userAssignedNATGateway"],
      var.network_profile.outbound_type
    )
    error_message = "'outbound_type' must be one of: 'loadBalancer', 'userDefinedRouting', 'managedNATGateway', 'userAssignedNATGateway'."
  }
}

variable "oidc_issuer_enabled" {
  description = "(Optional) Enable OIDC issuer for the AKS cluster."
  type        = bool
  default     = true
}

variable "private_cluster_enabled" {
  description = "(Optional) Enable private cluster mode for the AKS cluster."
  type        = bool
  default     = false
}

variable "private_dns_zone_id" {
  description = "(Optional) ID of the private DNS zone to use for the AKS cluster. Required if private_cluster_enabled is true."
  type        = string
  default     = null
}

variable "role_based_access_control_enabled" {
  description = "(Optional) Enable role-based access control (RBAC) for the AKS cluster. This is recommended for security compliance."
  type        = bool
  default     = true
}

variable "sku_tier" {
  description = "(Optional) The SKU tier for the AKS cluster. Standard is recommended for production Haven clusters."
  type        = string
  default     = "Standard"
  validation {
    condition     = contains(["Free", "Standard", "Premium"], var.sku_tier)
    error_message = "SKU tier must be one of: Free, Standard, Premium."
  }
}

variable "storage_profile" {
  description = "(Optional) Storage profile configuration for the AKS cluster."
  type = object({
    blob_driver_enabled         = optional(bool, false)
    disk_driver_enabled         = optional(bool, true)
    file_driver_enabled         = optional(bool, true)
    snapshot_controller_enabled = optional(bool, true)
  })
  default = {}
}

variable "tags" {
  description = "(Optional) A map of tags to assign to all resources."
  type        = map(string)
  default = {
    deployment_method = "terraform"
    module_name       = "module-haven-cluster-azure-digilab"
  }
}

variable "workload_autoscaler_profile" {
  description = "(Optional) Workload autoscaler profile for the AKS cluster. Omitted when null or both autoscalers are disabled to prevent perpetual changes."
  type = object({
    keda_enabled                    = optional(bool, false)
    vertical_pod_autoscaler_enabled = optional(bool, false)
  })
  default = null
}

variable "workload_identity_enabled" {
  description = "(Optional) Enable workload identity for the AKS cluster."
  type        = bool
  default     = true
}

# WAF - Operational Excellence: node OS upgrade channel
variable "node_os_upgrade_channel" {
  description = "(Optional) The upgrade channel for the nodes in the AKS cluster. Possible values are Unmanaged, SecurityPatch, NodeImage and None. Defaults to NodeImage."
  type        = string
  default     = "NodeImage"

  validation {
    condition     = contains(["Unmanaged", "SecurityPatch", "NodeImage", "None"], var.node_os_upgrade_channel)
    error_message = "The node upgrade channel type is invalid. Valid values: Unmanaged, SecurityPatch, NodeImage, None."
  }
}

# WAF - Reliability: cluster autoscaler expander strategie
variable "auto_scaler_profile_expander" {
  description = "(Optional) Expander to use for the cluster autoscaler. Possible values are least-waste, priority, most-pods and random. Defaults to priority."
  type        = string
  default     = "priority"

  validation {
    condition     = contains(["least-waste", "priority", "most-pods", "random"], var.auto_scaler_profile_expander)
    error_message = "The auto scaler expander type is invalid."
  }
}

# WAF - Reliability: nodes met lokale storage worden niet verwijderd door autoscaler
variable "skip_nodes_with_local_storage" {
  description = "(Optional) If true, the cluster autoscaler will not remove nodes with local storage. Defaults to true."
  type        = bool
  default     = true
}

# WAF - Operational Excellence: Prometheus metrics collectie via Azure Monitor
variable "prometheus_enabled" {
  description = "(Optional) Enable Azure Monitor managed Prometheus for metrics collection. Defaults to false."
  type        = bool
  default     = false
}

# Optionele override voor de node resource group naam
variable "node_resource_group" {
  description = "(Optional) Name of the node resource group. Defaults to '{resource_group_name}-nodes'."
  type        = string
  default     = null
}

# WAF - Operational Excellence: aanpasbare update timeout om state lock te voorkomen bij pipeline timeout
variable "timeouts_update" {
  description = "(Optional) Used when updating the Kubernetes Cluster. Defaults to 120 minutes (lager dan Azure DevOps pipeline timeout om state lock te voorkomen)."
  type        = string
  default     = "120m"
}

# WAF - Reliability: onderhoudsvensters voor de automatische node-OS- en patch-upgrades.
variable "maintenance_window_node_os" {
  description = "(Optional) Onderhoudsvenster voor node OS-upgrades (NodeImage/SecurityPatch). Null = geen beperking."
  type = object({
    frequency    = string           # "Daily" | "Weekly" | "AbsoluteMonthly" | "RelativeMonthly"
    interval     = number           # herhaling, bijv. 1 = elke dag/week
    duration     = number           # duur in uren (4-24)
    start_time   = optional(string) # "HH:MM" in de timezone van utc_offset
    utc_offset   = optional(string, "+00:00")
    day_of_week  = optional(string) # vereist bij frequency = "Weekly"
    day_of_month = optional(number) # vereist bij frequency = "AbsoluteMonthly"
    week_index   = optional(string) # vereist bij frequency = "RelativeMonthly"
  })
  default = null
}

variable "maintenance_window_auto_upgrade" {
  description = "(Optional) Onderhoudsvenster voor de cluster-auto-upgrade (patch/stable/rapid/node-image). Null = geen beperking."
  type = object({
    frequency    = string
    interval     = number
    duration     = number
    start_time   = optional(string)
    utc_offset   = optional(string, "+00:00")
    day_of_week  = optional(string)
    day_of_month = optional(number)
    week_index   = optional(string)
  })
  default = null
}

variable "node_provisioning_profile" {
  description = "(Optional) Node provisioning profile. mode 'Auto' enables Node Autoprovision (NIM/Karpenter); 'Manual' uses traditional node pools."
  type = object({
    mode               = optional(string, "Manual")
    default_node_pools = optional(string, "Auto")
  })
  default = {}
  validation {
    condition     = contains(["Auto", "Manual"], var.node_provisioning_profile.mode)
    error_message = "node_provisioning_profile.mode must be 'Auto' or 'Manual'."
  }
  validation {
    condition     = contains(["Auto", "None"], var.node_provisioning_profile.default_node_pools)
    error_message = "node_provisioning_profile.default_node_pools must be 'Auto' or 'None'."
  }
}
