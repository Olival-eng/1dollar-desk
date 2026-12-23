@echo off
chcp 949 >nul
setlocal
cd /d "%~dp0"
set NSIS="C:\Program Files (x86)\NSIS\makensis.exe"

rem 버전은 app\package.json 에서 읽음 (설치 파일, exe 정보, 설치 프로그램 정보가 모두 같은 버전이 되도록)
set VER=
for /f "usebackq delims=" %%V in (`node -p "require('./app/package.json').version"`) do set VER=%%V
if "%VER%"=="" (
  echo [오류] app\package.json 에서 버전을 읽지 못했습니다. Node.js 가 설치되어 있는지 확인하세요.
  goto :fail
)

echo ==========================================
echo  1달러데스크 설치 파일 만들기 (버전 %VER%)
echo ==========================================
echo.

if not exist %NSIS% (
  echo [오류] NSIS 가 설치되어 있지 않습니다.
  echo        https://nsis.sourceforge.io/Download 에서 설치한 뒤 다시 실행하세요.
  goto :fail
)
if not exist app\build\icon.ico (
  echo [오류] app\build\icon.ico 가 없습니다.
  goto :fail
)

echo [1/5] 앱 묶는 중 (electron-builder)...
cd app
if not exist node_modules (
  echo       node_modules 가 없어 npm install 을 먼저 실행합니다...
  call npm install
  if errorlevel 1 goto :fail
)
call npx electron-builder --win dir --x64
if errorlevel 1 goto :fail

echo       윈도우 7·임베디드용도 묶는 중 (Electron 22, 32비트. 처음 한 번은 약 90MB를 내려받습니다)...
call npx electron-builder --win dir --ia32 -c.electronVersion=22.3.27 -c.directories.output=dist-win7
if errorlevel 1 goto :fail

echo [2/5] exe 에 제작사/버전/아이콘 정보 넣는 중...
node build\set-exe-info.js dist\win-unpacked\1dollar-desk.exe
if errorlevel 1 goto :fail
node build\set-exe-info.js dist-win7\win-ia32-unpacked\1dollar-desk.exe
if errorlevel 1 goto :fail
cd ..

echo [3/5] 파일 모으는 중...
if exist deploy\win-unpacked rmdir /s /q deploy\win-unpacked
xcopy /e /i /q app\dist\win-unpacked deploy\win-unpacked >nul
if errorlevel 1 goto :fail
copy /y app\build\icon.ico deploy\win-unpacked\ >nul
if exist deploy\win7-unpacked rmdir /s /q deploy\win7-unpacked
xcopy /e /i /q app\dist-win7\win-ia32-unpacked deploy\win7-unpacked >nul
if errorlevel 1 goto :fail
copy /y app\build\icon.ico deploy\win7-unpacked\ >nul

echo [4/5] 설치 파일 만드는 중 (NSIS)...
cd deploy
%NSIS% /V2 /INPUTCHARSET UTF8 /DVERSION=%VER% installer.nsi
if errorlevel 1 goto :fail
%NSIS% /V2 /INPUTCHARSET UTF8 /DVERSION=%VER% /DWIN7 installer.nsi
if errorlevel 1 goto :fail
cd ..

echo [5/5] 결과 확인...
set EXE=deploy\1dollar-desk-setup-%VER%.exe
if not exist "%EXE%" goto :fail
set EXE7=deploy\1dollar-desk-setup-win7-%VER%.exe
if not exist "%EXE7%" goto :fail
for %%F in ("%EXE%") do set SIZE=%%~zF
echo.
echo ==========================================
echo  완성!  %EXE%   (Windows 10/11)
echo         %EXE7%   (Windows 7, 임베디드)
echo  아래는 Windows 10/11 파일 정보입니다.
echo  크기: %SIZE% 바이트
echo  SHA-256:
for /f "skip=1 tokens=*" %%H in ('certutil -hashfile "%EXE%" SHA256 ^| findstr /v "CertUtil"') do echo    %%H
echo ==========================================
echo.
echo 위의 "크기" 와 "SHA-256" 두 줄을 복사해서 Claude 에게 보내주세요.
echo (이 창을 닫지 말고 마우스로 긁어서 복사하거나, 아래 파일을 열어도 됩니다)
(
  echo 크기: %SIZE% 바이트
  for /f "skip=1 tokens=*" %%H in ('certutil -hashfile "%EXE%" SHA256 ^| findstr /v "CertUtil"') do echo SHA-256: %%H
) > deploy\build-result.txt
echo 결과 저장: deploy\build-result.txt
explorer /select,"%CD%\%EXE%"
pause
exit /b 0

:fail
echo.
echo [실패] 위의 빨간 글자(오류 내용)를 화면 캡처해서 Claude 에게 보내주세요.
pause
exit /b 1
