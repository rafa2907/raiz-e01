# Script de arranque de Windows Server 2025 del Integrante C.
# Lo ejecuta una sola vez el post-instalador de VirtualBox (VBOXPOST.CMD) en
# el primer inicio de sesión del Administrador. vm-lab-c.sh lo envía como
# -EncodedCommand sin comentarios. NO contiene secretos: el comando queda
# escrito en el log del post-instalador.
# Deja: WinRM por HTTP 5985 (NTLM con cifrado de mensajes, sin Basic ni
# tráfico sin cifrar), ping permitido, sin inicio de sesión automático ni
# contraseña guardada, y sin el unattend.xml en Panther.
$ErrorActionPreference = 'Continue'
Start-Transcript -Path C:\Windows\Temp\raiz-bootstrap.log | Out-Null

# Perfil privado: WinRM no acepta conexiones en redes públicas.
Get-NetConnectionProfile | Set-NetConnectionProfile -NetworkCategory Private
Enable-PSRemoting -Force -SkipNetworkProfileCheck | Out-Null
Set-Item WSMan:\localhost\Service\AllowUnencrypted -Value $false
Set-Item WSMan:\localhost\Service\Auth\Basic -Value $false
Set-Service WinRM -StartupType Automatic
Get-NetFirewallRule -Name 'WINRM-HTTP-In-TCP*' | Set-NetFirewallRule -Enabled True -Profile Any -RemoteAddress Any
Get-NetFirewallRule -Name 'FPS-ICMP4-ERQ-In*' | Enable-NetFirewallRule

# El unattend deja el inicio automático activo y la contraseña como secreto
# LSA "DefaultPassword" en texto recuperable: se eliminan ambos.
$w = 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Winlogon'
Set-ItemProperty -Path $w -Name AutoAdminLogon -Value '0'
foreach ($n in 'DefaultPassword', 'ForceAutoLogon', 'AutoLogonCount') {
  Remove-ItemProperty -Path $w -Name $n -ErrorAction SilentlyContinue
}
Add-Type -TypeDefinition @'
using System; using System.Runtime.InteropServices;
public static class RaizLsa {
  [StructLayout(LayoutKind.Sequential)] public struct U { public ushort L; public ushort M; public IntPtr B; }
  [StructLayout(LayoutKind.Sequential)] public struct O { public int L; public IntPtr R; public IntPtr N; public uint A; public IntPtr S; public IntPtr Q; }
  [DllImport("advapi32.dll")] static extern uint LsaOpenPolicy(IntPtr s, ref O o, uint a, out IntPtr h);
  [DllImport("advapi32.dll")] static extern uint LsaStorePrivateData(IntPtr h, ref U k, IntPtr d);
  [DllImport("advapi32.dll")] static extern uint LsaClose(IntPtr h);
  public static uint Borrar(string n) {
    O o = new O(); IntPtr h; uint r = LsaOpenPolicy(IntPtr.Zero, ref o, 0xF0FFF, out h);
    if (r != 0) return r;
    U k = new U(); k.B = Marshal.StringToHGlobalUni(n); k.L = (ushort)(n.Length * 2); k.M = (ushort)(k.L + 2);
    r = LsaStorePrivateData(h, ref k, IntPtr.Zero); LsaClose(h); Marshal.FreeHGlobal(k.B); return r;
  }
}
'@
'LSA DefaultPassword: 0x{0:X8}' -f [RaizLsa]::Borrar('DefaultPassword')

# Servidor sin ventanas al iniciar ni hibernación (archivo de varios GB).
Get-ScheduledTask -TaskName ServerManager -ErrorAction SilentlyContinue | Disable-ScheduledTask | Out-Null
powercfg.exe /hibernate off
Remove-Item -Force -ErrorAction SilentlyContinue C:\Windows\Panther\unattend.xml, C:\Windows\Panther\Unattend\unattend.xml

Set-Content -Path C:\Windows\Temp\raiz-bootstrap.ok -Value 'RAIZ_BOOTSTRAP_OK'
Stop-Transcript | Out-Null
