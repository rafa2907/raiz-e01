# Correo Electrónico Corporativo (Integrante B — BEN-COA)

Rol de Ansible idempotente para configurar el nodo `ben-coa-mail01.int.litoralcafe.mx` (`10.10.17.10`) sobre Debian 13 "trixie" para el dominio `litoralcafe.mx`.

## Alcance implementado
- **Postfix 3.10 + Dovecot 2.4:** Envío autenticado por puerto `587` (STARTTLS + SASL vía Dovecot), entrega local en formato `Maildir`, acceso `IMAPS` (`993`) y *relay* autorizado para las alertas de Zabbix (`10.10.1.12` / `10.10.1.20`).
- **Buzones alineados a HQ-XAL:** Cuentas `rsolis`, `imendoza`, `preyes`, `turibe`, `uprueba`, `lcampos`, `tmp-jlopez` y `monitoreo` con UIDs consistentes con OpenLDAP y variables preparadas para integración LDAPS (`uid=svc-correo,ou=servicios,dc=litoralcafe,dc=mx`).
- **SPF, DKIM (`raiz2026`) y DMARC:** Generación idempotente de llave RSA-2048 en el nodo destino, firma automática por *milter* (`127.0.0.1:8891`) y exportación de registros DNS en `/etc/raiz/dns-correo-litoralcafe.mx.zone` listos para BIND9 (Integrante A).
- **Validación automatizada:** Verificación de puertos (`25`, `587`, `143`, `993`, `8891`) y script `/usr/local/sbin/mail_validar_e2e.sh` para probar envío STARTTLS, entrega en `Maildir`, cabecera `DKIM-Signature` y acceso IMAPS.

## Secretos externos requeridos
Las contraseñas de buzones se inyectan desde `.secrets/coatepec.yml` (excluido por `.gitignore`). Ninguna contraseña ni llave privada se almacena en el repositorio.

## Ejecución local
```bash
ANSIBLE_CONFIG=configuracion/ansible.cfg \
ANSIBLE_ROLES_PATH=configuracion \
  ansible-playbook -i .secrets/coatepec_hosts.ini configuracion/correo/local_test.yml -K
```
