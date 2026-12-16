# Políticas de identidad y acceso — Proyecto RAÍZ

Las reglas de directorio e identidad se declaran en código. Los responsables de aplicación verifican la autorización basada en grupos.

## 1. Acceso

| Regla | Dónde |
|---|---|
| Una sola cuenta por persona, portable entre sedes; uid = inicial + apellido | `inventario/group_vars/all/directorio.yml` |
| El acceso se concede por grupo, nunca por cuenta: `ti`, `calidad-exportacion`, `planta-<sitio>` | `directorio.yml` → `ou=grupos` → claim `groups` del token |
| `calidad-exportacion` solo recibe lectura en las aplicaciones | La aplica cada servicio según el claim `groups` |
| Directorio cerrado: sin acceso anónimo; cada persona lee solo su entrada; solo las cuentas `svc-*` leen el árbol | `configuracion/directorio/tasks/main.yml` (olcAccess) |
| Una cuenta técnica de solo lectura por aplicación | `ou=servicios`, secretos en Vault |
| Las aplicaciones no ven contraseñas: autentican por OIDC contra Keycloak | `docs/integracion-oidc.md` |

## 2. Ciclo de vida de usuarios

| Evento | Procedimiento (siempre por cambio revisado en el repositorio + `make xalapa SEDE=xalapa`) |
|---|---|
| Alta | Agregar la persona a `directorio_personas` con `uidn` nuevo y sus grupos. |
| Cambio de área | Editar `grupos`. La membresía es exacta: lo que no está en el archivo se retira. |
| Baja | `estado: baja`. La cuenta se bloquea y sale de todos los grupos; no se borra (trazabilidad). Cerrar además sus sesiones activas en Keycloak (runbook). |
| Temporal de cosecha | uid con prefijo `tmp-`, `ou: temporales`, `expira: AAAA-MM-DD`. Deja de autenticar al terminar ese día (UTC). |
| Revisión | Al cierre de cosecha (fin de febrero) y cada semestre: revisar `directorio.yml` contra la nómina. |

Limitación conocida: mover a una persona de `ou` no está automatizado (se da de baja y de alta).

## 3. Seguridad

| Control | Valor | Dónde |
|---|---|---|
| Longitud mínima de contraseña | 12 | `directorio/defaults/main.yml` |
| Historial / vigencia | 5 contraseñas / 180 días | ídem |
| Bloqueo | 5 intentos fallidos → 15 min | ídem (LDAP) y protección de fuerza bruta del realm |
| Almacenamiento | Hash salado en el servidor; nunca en claro | overlay ppolicy |
| Transporte | Solo LDAPS/StartTLS (los binds sin cifrado se rechazan); SSO solo por HTTPS | `olcSecurity`, `sslRequired: all` |
| MFA | TOTP obligatorio para el grupo `ti` (rol `admin-infra`), en el primer inicio de sesión se enrola | flujo `raiz-navegador` |
| Sin atajos al MFA | Usuario/contraseña por API negado a administradores | flujo `raiz-directo` |
| Sesiones | 30 min de inactividad, 10 h máximo, tokens de 5 min | realm |
| Auditoría | Eventos de inicio de sesión y de administración, 30 días | realm |
| Secretos | Generados, cifrados con Vault, nunca en el repositorio | `scripts/generar-secretos.sh` |

Contraseña inicial: todas las cuentas de demostración nacen con la misma contraseña inicial del Vault. Es una simplificación de laboratorio; en producción se entrega una por persona con cambio obligatorio.

## 4. Recuperación

| Caso | Procedimiento |
|---|---|
| Olvido de contraseña | Lo atiende TI tras verificar identidad; no hay autoservicio (el IdP no escribe en LDAP). Comando en el runbook. |
| Pérdida del segundo factor | TI elimina la credencial OTP del usuario en Keycloak; al siguiente inicio de sesión se enrola de nuevo. |
| Cuenta bloqueada por intentos | Se libera sola a los 15 min, o TI la libera (runbook). |
| Pérdida del IdP o de la VM | `make recuperar SEDE=xalapa COMPONENTE=keycloak` o reconstrucción de la VM desde el [runbook](runbook-xalapa.md). |
| Pérdida de `vault-pass` en el estado privado | Recuperar la llave original desde una copia protegida. Si la llave se perdió, conservar el Vault cifrado existente y preparar rotación y reconstrucción coordinadas. |

## Alcance de la verificación

Se verificaron alta, cambio, baja y expiración en la VM. Desde el cliente se validaron los cinco binds técnicos y el rechazo de escritura como svc-keycloak (código LDAP 50).
Antes de usar cuentas fuera del laboratorio, definir credenciales iniciales
individuales y su entrega protegida. El inventario actual usa una credencial
inicial común para los datos de demostración. Ante una baja, retirar grupos,
bloquear el bind, cerrar sesiones del IdP y verificar rechazo desde la aplicación.
Los respaldos de LDAP y PostgreSQL contienen material sensible. Coordinar con B
el destino cifrado y con TI una restauración aislada con verificación de OTP.


Los servicios consumen la configuración derivada del Vault en el invitado. El directorio de ejecución de Keycloak y PostgreSQL tiene modo 0700 para root. Esto impide que una cuenta local con el mismo UID numérico que el contenedor lea el realm de arranque o la llave TLS a través del sistema de archivos del invitado. Los archivos de ejecución siguen necesitando protección de disco.

En el perfil OIDC de producción, Portal y Tienda usan clientes confidenciales con Authorization Code y PKCE S256. Se deshabilitan los clientes de prueba y se mantienen los flujos LDAP, grupos y TOTP de la política del realm. Los callbacks y orígenes requieren HTTPS exacto y los secretos de clientes se custodian por separado en Vault.
