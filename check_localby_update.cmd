@echo off
setlocal
cd /d "%~dp0"
if not exist "lib\browse_posts.dart" goto missing
if not exist "pubspec.yaml" goto missing
where flutter >nul 2>&1
if errorlevel 1 goto missing
echo Checking dependencies in this extracted copy...
call flutter pub get > localby-check-results.txt 2>&1
if errorlevel 1 goto failed
echo Running analyzer...
call flutter analyze --no-pub >> localby-check-results.txt 2>&1
set "analysis=%errorlevel%"
echo Running the complete test suite...
call flutter test --no-pub --reporter expanded >> localby-check-results.txt 2>&1
set "tests=%errorlevel%"
echo Analysis exit %analysis%, tests exit %tests%. >> localby-check-results.txt
type localby-check-results.txt
echo See localby-check-results.txt in this folder. Review warnings as well as errors.
pause
if not "%analysis%"=="0" exit /b 1
exit /b %tests%
:failed
type localby-check-results.txt
echo Dependency setup failed. See localby-check-results.txt.
pause
exit /b 1
:missing
echo Extract the complete ZIP and check that flutter is available on PATH.
pause
exit /b 1
