@echo off
rem Builds the offline Luau runner (once) and runs every test in tests\*_test.luau.
rem Needs Visual Studio 2022 (any edition) with "Desktop development with C++".
setlocal enabledelayedexpansion
cd /d "%~dp0.."

where cl >nul 2>nul
if not errorlevel 1 goto build
for %%e in (Community Professional Enterprise BuildTools) do (
    if exist "%ProgramFiles%\Microsoft Visual Studio\2022\%%e\VC\Auxiliary\Build\vcvars64.bat" (
        call "%ProgramFiles%\Microsoft Visual Studio\2022\%%e\VC\Auxiliary\Build\vcvars64.bat" >nul 2>nul
        goto build
    )
)
echo Visual Studio 2022 with C++ tools not found.
exit /b 1

:build
set "LU=third_party\luau"
set "OUT=build\tests"
if not exist "%OUT%\luau" mkdir "%OUT%\luau"

if exist "%OUT%\luau.lib" goto runner
echo Building Luau (first run only, about a minute)...
set "SRCS="
for %%d in (Ast Bytecode Compiler VM Common) do for %%f in (%LU%\%%d\src\*.cpp) do set "SRCS=!SRCS! %%f"
cl /nologo /c /std:c++17 /O2 /MT /EHsc /W0 /utf-8 /DLUA_USE_LONGJMP=1 ^
   /I %LU%\Common\include /I %LU%\Bytecode\include /I %LU%\Ast\include /I %LU%\Compiler\include /I %LU%\VM\include /I %LU%\VM\src ^
   /Fo"%OUT%\luau\\" !SRCS! >"%OUT%\luau-build.log"
if errorlevel 1 (
    type "%OUT%\luau-build.log"
    exit /b 1
)
lib /nologo /out:"%OUT%\luau.lib" "%OUT%\luau\*.obj"
if errorlevel 1 exit /b 1

:runner
cl /nologo /std:c++20 /O2 /MT /EHsc /W4 /permissive- /utf-8 ^
   /I %LU%\VM\include /I %LU%\Compiler\include ^
   tests\luau_runner.cpp "%OUT%\luau.lib" /Fo"%OUT%\\" /Fe"%OUT%\luau_runner.exe"
if errorlevel 1 exit /b 1

set FAILED=0
for %%t in (tests\*_test.luau) do (
    echo.
    echo == %%~nxt
    "%OUT%\luau_runner.exe" "%%t" --package "packages\vise_trailer" "tests\lib"
    if errorlevel 1 set FAILED=1
)
echo.
if "%FAILED%"=="1" (
    echo SOME TESTS FAILED
    exit /b 1
)
echo ALL TESTS PASSED
