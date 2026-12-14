@echo off
setlocal
cd /d "%~dp0backend" || exit /b 1
where node >nul 2>&1 || (echo Hay cai Node.js. & pause & exit /b 1)
if not exist "node_modules\express\package.json" (
  call npm ci || (pause & exit /b 1)
)
if not exist "node_modules\nodemailer\package.json" (
  call npm ci || (pause & exit /b 1)
)
if not defined DOTENV_CONFIG_PATH if not exist ".env" if exist "%LOCALAPPDATA%\AssetOne\backend.env" (
  set "DOTENV_CONFIG_PATH=%LOCALAPPDATA%\AssetOne\backend.env"
  set "DOTENV_CONFIG_QUIET=true"
)
if defined DOTENV_CONFIG_PATH goto start_api
if not exist ".env" (
  call npm run keys || (pause & exit /b 1)
  echo Da tao backend\.env. Dien tai khoan SQL Server, doc README.md va chay npm run migrate truoc khi dang nhap.
  pause
  exit /b 0
)
call npm run keys || (pause & exit /b 1)

:start_api
call npm start
set "ASSETONE_START_EXIT_CODE=%ERRORLEVEL%"
if not "%ASSETONE_START_EXIT_CODE%"=="0" pause
exit /b %ASSETONE_START_EXIT_CODE%
