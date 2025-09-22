terraform {
  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 3.0"
    }
    random = {
      source  = "hashicorp/random"
      version = "~> 3.1"
    }
  }
}

provider "azurerm" {
  features {}
}

# Get current client configuration
data "azurerm_client_config" "current" {}

# Resource Group
resource "azurerm_resource_group" "main" {
  name     = "rg-demo-networking"
  location = "East US"

  tags = {
    Environment = "Demo"
    Project     = "Azure-Networking-Demo"
  }
}

# Primary Virtual Network
resource "azurerm_virtual_network" "main" {
  name                = "vnet-demo"
  address_space       = ["10.0.0.0/16"]
  location            = azurerm_resource_group.main.location
  resource_group_name = azurerm_resource_group.main.name

  tags = {
    Name = "demo-vnet"
  }
}

# Public Subnet with Service Endpoint
resource "azurerm_subnet" "public" {
  name                 = "subnet-public"
  resource_group_name  = azurerm_resource_group.main.name
  virtual_network_name = azurerm_virtual_network.main.name
  address_prefixes     = ["10.0.1.0/24"]
  service_endpoints    = ["Microsoft.Storage"]
}

# Private Subnet with Service Endpoint
resource "azurerm_subnet" "private" {
  name                 = "subnet-private"
  resource_group_name  = azurerm_resource_group.main.name
  virtual_network_name = azurerm_virtual_network.main.name
  address_prefixes     = ["10.0.2.0/24"]
  service_endpoints    = ["Microsoft.Storage"]
}

# Subnet for Application Gateway
resource "azurerm_subnet" "app_gateway" {
  name                 = "subnet-app-gateway"
  resource_group_name  = azurerm_resource_group.main.name
  virtual_network_name = azurerm_virtual_network.main.name
  address_prefixes     = ["10.0.3.0/24"]
}

# Network Security Group for bastion
resource "azurerm_network_security_group" "bastion" {
  name                = "nsg-bastion"
  location            = azurerm_resource_group.main.location
  resource_group_name = azurerm_resource_group.main.name

  security_rule {
    name                       = "SSH"
    priority                   = 1001
    direction                  = "Inbound"
    access                     = "Allow"
    protocol                   = "Tcp"
    source_port_range          = "*"
    destination_port_range     = "22"
    source_address_prefix      = "*"  # Replace with YOUR_IP/32 for security
    destination_address_prefix = "*"
  }

  security_rule {
    name                       = "HTTP"
    priority                   = 1002
    direction                  = "Inbound"
    access                     = "Allow"
    protocol                   = "Tcp"
    source_port_range          = "*"
    destination_port_range     = "80"
    source_address_prefix      = "*"
    destination_address_prefix = "*"
  }

  tags = {
    Name = "demo-nsg-bastion"
  }
}

# Network Security Group for private subnet
resource "azurerm_network_security_group" "private" {
  name                = "nsg-private"
  location            = azurerm_resource_group.main.location
  resource_group_name = azurerm_resource_group.main.name

  security_rule {
    name                       = "SSH_from_public"
    priority                   = 1001
    direction                  = "Inbound"
    access                     = "Allow"
    protocol                   = "Tcp"
    source_port_range          = "*"
    destination_port_range     = "22"
    source_address_prefix      = "10.0.1.0/24"
    destination_address_prefix = "*"
  }

  security_rule {
    name                        = "SpringBoot"
    priority                    = 1002
    direction                   = "Inbound"
    access                      = "Allow"
    protocol                    = "Tcp"
    source_port_range           = "*"
    destination_port_range      = "8080"
    source_address_prefix       = "10.0.0.0/16"
    destination_address_prefix  = "*"
  }

  security_rule {
    name                        = "AppGatewayToSpringBoot"
    priority                    = 1003
    direction                   = "Inbound"
    access                      = "Allow"
    protocol                    = "Tcp"
    source_port_range           = "*"
    destination_port_range      = "8080"
    source_address_prefix       = "10.0.3.0/24"
    destination_address_prefix  = "*"
  }

  security_rule {
    name                        = "AllowSecondaryVNet"
    priority                    = 1004
    direction                   = "Inbound"
    access                      = "Allow"
    protocol                    = "*"
    source_port_range           = "*"
    destination_port_range      = "*"
    source_address_prefix       = "10.1.0.0/16"
    destination_address_prefix  = "*"
  }

  tags = {
    Name = "demo-nsg-private"
  }
}

# Network Security Group for Application Gateway subnet
resource "azurerm_network_security_group" "app_gateway" {
  name                = "nsg-app-gateway"
  location            = azurerm_resource_group.main.location
  resource_group_name = azurerm_resource_group.main.name

  security_rule {
    name                       = "HTTP"
    priority                   = 1001
    direction                  = "Inbound"
    access                     = "Allow"
    protocol                   = "Tcp"
    source_port_range          = "*"
    destination_port_range     = "80"
    source_address_prefix      = "*"
    destination_address_prefix = "*"
  }

  security_rule {
    name                       = "AppGWManagement"
    priority                   = 1002
    direction                  = "Inbound"
    access                     = "Allow"
    protocol                   = "Tcp"
    source_port_range          = "*"
    destination_port_range     = "65200-65535"
    source_address_prefix      = "GatewayManager"
    destination_address_prefix = "*"
  }

  tags = {
    Name = "demo-nsg-app-gateway"
  }
}

# Associate NSGs with subnets
resource "azurerm_subnet_network_security_group_association" "public" {
  subnet_id                 = azurerm_subnet.public.id
  network_security_group_id = azurerm_network_security_group.bastion.id
}

resource "azurerm_subnet_network_security_group_association" "private" {
  subnet_id                 = azurerm_subnet.private.id
  network_security_group_id = azurerm_network_security_group.private.id
}

resource "azurerm_subnet_network_security_group_association" "app_gateway" {
  subnet_id                 = azurerm_subnet.app_gateway.id
  network_security_group_id = azurerm_network_security_group.app_gateway.id
}

# Public IP for bastion
resource "azurerm_public_ip" "bastion" {
  name                = "pip-bastion-demo"
  resource_group_name = azurerm_resource_group.main.name
  location            = azurerm_resource_group.main.location
  allocation_method   = "Static"
  sku                 = "Standard"

  tags = {
    Name = "demo-bastion-public-ip"
  }
}

# Public IP for NAT Gateway
resource "azurerm_public_ip" "nat" {
  name                = "pip-nat-demo"
  resource_group_name = azurerm_resource_group.main.name
  location            = azurerm_resource_group.main.location
  allocation_method   = "Static"
  sku                 = "Standard"

  tags = {
    Name = "demo-nat-public-ip"
  }
}

# Public IP for Application Gateway
resource "azurerm_public_ip" "app_gateway" {
  name                = "pip-app-gateway-demo"
  resource_group_name = azurerm_resource_group.main.name
  location            = azurerm_resource_group.main.location
  allocation_method   = "Static"
  sku                 = "Standard"

  tags = {
    Name = "demo-app-gateway-public-ip"
  }
}

# NAT Gateway
resource "azurerm_nat_gateway" "main" {
  name                    = "nat-gateway-demo"
  location                = azurerm_resource_group.main.location
  resource_group_name     = azurerm_resource_group.main.name
  sku_name                = "Standard"
  idle_timeout_in_minutes = 10

  tags = {
    Name = "demo-nat-gateway"
  }
}

# Associate public IP with NAT Gateway
resource "azurerm_nat_gateway_public_ip_association" "main" {
  nat_gateway_id       = azurerm_nat_gateway.main.id
  public_ip_address_id = azurerm_public_ip.nat.id
}

# Associate NAT Gateway with private subnet
resource "azurerm_subnet_nat_gateway_association" "main" {
  subnet_id      = azurerm_subnet.private.id
  nat_gateway_id = azurerm_nat_gateway.main.id
}

# Network Interface for bastion
resource "azurerm_network_interface" "bastion" {
  name                = "nic-bastion-demo"
  location            = azurerm_resource_group.main.location
  resource_group_name = azurerm_resource_group.main.name

  ip_configuration {
    name                          = "internal"
    subnet_id                     = azurerm_subnet.public.id
    private_ip_address_allocation = "Dynamic"
    public_ip_address_id          = azurerm_public_ip.bastion.id
  }
}

# Network Interface for private VM
resource "azurerm_network_interface" "private" {
  name                = "nic-private-demo"
  location            = azurerm_resource_group.main.location
  resource_group_name = azurerm_resource_group.main.name

  ip_configuration {
    name                          = "internal"
    subnet_id                     = azurerm_subnet.private.id
    private_ip_address_allocation = "Dynamic"
  }
}

# Random ID for storage account naming
resource "random_id" "storage" {
  byte_length = 4
}

# Storage Account
resource "azurerm_storage_account" "demo" {
  name                     = "demostorage${random_id.storage.hex}"
  resource_group_name      = azurerm_resource_group.main.name
  location                 = azurerm_resource_group.main.location
  account_tier             = "Standard"
  account_replication_type = "LRS"
  public_network_access_enabled = true  # Set to false after private endpoint validation

  tags = {
    Name = "demo-storage-account"
  }
}

# Role assignment for Storage Blob Data Contributor
resource "azurerm_role_assignment" "storage_contributor" {
  scope                = azurerm_storage_account.demo.id
  role_definition_name = "Storage Blob Data Contributor"
  principal_id         = data.azurerm_client_config.current.object_id
}

# Storage Container
resource "azurerm_storage_container" "demo" {
  name                  = "demo-files"
  storage_account_name  = azurerm_storage_account.demo.name
  container_access_type = "private"
  depends_on = [azurerm_role_assignment.storage_contributor]
}

# Sample files
resource "azurerm_storage_blob" "sample1" {
  name                   = "readme.txt"
  storage_account_name   = azurerm_storage_account.demo.name
  storage_container_name = azurerm_storage_container.demo.name
  type                   = "Block"
  source_content         = "Hello from Azure Storage via Private Endpoint!"
  depends_on = [azurerm_storage_container.demo]
}

# Private DNS Zone for Storage Account
resource "azurerm_private_dns_zone" "storage" {
  name                = "privatelink.blob.core.windows.net"
  resource_group_name = azurerm_resource_group.main.name
}

# Link DNS zone to VNet
resource "azurerm_private_dns_zone_virtual_network_link" "storage" {
  name                  = "storage-dns-link"
  resource_group_name   = azurerm_resource_group.main.name
  private_dns_zone_name = azurerm_private_dns_zone.storage.name
  virtual_network_id    = azurerm_virtual_network.main.id
}

# Private Endpoint
resource "azurerm_private_endpoint" "storage" {
  name                = "pe-storage-demo"
  location            = azurerm_resource_group.main.location
  resource_group_name = azurerm_resource_group.main.name
  subnet_id           = azurerm_subnet.private.id

  private_service_connection {
    name                           = "storage-connection"
    private_connection_resource_id = azurerm_storage_account.demo.id
    subresource_names              = ["blob"]
    is_manual_connection           = false
  }

  private_dns_zone_group {
    name                 = "storage-dns-zone-group"
    private_dns_zone_ids = [azurerm_private_dns_zone.storage.id]
  }

  tags = {
    Name = "demo-storage-private-endpoint"
  }
}

# Bastion VM
resource "azurerm_linux_virtual_machine" "bastion" {
  name                = "vm-bastion-demo"
  resource_group_name = azurerm_resource_group.main.name
  location            = azurerm_resource_group.main.location
  size                = "Standard_B1s"
  admin_username      = "azureuser"
  disable_password_authentication = true

  network_interface_ids = [
    azurerm_network_interface.bastion.id,
  ]

  admin_ssh_key {
    username   = "azureuser"
    public_key = file("~/.ssh/id_rsa.pub")
  }

  os_disk {
    caching              = "ReadWrite"
    storage_account_type = "Premium_LRS"
  }

  source_image_reference {
    publisher = "Canonical"
    offer     = "0001-com-ubuntu-server-jammy"
    sku       = "22_04-lts-gen2"
    version   = "latest"
  }

  custom_data = base64encode(<<-EOF
#!/bin/bash
apt update
apt install -y nginx
systemctl start nginx
systemctl enable nginx

cat > /var/www/html/index.html << HTML
<h1>Azure Bastion Host</h1>
<p><strong>VNet:</strong> vnet-demo</p>
<p><strong>Subnet:</strong> Public (10.0.1.0/24)</p>
<p><strong>Private IP:</strong> $(hostname -I | tr -d ' ')
<p><strong>Hostname:</strong> $(hostname)</p>
<p><strong>Purpose:</strong> Bastion for SSH access to private VMs</p>
<p><strong>Accessible from:</strong> Public internet</p>
<hr>
<p><em>Generated at: $(date)</em></p>
HTML
EOF
  )

  tags = {
    Name = "demo-bastion-vm"
  }
}

# Private VM with Spring Boot
resource "azurerm_linux_virtual_machine" "private" {
  name                = "vm-private-demo"
  resource_group_name = azurerm_resource_group.main.name
  location            = azurerm_resource_group.main.location
  size                = "Standard_B1s"
  admin_username      = "azureuser"
  disable_password_authentication = true

  network_interface_ids = [
    azurerm_network_interface.private.id,
  ]

  admin_ssh_key {
    username   = "azureuser"
    public_key = file("~/.ssh/id_rsa.pub")
  }

  os_disk {
    caching              = "ReadWrite"
    storage_account_type = "Premium_LRS"
  }

  source_image_reference {
    publisher = "Canonical"
    offer     = "0001-com-ubuntu-server-jammy"
    sku       = "22_04-lts-gen2"
    version   = "latest"
  }

  custom_data = base64encode(templatefile("${path.module}/spring-boot-setup.sh", {
    storage_account_name = azurerm_storage_account.demo.name
    container_name       = azurerm_storage_container.demo.name
    vnet_name           = azurerm_virtual_network.main.name
    resource_group      = azurerm_resource_group.main.name
  }))

  tags = {
    Name = "demo-private-vm"
  }

  depends_on = [
    azurerm_private_endpoint.storage,
    azurerm_storage_blob.sample1
  ]
}

# Application Gateway
resource "azurerm_application_gateway" "main" {
  name                = "ag-demo"
  resource_group_name = azurerm_resource_group.main.name
  location            = azurerm_resource_group.main.location

  sku {
    name     = "Standard_v2"
    tier     = "Standard_v2"
    capacity = 1
  }

  gateway_ip_configuration {
    name      = "gateway-ip-config"
    subnet_id = azurerm_subnet.app_gateway.id
  }

  frontend_port {
    name = "frontend-port"
    port = 80
  }

  frontend_ip_configuration {
    name                 = "frontend-ip-config"
    public_ip_address_id = azurerm_public_ip.app_gateway.id
  }

  backend_address_pool {
    name = "backend-pool"
    ip_addresses = [azurerm_network_interface.private.private_ip_address]
  }

  backend_http_settings {
    name                  = "backend-http-settings"
    cookie_based_affinity = "Disabled"
    path                  = "/"
    port                  = 8080
    protocol              = "Http"
    request_timeout       = 60
    probe_name            = "health-probe"
  }

  http_listener {
    name                           = "http-listener"
    frontend_ip_configuration_name = "frontend-ip-config"
    frontend_port_name             = "frontend-port"
    protocol                       = "Http"
  }

  request_routing_rule {
    name                       = "routing-rule"
    rule_type                  = "Basic"
    http_listener_name         = "http-listener"
    backend_address_pool_name  = "backend-pool"
    backend_http_settings_name = "backend-http-settings"
    priority                   = 1
  }

  probe {
    name                = "health-probe"
    protocol            = "Http"
    path                = "/health"
    host                = azurerm_network_interface.private.private_ip_address
    interval            = 30
    timeout             = 30
    unhealthy_threshold = 3
    match {
      status_code = ["200"]
    }
  }

  tags = {
    Name = "demo-application-gateway"
  }
}

# Secondary Virtual Network
resource "azurerm_virtual_network" "secondary" {
  name                = "vnet-secondary"
  address_space       = ["10.1.0.0/16"]
  location            = azurerm_resource_group.main.location
  resource_group_name = azurerm_resource_group.main.name

  tags = {
    Name = "demo-vnet-secondary"
    Type = "Secondary"
  }
}

# Secondary VNet subnets
resource "azurerm_subnet" "secondary_public" {
  name                 = "subnet-secondary-public"
  resource_group_name  = azurerm_resource_group.main.name
  virtual_network_name = azurerm_virtual_network.secondary.name
  address_prefixes     = ["10.1.1.0/24"]
}

resource "azurerm_subnet" "secondary_private" {
  name                 = "subnet-secondary-private"
  resource_group_name  = azurerm_resource_group.main.name
  virtual_network_name = azurerm_virtual_network.secondary.name
  address_prefixes     = ["10.1.2.0/24"]
}

# Network Security Group for secondary private subnet
resource "azurerm_network_security_group" "secondary_private" {
  name                = "nsg-secondary-private"
  location            = azurerm_resource_group.main.location
  resource_group_name = azurerm_resource_group.main.name

  security_rule {
    name                       = "SSH_from_primary_vnet"
    priority                   = 1001
    direction                  = "Inbound"
    access                     = "Allow"
    protocol                   = "Tcp"
    source_port_range          = "*"
    destination_port_range     = "22"
    source_address_prefix      = "10.0.0.0/16"
    destination_address_prefix = "*"
  }

  security_rule {
    name                       = "ICMP_from_primary_vnet"
    priority                   = 1002
    direction                  = "Inbound"
    access                     = "Allow"
    protocol                   = "Icmp"
    source_port_range          = "*"
    destination_port_range     = "*"
    source_address_prefix      = "10.0.0.0/16"
    destination_address_prefix = "*"
  }

  security_rule {
    name                       = "HTTP_from_primary_vnet"
    priority                   = 1003
    direction                  = "Inbound"
    access                     = "Allow"
    protocol                   = "Tcp"
    source_port_range          = "*"
    destination_port_range     = "80"
    source_address_prefix      = "10.0.0.0/16"
    destination_address_prefix = "*"
  }

  tags = {
    Name = "demo-nsg-secondary-private"
  }
}

# Associate NSG with secondary private subnet
resource "azurerm_subnet_network_security_group_association" "secondary_private" {
  subnet_id                 = azurerm_subnet.secondary_private.id
  network_security_group_id = azurerm_network_security_group.secondary_private.id
}

# Network Interface for secondary VM
resource "azurerm_network_interface" "secondary" {
  name                = "nic-secondary-demo"
  location            = azurerm_resource_group.main.location
  resource_group_name = azurerm_resource_group.main.name

  ip_configuration {
    name                          = "internal"
    subnet_id                     = azurerm_subnet.secondary_private.id
    private_ip_address_allocation = "Dynamic"
  }
}

# Secondary VM
resource "azurerm_linux_virtual_machine" "secondary" {
  name                = "vm-secondary-demo"
  resource_group_name = azurerm_resource_group.main.name
  location            = azurerm_resource_group.main.location
  size                = "Standard_B1s"
  admin_username      = "azureuser"
  disable_password_authentication = true

  network_interface_ids = [
    azurerm_network_interface.secondary.id,
  ]

  admin_ssh_key {
    username   = "azureuser"
    public_key = file("~/.ssh/id_rsa.pub")
  }

  os_disk {
    caching              = "ReadWrite"
    storage_account_type = "Premium_LRS"
  }

  source_image_reference {
    publisher = "Canonical"
    offer     = "0001-com-ubuntu-server-jammy"
    sku       = "22_04-lts-gen2"
    version   = "latest"
  }

  custom_data = base64encode(<<-EOF
#!/bin/bash
apt update
apt install -y nginx curl htop
systemctl start nginx
systemctl enable nginx

cat > /var/www/html/index.html << HTML
<h1>Secondary VNet Web Server</h1>
<p><strong>VNet:</strong> vnet-secondary</p>
<p><strong>Subnet:</strong> Secondary Private (10.1.2.0/24)</p>
<p><strong>Private IP:</strong> $(hostname -I | tr -d ' ')
<p><strong>Hostname:</strong> $(hostname)</p>
<p><strong>Purpose:</strong> VNet Peering Demo</p>
<p><strong>Accessible from:</strong> Primary VNet via peering</p>
<hr>
<p><em>Generated at: $(date)</em></p>
HTML

cat > /home/azureuser/test-vnet-connectivity.sh << 'SCRIPT'
#!/bin/bash
echo "=== Secondary VNet VM Status ==="
echo "Hostname: $(hostname)"
echo "Private IP: $(hostname -I | tr -d ' ')"
echo "VNet: vnet-secondary"
echo ""
echo "=== Testing connectivity to Primary VNet ==="
echo "Testing ping to primary VM..."
for ip in 10.0.2.{4..10}; do
  if ping -c 1 -W 2 $ip >/dev/null 2>&1; then
    echo "SUCCESS: Can reach $ip (Primary VNet VM)"
    echo "Testing Spring Boot app..."
    curl -s http://$ip:8080/health || echo "Spring Boot not responding"
    break
  fi
done
SCRIPT
chmod +x /home/azureuser/test-vnet-connectivity.sh
chown azureuser:azureuser /home/azureuser/test-vnet-connectivity.sh
EOF
  )

  tags = {
    Name = "demo-secondary-vm"
    VNet = "Secondary"
  }
}

# VNet Peering
resource "azurerm_virtual_network_peering" "primary_to_secondary" {
  name                = "primary-to-secondary"
  resource_group_name = azurerm_resource_group.main.name
  virtual_network_name = azurerm_virtual_network.main.name
  remote_virtual_network_id = azurerm_virtual_network.secondary.id
  allow_virtual_network_access = true
  allow_forwarded_traffic      = true
  allow_gateway_transit        = false
  use_remote_gateways          = false
}

resource "azurerm_virtual_network_peering" "secondary_to_primary" {
  name                = "secondary-to-primary"
  resource_group_name = azurerm_resource_group.main.name
  virtual_network_name = azurerm_virtual_network.secondary.name
  remote_virtual_network_id = azurerm_virtual_network.main.id
  allow_virtual_network_access = true
  allow_forwarded_traffic      = true
  allow_gateway_transit        = false
  use_remote_gateways          = false
}

# Outputs
output "resource_group_name" {
  value = azurerm_resource_group.main.name
}

output "bastion_ip" {
  value = azurerm_public_ip.bastion.ip_address
}

output "private_vm_ip" {
  value = azurerm_network_interface.private.private_ip_address
}

output "secondary_vm_ip" {
  value = azurerm_network_interface.secondary.private_ip_address
}

output "app_gateway_url" {
  value = "http://${azurerm_public_ip.app_gateway.ip_address}"
}

output "storage_account_name" {
  value = azurerm_storage_account.demo.name
}

output "private_endpoint_ip" {
  value = azurerm_private_endpoint.storage.private_service_connection[0].private_ip_address
}

output "ssh_to_bastion" {
  value = "ssh azureuser@${azurerm_public_ip.bastion.ip_address}"
}

output "ssh_to_private_vm" {
  value = "ssh -J azureuser@${azurerm_public_ip.bastion.ip_address} azureuser@${azurerm_network_interface.private.private_ip_address}"
}

output "ssh_to_secondary_vm" {
  value = "ssh -J azureuser@${azurerm_public_ip.bastion.ip_address} azureuser@${azurerm_network_interface.secondary.private_ip_address}"
}

output "test_commands" {
  value = {
    spring_boot_health = "curl http://${azurerm_network_interface.private.private_ip_address}:8080/health"
    cross_vnet_ping    = "ping ${azurerm_network_interface.secondary.private_ip_address}"
    public_app_gateway = "curl http://${azurerm_public_ip.app_gateway.ip_address}/health"
    bastion_web        = "curl http://${azurerm_public_ip.bastion.ip_address}"
  }
}