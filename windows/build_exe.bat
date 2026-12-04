@echo off
setlocal
if not defined LEXI_PYTHON set "LEXI_PYTHON=%~dp0.venv\Scripts\python.exe"

if not exist "%LEXI_PYTHON%" (
    python -m venv "%~dp0.venv"
    if errorlevel 1 exit /b 1
)
"%LEXI_PYTHON%" -m pip install -r "%~dp0requirements-build.txt"
if errorlevel 1 exit /b 1

"%LEXI_PYTHON%" -m PyInstaller --noconfirm --noconsole --onefile --clean ^
    --name "Lexi" ^
    --icon "%~dp0lexi.ico" ^
    --distpath "%~dp0dist" ^
    --workpath "%~dp0build" ^
    --specpath "%~dp0build" ^
    --add-data "%~dp0lexi.ico;." ^
    --add-data "%~dp0lexi_icon.png;." ^
    "%~dp0lexi_win_island.py"
if errorlevel 1 exit /b 1

echo Built "%~dp0dist\Lexi.exe"
exit /b 0
