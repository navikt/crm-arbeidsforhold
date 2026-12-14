@echo off
setlocal
node "%~dp0create-scratch-org.js" %*
exit /b %ERRORLEVEL%
