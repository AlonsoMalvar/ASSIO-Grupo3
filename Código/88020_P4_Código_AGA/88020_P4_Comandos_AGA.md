# Comandos de la Práctica 4 · Grupo 3

ASSIO (88020) · Monitorización del sistema, tareas programadas y mantenimiento (proyecto AURORA-6)

Cada comando lleva una explicación corta de lo que hace y, cuando sirve, el resultado que obtuvimos. Todo se hizo el 10/12/2026 en el servidor del grupo (`server-asio-g3`, en el PC de Guillermo). El reloj de la VM estaba atrasado y marca 20/11/2026 00:43 - 00:57 UTC; las horas de abajo son las de la VM. La preparación, los logs, cron y el mantenimiento los hizo la cuenta de administración `guillermo` (necesitan sudo). Cada escenario lo lanzó su integrante con su propia cuenta y lo observó otro compañero desde una segunda sesión SSH.

| Miembro | Integrante | Cuenta | Escenario | Generador | Script de cron |
|---|---|---|---|---|---|
| A | Guillermo | usuario_a | CPU y RAM | `generar_carga_cpu.sh 90 1 128` | `status_cpu.sh` |
| B | Alonso | alonso | Red | `generar_trafico_red.sh 10.0.2.2 90 1` | `status_red.sh enp0s3` |
| C | Ariadna | ariadna | Disco | `generar_carga_disco.sh 256 90 /var/tmp` | `status_disco.sh /` |

## Índice

- [0. Preparación del servidor](#0-preparación-del-servidor)
- [1. Línea base común](#1-línea-base-común)
- [2A. CPU y RAM (Guillermo)](#2a-cpu-y-ram-guillermo)
- [2B. Red (Alonso)](#2b-red-alonso)
- [2C. Disco (Ariadna)](#2c-disco-ariadna)
- [3. Logs](#3-logs)
- [4. Cron](#4-cron)
- [5. Mantenimiento](#5-mantenimiento)

---

# 0. Preparación del servidor

```powershell
ssh -p 2222 guillermo@127.0.0.1
```
Entra en la VM con la cuenta de administración (127.0.0.1 y no localhost, porque en Windows localhost va por IPv6).

```bash
hostnamectl | grep -E 'Operating System|Kernel|Virtualization'
nproc; free -h; lsblk -d; df -h /
```
Entorno: Ubuntu 26.04.1 LTS, kernel 7.0.0-38-generic, 1 vCPU, 1.6 GiB de RAM, 3.0 GiB de swap, disco de 25G y raíz de 22G (18 % usado).

```bash
findmnt -T /tmp; findmnt -T /var/tmp
```
Tipo de sistema de archivos de cada ruta. `/tmp` es **tmpfs** (en RAM) y `/var/tmp` está en `/dev/sda2` (ext4, disco). Por eso la prueba de disco se hizo en `/var/tmp`.

```bash
sudo install -d -o root -g root -m 0755 /opt/aurora6 /opt/aurora6/tools
sudo install -o root -g root -m 0755 generar_carga_cpu.sh generar_trafico_red.sh generar_carga_disco.sh /opt/aurora6/tools/
sudo install -o root -g root -m 0755 status_cpu.sh status_red.sh status_disco.sh /opt/aurora6/tools/
sudo install -d -o root -g root -m 0750 /var/log/aurora6
```
Instala los scripts del docente: de root y con modo 755, para que todos los ejecuten pero nadie más los modifique. El directorio de logs queda en 750 (solo root escribe y los demás no pueden ni listarlo).

```bash
echo 'Inicio de las pruebas de la P4' | logger -t aurora6-p4-admin
```
Deja una marca en el journal con la etiqueta `aurora6-p4-admin` para saber desde cuándo consultar.

# 1. Línea base común

Cada integrante, con su cuenta y antes de cualquier carga:

```bash
date -Is; whoami; hostname
uptime
top -b -n 2 -d 1 | awk '/^top -/{k++} k==2' | head -n 12
free -h
df -h
ip a
```
- `top -b -n 2 -d 1`: modo batch, 2 muestras separadas 1 s. Nos quedamos con la segunda, porque la primera da porcentajes desde el arranque.
- `free -h`: lo que importa es `available` (1.2 GiB de 1.6 GiB). `buff/cache` es caché que se libera si hace falta.
- `df -h`: `/dev/sda2` 22G, 3.5G usados, 17G libres (18 %).
- `ip a`: `enp0s3` con `10.0.2.15/24`.
- `uptime`: carga media de 1, 5 y 15 min. Con 1 vCPU, una carga de 1 ya es la CPU llena. Resultados: A 2.77/1.48/0.73, B 2.31/2.11/1.12, C 1.21/1.63/1.09.

# 2A. CPU y RAM (Guillermo)

```bash
setsid nohup stdbuf -oL /opt/aurora6/tools/generar_carga_cpu.sh 90 1 128 > /tmp/p4_carga_cpu.out 2>&1 < /dev/null &
```
Lanza el generador en segundo plano: 90 s, 1 proceso (el máximo con 1 vCPU) y 128 MiB. `setsid nohup` lo separa de la sesión para que siga aunque se cierre y `stdbuf -oL` hace que la salida se escriba línea a línea en el archivo. Inicio 00:44:31 (PID 13682), trabajador PID 13686, fin 00:46:01 con resultado 0.

```bash
top -b -n 2 -d 1 -o %CPU | awk '/^top -/{k++} k==2' | head -n 12
ps aux --sort=-%cpu | head -n 4
free -h; uptime
```
Durante: `aurora6-cpu` (PID 13686) al 76 % en top y 76.7 % en ps (`python3 - 90 1 128`), CPU 0.0 % inactiva, RAM usada de 400.6 a 522.6 MiB, carga 2.52 (3.93 en la observación de Alonso). Después: memoria otra vez en 405.8 MiB y carga bajando.

```bash
pgrep -a -u usuario_a -f 'aurora6|python3'
```
Lo que usó Alonso para ver el proceso de otra cuenta desde su sesión.

# 2B. Red (Alonso)

```bash
ip -br addr show enp0s3; ip route get 10.0.2.2
```
La interfaz y la ruta hacia el destino. `10.0.2.2` es la pasarela del NAT de VirtualBox (el propio PC).

```bash
ip -s link show enp0s3
ping -c 10 10.0.2.2
ss -tuna
```
- `ip -s link`: contadores acumulados RX/TX en bytes y paquetes, errores y descartes. Hay que restar muestras: de antes a después, +242 paquetes recibidos y +226 enviados.
- `ping -c 10`: 10 paquetes; antes 0 % pérdida y 3.2 ms de media, después 0 % y 13.9 ms (picos de 64 ms).
- `ss -tuna`: sockets TCP y UDP (escucha y conectados). SSH en el 22, DNS local en 127.0.0.53/54, DHCP en el 68, chrony en el 323 y la sesión SSH `10.0.2.15:22 ↔ 10.0.2.2:61523`. ICMP no sale en ss.

```bash
setsid nohup stdbuf -oL /opt/aurora6/tools/generar_trafico_red.sh 10.0.2.2 90 1 > /tmp/p4_trafico_red.out 2>&1 < /dev/null &
pgrep -a ping
```
Un ping por segundo durante 90 s. Resultado: 89/89 recibidos, 0 % de pérdida, RTT 0.706/7.467/95.902 ms y código 1, porque `-c 90 -w 90` no deja tiempo al paquete 90 (no es pérdida).

# 2C. Disco (Ariadna)

```bash
df -h; df -B1 /var/tmp
du -sh /var/tmp/aurora6-* 2>/dev/null
```
`df -B1` da los bytes exactos (df -h redondea y apenas cambia). Antes: 3737178112 B usados.

```bash
setsid nohup stdbuf -oL /opt/aurora6/tools/generar_carga_disco.sh 256 90 /var/tmp > /tmp/p4_carga_disco.out 2>&1 < /dev/null &
```
Escribe 256 MiB en 90 s en `/var/tmp/aurora6-disco-y6qbsajs/datos.bin` (más `LEEME.txt`). Terminó con 268435456 bytes y resultado 0.

```bash
top -b -n 2 -d 1 | awk '/^top -/{k++} k==2' | head -n 12
vmstat 1 3
```
python3 (PID 14553) usa poca CPU (1-8.5 %); el trabajo lo hace el kernel: `bo` con ráfagas de unos 8 MiB/s y `wa` hasta 25 %. La caché de memoria crece ~263 MiB.

```bash
ls -ld /var/tmp/aurora6-*; du -sh /var/tmp/aurora6-* 2>&1
```
Desde otra cuenta: el directorio es `drwx------` de ariadna y `du` da Permission denied. El compañero valida con df, top y vmstat.

```bash
rm -f -- /var/tmp/aurora6-disco-y6qbsajs/datos.bin /var/tmp/aurora6-disco-y6qbsajs/LEEME.txt && rmdir -- /var/tmp/aurora6-disco-y6qbsajs
df -B1 /var/tmp
```
Limpieza con el comando exacto que imprime el generador. Se recuperaron 268443648 B (256 MiB).

# 3. Logs

```bash
sudo journalctl -t aurora6-p4 -t aurora6-p4-admin --since '2026-11-20T00:43:50+00:00' --no-pager -o short-iso
```
Marcas de inicio y fin de los tres generadores (`logger -t aurora6-p4`). Ejemplo: `CPU inicio PID=13682 segundos=90 procesos=1 RAM_total_MiB=128` a las 00:44:31.

```bash
sudo journalctl --since '15 minutes ago' --no-pager | tail -n 12
```
Actividad reciente: los simuladores de la P3 y cada uso de sudo con su `COMMAND=`.

```bash
sudo journalctl -p warning -b --no-pager | tail -n 14
```
Prioridad warning o peor desde el arranque. Solo avisos del kernel `workqueue: ... hogged CPU for >10000us`: hardware emulado lento con 1 vCPU.

```bash
sudo journalctl -u ssh --since '2026-11-20T00:43:50+00:00' --no-pager -o short-iso | grep -E 'Accepted|session opened|Disconnected'
```
Las 10 sesiones SSH de las pruebas (`Accepted password for ... from 10.0.2.2`).

# 4. Cron

```bash
sudo /opt/aurora6/tools/status_cpu.sh && sudo /opt/aurora6/tools/status_red.sh enp0s3 && sudo /opt/aurora6/tools/status_disco.sh /
stat -c '%U:%G %a %n' /opt/aurora6/tools/status_*.sh
systemctl is-active cron; systemctl is-enabled cron
```
Prueba manual de los scripts, permisos (root:root 755) y estado de cron (active, enabled).

```bash
sudo tee /etc/cron.d/aurora6-p4 > /dev/null <<'EOF'
SHELL=/bin/bash
PATH=/usr/sbin:/usr/bin:/sbin:/bin
MAILTO=""
* * * * * root /opt/aurora6/tools/status_cpu.sh >> /var/log/aurora6/cron_cpu.error.log 2>&1
* * * * * root /opt/aurora6/tools/status_red.sh enp0s3 >> /var/log/aurora6/cron_red.error.log 2>&1
* * * * * root /opt/aurora6/tools/status_disco.sh / >> /var/log/aurora6/cron_disco.error.log 2>&1
EOF
sudo chmod 644 /etc/cron.d/aurora6-p4
```
Una línea por rol, cada minuto, como root. El campo `root` solo existe en `/etc/crontab` y `/etc/cron.d`. El archivo no lleva extensión (cron ignora nombres con punto). Activado a las 00:52:59.

```bash
sudo journalctl -u cron --since '2026-11-20T00:53:01+00:00' --no-pager -o short-iso | grep CMD
sudo ls -l /var/log/aurora6
sudo tail -n 15 /var/log/aurora6/status_cpu.log
sudo grep -A3 '===' /var/log/aurora6/status_disco.log | tail -n 16
sudo grep -E '^===|RX|TX' -A1 /var/log/aurora6/status_red.log | tail -n 30
```
12 ejecuciones automáticas (00:53, 00:54, 00:55 y 00:56) y sus entradas en cada log. Los `cron_*.error.log` quedaron vacíos.

```bash
sudo sed -i -E 's|^(\* \* \* \* \* root)|# \1|' /etc/cron.d/aurora6-p4
cat /etc/cron.d/aurora6-p4
```
Desactiva la tarea comentando las líneas (00:57:07). Los logs se conservan.

# 5. Mantenimiento

```bash
date -Is
sudo du -sh /var/log
df -h /; df -B1 /
sudo du -sh /var/cache/apt/archives
journalctl --disk-usage
sudo apt-get -s autoremove | grep -E '^Remv|upgraded'
```
Antes: /var/log 87M, / con 3.5G usados (18 %), caché de apt 255M (58 .deb), journal 80.3M. La simulación no propone quitar nada.

```bash
sudo apt autoremove
sudo apt clean
```
`autoremove` quita dependencias que ya no hacen falta (0 en nuestro caso). `clean` borra los .deb descargados.

Después: / con 3.2G usados (16 %), 379092992 B liberados (361.5 MiB), caché de apt 16K y /var/log igual (87M).

```bash
sudo du -sh /var/log/* | sort -h | tail -n 8
ls /etc/logrotate.d
systemctl list-timers logrotate.timer --no-pager
grep -E 'SystemMaxUse|SystemKeepFree' /etc/systemd/journald.conf
```
Ampliación: el journal es lo que más ocupa (81M), logrotate rota los logs de rsyslog cada semana y journald usa sus límites por defecto.
