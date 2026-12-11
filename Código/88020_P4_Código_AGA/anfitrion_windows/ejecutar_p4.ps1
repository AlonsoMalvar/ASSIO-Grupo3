# P4 ASSIO - ejecuta toda la práctica en server-asio-g3 desde el PC anfitrión y guarda salidas y capturas.
# Lo abre lanzar_p4.ps1 en una consola de 120x40. Las contraseñas las escribes tú cuando se piden:
#   guillermo 4 veces (+ sudo 2 veces), y usuario_a, alonso y ariadna 3 veces cada una.
# Orden: preparación -> escenario A (CPU) -> B (red) -> C (disco) -> logs, cron y mantenimiento.
# Cada escenario lo lanza su dueño y lo observa otro compañero desde una segunda sesión SSH:
#   A (usuario_a) lo observa alonso, B (alonso) lo observa ariadna, C (ariadna) lo observa usuario_a.
Set-Location $PSScriptRoot
$VM  = "server-asio-g3"
$VBM = "C:\Program Files\Oracle\VirtualBox\VBoxManage.exe"
$ADM = "guillermo@127.0.0.1"
function Ban($t) { Clear-Host; Write-Host "### $t   [$(Get-Date -Format 'dd/MM/yyyy HH:mm:ss')]"; Write-Host "" }
function Sesion($user, $modo, $rol, $aviso) {
    Ban "Escenario $rol - $modo con la cuenta $user"
    Write-Host $aviso
    Write-Host ""
    ssh -t -p 2222 "$user@127.0.0.1" "bash /tmp/p4_sesion.sh $modo $rol"
}

if (-not ((& $VBM list runningvms) -match $VM)) { Write-Host "Arranca primero la VM $VM y vuelve a lanzar el script."; return }

# Servidor de capturas (guarda en .\capturas)
Start-Process powershell.exe -WindowStyle Minimized -ArgumentList "-NoProfile -ExecutionPolicy Bypass -File `"$PSScriptRoot\servidor_capturas.ps1`""
Start-Sleep -Seconds 3

# 1) Copia de scripts y preparación (cuenta de administración)
Ban "Copiando scripts a la VM (contrasena de guillermo, 1/4)"
scp -P 2222 p4_admin.sh p4_sesion.sh scripts\generar_carga_cpu.sh scripts\generar_trafico_red.sh scripts\generar_carga_disco.sh scripts\status_cpu.sh scripts\status_red.sh scripts\status_disco.sh scripts\cron_ejemplo.txt "${ADM}:~/"
if (-not $?) { Write-Host "Fallo al copiar"; return }
Ban "Preparacion en la VM (contrasena de guillermo 2/4 y despues la de sudo)"
ssh -t -p 2222 $ADM "mkdir -p ~/p4/scripts && mv -f ~/p4_admin.sh ~/p4_sesion.sh ~/p4/ && mv -f ~/generar_*.sh ~/status_*.sh ~/cron_ejemplo.txt ~/p4/scripts/ && bash ~/p4/p4_admin.sh preparar"

# 2) Escenarios A, B y C: lanzar (dueño) -> observar (otro compañero) -> después (dueño)
Sesion "usuario_a" "lanzar"   "A" "Contrasena de usuario_a. Linea base + CPU antes/durante (el generador dura 90 s)."
Sesion "alonso"    "observar" "A" "Contrasena de alonso. ESCRIBELA RAPIDO: hay que observar mientras dura la carga de CPU."
Sesion "usuario_a" "despues"  "A" "Contrasena de usuario_a. Espera a que termine la carga y toma el estado despues."

Sesion "alonso"    "lanzar"   "B" "Contrasena de alonso. Linea base + red antes/durante (el trafico dura 90 s)."
Sesion "ariadna"   "observar" "B" "Contrasena de ariadna. ESCRIBELA RAPIDO: hay que observar mientras dura el trafico."
Sesion "alonso"    "despues"  "B" "Contrasena de alonso. Espera a que termine el trafico y toma el estado despues."

Sesion "ariadna"   "lanzar"   "C" "Contrasena de ariadna. Linea base + disco antes/durante (la escritura dura 90 s)."
Sesion "usuario_a" "observar" "C" "Contrasena de usuario_a. ESCRIBELA RAPIDO: hay que observar mientras dura la escritura."
Sesion "ariadna"   "despues"  "C" "Contrasena de ariadna. Espera a que termine, toma el despues y borra sus temporales."

# 3) Logs, cron (unos 5 minutos de espera) y mantenimiento
Ban "Logs, cron y mantenimiento (contrasena de guillermo 3/4 y despues la de sudo). Tarda unos 8 minutos."
ssh -t -p 2222 $ADM "bash ~/p4/p4_admin.sh final"

# 4) Recogida de salidas
Ban "Trayendo las salidas (contrasena de guillermo 4/4)"
New-Item -ItemType Directory -Force salidas | Out-Null
scp -P 2222 "${ADM}:~/p4/p4_*.txt" "${ADM}:/tmp/p4_sesion_*.txt" "${ADM}:/tmp/p4_*.out" salidas\
Write-Host ""
Write-Host "LISTO. Salidas en $PSScriptRoot\salidas y capturas en $PSScriptRoot\capturas"
