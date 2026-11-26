@echo off
node "%~dp0fake-cli.mjs" openclaw %*
exit /b %ERRORLEVEL%
