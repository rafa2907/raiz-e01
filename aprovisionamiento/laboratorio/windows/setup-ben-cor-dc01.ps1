# Aprovisionamiento completo base para ben-cor-dc01 (Windows Server 2025 - Córdoba)
param(
[string]$NewComputerName = "ben-cor-dc01",
[string]$DomainName = "cor.int.litoralcafe.mx",
[string]$ZabbixServerIp = "10.10.1.12"
)

if ($env:COMPUTERNAME -ne $NewComputerName) {
Rename-Computer -NewName $NewComputerName -Force
}

Install-WindowsFeature -Name AD-Domain-Services, DNS -IncludeManagementTools

# Descomentar para promover el bosque/dominio en una instancia limpia de Windows Server 2025:
# Import-Module ADDSDeployment
# Install-ADDSForest -DomainName $DomainName -InstallDns -Force

# Regla de firewall para Zabbix Agent 2 (10050/TCP)
New-NetFirewallRule -DisplayName "Zabbix Agent 10050" -Direction Inbound -Protocol TCP -LocalPort 10050 -RemoteAddress $ZabbixServerIp -Action Allow -ErrorAction SilentlyContinue
