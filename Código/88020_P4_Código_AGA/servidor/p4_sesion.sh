#!/bin/bash
# P4 ASSIO - evidencias que cada integrante obtiene en SU PROPIA sesión SSH.
# Uso, dentro de la sesión SSH con la cuenta de trabajo:
#   bash /tmp/p4_sesion.sh lanzar   A|B|C   línea base, estado "antes", arranque del generador y "durante"
#   bash /tmp/p4_sesion.sh observar A|B|C   validación desde una segunda sesión SSH (otro compañero)
#   bash /tmp/p4_sesion.sh despues  A|B|C   estado "después" (espera a que termine el generador)
# Guarda la salida en /tmp/p4_sesion_<usuario>_<modo>_<rol>.txt y pide al anfitrión las capturas.

MODO="${1:-}"; R="${2:-}"
T=/opt/aurora6/tools
DEST=10.0.2.2                # destino de red: puerta de enlace NAT = PC anfitrión
IFACE=enp0s3
case "$R" in A|B|C) ;; *) echo "Uso: bash $0 lanzar|observar|despues A|B|C"; exit 1 ;; esac
case "$MODO" in lanzar|observar|despues) ;; *) echo "Uso: bash $0 lanzar|observar|despues A|B|C"; exit 1 ;; esac

H="$(hostname)"; ME="$(whoami)"
LOG="/tmp/p4_sesion_${ME}_${MODO}_${R}.txt"
exec > >(tee "$LOG") 2>&1

# Directorio de la prueba de disco: /tmp si es un disco, /var/tmp si /tmp es tmpfs (memoria)
DBASE=/tmp
[ "$(findmnt -n -o FSTYPE -T /tmp)" = "tmpfs" ] && DBASE=/var/tmp

shot() {
    sleep 1
    if { exec 3<>/dev/tcp/10.0.2.2/8765; } 2>/dev/null; then
        printf 'GET /%s HTTP/1.0\r\n\r\n' "$1" >&3; cat <&3 >/dev/null; exec 3>&-
    fi
    sleep 1
}
ban() { clear; echo "### $1   [$(date '+%d/%m/%Y %H:%M:%S %Z')]"; echo; }
u() { echo "$ME@$H:~\$ $*"; bash -c "$*" 2>&1; }
# top en modo batch: se toma la 2.ª muestra (la 1.ª da medias desde el arranque)
topn() { echo "top -b -n 2 -d 1 $2 | awk '/^top -/{k++} k==2' | head -n $1"; }

case "$R" in
    A) GEN=generar_carga_cpu.sh;   PAT='generar_carga_cpu|aurora6-cpu'; OUT=/tmp/p4_carga_cpu.out ;;
    B) GEN=generar_trafico_red.sh; PAT='generar_trafico_red|ping -n -c';  OUT=/tmp/p4_trafico_red.out ;;
    C) GEN=generar_carga_disco.sh; PAT='generar_carga_disco';             OUT=/tmp/p4_carga_disco.out ;;
esac

if [ "$MODO" = "lanzar" ]; then
    ban "1  Línea base común (1/2) - miembro $R con su cuenta $ME, antes de cualquier carga"
    u "date -Is; whoami; hostname"
    u "uptime"
    u "$(topn 12)"
    u "free -h"
    shot S_${R}_1_base_1

    ban "1  Línea base común (2/2) - miembro $R ($ME)"
    u "df -h"
    u "ip a"
    shot S_${R}_1_base_2

    case "$R" in
    A)
        ban "2A Miembro A ($ME): CPU/RAM ANTES de la carga"
        u "date -Is; nproc"
        u "uptime"
        u "$(topn 14 '-o %CPU')"
        u "ps aux --sort=-%cpu | head -n 6"
        u "free -h"
        shot A_1_antes
        setsid nohup stdbuf -oL "$T/$GEN" 90 1 128 > "$OUT" 2>&1 < /dev/null &
        sleep 15
        ban "2A Miembro A ($ME): CPU/RAM DURANTE la carga (generador lanzado con 90 s, 1 proceso, 128 MiB)"
        u "cat $OUT"
        u "uptime"
        u "$(topn 12 '-o %CPU')"
        u "ps aux --sort=-%cpu | head -n 4"
        u "free -h"
        shot A_2_durante
        ;;
    B)
        ban "2B Miembro B ($ME): red ANTES del tráfico (destino $DEST, interfaz $IFACE)"
        u "date -Is; ip -br addr show $IFACE; ip route get $DEST"
        u "ip -s link show $IFACE"
        u "ping -c 10 $DEST"
        u "ss -tuna"
        shot B_1_antes
        setsid nohup stdbuf -oL "$T/$GEN" "$DEST" 90 1 > "$OUT" 2>&1 < /dev/null &
        sleep 15
        ban "2B Miembro B ($ME): red DURANTE el tráfico (generador lanzado: 90 s, 1 paquete/s)"
        u "head -n 3 $OUT; tail -n 4 $OUT"
        u "date -Is; ip -s link show $IFACE"
        u "ss -tuna"
        u "pgrep -a ping"
        shot B_2_durante
        ;;
    C)
        ban "2C Miembro C ($ME): disco ANTES de la carga (directorio base $DBASE)"
        u "date -Is; findmnt -T /tmp; findmnt -T $DBASE"
        u "df -h"
        u "df -B1 $DBASE"
        u "du -sh $DBASE/aurora6-* 2>/dev/null || echo 'sin temporales aurora6-*'"
        u "$(topn 5)"
        shot C_1_antes
        setsid nohup stdbuf -oL "$T/$GEN" 256 90 "$DBASE" > "$OUT" 2>&1 < /dev/null &
        sleep 25
        ban "2C Miembro C ($ME): disco DURANTE la carga (generador lanzado: 256 MiB en 90 s)"
        u "cat $OUT"
        u "df -h $DBASE"
        u "df -B1 $DBASE"
        u "du -sh $DBASE/aurora6-* 2>/dev/null"
        u "$(topn 12)"
        u "vmstat 1 3"
        shot C_2_durante
        ;;
    esac
    echo; echo "Fin de la sesión 'lanzar' de $ME. El generador sigue en segundo plano. Salida en $LOG"
    exit 0
fi

if [ "$MODO" = "observar" ]; then
    case "$R" in A) DUE=usuario_a ;; B) DUE=alonso ;; C) DUE=ariadna ;; esac
    if ! pgrep -f "$PAT" >/dev/null; then
        echo "AVISO: el generador del miembro $R ya no está activo; la observación llega tarde."
    fi
    case "$R" in
    A)
        ban "2A Validación desde otra sesión SSH: $ME observa la carga de CPU de $DUE"
        u "date -Is; whoami; who"
        u "pgrep -a -u $DUE -f 'aurora6|python3'"
        u "$(topn 12 '-o %CPU')"
        u "ps aux --sort=-%cpu | head -n 4"
        u "free -h; uptime"
        shot A_3_observa_${ME}
        ;;
    B)
        ban "2B Validación desde otra sesión SSH: $ME observa el tráfico de red de $DUE"
        u "date -Is; whoami; who"
        u "pgrep -a -u $DUE ping"
        u "ping -c 10 $DEST"
        u "ip -s link show $IFACE"
        u "ss -tuna"
        shot B_3_observa_${ME}
        ;;
    C)
        ban "2C Validación desde otra sesión SSH: $ME observa la carga de disco de $DUE"
        u "date -Is; whoami; who"
        u "pgrep -a -u $DUE -f 'generar_carga_disco|python3'"
        u "df -h $DBASE; df -B1 $DBASE"
        u "ls -ld $DBASE/aurora6-*"
        u "du -sh $DBASE/aurora6-* 2>&1"
        u "$(topn 10)"
        u "vmstat 1 3"
        shot C_3_observa_${ME}
        ;;
    esac
    echo; echo "Fin de la observación de $ME. Salida en $LOG"
    exit 0
fi

# despues: esperar a que termine el generador de este rol
printf 'Esperando a que termine el generador del miembro %s' "$R"
for i in $(seq 1 150); do
    pgrep -u "$ME" -f "$PAT" >/dev/null || break
    printf '.'; sleep 2
done
echo; sleep 8

case "$R" in
A)
    ban "2A Miembro A ($ME): CPU/RAM DESPUÉS de la carga"
    u "cat $OUT"
    u "date -Is; uptime"
    u "$(topn 12 '-o %CPU')"
    u "ps aux --sort=-%cpu | head -n 4"
    u "free -h"
    shot A_4_despues
    ;;
B)
    ban "2B Miembro B ($ME): red DESPUÉS del tráfico"
    u "tail -n 7 $OUT"
    u "date -Is; ip -s link show $IFACE"
    u "ping -c 10 $DEST"
    u "ss -tuna"
    shot B_4_despues
    ;;
C)
    DIR="$(ls -d "$DBASE"/aurora6-disco-* 2>/dev/null | head -n 1)"
    ban "2C Miembro C ($ME): disco DESPUÉS de la carga (temporales conservados)"
    u "tail -n 6 $OUT"
    u "date -Is; df -h $DBASE"
    u "df -B1 $DBASE"
    u "du -sh $DBASE/aurora6-*"
    u "ls -l $DIR"
    u "$(topn 5)"
    shot C_4_despues

    ban "2C Miembro C ($ME): limpieza de SOLO los temporales de esta ejecución"
    LIMPIA="$(grep -A1 'Limpieza exacta' "$OUT" | tail -n 1)"
    u "df -B1 $DBASE"
    u "$LIMPIA"
    u "ls -d $DBASE/aurora6-* 2>/dev/null || echo 'temporales aurora6-* eliminados'"
    u "df -B1 $DBASE; df -h $DBASE"
    shot C_5_limpieza
    ;;
esac
echo; echo "Fin de la sesión 'despues' de $ME. Salida en $LOG"
