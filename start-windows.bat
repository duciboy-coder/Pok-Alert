@echo off
setlocal EnableExtensions EnableDelayedExpansion
chcp 65001 >nul
title PokeAlert CH - Surveillance Restocks Pokemon TCG (Suisse)
cd /d "%~dp0"

set "PORT=4577"
set "RUBYOPT=-EUTF-8"

REM Ajouter les chemins courants Ruby / WinGet / SQLite au PATH
set "PATH=%~dp0;%LOCALAPPDATA%\Microsoft\WinGet\Links;C:\Ruby34-x64\bin;C:\Ruby33-x64\bin;C:\Ruby32-x64\bin;C:\Ruby31-x64\bin;%LOCALAPPDATA%\Programs\Ruby34-x64\bin;%LOCALAPPDATA%\Programs\Ruby33-x64\bin;C:\Program Files\SQLite;%PATH%"

REM Chercher sqlite3.exe dans les packages WinGet si le lien n'est pas encore cree
for /d %%D in ("%LOCALAPPDATA%\Microsoft\WinGet\Packages\SQLite*") do (
    if exist "%%D\sqlite3.exe" set "PATH=%%D;!PATH!"
)

echo ======================================================
echo   PokeAlert CH - Lancement sur Windows
echo ======================================================
echo.

REM 1. Verifier Ruby
where ruby >nul 2>&1
if errorlevel 1 (
    echo [1/3] Ruby n'est pas encore installe. Installation automatique via winget...
    where winget >nul 2>&1
    if errorlevel 1 (
        echo.
        echo ERREUR : winget n'est pas disponible sur ce PC.
        echo Installez Ruby depuis https://rubyinstaller.org/downloads/ puis relancez start-windows.bat
        echo.
        pause
        exit /b 1
    )
    winget install --id RubyInstallerTeam.Ruby.3.3 -e --accept-source-agreements --accept-package-agreements
    set "PATH=C:\Ruby33-x64\bin;C:\Ruby34-x64\bin;%LOCALAPPDATA%\Programs\Ruby33-x64\bin;%LOCALAPPDATA%\Microsoft\WinGet\Links;!PATH!"
    where ruby >nul 2>&1
    if errorlevel 1 (
        echo.
        echo Ruby vient d'etre installe ! Fermez cette fenetre puis double-cliquez a nouveau sur start-windows.bat.
        echo.
        pause
        exit /b 0
    )
)

REM 2. Verifier le gem webrick (requis a partir de Ruby 3.0)
ruby -r webrick -e "exit 0" >nul 2>&1
if errorlevel 1 (
    echo [2/3] Installation du module serveur web ^(webrick^)...
    call gem install webrick --no-document
)

REM 3. Verifier SQLite3 CLI
where sqlite3 >nul 2>&1
if errorlevel 1 (
    echo [3/3] SQLite3 n'est pas encore installe. Installation automatique via winget...
    where winget >nul 2>&1
    if errorlevel 1 (
        echo.
        echo ERREUR : Installez sqlite3 depuis https://www.sqlite.org/download.html ^(sqlite-tools-win-x64^)
        echo puis copiez sqlite3.exe dans ce dossier et relancez start-windows.bat.
        echo.
        pause
        exit /b 1
    )
    winget install --id SQLite.SQLite -e --accept-source-agreements --accept-package-agreements
    set "PATH=%LOCALAPPDATA%\Microsoft\WinGet\Links;!PATH!"
    for /d %%D in ("%LOCALAPPDATA%\Microsoft\WinGet\Packages\SQLite*") do (
        if exist "%%D\sqlite3.exe" set "PATH=%%D;!PATH!"
    )
    where sqlite3 >nul 2>&1
    if errorlevel 1 (
        echo.
        echo SQLite3 vient d'etre installe ! Fermez cette fenetre puis double-cliquez a nouveau sur start-windows.bat.
        echo.
        pause
        exit /b 0
    )
)

echo.
echo [OK] Ruby et SQLite3 prets !
echo Demarrage de PokeAlert CH sur http://127.0.0.1:%PORT% ...
echo.
echo IMPORTANT : NE FERMEZ PAS CETTE FENETRE NOIRE tant que vous utilisez le site !
echo             ^(Si vous la fermez, le site affichera "Failed to fetch".^)
echo.

REM Attendre que le serveur reponde vraiment avant d'ouvrir le navigateur
start "" /b powershell -NoProfile -WindowStyle Hidden -Command "for($i=0;$i -lt 25;$i++){ try { $r = Invoke-WebRequest -UseBasicParsing -Uri 'http://127.0.0.1:%PORT%/api/health' -TimeoutSec 2; if($r.StatusCode -eq 200){ Start-Process 'http://127.0.0.1:%PORT%'; break } } catch {}; Start-Sleep -Milliseconds 700 }"

ruby server.rb %PORT%
echo.
echo ======================================================
echo   Le serveur PokeAlert CH s'est arrete.
echo   Si une erreur s'affiche ci-dessus, envoyez une capture d'ecran.
echo ======================================================
pause
