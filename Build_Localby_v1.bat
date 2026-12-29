@echo off
setlocal
cd /d "%~dp0"
findstr /L /C:"signup-gender" "lib\auth_brand_update.dart" >nul
if errorlevel 1 (
  echo Missing updated signup screen. Merge the patch into the project root first.
  exit /b 1
)
call flutter pub get
if errorlevel 1 exit /b 1
if defined LOCALBY_GITHUB_OWNER (
  call flutter build apk --release --dart-define=LOCALBY_GITHUB_OWNER=%LOCALBY_GITHUB_OWNER%
) else (
  echo Test build only. GitHub auto updates and invite downloads are not configured.
  call flutter build apk --release
)
if errorlevel 1 exit /b 1
copy /Y "build\app\outputs\flutter-apk\app-release.apk" "build\app\outputs\flutter-apk\Localby.apk" >nul
if errorlevel 1 exit /b 1
echo Localby v0.1.0 ready in build\app\outputs\flutter-apk\Localby.apk
echo GitHub release tag v0.1.0 - attach Localby.apk
