Unicode true
; 1달러데스크 설치 프로그램 (NSIS)
; - 관리자 권한으로 Program Files 에 설치하고 Windows 방화벽 허용 규칙을 등록한다
; - 예전 사용자별 설치(AppData\Local\Programs)는 자동으로 정리한다
; 빌드: makensis /INPUTCHARSET UTF8 /DVERSION=0.1.4 installer.nsi  (설치파일만들기.cmd 가 자동으로 넘김)
!define APPNAME "1달러데스크"
!define APPDIR "1dollar-desk"
!define EXE "1dollar-desk.exe"
!ifndef VERSION
  !define VERSION "0.1.4"
!endif
!define COMPANY "1dollardesk"
!define UNKEY "Software\Microsoft\Windows\CurrentVersion\Uninstall\1dollar-desk"
!define RUNKEY "Software\Microsoft\Windows\CurrentVersion\Run"
!define FWRULE "1dollar-desk"

Name "$(APPTITLE)"
; /DWIN7 을 넘기면 Windows 7·임베디드용 (Electron 22, 32비트. 32비트와 64비트 Windows 모두 설치됨)
!ifdef WIN7
  !define SRC "win7-unpacked"
  !define OUT "1dollar-desk-setup-win7-${VERSION}.exe"
!else
  !define SRC "win-unpacked"
  !define OUT "1dollar-desk-setup-${VERSION}.exe"
!endif
OutFile "${OUT}"
InstallDir "$PROGRAMFILES64\${APPDIR}"
RequestExecutionLevel admin
SetCompressor /SOLID lzma
BrandingText "$(APPTITLE) ${VERSION}"

!include "MUI2.nsh"
!include "LogicLib.nsh"
!include "WinVer.nsh"
!include "x64.nsh"
!define MUI_ICON "${SRC}\icon.ico"
!define MUI_UNICON "${SRC}\icon.ico"
!define MUI_FINISHPAGE_NOREBOOTSUPPORT
; 설치 첫 화면: 사기 주의 안내
!define MUI_WELCOMEPAGE_TITLE "$(WTITLE)"
!define MUI_WELCOMEPAGE_TEXT "$(WTEXT)"
!insertmacro MUI_PAGE_WELCOME
!insertmacro MUI_PAGE_COMPONENTS
!insertmacro MUI_PAGE_INSTFILES
!insertmacro MUI_UNPAGE_CONFIRM
!insertmacro MUI_UNPAGE_INSTFILES
; 설치 화면 언어: Windows 표시 언어가 한국어면 한국어, 그 밖에는 영어 (맨 앞에 넣은 언어가 기본값)
!insertmacro MUI_LANGUAGE "English"
!insertmacro MUI_LANGUAGE "Korean"
!define KO ${LANG_KOREAN}
!define EN ${LANG_ENGLISH}

; 바로가기와 프로그램 목록에 보이는 이름. 언어를 바꿔 다시 설치해도 겹치지 않게 두 이름을 모두 지우고 새로 만든다
!define APPNAME_EN "1DollarDesk"
LangString APPTITLE ${KO} "${APPNAME}"
LangString APPTITLE ${EN} "${APPNAME_EN}"
LangString UNLINK ${KO} "${APPNAME} 제거"
LangString UNLINK ${EN} "Uninstall ${APPNAME_EN}"
LangString WTITLE ${KO} "누가 시켜서 설치하는 거라면 사기입니다"
LangString WTITLE ${EN} "If someone told you to install this, it is a scam"
LangString WTEXT ${KO} "이 프로그램으로 접속한 사람은 내 PC 화면을 보고 마우스와 키보드를 마음대로 쓸 수 있습니다.$\r$\n$\r$\n은행, 경찰, 검찰, 금융감독원, 고객센터는 원격 제어 프로그램 설치를 요구하지 않습니다. 전화나 문자로 설치하라는 말을 들었다면 [취소]를 누르고 전화를 끊으세요.$\r$\n$\r$\n피해가 의심되면 경찰청 112에 신고하세요.$\r$\n$\r$\n내가 직접 쓰려고 설치하는 경우에만 [다음]을 누르세요."
LangString WTEXT ${EN} "Anyone who connects with this program can see your screen and freely use your mouse and keyboard.$\r$\n$\r$\nBanks, the police, government agencies and customer support never ask you to install remote control software. If a call or text message told you to install this, click [Cancel] and hang up.$\r$\n$\r$\nIf you think you have been scammed, report it to the police (112 in Korea).$\r$\n$\r$\nClick [Next] only if you are installing this for your own use."
LangString NEEDADMIN ${KO} "관리자 권한이 필요합니다.$\r$\n설치 파일을 다시 실행하고 '예'를 눌러 주세요."
LangString NEEDADMIN ${EN} "Administrator rights are required.$\r$\nRun the installer again and click 'Yes'."
LangString OLDWIN ${KO} "이 PC의 Windows(XP, Vista 또는 같은 세대의 임베디드)는 지원하지 않습니다.$\r$\nWindows 7 이상에서 설치해 주세요."
LangString OLDWIN ${EN} "This version of Windows (XP, Vista or an embedded edition of the same generation) is not supported.$\r$\nPlease install on Windows 7 or later."
LangString NEEDWIN7 ${KO} "이 설치 파일은 Windows 10/11 64비트용입니다.$\r$\n이 PC에는 'Windows 7·임베디드용' 설치 파일(1dollar-desk-setup-win7)을 받아 설치해 주세요."
LangString NEEDWIN7 ${EN} "This installer is for 64-bit Windows 10/11.$\r$\nOn this PC, please use the installer for Windows 7 and embedded editions (1dollar-desk-setup-win7)."
LangString SECMAIN ${KO} "1달러데스크 (필수)"
LangString SECMAIN ${EN} "1DollarDesk (required)"
LangString SECAUTO ${KO} "윈도우 시작할 때 자동 실행 (원격 PC에 권장)"
LangString SECAUTO ${EN} "Start with Windows (recommended for remote PCs)"

; 설치 파일 속성(자세히 탭)에 보이는 정보. 비어 있으면 백신이 더 의심한다
VIProductVersion "${VERSION}.0"
VIFileVersion "${VERSION}.0"
VIAddVersionKey /LANG=1042 "ProductName" "${APPNAME}"
VIAddVersionKey /LANG=1042 "CompanyName" "${COMPANY}"
VIAddVersionKey /LANG=1042 "LegalCopyright" "Copyright (C) 2026 ${COMPANY}"
VIAddVersionKey /LANG=1042 "FileDescription" "${APPNAME} 설치 프로그램"
VIAddVersionKey /LANG=1042 "FileVersion" "${VERSION}"
VIAddVersionKey /LANG=1042 "ProductVersion" "${VERSION}"
VIAddVersionKey /LANG=1042 "OriginalFilename" "${OUT}"
VIAddVersionKey /LANG=1033 "ProductName" "${APPNAME_EN}"
VIAddVersionKey /LANG=1033 "CompanyName" "${COMPANY}"
VIAddVersionKey /LANG=1033 "LegalCopyright" "Copyright (C) 2026 ${COMPANY}"
VIAddVersionKey /LANG=1033 "FileDescription" "${APPNAME_EN} Setup"
VIAddVersionKey /LANG=1033 "FileVersion" "${VERSION}"
VIAddVersionKey /LANG=1033 "ProductVersion" "${VERSION}"
VIAddVersionKey /LANG=1033 "OriginalFilename" "${OUT}"

; 32비트 Windows 에는 64비트용 폴더와 레지스트리가 따로 없음
!macro SetArch
  ${If} ${RunningX64}
    SetRegView 64
    StrCpy $INSTDIR "$PROGRAMFILES64\${APPDIR}"
  ${Else}
    StrCpy $INSTDIR "$PROGRAMFILES32\${APPDIR}"
  ${EndIf}
!macroend

Function .onInit
  ; 이 PC에서 실행되지 않는 버전이면 설치하지 않고 이유를 알림
  ${IfNot} ${AtLeastWin7}
    MessageBox MB_ICONSTOP "$(OLDWIN)" /SD IDOK
    SetErrorLevel 1150
    Quit
  ${EndIf}
!ifndef WIN7
  ${IfNot} ${AtLeastWin10}
  ${OrIfNot} ${RunningX64}
    MessageBox MB_ICONSTOP "$(NEEDWIN7)" /SD IDOK
    SetErrorLevel 1150
    Quit
  ${EndIf}
!endif
  UserInfo::GetAccountType
  Pop $0
  ${If} $0 != "admin"
    MessageBox MB_ICONSTOP "$(NEEDADMIN)"
    SetErrorLevel 740
    Quit
  ${EndIf}
  !insertmacro SetArch
  SetShellVarContext all
  ; 실행 중이면 덮어쓰기가 실패하므로 종료하고 완전히 끝날 때까지 기다림
  nsExec::Exec 'taskkill /F /IM ${EXE}'
  Sleep 2000
FunctionEnd

Section "$(SECMAIN)" SecMain
  SectionIn RO

  ; 예전 버전(사용자별 설치, 0.1.x)의 파일/바로가기/등록 정보 정리. 사용자 설정과 주소록은 그대로 둔다
  SetShellVarContext current
  RMDir /r "$LOCALAPPDATA\Programs\${APPDIR}"
  Delete "$DESKTOP\${APPNAME}.lnk"
  RMDir /r "$SMPROGRAMS\${APPNAME}"
  DeleteRegKey HKCU "${UNKEY}"
  DeleteRegValue HKCU "${RUNKEY}" "1dollar-desk"
  SetShellVarContext all

  SetOutPath "$INSTDIR"
  File /r "${SRC}\*.*"
  WriteUninstaller "$INSTDIR\uninstall.exe"
  Delete "$DESKTOP\${APPNAME}.lnk"
  Delete "$DESKTOP\${APPNAME_EN}.lnk"
  RMDir /r "$SMPROGRAMS\${APPNAME}"
  RMDir /r "$SMPROGRAMS\${APPNAME_EN}"

  CreateShortcut "$DESKTOP\$(APPTITLE).lnk" "$INSTDIR\${EXE}" "" "$INSTDIR\icon.ico"
  CreateDirectory "$SMPROGRAMS\$(APPTITLE)"
  CreateShortcut "$SMPROGRAMS\$(APPTITLE)\$(APPTITLE).lnk" "$INSTDIR\${EXE}" "" "$INSTDIR\icon.ico"
  CreateShortcut "$SMPROGRAMS\$(APPTITLE)\$(UNLINK).lnk" "$INSTDIR\uninstall.exe"

  WriteRegStr HKLM "${UNKEY}" "DisplayName" "$(APPTITLE)"
  WriteRegStr HKLM "${UNKEY}" "DisplayVersion" "${VERSION}"
  WriteRegStr HKLM "${UNKEY}" "Publisher" "${COMPANY}"
  WriteRegStr HKLM "${UNKEY}" "DisplayIcon" "$INSTDIR\icon.ico"
  WriteRegStr HKLM "${UNKEY}" "InstallLocation" "$INSTDIR"
  WriteRegStr HKLM "${UNKEY}" "UninstallString" '"$INSTDIR\uninstall.exe"'
  WriteRegDWORD HKLM "${UNKEY}" "NoModify" 1
  WriteRegDWORD HKLM "${UNKEY}" "NoRepair" 1

  ; Windows 방화벽 허용 규칙 (첫 실행 때 뜨던 방화벽 창 대신). 같은 이름 규칙은 지우고 다시 만든다
  nsExec::Exec 'netsh advfirewall firewall delete rule name="${FWRULE}"'
  nsExec::Exec 'netsh advfirewall firewall add rule name="${FWRULE}" dir=in action=allow program="$INSTDIR\${EXE}" enable=yes profile=any description="1dollardesk remote desktop"'

  ; 설치가 끝나면 자동으로 다시 실행. explorer 를 거쳐 관리자 권한이 아닌 보통 권한으로 실행한다
  ; (관리자 권한으로 뜨면 탐색기에서 앱 창으로 파일을 끌어다 놓을 수 없음)
  ${If} ${FileExists} "$WINDIR\explorer.exe"
    Exec '"$WINDIR\explorer.exe" "$INSTDIR\${EXE}"'
  ${Else} ; 탐색기를 뺀 임베디드 Windows
    Exec '"$INSTDIR\${EXE}"'
  ${EndIf}
SectionEnd

Section "$(SECAUTO)" SecAuto
  ; --hidden: PC 켤 때는 창 없이 트레이 아이콘만 (바로가기로 켜면 창이 보임)
  WriteRegStr HKLM "${RUNKEY}" "1dollar-desk" '"$INSTDIR\${EXE}" --hidden'
SectionEnd

Section "-NoAuto"
  ; 자동 실행을 고르지 않았으면 예전 설정을 지운다
  ${IfNot} ${SectionIsSelected} ${SecAuto}
    DeleteRegValue HKLM "${RUNKEY}" "1dollar-desk"
  ${EndIf}
SectionEnd

Function un.onInit
  ${If} ${RunningX64}
    SetRegView 64
  ${EndIf}
  SetShellVarContext all
FunctionEnd

Section "Uninstall"
  nsExec::Exec 'taskkill /F /IM ${EXE}'
  Sleep 1000
  nsExec::Exec 'netsh advfirewall firewall delete rule name="${FWRULE}"'
  Delete "$DESKTOP\${APPNAME}.lnk"
  Delete "$DESKTOP\${APPNAME_EN}.lnk"
  RMDir /r "$SMPROGRAMS\${APPNAME}"
  RMDir /r "$SMPROGRAMS\${APPNAME_EN}"
  RMDir /r "$INSTDIR"
  DeleteRegKey HKLM "${UNKEY}"
  DeleteRegValue HKLM "${RUNKEY}" "1dollar-desk"
SectionEnd
