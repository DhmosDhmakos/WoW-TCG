@echo off
cd /d "%~dp0"
ruby web.rb --multiplayer
if errorlevel 1 pause
