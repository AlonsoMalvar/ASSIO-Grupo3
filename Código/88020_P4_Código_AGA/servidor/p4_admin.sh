#!/bin/bash
# P4 ASSIO - partes de la cuenta de administración (guillermo) en server-asio-g3.
# Muestra cada bloque en pantalla y pide al PC anfitrión (10.0.2.2:8765) la captura de la ventana.
# Uso (SIN sudo delante; pide la contraseña de sudo una vez):
#   bash ~/p4/p4_admin.sh preparar   entorno, instalación de herramientas en /opt/aurora6/tools
#   bash ~/p4/p4_admin.sh final      logs, cron (activar, comprobar, desactivar) y mantenimiento
# Salidas en ~/p4/p4_salidas_<fase>.txt

FASE="${1:-}"
DIR="$(cd "$(dirname "$0")" && pwd)"
H="$(hostname)"; ME="$(whoami)"
T=/opt/aurora6/tools
LOGD=/var/log/aurora6
CRONF=/etc/cron.d/aurora6-p4
case "$FASE" in preparar|final) ;; *) echo "Uso: bash $0 preparar|final"; exit 1 ;; esac
sudo -v || exit 1
LOG="$DIR/p4_salidas_${FASE}.txt"
exec > >(tee -a "$LOG") 2>&1
echo "##### P4 ASSIO - $FASE - $(date '+%Y-%m-%d %H:%M:%S %Z') - host $H - admin $ME"

shot() {
    sleep 1
    if { exec 3<>/dev/tcp/10.0.2.2/8765; } 2>/dev/null; then
        printf 'GET /%s HTTP/1.0\r\n\r\n' "$1" >&3; cat <&3 >/dev/null; exec 3>&-
    else
        echo "(sin servidor de capturas: $1)"
    fi
    sleep 1
}
ban() { clear; echo "### $1   [$(date '+%d/%m/%Y %H:%M:%S %Z')]"; echo; }
g() { echo "$ME@$H:~\$ $*"; bash -c "$*" 2>&1; }
keep_sudo() { while true; do sudo -n -v 2>/dev/null; sleep 50; done; }

if [ "$FASE" = "preparar" ]; then

ban "0  Entorno del servidor para la P4"
g "date -Is; hostnamectl | grep -E 'Static hostname|Operating System|Kernel|Virtualization|Architecture'"
g "nproc; lscpu | grep -E '^Model name|^CPU\(s\)'"
g "free -h"
g "lsblk -d -o NAME,SIZE,TYPE,MODEL; df -h /"
g "ip -4 -br addr; ip route | head -n 2"
g "findmnt -T /tmp; findmnt -T /var/tmp"
g "command -v python3 ping vmstat logger; python3 --version"
shot 00_entorno

ban "0  Instalación de los generadores y scripts de estado en $T (root:root, 0755)"
g "sudo install -d -o root -g root -m 0755 /opt/aurora6 $T"
g "sudo install -o root -g root -m 0755 $DIR/scripts/generar_carga_cpu.sh $DIR/scripts/generar_trafico_red.sh $DIR/scripts/generar_carga_disco.sh $T/"
g "sudo install -o root -g root -m 0755 $DIR/scripts/status_cpu.sh $DIR/scripts/status_red.sh $DIR/scripts/status_disco.sh $T/"
g "sudo install -d -o root -g root -m 0750 $LOGD"
g "ls -l $T"
g "sudo stat -c '%U:%G %a %n' $T $LOGD"
g "sudo install -o root -g root -m 0755 $DIR/p4_sesion.sh /tmp/p4_sesion.sh; ls -l /tmp/p4_sesion.sh"
g "sudo rm -rf /tmp/aurora6-disco-* /var/tmp/aurora6-disco-* /tmp/p4_carga_cpu.out /tmp/p4_trafico_red.out /tmp/p4_carga_disco.out"
g "date -Is; echo 'Inicio de las pruebas de la P4' | logger -t aurora6-p4-admin"
shot 00_instalar
date -Is > "$DIR/p4_inicio.txt"

else   # final

INI="$(cat "$DIR/p4_inicio.txt" 2>/dev/null || date -Is -d '60 minutes ago')"
keep_sudo & KP=$!

ban "3  Logs (1/3): eventos de los generadores (etiqueta aurora6-p4) desde el inicio de la práctica"
g "date -Is; timedatectl | grep 'Time zone'"
g "sudo journalctl -t aurora6-p4 -t aurora6-p4-admin --since '$INI' --no-pager -o short-iso"
shot 06_logs_generadores

ban "3  Logs (2/3): journalctl --since '15 minutes ago' (últimas líneas) y advertencias del arranque"
g "sudo journalctl --since '15 minutes ago' --no-pager | tail -n 12"
g "sudo journalctl -p warning -b --no-pager | tail -n 14"
shot 07_logs_general_warning

ban "3  Logs (3/3): sesiones SSH de los tres integrantes durante las pruebas"
g "sudo journalctl -u ssh --since '$INI' --no-pager -o short-iso | grep -E 'Accepted|session opened|Disconnected' | tail -n 24"
shot 08_logs_ssh

ban "4  Cron (1/4): scripts de estado, comprobación manual y permisos"
g "sudo $T/status_cpu.sh && sudo $T/status_red.sh enp0s3 && sudo $T/status_disco.sh / && echo 'Ejecución manual correcta'"
g "stat -c '%U:%G %a %n' $T/status_cpu.sh $T/status_red.sh $T/status_disco.sh"
g "sudo stat -c '%U:%G %a %n' $LOGD $LOGD/*"
g "systemctl is-active cron; systemctl is-enabled cron"
shot 09_cron_scripts

ban "4  Cron (2/4): /etc/cron.d/aurora6-p4 con una línea por rol, ejecución cada minuto como root"
sudo tee "$CRONF" >/dev/null <<'EOF'
# ASSIO P4 - Grupo 3 - tareas temporales de estado (una por rol), cada minuto.
# Minuto hora día_mes mes día_semana usuario comando
SHELL=/bin/bash
PATH=/usr/sbin:/usr/bin:/sbin:/bin
MAILTO=""
* * * * * root /opt/aurora6/tools/status_cpu.sh >> /var/log/aurora6/cron_cpu.error.log 2>&1
* * * * * root /opt/aurora6/tools/status_red.sh enp0s3 >> /var/log/aurora6/cron_red.error.log 2>&1
* * * * * root /opt/aurora6/tools/status_disco.sh / >> /var/log/aurora6/cron_disco.error.log 2>&1
EOF
sudo chown root:root "$CRONF"; sudo chmod 0644 "$CRONF"
g "stat -c '%U:%G %a %n' $CRONF"
g "cat $CRONF"
g "date -Is; echo 'Tarea cron temporal ACTIVADA'"
shot 10_cron_activado
date -Is > "$DIR/p4_cron_on.txt"

ban "4  Cron: esperando cuatro cambios de minuto para tener varias ejecuciones automáticas"
for i in $(seq 230 -10 10); do printf '\rQuedan %3d s ' "$i"; sleep 10; done; echo

CON="$(cat "$DIR/p4_cron_on.txt")"
ban "4  Cron (3/4): ejecuciones automáticas registradas por cron en el journal"
g "sudo journalctl -u cron --since '$CON' --no-pager -o short-iso | grep -E 'CMD' | tail -n 15"
g "sudo ls -l $LOGD"
shot 11_cron_journal

ban "4  Cron (4/4a): entradas de status_cpu.log (A) y status_disco.log (C)"
g "sudo tail -n 15 $LOGD/status_cpu.log"
g "sudo grep -A3 '===' $LOGD/status_disco.log | tail -n 16"
shot 12_cron_logs_cpu_disco

ban "4  Cron (4/4b): entradas de status_red.log (B)"
g "sudo grep -E '^===|RX|TX' -A1 $LOGD/status_red.log | grep -vE '^--' | tail -n 30"
shot 13_cron_logs_red

ban "4  Cron: desactivación de la tarea temporal (se comentan las líneas; se conservan los logs)"
g "sudo sed -i -E 's|^(\* \* \* \* \* root)|# \1|' $CRONF"
g "cat $CRONF"
g "date -Is; echo 'Tarea cron temporal DESACTIVADA'"
g "sudo cat $LOGD/cron_cpu.error.log $LOGD/cron_red.error.log $LOGD/cron_disco.error.log 2>/dev/null | head -n 5; echo '(fin de los logs de error de cron)'"
shot 14_cron_desactivado

ban "5  Mantenimiento (1/3): estado ANTES"
g "date -Is"
g "sudo du -sh /var/log"
g "df -h /"
g "df -B1 /"
g "sudo du -sh /var/cache/apt/archives; ls /var/cache/apt/archives/*.deb 2>/dev/null | wc -l"
g "journalctl --disk-usage"
g "sudo apt-get -s autoremove | grep -E '^Remv|upgraded'"
shot 15_mant_antes

ban "5  Mantenimiento (2/3): sudo apt autoremove y sudo apt clean"
g "sudo apt -o DPkg::Lock::Timeout=180 -y autoremove 2>&1 | grep -vE '^(Reading|Building|Leyendo|Creando)' | tail -n 22"
g "sudo apt clean; echo 'apt clean: código '\$?"
shot 16_mant_apt

ban "5  Mantenimiento (3/3): estado DESPUÉS"
g "date -Is"
g "sudo du -sh /var/log"
g "df -h /"
g "df -B1 /"
g "sudo du -sh /var/cache/apt/archives; ls /var/cache/apt/archives/*.deb 2>/dev/null | wc -l"
g "journalctl --disk-usage"
shot 17_mant_despues

ban "5  Ampliación: por qué crecen los logs y cómo se controlan (logrotate y journald)"
g "sudo du -sh /var/log/* 2>/dev/null | sort -h | tail -n 8"
g "ls /etc/logrotate.d"
g "grep -vE '^\s*#|^\s*$' /etc/logrotate.d/rsyslog | head -n 12"
g "systemctl list-timers logrotate.timer --no-pager | head -n 2"
g "grep -hE '^\s*#?\s*(SystemMaxUse|SystemKeepFree|MaxRetentionSec)' /etc/systemd/journald.conf"
shot 18_logrotate

kill "$KP" 2>/dev/null
clear; echo "Capturas terminadas."; shot fin
fi
