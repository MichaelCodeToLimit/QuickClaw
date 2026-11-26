@echo off
node "%~dp0fake-cli.mjs" claude %*
exit /b %ERRORLEVEL%
