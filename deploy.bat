@echo off
REM Deploy Astro Fuwari blog to GitHub Pages
REM Usage: deploy.bat "your commit message"

if "%~1"=="" (
    set "MSG=Update blog %date%"
) else (
    set "MSG=%~1"
)

echo ==^> Building Astro site...
call pnpm build
if %ERRORLEVEL% NEQ 0 (
    echo Build failed!
    exit /b 1
)

echo ==^> Renaming _astro to astro for GitHub Pages...
cd dist

if exist "_astro" (
    move _astro astro >nul
    REM Byte-level find-replace to avoid corrupting UTF-8 Chinese text
    python -c "import pathlib;[p.write_bytes(p.read_bytes().replace(b'/_astro/',b'/astro/')) for p in pathlib.Path('.').rglob('*') if p.suffix in ('.html','.js','.css') and p.is_file()]"
    echo    Done renaming.
)

echo ==^> Deploying: %MSG%
if exist ".git" rmdir /s /q .git
git init
git add -A
git commit -m "%MSG%"
git branch -M master
git remote add origin https://github.com/dididudu998/dididudu998.github.io.git
git push --force origin master
if %ERRORLEVEL% NEQ 0 (
    echo.
    echo [FAILED] git push failed - the site was NOT updated!
    echo          Check your network / Git credentials, then re-run this script.
    exit /b 1
)

echo ==^> Deploy complete!
