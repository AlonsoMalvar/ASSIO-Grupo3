# Abre una consola de 120x40 y ejecuta ejecutar_p4.ps1 dentro (las capturas salen todas del mismo tamaño).
# Uso: powershell -ExecutionPolicy Bypass -File .\lanzar_p4.ps1
$cmd = "mode con: cols=120 lines=40; `$host.UI.RawUI.WindowTitle='server-asio-g3 (SSH) P4'; & '$PSScriptRoot\ejecutar_p4.ps1'"
Start-Process conhost.exe -ArgumentList "powershell.exe -NoExit -NoProfile -ExecutionPolicy Bypass -Command `"$cmd`""
