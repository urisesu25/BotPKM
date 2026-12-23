@echo off
chcp 65001 >nul
title Twitch - Pokemon
rem Abre el puente entre Twitch y el juego. Deja esta ventana abierta mientras juegas.
rem Quita la "edicion rapida": si no, un clic en la ventana la congela (modo Seleccionar) y dejan de llegar los canjes.
powershell -NoProfile -Command "$s='[DllImport(\"kernel32.dll\")]public static extern IntPtr GetStdHandle(int h);[DllImport(\"kernel32.dll\")]public static extern bool GetConsoleMode(IntPtr h,out uint m);[DllImport(\"kernel32.dll\")]public static extern bool SetConsoleMode(IntPtr h,uint m);';$k=Add-Type -MemberDefinition $s -Name C -Namespace W -PassThru;$h=$k::GetStdHandle(-10);$m=0;[void]$k::GetConsoleMode($h,[ref]$m);[void]$k::SetConsoleMode($h,($m -band -bnot 0x40) -bor 0x80)"
where node >nul 2>nul || (echo Falta Node.js. Instalalo desde https://nodejs.org y vuelve a abrir esto. & pause & exit /b)
node --no-warnings "%~dp0puente.mjs" "%~dp0.."
pause
