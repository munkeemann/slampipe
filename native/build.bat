@echo off
for /f "delims=" %%i in ('"%ProgramFiles(x86)%\Microsoft Visual Studio\Installer\vswhere.exe" -products * -latest -property installationPath') do call "%%i\VC\Auxiliary\Build\vcvars64.bat" >nul
cd /d "%~dp0"
cl /nologo /O1 /GS- /W3 steady_locale.c /link /DLL /NODEFAULTLIB /ENTRY:DllMain /OUT:steady_locale.dll kernel32.lib
del steady_locale.obj steady_locale.exp steady_locale.lib
