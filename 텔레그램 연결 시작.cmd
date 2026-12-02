@echo off
chcp 65001 >nul
title AX 텔레그램 연결 (이 창을 닫지 마세요)
cd /d "%~dp0"
"%USERPROFILE%\.local\bin\claude.exe" --channels plugin:telegram@claude-plugins-official
