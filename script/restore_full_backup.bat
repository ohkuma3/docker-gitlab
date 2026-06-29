@echo off
setlocal EnableDelayedExpansion

cd /d %~dp0..

echo.
echo ============================================
echo GitLab Full Restore Script
echo ============================================
echo.

REM --------------------------------------------
REM Backup Directory
REM --------------------------------------------

set "BACKUP_DIR=backup_output"

if not exist "!BACKUP_DIR!" (
    echo ERROR: backup_output directory not found
    pause
    exit /b 1
)

REM --------------------------------------------
REM Search Backup Archives
REM --------------------------------------------

echo Searching full backup archives...
echo.

set COUNT=0

for /f "delims=" %%f in ('powershell -NoProfile -Command "Get-ChildItem -Path \"backup_output\" -Filter *.tar.gz | Select-Object -ExpandProperty Name"') do (
    set /a COUNT+=1
    set "CURRENT_FILE=%%f"

    echo [!COUNT!] !CURRENT_FILE!

    set "FILE!COUNT!=!CURRENT_FILE!"
)

if !COUNT! EQU 0 (
    echo ERROR: no full backup archive found
    pause
    exit /b 1
)

echo.
set /p SELECT=Select backup number:

if "!SELECT!"=="" (
    echo ERROR: no selection
    pause
    exit /b 1
)

set "ARCHIVE_FILE=!FILE%SELECT%!"

if "!ARCHIVE_FILE!"=="" (
    echo ERROR: invalid selection
    pause
    exit /b 1
)

echo.
echo Selected:
echo !ARCHIVE_FILE!

echo.
echo ============================================
echo WARNING
echo ============================================
echo.
echo Current GitLab data will be overwritten.
echo.

set /p CONFIRM=Continue? (YES/NO):

if /I not "!CONFIRM!"=="YES" (
    echo Cancelled
    pause
    exit /b 0
)

REM --------------------------------------------
REM Stop Containers
REM --------------------------------------------

echo.
echo ============================================
echo Stop Containers
echo ============================================

docker compose down

if errorlevel 1 (
    echo ERROR: docker compose down failed
    pause
    exit /b 1
)

REM --------------------------------------------
REM Cleanup Old GitLab Directory
REM --------------------------------------------

echo.
echo ============================================
echo Cleanup Old Data
echo ============================================

if exist gitlab (
    rmdir /S /Q gitlab
)

REM --------------------------------------------
REM Extract Full Backup Archive
REM --------------------------------------------

echo.
echo ============================================
echo Extract Backup Archive
echo ============================================

set "FULL_ARCHIVE_PATH=backup_output\!ARCHIVE_FILE!"

echo.
echo Archive Path:
echo !FULL_ARCHIVE_PATH!
echo.

if not exist "!FULL_ARCHIVE_PATH!" (
    echo ERROR: archive file not found
    pause
    exit /b 1
)

tar -xzf "!FULL_ARCHIVE_PATH!"

if errorlevel 1 (
    echo ERROR: extract failed
    pause
    exit /b 1
)

REM --------------------------------------------
REM Start GitLab
REM --------------------------------------------

echo.
echo ============================================
echo Start GitLab
echo ============================================

docker compose up -d

if errorlevel 1 (
    echo ERROR: docker compose up failed
    pause
    exit /b 1
)

echo.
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
echo ============================================
echo Restore Config into Container
echo ============================================

if exist "gitlab\config" (
    docker cp gitlab\config\. gitlab-ce:/etc/gitlab/
    if errorlevel 1 (
        echo ERROR: Config copy failed
        pause
        exit /b 1
    )
    echo Restarting GitLab to apply restored config...
    docker restart gitlab-ce
    timeout /t 180 >nul
)

REM --------------------------------------------
REM Search GitLab Backup File
REM --------------------------------------------

echo.
echo ============================================
echo Search GitLab Backup File
echo ============================================

set "GITLAB_BACKUP="

for /f "delims=" %%f in ('powershell -NoProfile -Command "Get-ChildItem -Path \"gitlab\backups\" -Filter *_gitlab_backup.tar | Select-Object -ExpandProperty Name"') do (
    set "GITLAB_BACKUP=%%f"
)

if "!GITLAB_BACKUP!"=="" (
    echo ERROR: GitLab backup tar not found
    pause
    exit /b 1
)

echo Found:
echo !GITLAB_BACKUP!

REM --------------------------------------------
REM Create Backup ID
REM --------------------------------------------

set "BACKUP_ID=!GITLAB_BACKUP:.tar=!"
set "BACKUP_ID=!BACKUP_ID:_gitlab_backup=!"

echo.
echo BACKUP ID:
echo !BACKUP_ID!

REM --------------------------------------------
REM Copy Backup Tar into Named Volume
REM --------------------------------------------

echo.
echo ============================================
echo Copy Backup Tar into Container
echo ============================================

if not exist "gitlab\backups\!GITLAB_BACKUP!" (
    echo ERROR: Backup tar file not found: gitlab\backups\!GITLAB_BACKUP!
    pause
    exit /b 1
)

docker cp "gitlab\backups\!GITLAB_BACKUP!" gitlab-ce:/gitlab/backups/
if errorlevel 1 (
    echo ERROR: Backup tar copy failed
    pause
    exit /b 1
)
echo Done.

REM --------------------------------------------
REM Stop Puma / Sidekiq
REM --------------------------------------------

echo.
echo ============================================
echo Stop Puma / Sidekiq
echo ============================================

docker exec -it gitlab-ce gitlab-ctl stop puma
docker exec -it gitlab-ce gitlab-ctl stop sidekiq

REM --------------------------------------------
REM Fix PostgreSQL Extensions
REM --------------------------------------------

echo.
echo ============================================
echo Fix PostgreSQL Extensions
echo ============================================

docker exec -i gitlab-ce gitlab-psql -d gitlabhq_production -c "DROP EXTENSION IF EXISTS pg_trgm CASCADE;"
docker exec -i gitlab-ce gitlab-psql -d gitlabhq_production -c "DROP EXTENSION IF EXISTS btree_gist CASCADE;"

REM --------------------------------------------
REM Restore GitLab Backup
REM --------------------------------------------

echo.
echo ============================================
echo Restore GitLab Backup
echo ============================================

echo.
echo IMPORTANT:
echo When prompted:
echo.
echo     Do you want to continue (yes/no)?
echo.
echo Type:
echo.
echo     yes
echo.

docker exec -it gitlab-ce gitlab-backup restore BACKUP=!BACKUP_ID!

if errorlevel 1 (
    echo ERROR: restore failed
    pause
    exit /b 1
)

REM --------------------------------------------
REM Restart GitLab
REM --------------------------------------------

echo.
echo ============================================
echo Restart GitLab
echo ============================================

docker restart gitlab-ce

echo.
echo ============================================
echo Restore Complete
echo ============================================

echo.
echo Open:
echo http://localhost:8929
echo.

pause