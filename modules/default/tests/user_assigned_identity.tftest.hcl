mock_provider "azurerm" {}

variables {
  name                = "aks-identity-test"
  location            = "westeurope"
  resource_group_name = "rg-identity-test"
  kubernetes_version  = "1.36.3"

  private_cluster_enabled = true
  private_dns_zone_id     = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-dns/providers/Microsoft.Network/privateDnsZones/privatelink.westeurope.azmk8s.io"

  aks_default_node_pool = {
    vm_size                        = "Standard_D4s_v5"
    cluster_auto_scaling_enabled   = true
    cluster_auto_scaling_min_count = 1
    cluster_auto_scaling_max_count = 3
  }

  aks_azure_active_directory_role_based_access_control = {
    admin_group_object_ids = ["00000000-0000-0000-0000-000000000001"]
    azure_rbac_enabled     = true
  }

  virtual_network = {
    id                  = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-identity-test/providers/Microsoft.Network/virtualNetworks/vnet-identity-test"
    name                = "vnet-identity-test"
    resource_group_name = "rg-identity-test"
    address_space       = ["10.0.0.0/16"]
    subnet = {
      name             = "snet-aks"
      address_prefixes = ["10.0.0.0/24"]
    }
  }
}

run "default_creates_identity" {
  command = plan

  override_resource {
    target          = azurerm_user_assigned_identity.aks_identity[0]
    override_during = plan
    values = {
      id           = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-identity-test/providers/Microsoft.ManagedIdentity/userAssignedIdentities/id-aks-identity-test"
      principal_id = "22222222-2222-2222-2222-222222222222"
    }
  }

  assert {
    condition     = length(azurerm_user_assigned_identity.aks_identity) == 1
    error_message = "Module must create the cluster identity when none is supplied."
  }

  assert {
    condition     = azurerm_kubernetes_cluster.default.identity[0].type == "UserAssigned"
    error_message = "Private cluster must use a user-assigned identity."
  }

  assert {
    condition     = azurerm_user_assigned_identity.aks_identity[0].name == "id-aks-identity-test"
    error_message = "Module-created identity must use the default name."
  }

  assert {
    condition     = contains(azurerm_kubernetes_cluster.default.identity[0].identity_ids, azurerm_user_assigned_identity.aks_identity[0].id)
    error_message = "Cluster must use the module-created identity."
  }

  assert {
    condition     = azurerm_role_assignment.aks_identity_network_contributor[0].principal_id == azurerm_user_assigned_identity.aks_identity[0].principal_id
    error_message = "Network Contributor must be granted to the module-created identity."
  }

  assert {
    condition     = output.cluster_identity_principal_id == azurerm_user_assigned_identity.aks_identity[0].principal_id
    error_message = "Output must expose the module-created identity's principal ID."
  }
}

run "supplied_identity_used" {
  command = plan

  variables {
    user_assigned_identity = {
      id           = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-identity-test/providers/Microsoft.ManagedIdentity/userAssignedIdentities/id-supplied"
      principal_id = "11111111-1111-1111-1111-111111111111"
    }
  }

  assert {
    condition     = length(azurerm_user_assigned_identity.aks_identity) == 0
    error_message = "Module must not create an identity when one is supplied."
  }

  assert {
    condition     = azurerm_kubernetes_cluster.default.identity[0].type == "UserAssigned"
    error_message = "Cluster must use a user-assigned identity."
  }

  assert {
    condition     = length(azurerm_kubernetes_cluster.default.identity[0].identity_ids) == 1 && contains(azurerm_kubernetes_cluster.default.identity[0].identity_ids, var.user_assigned_identity.id)
    error_message = "Cluster must use the supplied identity."
  }

  assert {
    condition     = azurerm_role_assignment.aks_identity_private_dns_zone_contributor[0].principal_id == var.user_assigned_identity.principal_id
    error_message = "Private DNS Zone Contributor must be granted to the supplied identity."
  }

  assert {
    condition     = azurerm_role_assignment.aks_identity_network_contributor[0].principal_id == var.user_assigned_identity.principal_id
    error_message = "Network Contributor must be granted to the supplied identity."
  }

  assert {
    condition     = output.cluster_identity_principal_id == var.user_assigned_identity.principal_id
    error_message = "Output must expose the supplied identity's principal ID."
  }
}

run "public_cluster_supplied_identity" {
  command = plan

  variables {
    private_cluster_enabled = false
    private_dns_zone_id     = null
    user_assigned_identity = {
      id           = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-identity-test/providers/Microsoft.ManagedIdentity/userAssignedIdentities/id-supplied"
      principal_id = "11111111-1111-1111-1111-111111111111"
    }
  }

  assert {
    condition     = length(azurerm_user_assigned_identity.aks_identity) == 0
    error_message = "Module must not create an identity when one is supplied."
  }

  assert {
    condition     = azurerm_kubernetes_cluster.default.identity[0].type == "UserAssigned"
    error_message = "Public cluster with a supplied identity must use UserAssigned."
  }

  assert {
    condition     = length(azurerm_kubernetes_cluster.default.identity[0].identity_ids) == 1 && contains(azurerm_kubernetes_cluster.default.identity[0].identity_ids, var.user_assigned_identity.id)
    error_message = "Public cluster must use the supplied identity."
  }
}

run "public_cluster_explicit_system_assigned" {
  command = plan

  variables {
    identity_type           = "SystemAssigned"
    private_cluster_enabled = false
    private_dns_zone_id     = null
  }

  override_resource {
    target          = azurerm_kubernetes_cluster.default
    override_during = plan
    values = {
      id          = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-identity-test/providers/Microsoft.ContainerService/managedClusters/aks-identity-test"
      kube_config = [{}]
      identity = {
        principal_id = "33333333-3333-3333-3333-333333333333"
        tenant_id    = "00000000-0000-0000-0000-000000000000"
      }
    }
  }

  assert {
    condition     = azurerm_kubernetes_cluster.default.identity[0].type == "SystemAssigned"
    error_message = "Explicit SystemAssigned must select the system-assigned identity."
  }

  assert {
    condition     = length(azurerm_user_assigned_identity.aks_identity) == 0
    error_message = "Public cluster with a system-assigned identity must not create an unused user-assigned identity."
  }

  assert {
    condition     = length(azurerm_kubernetes_cluster.default.identity[0].identity_ids) == 0
    error_message = "SystemAssigned must not attach user-assigned identities."
  }

  assert {
    condition     = output.cluster_identity_principal_id == "33333333-3333-3333-3333-333333333333"
    error_message = "Output must expose the system-assigned principal ID."
  }
}

run "public_cluster_default_user_assigned" {
  command = plan

  variables {
    private_cluster_enabled = false
    private_dns_zone_id     = null
  }

  override_resource {
    target          = azurerm_user_assigned_identity.aks_identity[0]
    override_during = plan
    values = {
      id           = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-identity-test/providers/Microsoft.ManagedIdentity/userAssignedIdentities/id-aks-identity-test"
      principal_id = "22222222-2222-2222-2222-222222222222"
    }
  }

  assert {
    condition     = length(azurerm_user_assigned_identity.aks_identity) == 1
    error_message = "Public clusters must also create a user-assigned identity by default."
  }

  assert {
    condition     = azurerm_kubernetes_cluster.default.identity[0].type == "UserAssigned" && contains(azurerm_kubernetes_cluster.default.identity[0].identity_ids, azurerm_user_assigned_identity.aks_identity[0].id)
    error_message = "Public clusters must use the module-created identity by default."
  }

  assert {
    condition     = length(azurerm_role_assignment.aks_identity_managed_vnet_network_contributor) == 1 && azurerm_role_assignment.aks_identity_managed_vnet_network_contributor[0].principal_id == azurerm_user_assigned_identity.aks_identity[0].principal_id
    error_message = "The identity must get Network Contributor on a module-created VNet."
  }
}

run "public_cluster_existing_vnet_no_network_role" {
  command = plan

  variables {
    private_cluster_enabled = false
    private_dns_zone_id     = null
    virtual_network = {
      is_existing         = true
      id                  = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-identity-test/providers/Microsoft.Network/virtualNetworks/vnet-identity-test"
      name                = "vnet-identity-test"
      resource_group_name = "rg-identity-test"
      subnet = {
        is_existing = true
        name        = "snet-aks"
      }
    }
  }

  override_data {
    target = data.azurerm_subnet.existing[0]
    values = {
      id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-identity-test/providers/Microsoft.Network/virtualNetworks/vnet-identity-test/subnets/snet-aks"
    }
  }

  assert {
    condition     = length(azurerm_role_assignment.aks_identity_managed_vnet_network_contributor) == 0 && length(azurerm_role_assignment.aks_identity_network_contributor) == 0
    error_message = "Network roles on an existing VNet must be managed by the caller."
  }
}

run "private_cluster_with_dns_no_duplicate_network_role" {
  command = plan

  assert {
    condition     = length(azurerm_role_assignment.aks_identity_network_contributor) == 1 && length(azurerm_role_assignment.aks_identity_managed_vnet_network_contributor) == 0
    error_message = "Private clusters with a custom DNS zone must keep the existing grant without a duplicate."
  }
}

run "private_cluster_system_assigned_without_custom_dns" {
  command = plan

  variables {
    identity_type       = "SystemAssigned"
    private_dns_zone_id = null
  }

  assert {
    condition     = azurerm_kubernetes_cluster.default.identity[0].type == "SystemAssigned" && length(azurerm_user_assigned_identity.aks_identity) == 0
    error_message = "Private networking alone must not select a user-assigned identity."
  }

  assert {
    condition     = length(azurerm_role_assignment.aks_identity_private_dns_zone_contributor) == 0 && length(azurerm_role_assignment.aks_identity_network_contributor) == 0 && length(azurerm_role_assignment.aks_identity_managed_vnet_network_contributor) == 0
    error_message = "Without a custom DNS zone, private DNS and network roles must be omitted."
  }
}

run "invalid_identity_type_rejected" {
  command = plan

  variables {
    identity_type = "Invalid"
  }

  expect_failures = [var.identity_type]
}

run "system_assigned_with_supplied_identity_rejected" {
  command = plan

  variables {
    identity_type           = "SystemAssigned"
    private_cluster_enabled = false
    private_dns_zone_id     = null
    user_assigned_identity = {
      id           = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-identity-test/providers/Microsoft.ManagedIdentity/userAssignedIdentities/id-supplied"
      principal_id = "11111111-1111-1111-1111-111111111111"
    }
  }

  expect_failures = [var.identity_type]
}

run "system_assigned_with_custom_dns_rejected" {
  command = plan

  variables {
    identity_type = "SystemAssigned"
  }

  expect_failures = [var.identity_type]
}
