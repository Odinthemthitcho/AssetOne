@echo off
setlocal
cd /d "%~dp0"
where flutter >nul 2>&1 || (echo Hay them Flutter vao PATH. & pause & exit /b 1)
call flutter pub get || (pause & exit /b 1)
echo Mo san may ao Android. Co the dung so ca nhan hoac du lieu mau khi chua co API.
call flutter run --dart-define-from-file=config/development.json
if errorlevel 1 pause
