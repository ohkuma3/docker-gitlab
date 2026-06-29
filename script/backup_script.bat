@echo off
setlocal enabledelayedexpansion

REM ============================================
REM GitLab Full Backup Script for Windows
REM ============================================

cd /d %~dp0

REM --------------------------------------------
REM Create timestamp
REM --------------------------------------------

for /f %%i in ('powershell -NoProfile -Command "Get-Date -Format yyyyMMdd_HHmmss"') do set DT=%%i

REM --------------------------------------------
REM Directory & Retention settings
REM --------------------------------------------

set BACKUP_DIR=backup_output
set TEMP_DIR=%BACKUP_DIR%\gitlab_backup_%DT%

REM 世代管理の保存日数（この日数より古いファイルを削除します）
set PURGE_DAYS=10

echo.
echo ============================================
echo Create backup directories
echo ============================================

mkdir "%BACKUP_DIR%" >nul 2>&1
mkdir "%TEMP_DIR%" >nul 2>&1

REM --------------------------------------------
REM Step 1 : GitLab official backup
REM --------------------------------------------

echo.
echo ============================================
echo Step 1 : GitLab Backup Create
echo ============================================

docker exec -t gitlab-ce gitlab-backup create

if errorlevel 1 (
echo.
echo ERROR: gitlab-backup create failed
pause
exit /b 1
)

REM --------------------------------------------
REM Step 2 : Copy required files
REM --------------------------------------------

echo.
echo ============================================
echo Step 2 : Copy Files
echo ============================================

mkdir "%TEMP_DIR%\gitlab" >nul 2>&1

REM compose file
copy docker-compose.yml "%TEMP_DIR%" >nul

REM env file
copy .env "%TEMP_DIR%" >nul

REM backup_script.bat file
copy backup_script.bat "%TEMP_DIR%" >nul

REM restore_full_backup.bat file
copy restore_full_backup.bat "%TEMP_DIR%" >nul

REM GitLab config (from named volume)
docker cp gitlab-ce:/etc/gitlab "%TEMP_DIR%\gitlab\config"

REM GitLab official backup tar files (from named volume)
docker cp gitlab-ce:/gitlab/backups "%TEMP_DIR%\gitlab\backups"

REM --------------------------------------------
REM Step 3 : Compress archive
REM --------------------------------------------

echo.
echo ============================================
echo Step 3 : Compress TAR.GZ
echo ============================================

tar -czf "%BACKUP_DIR%\gitlab_full_backup_%DT%.tar.gz" -C "%TEMP_DIR%" .
if errorlevel 1 (
echo.
echo ERROR: compression failed
pause
exit /b 1
)

REM --------------------------------------------
REM Step 4 : Cleanup temp files
REM --------------------------------------------

echo.
echo ============================================
echo Step 4 : Cleanup Temp
echo ============================================

rmdir /S /Q "%TEMP_DIR%"

REM --------------------------------------------
REM Step 5 : Delete backups older than specified days (世代管理)
REM --------------------------------------------

echo.
echo ============================================
echo Step 5 : Delete Old Backups (Older than %PURGE_DAYS% days)
echo ============================================

if exist "%BACKUP_DIR%" (
    forfiles /p "%BACKUP_DIR%" /m "gitlab_full_backup_*.tar.gz" /d -%PURGE_DAYS% /c "cmd /c del /q @path" 2>nul
)

REM --------------------------------------------
REM Complete
REM --------------------------------------------

echo.
echo ============================================
echo Backup Complete
echo ============================================

echo.
echo Output:
echo %BACKUP_DIR%\gitlab_full_backup_%DT%.tar.gz

echo.
pause