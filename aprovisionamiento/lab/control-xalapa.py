#!/usr/bin/env python3
"""Ciclo de vida de Xalapa y diagnóstico del alcance integral de RAÍZ."""

import fcntl
import hashlib
import json
import os
from pathlib import Path
import shlex
import shutil
import socket
import subprocess
import sys
import tarfile
import tempfile
import time
import uuid

ROOT = Path(__file__).resolve().parents[2]
STATE = Path(os.environ.get("XDG_STATE_HOME") or Path.home() / ".local/state").resolve() / "raiz-e01"
CACHE = Path(os.environ.get("XDG_CACHE_HOME") or Path.home() / ".cache").resolve() / "raiz-e01/imagenes"
INSTANCE = STATE / "xalapa"
MANIFEST = INSTANCE / "recursos.json"
VM = "hq-xal-idp01"
VM_FILE = INSTANCE / VM / f"{VM}.vbox"
DISK = INSTANCE / "debian.vdi"
SEED = INSTANCE / "cidata.iso"
PORT = 2211
NETWORK = "raiz-lan"
LAN_IP = "10.10.1.11"
DEFAULT_LAN_PREFIX = 16
LEGACY_LAN_PREFIX = 24
PROJECT_PEERS = {"hq-xal-mon01", "ben-coa-mail01", "ben-coa-nas01",
                 "ben-cor-dc01", "ben-hua-srv01", "nube-app01"}
BUILD = "20261209-2687"
IMAGE = f"debian-13-genericcloud-amd64-{BUILD}.tar.xz"
IMAGE_URL = f"https://cloud.debian.org/images/cloud/trixie/{BUILD}/{IMAGE}"
IMAGE_SHA512 = ("241ebb6ed49df07ea170c385ffe28ccc0f1a0e383bf53ce9ebbfdd95bf996c07a7"
                "c45cb1704cd9144438ffae01be766da05eb6c8595b9da1a8922d021cab16e5")
RAM = 3072
CPUS = 2
DISK_MIB = 20480


def run(*args, **kwargs):
    return subprocess.run(args, cwd=ROOT, check=True, **kwargs)


def output(*args):
    return run(*args, stdout=subprocess.PIPE, text=True).stdout


def vbox(*args, **kwargs):
    return run("VBoxManage", *args, **kwargs)


def machine(identifier):
    command = ["VBoxManage", "showvminfo", identifier, "--machinereadable"]
    for _ in range(6):
        result = subprocess.run(command, capture_output=True, text=True)
        if not result.returncode:
            return dict(line.replace('"=', '=', 1).lstrip('"').split("=", 1)
                        for line in result.stdout.splitlines() if "=" in line)
        if "VBOX_E_OBJECT_NOT_FOUND" in result.stderr:
            return {}
        if "VBOX_E_INVALID_OBJECT_STATE" not in result.stderr:
            break
        # VirtualBox puede liberar la sesión directa mientras se apaga el invitado.
        time.sleep(0.5)
    raise RuntimeError(result.stderr.strip())


def private_directory(path):
    path.mkdir(mode=0o700, parents=True, exist_ok=True)
    if path.is_symlink() or path.stat().st_uid != os.getuid() or path.stat().st_mode & 0o077:
        raise RuntimeError(f"Directorio de trabajo no privado: {path}")


def require_tools():
    for tool in ("VBoxManage", "curl", "xorriso", "ssh", "ssh-keygen", "openssl",
                 "ansible-playbook", "ansible-inventory", "ansible-vault", "ansible-doc"):
        if not shutil.which(tool):
            raise RuntimeError(f"Falta {tool}")
    if os.uname().machine != "x86_64" or not Path("/dev/vboxdrv").is_char_device():
        raise RuntimeError("Se necesita un anfitrión Linux x86_64 con vboxdrv operativo")
    vbox("--version")
    for module in ("community.general.ldap_attrs", "community.crypto.x509_certificate",
                   "community.docker.docker_compose_v2"):
        run("ansible-doc", "-t", "module", module, stdout=subprocess.DEVNULL)


def read_manifest():
    if not INSTANCE.exists():
        return None
    private_directory(INSTANCE)
    if MANIFEST.is_symlink() or not MANIFEST.is_file():
        raise RuntimeError(f"Falta registro válido en {INSTANCE}")
    record = json.loads(MANIFEST.read_text())
    if record["project"] != "raiz-e01/xalapa/v1":
        raise RuntimeError("El registro pertenece a otro proyecto")
    for key in ("vm", "disk", "seed"):
        if record[key] is not None:
            uuid.UUID(record[key])
    return record


def save_manifest(record):
    tmp = MANIFEST.with_suffix(".tmp")
    tmp.write_text(json.dumps(record, indent=2) + "\n")
    tmp.replace(MANIFEST)


def assert_network_available(owned):
    # Compartir L2 requiere UUID explícito y nombre de un nodo oficial de RAÍZ.
    allowed = {str(uuid.UUID(value)) for value in os.environ.get("XALAPA_PARES_VBOX", "").split()}
    for line in output("VBoxManage", "list", "vms").splitlines():
        identifier = line.rsplit("{", 1)[1].rstrip("}")
        if identifier == owned:
            continue
        info = machine(identifier)
        if identifier in allowed and info.get("name", "").strip('"') in PROJECT_PEERS:
            continue
        if f'"{NETWORK}"' in (value for key, value in info.items() if key.startswith("intnet")):
            raise RuntimeError(f"La red {NETWORK} ya está asociada a la VM {identifier}")
    with socket.socket() as probe:
        probe.bind(("127.0.0.1", PORT))


def resource_check():
    available = next(int(line.split()[1]) for line in Path("/proc/meminfo").read_text().splitlines()
                     if line.startswith("MemAvailable:")) // 1024
    free = shutil.disk_usage(STATE).free // (1024 ** 3)
    print(f"Anfitrión: RAM disponible {available} MiB, disco disponible {free} GiB", flush=True)
    if available < RAM + 1024 or free < 12:
        raise RuntimeError("Se requieren 4096 MiB de RAM disponible y 12 GiB libres para Xalapa")


def owned_machine(record):
    info = machine(record["vm"])
    if not info:
        return info
    if info.get("CfgFile") != f'"{VM_FILE}"' or info.get("name") != f'"{VM}"':
        raise RuntimeError("El UUID de la VM no corresponde a la configuración registrada")
    if any(key.startswith("SnapshotName") for key in info):
        raise RuntimeError("Hay snapshots sin registrar; operación cancelada")
    expected = {"SATA-ImageUUID-0-0": record["disk"], "SATA-ImageUUID-1-0": record["seed"]}
    for slot, value in info.items():
        if "-ImageUUID-" in slot and value not in ('""', '"00000000-0000-0000-0000-000000000000"'):
            if value != f'"{expected.get(slot)}"':
                raise RuntimeError(f"Medio sin registrar en {slot}; operación cancelada")
    return info


def image_cache():
    private_directory(CACHE)
    image = CACHE / IMAGE
    if not image.exists():
        partial = image.with_suffix(".part")
        run("curl", "--proto", "=https", "--tlsv1.2", "--fail", "--location",
            "--retry", "2", "--connect-timeout", "20", "--silent", "--show-error",
            "--output", partial, IMAGE_URL)
        with partial.open("rb") as stream:
            if hashlib.file_digest(stream, "sha512").hexdigest() != IMAGE_SHA512:
                partial.unlink()
                raise RuntimeError("La descarga Debian no coincide con SHA-512")
        partial.replace(image)
    with image.open("rb") as stream:
        if hashlib.file_digest(stream, "sha512").hexdigest() != IMAGE_SHA512:
            raise RuntimeError(f"Caché inválida: {image}")
    print(f"Debian Cloud {BUILD}: SHA-512 verificado", flush=True)
    return image


def build_disk(record):
    image = image_cache()
    with tempfile.TemporaryDirectory(dir=INSTANCE, prefix="disco-") as directory:
        temporary_disk = Path(directory) / DISK.name
        with tarfile.open(image, mode="r|xz") as archive:
            member = archive.next()
            if not member or member.name != "disk.raw" or not member.isfile():
                raise RuntimeError("El archivo oficial no contiene el disco esperado")
            with archive.extractfile(member) as raw, subprocess.Popen(
                ["VBoxManage", "convertfromraw", "stdin", str(temporary_disk), str(member.size),
                 "--format=VDI", f"--uuid={record['disk']}"], stdin=subprocess.PIPE,
            ) as conversion:
                with conversion.stdin as target:
                    shutil.copyfileobj(raw, target, length=1024 * 1024)
                if conversion.wait():
                    raise RuntimeError("Falló la conversión del disco Debian")
        temporary_disk.replace(DISK)


def mac_addresses(record):
    address_bits = uuid.UUID(record["vm"]).hex[:8]
    return [f"02{address_bits}{index:02x}" for index in (1, 2)]


def lan_prefix(record=None):
    stored = DEFAULT_LAN_PREFIX if record is None else record.get("lan_prefix", LEGACY_LAN_PREFIX)
    value = os.environ.get("XALAPA_PREFIJO_LAN", str(stored))
    if value not in {"16", "24"}:
        raise RuntimeError("XALAPA_PREFIJO_LAN admite 16 o 24")
    prefix = int(value)
    if record is not None and prefix != stored:
        raise RuntimeError("El prefijo solicitado difiere del registrado. Usa el prefijo original o una VM propia nueva.")
    return prefix


def build_seed(record):
    key = INSTANCE / "ansible_ed25519"
    if not key.exists():
        run("ssh-keygen", "-q", "-t", "ed25519", "-N", "", "-C", f"raiz-{VM}", "-f", key)
    with tempfile.TemporaryDirectory(dir=INSTANCE, prefix="seed-") as temporary:
        source = Path(temporary)
        host_key = source / "host_ed25519"
        run("ssh-keygen", "-q", "-t", "ed25519", "-N", "", "-C", VM, "-f", host_key)
        host_public = host_key.with_suffix(".pub").read_text().strip()
        user_data = {
            "hostname": VM,
            "ssh_pwauth": False,
            "disable_root": True,
            "ssh_deletekeys": True,
            "ssh_genkeytypes": ["ed25519"],
            "ssh_keys": {"ed25519_private": host_key.read_text(), "ed25519_public": host_public},
            "users": [{"name": "ansible", "shell": "/bin/bash", "lock_passwd": True,
                       "sudo": "ALL=(ALL) NOPASSWD:ALL",
                       "ssh_authorized_keys": [key.with_suffix(".pub").read_text().strip()]}],
        }
        wan, lan = (":".join(mac[i:i + 2] for i in range(0, 12, 2))
                    for mac in mac_addresses(record))
        network_data = {
            "version": 2,
            "ethernets": {
                "raiznat": {"match": {"macaddress": wan}, "set-name": "raiznat", "dhcp4": True},
                "raizlan": {"match": {"macaddress": lan}, "set-name": "raizlan",
                            "addresses": [f"{LAN_IP}/{lan_prefix(record)}"], "optional": True},
            },
        }
        (source / "network-config").write_text(json.dumps(network_data) + "\n")
        (source / "user-data").write_text("#cloud-config\n" + json.dumps(user_data) + "\n")
        (source / "meta-data").write_text(f"instance-id: {record['vm']}-net3\nlocal-hostname: {VM}\n")
        (INSTANCE / "known_hosts").write_text(f"[127.0.0.1]:{PORT} {host_public}\n")
        image = source / SEED.name
        run("xorriso", "-as", "mkisofs", "-quiet", "-V", "cidata", "-J", "-R", "-o", image,
            source / "user-data", source / "meta-data", source / "network-config")
        image.replace(SEED)


def medium_info(kind, identifier):
    result = subprocess.run(["VBoxManage", "showmediuminfo", kind, identifier],
                            capture_output=True, text=True)
    if result.returncode:
        if "VBOX_E_OBJECT_NOT_FOUND" in result.stderr:
            return {}
        raise RuntimeError(result.stderr.strip())
    return dict((key.strip(), value.strip()) for key, _, value in
                (line.partition(":") for line in result.stdout.splitlines()) if value)


def recorded_medium(kind, path, identifier):
    registry = "hdds" if kind == "disk" else "dvds"
    for block in output("VBoxManage", "list", registry).split("\n\n"):
        info = dict((key.strip(), value.strip()) for key, _, value in
                    (line.partition(":") for line in block.splitlines()) if value)
        if info.get("UUID") == identifier:
            if info.get("Location") != str(path):
                raise RuntimeError(f"La ubicación del medio {identifier} difiere del registro")
            return info
        if info.get("Location") == str(path):
            raise RuntimeError(f"El medio registrado en {path} tiene un UUID ajeno a esta instancia")
    return {}


def ssh_options():
    return ["-o", "BatchMode=yes", "-o", "ConnectTimeout=5",
            "-o", "StrictHostKeyChecking=yes", "-o", "IdentitiesOnly=yes",
            "-o", "GlobalKnownHostsFile=/dev/null",
            "-o", f"UserKnownHostsFile={INSTANCE / 'known_hosts'}",
            "-i", str(INSTANCE / "ansible_ed25519")]


def ssh(*args, **kwargs):
    return run("ssh", *ssh_options(), "-p", str(PORT), "ansible@127.0.0.1",
               *args, **kwargs)


def wait_for_guest():
    deadline = time.monotonic() + 180
    while time.monotonic() < deadline:
        try:
            ssh("true", stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=8)
        except (subprocess.CalledProcessError, subprocess.TimeoutExpired):
            time.sleep(2)
        else:
            ssh("cloud-init status --wait && sudo -n true", timeout=240)
            return
    ssh("true", timeout=8)
    raise RuntimeError("SSH no estuvo disponible a tiempo")


def create_vm():
    record = read_manifest()
    if record is None:
        resource_check()
        if machine(VM):
            raise RuntimeError(f"Ya existe {VM} sin registro; operación cancelada")
        assert_network_available(None)
        private_directory(INSTANCE)
        record = {"project": "raiz-e01/xalapa/v1", "vm": str(uuid.uuid4()),
                  "disk": str(uuid.uuid4()), "seed": None, "configured": False,
                  "lan_prefix": lan_prefix()}
        save_manifest(record)

    lan_prefix(record)
    info = owned_machine(record)
    if not record["configured"]:
        assert_network_available(record["vm"])
        if not DISK.exists():
            build_disk(record)
        if not info or info.get("SATA-ImageUUID-0-0") != f'"{record["disk"]}"':
            vbox("modifymedium", "disk", DISK, "--resize", str(DISK_MIB))
        if not SEED.exists():
            build_seed(record)
        if record["seed"] is None:
            record["seed"] = medium_info("dvd", SEED)["UUID"]
            save_manifest(record)
        recorded_medium("disk", DISK, record["disk"])
        recorded_medium("dvd", SEED, record["seed"])
        if not info:
            vbox("createvm", "--name", VM, "--ostype", "Debian13_64", "--platform-architecture=x86",
                 "--basefolder", INSTANCE, "--uuid", record["vm"], "--register")
            info = owned_machine(record)
        identifier = record["vm"]
        wan, lan = mac_addresses(record)
        vbox("modifyvm", identifier, "--memory", str(RAM), "--cpus", str(CPUS),
             "--firmware", "bios", "--rtc-use-utc", "on", "--boot1", "disk",
             "--nic1", "nat", "--nic-type1", "virtio", "--macaddress1", wan,
             "--nic2", "intnet", "--nic-type2", "virtio", "--macaddress2", lan, "--intnet2", NETWORK,
             "--nic3", "none", "--nic4", "none")
        for key, value in info.items():
            if key.startswith("Forwarding(") and value.startswith('"ssh,'):
                vbox("modifyvm", identifier, "--natpf1", "delete", "ssh")
        vbox("modifyvm", identifier, "--natpf1", f"ssh,tcp,127.0.0.1,{PORT},,22")
        if info.get("storagecontrollername0") != '"SATA"':
            vbox("storagectl", identifier, "--name", "SATA", "--add", "sata",
                 "--controller", "IntelAhci", "--portcount", "2")
        for slot, kind, path in ((0, "hdd", DISK), (1, "dvddrive", SEED)):
            vbox("storageattach", identifier, "--storagectl", "SATA", "--port", str(slot),
                 "--device", "0", "--type", kind, "--medium", path)
        record["configured"] = True
        save_manifest(record)
        print(f"Recursos propios: VM {record['vm']}, VDI {record['disk']}, ISO {record['seed']}", flush=True)

    info = owned_machine(record)
    expected = {"memory": str(RAM), "cpus": str(CPUS), "nic1": '"nat"',
                "nic2": '"intnet"', "intnet2": f'"{NETWORK}"',
                "nictype1": '"virtio"', "nictype2": '"virtio"',
                "SATA-ImageUUID-0-0": f'"{record["disk"]}"',
                "SATA-ImageUUID-1-0": f'"{record["seed"]}"'}
    forwardings = [value for key, value in info.items() if key.startswith("Forwarding(")]
    if any(info.get(key) != value for key, value in expected.items()) or forwardings != [
            f'"ssh,tcp,127.0.0.1,{PORT},,22"']:
        raise RuntimeError("La VM registrada tiene cambios de hardware o reenvío no gestionados")
    if info.get("VMState") == '"poweroff"':
        assert_network_available(record["vm"])
        vbox("startvm", record["vm"], "--type", "headless")
    elif info.get("VMState") != '"running"':
        raise RuntimeError(f"Estado VBoxManage no admitido: {info.get('VMState')}")
    wait_for_guest()
    run("ssh-keygen", "-lf", INSTANCE / "known_hosts")


def inventory_write(directory, private):
    variables = directory / "group_vars/all"
    variables.mkdir(parents=True, exist_ok=True)
    for name in ("principal.yml", "directorio.yml"):
        shutil.copyfile(ROOT / "inventario/group_vars/all" / name, variables / name)
    inventory = directory / "hosts.yml"
    hostvars = {"ansible_host": "127.0.0.1", "ansible_port": PORT, "ansible_user": "ansible",
                "iface_lan": "raizlan", "xal_red_cloud_init": True,
                "xal_prefijo_lan": lan_prefix(read_manifest() if private else None)}
    if private:
        hostvars["ansible_ssh_common_args"] = shlex.join(ssh_options())
    inventory.write_text(json.dumps({"all": {"children": {"xalapa": {"hosts": {VM: hostvars}}}}}))
    return inventory


def ansible_environment():
    return dict(os.environ, ANSIBLE_CONFIG=str(ROOT / "ansible.cfg"),
                ANSIBLE_HOST_KEY_CHECKING="True",
                ANSIBLE_SSH_ARGS="-o ControlMaster=no")


def playbook(name, *args):
    inventory = INSTANCE / "inventario/hosts.yml"
    variables = os.environ.get("XALAPA_VARS_FILE")
    if variables:
        args = ("--extra-vars", f"@{Path(variables).expanduser().resolve(strict=True)}", *args)
    team_inventory = os.environ.get("RAIZ_INVENTARIO")
    if name == "dns-correo-xalapa":
        team_inventory = team_inventory or os.environ.get("XALAPA_COATEPEC_INVENTARIO")
        if not team_inventory:
            raise RuntimeError("Indica el inventario autorizado en RAIZ_INVENTARIO o XALAPA_COATEPEC_INVENTARIO")
    inventories = ("-i", inventory)
    if team_inventory:
        inventories = ("-i", Path(team_inventory).expanduser().resolve(strict=True), *inventories)
    run("ansible-playbook", *inventories, "--vault-password-file", INSTANCE / "vault-pass",
        f"configuracion/{name}.yml", "--limit", VM, *args, env=ansible_environment())


def configure(apply=True):
    inventory = inventory_write(INSTANCE / "inventario", private=True)
    vault = inventory.parent / "group_vars/all/vault.yml"
    run("./scripts/generar-secretos.sh", env=dict(os.environ, VAULT_PASS_FILE=str(INSTANCE / "vault-pass"),
                                                RAIZ_VAULT_FILE=str(vault)))
    if apply:
        playbook("xalapa")


def validate():
    record = read_manifest()
    if not record or owned_machine(record).get("VMState") != '"running"':
        raise RuntimeError("No hay una VM propia de Xalapa en ejecución")
    ssh("cat /etc/debian_version; ip -br -4 address; "
        "sudo named-checkconf -z; sudo docker compose -f /opt/raiz/identidad/compose.yml ps")
    playbook("validar-xalapa")


def destroy():
    if os.environ.get("CONFIRMAR_BORRADO_VM") != "SI":
        raise RuntimeError("La destrucción requiere CONFIRMAR_BORRADO_VM=SI")
    record = read_manifest()
    if record is None:
        print("Sin recursos de Xalapa registrados")
        return
    info = owned_machine(record)
    disk = recorded_medium("disk", DISK, record["disk"])
    seed = recorded_medium("dvd", SEED, record["seed"]) if record["seed"] else {}
    # Consultar todas las VMs detecta también una segunda referencia al ISO.
    owned_ids = {f'"{record[key]}"' for key in ("disk", "seed") if record[key]}
    for line in output("VBoxManage", "list", "vms").splitlines():
        identifier = line.rsplit("{", 1)[1].rstrip("}")
        if identifier != record["vm"] and owned_ids.intersection(machine(identifier).values()):
            raise RuntimeError("Un medio del proyecto está en uso por otra VM")
    if info:
        if info.get("VMState") == '"running"':
            try:
                ssh("sudo -n systemctl --no-block poweroff", timeout=8)
            except (subprocess.CalledProcessError, subprocess.TimeoutExpired):
                vbox("controlvm", record["vm"], "acpipowerbutton")
            for _ in range(60):
                if owned_machine(record).get("VMState") == '"poweroff"':
                    break
                time.sleep(1)
        if owned_machine(record).get("VMState") != '"poweroff"':
            raise RuntimeError("La VM aún no está apagada; se conserva el registro para reintentar")
        vbox("unregistervm", record["vm"])
    if disk and recorded_medium("disk", DISK, record["disk"]):
        vbox("closemedium", "disk", record["disk"], "--delete")
    if seed and recorded_medium("dvd", SEED, record["seed"]):
        vbox("closemedium", "dvd", record["seed"])
    if machine(record["vm"]) or recorded_medium("disk", DISK, record["disk"]) or (
            record["seed"] and recorded_medium("dvd", SEED, record["seed"])):
        raise RuntimeError("Persisten recursos registrados")
    shutil.rmtree(INSTANCE)
    print(f"Limpieza verificada: VM {record['vm']}, VDI {record['disk']}, ISO {record['seed']}; "
          "sin estado, claves SSH ni red interna persistente del proyecto")


def review():
    with tempfile.TemporaryDirectory(prefix="raiz-xalapa-revisar-") as directory:
        inventory = inventory_write(Path(directory), private=False)
        environment = ansible_environment()
        actual = json.loads(output("ansible-inventory", "-i", inventory, "--list"))
        if set(actual["_meta"]["hostvars"]) != {VM}:
            raise RuntimeError("El inventario efectivo tiene hosts ajenos")
        for file in ("xalapa", "validar-xalapa", "destruir-idp", "dns-correo-xalapa"):
            run("ansible-playbook", "-i", inventory, "--syntax-check",
                f"configuracion/{file}.yml", env=environment)
        run("ansible-inventory", "-i", inventory, "--graph", env=environment)


def recover(component):
    record = read_manifest()
    if not record or owned_machine(record).get("VMState") != '"running"':
        raise RuntimeError("La recuperación requiere una VM propia activa")
    cases = {"dns": ("sudo systemctl stop named", "sudo systemctl start named",
                     "dig +short +time=2 +tries=1 @10.10.1.11 hq-xal-idp01.int.litoralcafe.mx A | grep -Fx 10.10.1.11"),
             "ldap": ("sudo systemctl stop slapd", "sudo systemctl start slapd",
                      "sudo ldapsearch -LLL -Q -Y EXTERNAL -H ldapi:/// -b cn=config -s base dn | grep -F 'dn: cn=config'")}
    compose = "sudo docker compose -f /opt/raiz/identidad/compose.yml"
    if component in ("keycloak", "db"):
        stop = f"{compose} rm --stop --force {component}"
        start = f"{compose} up -d {component}"
        if component == "db":
            probe = f"{compose} exec -T db pg_isready -U keycloak -d keycloak"
        else:
            probe = ("curl --fail --silent --show-error --max-time 3 "
                     "https://sso.litoralcafe.mx/realms/litoralcafe/.well-known/openid-configuration >/dev/null")
    elif component in cases:
        stop, start, probe = cases[component]
    else:
        raise RuntimeError("COMPONENTE debe ser dns, ldap, keycloak o db")
    ssh(probe)
    ssh(stop)
    try:
        ssh(probe, timeout=8, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    except (subprocess.CalledProcessError, subprocess.TimeoutExpired):
        print(f"{component}: fallo de la sonda confirmado", flush=True)
    else:
        ssh(start, timeout=120)
        raise RuntimeError(f"La sonda aún responde tras detener {component}; recuperación no medible")
    begin = time.monotonic()
    ssh(start, timeout=120)
    for _ in range(60):
        try:
            ssh(probe, timeout=8, stderr=subprocess.DEVNULL)
        except (subprocess.CalledProcessError, subprocess.TimeoutExpired):
            time.sleep(2)
        else:
            print(f"{component}: sonda restablecida en {time.monotonic() - begin:.1f} s", flush=True)
            validate()
            return
    raise RuntimeError(f"{component}: la sonda no volvió a responder")


def integral_status():
    print("Coatepec (B): coatepec-up inicia dominios libvirt preexistentes y requiere inventario privado.",
          "Córdoba/Huatusco (C): provisionar_lab.sh crea hardware y monta ISOs; faltan instalación "
          "desatendida, transporte Windows e inventario inicial para monitoreo.",
          "Nube (D): faltan cuenta y créditos autorizados, estado aislado y verificación SSH del destino.",
          "RAÍZ integral incompleto. El estado registrado aquí pertenece a Xalapa.",
          sep="\n", file=sys.stderr)


def main():
    action = sys.argv[1] if len(sys.argv) > 1 else ""
    scope = os.environ.get("SEDE", "")
    if scope not in ("", "xalapa"):
        raise RuntimeError("SEDE admite xalapa o vacío para alcance integral")
    if action == "revisar":
        review()
        if not scope:
            integral_status()
            return 3
        return 0

    private_directory(STATE)
    with (STATE / "ciclo.lock").open("a") as lock:
        try:
            fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
        except BlockingIOError:
            raise RuntimeError("Ya hay una operación RAÍZ en curso") from None
        if action == "requisitos":
            require_tools()
            resource_check()
        elif action == "vm":
            require_tools()
            create_vm()
        elif action in ("secretos", "xalapa"):
            record = read_manifest()
            if not record or owned_machine(record).get("VMState") != '"running"':
                raise RuntimeError("Primero crea una VM propia con make vm")
            configure(apply=action == "xalapa")
        elif action == "dns-correo":
            record = read_manifest()
            if not record or owned_machine(record).get("VMState") != '"running"':
                raise RuntimeError("Primero inicia y configura la VM propia de Xalapa")
            playbook("dns-correo-xalapa")
        elif action == "crear":
            try:
                require_tools()
                create_vm()
                configure()
                validate()
            finally:
                if not scope:
                    integral_status()
            if not scope:
                return 3
        elif action == "validar":
            try:
                validate()
            finally:
                if not scope:
                    integral_status()
            if not scope:
                return 3
        elif action == "destruir":
            destroy()
        elif action == "estado":
            record = read_manifest()
            if record is None:
                print("Sin recursos de Xalapa registrados")
            else:
                print(json.dumps(record, indent=2))
                print("Estado VBoxManage:", owned_machine(record).get("VMState", "sin registrar"))
        elif action == "recuperar":
            recover(os.environ.get("COMPONENTE", ""))
        elif action == "ssh":
            record = read_manifest()
            if not record or owned_machine(record).get("VMState") != '"running"':
                raise RuntimeError("No hay una VM de Xalapa propia activa")
            remote = sys.argv[2:]
            if remote:
                ssh(shlex.join(remote))
            else:
                ssh()
        else:
            raise RuntimeError("Usa crear, validar, destruir, estado, requisitos, revisar, recuperar, dns-correo o ssh")
    return 0


if __name__ == "__main__":
    os.umask(0o077)
    try:
        sys.exit(main())
    except (RuntimeError, OSError, ValueError, subprocess.SubprocessError) as error:
        print(f"RAÍZ: {error}", file=sys.stderr)
        sys.exit(1)
