@echo off
setlocal enabledelayedexpansion
cd /d %~dp0..

echo.
echo ============================================
echo Run GitLab Database Migrations
echo ============================================
echo.

REM Check if container is running
docker ps --format "{{.Names}}" | findstr /C:"gitlab-ce" >nul
if errorlevel 1 (
    echo GitLab container is NOT running.
    echo Please start: docker compose up -d
    pause
    exit /b 1
)

REM Wait for healthy
echo Waiting for GitLab to become healthy...
echo.
set MAX_RETRY=300
set RETRY=0
:WAIT_LOOP
set /a RETRY+=1
if !RETRY! gtr !MAX_RETRY! (
    echo.
    echo Timeout: GitLab did not become healthy within !MAX_RETRY! seconds.
    pause
    exit /b 1
)
for /f "tokens=*" %%s in ('docker inspect --format "{{.State.Health.Status}}" gitlab-ce 2^>nul') do set STATUS=%%s
if /I "!STATUS!"=="healthy" goto HEALTHY
if /I "!STATUS!"=="none" goto HEALTHY
if /I "!STATUS!"=="starting" (
    <nul set /p "=."
    timeout /t 1 /nobreak >nul
    goto WAIT_LOOP
)
if /I "!STATUS!"=="unhealthy" (
    echo.
    echo GitLab health check failed ^(!STATUS!^)
    pause
    exit /b 1
)
<nul set /p "=."
timeout /t 1 /nobreak >nul
goto WAIT_LOOP
:HEALTHY

echo.
echo GitLab is healthy ^(!STATUS!^)
echo.
echo Running database migrations...
echo.

docker compose exec -T web gitlab-rake db:migrate 2>&1
if errorlevel 1 (
    echo.
    echo FAILED: Migration encountered errors.
    pause
    exit /b 1
)

echo.
echo SUCCESS: Database migration completed.
pause
