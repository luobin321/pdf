@echo off
setlocal EnableExtensions
set "PYTHONIOENCODING=utf-8"
set "PY=%PDF_SKILL_PYTHON%"
if not defined PY (
  for /f "usebackq delims=" %%i in (`powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0find_python.ps1"`) do set "PY=%%i"
)
if not defined PY (
  echo [pdf.cmd] No Python with PyMuPDF found. Install Python 3 and run: pip install pymupdf
  echo [pdf.cmd] Or set PDF_SKILL_PYTHON to a python.exe that has pymupdf.
  exit /b 1
)
"%PY%" "%~dp0pdf_tool.py" %*
exit /b %ERRORLEVEL%
