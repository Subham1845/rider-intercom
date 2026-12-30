@echo off
setlocal enabledelayedexpansion

set "REPO_ROOT=%~dp0.."
set "TMP_SCAFFOLD=%TEMP%\rider_intercom_scaffold_%RANDOM%"

if not exist "%REPO_ROOT%\app\android" (
  echo Generating fresh Flutter Android scaffolding...
  call flutter create --org com.riderintercom --project-name rider_intercom --platforms=android "%TMP_SCAFFOLD%"
  xcopy /E /I /Q "%TMP_SCAFFOLD%\android" "%REPO_ROOT%\app\android"
  rmdir /S /Q "%TMP_SCAFFOLD%"
)

python "%REPO_ROOT%\scripts\configure_platforms.py" "%REPO_ROOT%\app"
if errorlevel 1 exit /b 1

cd /d "%REPO_ROOT%\app"
call flutter pub get
if errorlevel 1 exit /b 1

call flutter build apk --release ^
  --dart-define="TOKEN_SERVER_URL=%TOKEN_SERVER_URL%" ^
  --dart-define="APP_KEY=%APP_KEY%"
if errorlevel 1 exit /b 1

echo.
echo APK ready at: app\build\app\outputs\flutter-apk\app-release.apk
endlocal
