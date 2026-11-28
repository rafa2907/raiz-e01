locals {
  common_tags = {
    proyecto    = "raiz"
    equipo      = var.equipo
    sitio       = "NUBE"
    responsable = var.responsable
    expira      = var.fecha_expiracion
  }
  rg_name      = "raiz-${var.equipo}-nube-rg"
  storage_seed = substr(sha256("${local.rg_name}-${var.location}"), 0, 8)
}

resource "azurerm_resource_group" "nube" {
  name     = local.rg_name
  location = var.location
  tags     = local.common_tags
}

resource "azurerm_virtual_network" "nube" {
  name                = "raiz-${var.equipo}-nube-vnet"
  address_space       = ["10.20.0.0/16"]
  location            = azurerm_resource_group.nube.location
  resource_group_name = azurerm_resource_group.nube.name
  tags                = local.common_tags
}

resource "azurerm_subnet" "app" {
  name                 = "raiz-${var.equipo}-nube-snet-app"
  resource_group_name  = azurerm_resource_group.nube.name
  virtual_network_name = azurerm_virtual_network.nube.name
  address_prefixes     = ["10.20.1.0/24"]
}

resource "azurerm_subnet" "datos" {
  name                 = "raiz-${var.equipo}-nube-snet-datos"
  resource_group_name  = azurerm_resource_group.nube.name
  virtual_network_name = azurerm_virtual_network.nube.name
  address_prefixes     = ["10.20.2.0/24"]
}

resource "azurerm_subnet" "gestion" {
  name                 = "raiz-${var.equipo}-nube-snet-gestion"
  resource_group_name  = azurerm_resource_group.nube.name
  virtual_network_name = azurerm_virtual_network.nube.name
  address_prefixes     = ["10.20.15.0/24"]
}

resource "azurerm_public_ip" "app01" {
  name                = "raiz-${var.equipo}-nube-pip01"
  location            = azurerm_resource_group.nube.location
  resource_group_name = azurerm_resource_group.nube.name
  allocation_method   = "Static"
  sku                 = "Standard"
  domain_name_label   = "raiz-${var.equipo}-nube-${local.storage_seed}"
  tags                = local.common_tags
}

resource "azurerm_network_security_group" "app" {
  name                = "raiz-${var.equipo}-nube-nsg01"
  location            = azurerm_resource_group.nube.location
  resource_group_name = azurerm_resource_group.nube.name
  tags                = local.common_tags

  security_rule {
    name                       = "Allow-HTTPS"
    priority                   = 100
    direction                  = "Inbound"
    access                     = "Allow"
    protocol                   = "Tcp"
    source_port_range          = "*"
    destination_port_range     = "443"
    source_address_prefix      = "*"
    destination_address_prefix = "*"
  }

  security_rule {
    name                       = "Allow-HTTP-ACME"
    priority                   = 110
    direction                  = "Inbound"
    access                     = "Allow"
    protocol                   = "Tcp"
    source_port_range          = "*"
    destination_port_range     = "80"
    source_address_prefix      = "*"
    destination_address_prefix = "*"
  }

  security_rule {
    name                       = "Allow-WireGuard-VPN"
    priority                   = 120
    direction                  = "Inbound"
    access                     = "Allow"
    protocol                   = "Udp"
    source_port_range          = "*"
    destination_port_range     = "51820"
    source_address_prefix      = var.vpn_allowed_cidr
    destination_address_prefix = "*"
  }

  security_rule {
    name                       = "Allow-SSH-Admin"
    priority                   = 130
    direction                  = "Inbound"
    access                     = "Allow"
    protocol                   = "Tcp"
    source_port_range          = "*"
    destination_port_range     = "22"
    source_address_prefix      = var.ssh_allowed_cidr
    destination_address_prefix = "*"
  }
}

resource "azurerm_subnet_network_security_group_association" "app" {
  subnet_id                 = azurerm_subnet.app.id
  network_security_group_id = azurerm_network_security_group.app.id
}

resource "azurerm_network_interface" "app01" {
  name                = "raiz-${var.equipo}-nube-nic01"
  location            = azurerm_resource_group.nube.location
  resource_group_name = azurerm_resource_group.nube.name
  tags                = local.common_tags

  ip_configuration {
    name                          = "internal"
    subnet_id                     = azurerm_subnet.app.id
    private_ip_address_allocation = "Static"
    private_ip_address            = "10.20.1.10"
    public_ip_address_id          = azurerm_public_ip.app01.id
  }
}

resource "azurerm_linux_virtual_machine" "app01" {
  name                            = "raiz-${var.equipo}-nube-app01"
  computer_name                   = "nube-app01"
  resource_group_name             = azurerm_resource_group.nube.name
  location                        = azurerm_resource_group.nube.location
  size                            = var.vm_size
  admin_username                  = "raizadmin"
  disable_password_authentication = true
  network_interface_ids           = [azurerm_network_interface.app01.id]
  tags                            = local.common_tags

  admin_ssh_key {
    username   = "raizadmin"
    public_key = file(var.ssh_public_key_path)
  }

  os_disk {
    name                 = "raiz-${var.equipo}-nube-osdisk01"
    caching              = "ReadWrite"
    storage_account_type = "StandardSSD_LRS"
    disk_size_gb         = 30
  }

  source_image_reference {
    publisher = var.vm_image_publisher
    offer     = var.vm_image_offer
    sku       = var.vm_image_sku
    version   = var.vm_image_version
  }
}

resource "azurerm_storage_account" "respaldos" {
  name                            = "raize${replace(var.equipo, "e", "")}nube${local.storage_seed}"
  resource_group_name             = azurerm_resource_group.nube.name
  location                        = azurerm_resource_group.nube.location
  account_tier                    = "Standard"
  account_replication_type        = "LRS"
  min_tls_version                 = "TLS1_2"
  allow_nested_items_to_be_public = false
  tags                            = local.common_tags
}

resource "azurerm_storage_container" "respaldos_trazabilidad" {
  name                  = "respaldos-trazabilidad"
  storage_account_id    = azurerm_storage_account.respaldos.id
  container_access_type = "private"
}
