// 1달러데스크: 빌드된 1dollar-desk.exe 에 제작사/버전/설명/아이콘 정보를 넣는다 (코드 서명은 아님)
// electron-builder 의 signAndEditExecutable 을 끈 상태라 이 정보가 비어 있거나 "Electron" 으로 남아 있었음.
// 정보가 빈 exe 는 백신이 더 의심하므로 rcedit 으로 직접 채운다.
// 사용: app 폴더에서  node build\set-exe-info.js [exe 경로]
//       (rcedit 이 없으면 먼저  npm install --no-save rcedit@4 )
const path = require('path');
const fs = require('fs');
const { execFileSync } = require('child_process');

const app = path.join(__dirname, '..');
const pkg = JSON.parse(fs.readFileSync(path.join(app, 'package.json'), 'utf8'));
const exe = process.argv[2] || path.join(app, 'dist', 'win-unpacked', '1dollar-desk.exe');
if (!fs.existsSync(exe)) { console.error('[오류] exe 가 없습니다: ' + exe); process.exit(1); }

let binDir;
try {
  binDir = path.join(path.dirname(require.resolve('rcedit/package.json', { paths: [app] })), 'bin');
} catch (e) {
  console.error('[오류] rcedit 이 없습니다. app 폴더에서  npm install --no-save rcedit@4  를 실행하세요.');
  process.exit(1);
}
const rcedit = ['rcedit-x64.exe', 'rcedit.exe'].map(f => path.join(binDir, f)).find(f => fs.existsSync(f));
if (!rcedit) { console.error('[오류] rcedit 실행 파일을 찾지 못했습니다: ' + binDir); process.exit(1); }

const name = (pkg.build && pkg.build.productName) || '1달러데스크';
const ver = pkg.version.split('-')[0].split('.').concat(['0', '0', '0', '0']).slice(0, 4).join('.');
const strings = {
  CompanyName: '1dollardesk',
  ProductName: name,
  FileDescription: name + ' 원격 데스크톱',
  LegalCopyright: 'Copyright (C) ' + new Date().getFullYear() + ' 1dollardesk',
  OriginalFilename: '1dollar-desk.exe',
  InternalName: '1dollar-desk',
};
const args = [exe, '--set-file-version', ver, '--set-product-version', ver];
const ico = path.join(app, 'build', 'icon.ico');
if (fs.existsSync(ico)) args.push('--set-icon', ico);
for (const [k, v] of Object.entries(strings)) args.push('--set-version-string', k, v);

execFileSync(rcedit, args, { stdio: 'inherit' });
console.log('exe 정보 기록 완료: ' + path.basename(exe) + ' ' + ver);
