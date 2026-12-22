// 1달러데스크: 빌드된 1dollar-desk.exe 에 제작사/버전/설명/아이콘 정보를 넣는다 (코드 서명은 아님)
// electron-builder 의 signAndEditExecutable 을 끈 상태라 이 정보가 "Electron" 으로 남아 있었음.
// 정보가 빈 exe 는 백신이 더 의심하므로 직접 채운다.
// rcedit(외부 exe) 대신 electron-builder 에 이미 들어 있는 resedit(순수 JS)을 쓴다.
//  - rcedit 은 Windows API(EndUpdateResource)로 고치다가 백신이 새 exe 를 잡고 있으면
//    "Unable to commit changes" 로 실패했음. resedit 은 파일을 메모리에서 고쳐 한 번에 쓴다.
// 사용: app 폴더에서  node build\set-exe-info.js [exe 경로]
// 실패해도 빌드는 계속되도록 경고만 하고 끝낸다 (exe 정보가 비어 있을 뿐 앱은 정상).
const path = require('path');
const fs = require('fs');

const app = path.join(__dirname, '..');
const pkg = JSON.parse(fs.readFileSync(path.join(app, 'package.json'), 'utf8'));
const exe = path.resolve(process.argv[2] || path.join(app, 'dist', 'win-unpacked', '1dollar-desk.exe'));
const ico = path.join(app, 'build', 'icon.ico');

function warn(msg) {
  console.log('[경고] ' + msg);
  console.log('       exe 정보 없이 계속 진행합니다 (앱 동작에는 영향 없음).');
  process.exit(0);
}
function sleep(ms) { Atomics.wait(new Int32Array(new SharedArrayBuffer(4)), 0, 0, ms); }

if (!fs.existsSync(exe)) { console.error('[오류] exe 가 없습니다: ' + exe); process.exit(1); }

let ResEdit;
try {
  ResEdit = require(require.resolve('resedit', { paths: [app] }));
} catch (e) {
  warn('resedit 모듈을 찾지 못했습니다 (app 폴더에서 npm install 을 먼저 실행하세요).');
}

const name = (pkg.build && pkg.build.productName) || '1달러데스크';
const v = pkg.version.split('-')[0].split('.').map(n => parseInt(n, 10) || 0).concat([0, 0, 0, 0]).slice(0, 4);
const verText = v.join('.');

let out;
try {
  const exeObj = ResEdit.NtExecutable.from(fs.readFileSync(exe), { ignoreCert: true });
  const res = ResEdit.NtExecutableResource.from(exeObj);

  // 버전 정보
  const vi = ResEdit.Resource.VersionInfo.fromEntries(res.entries)[0] || ResEdit.Resource.VersionInfo.createEmpty();
  const langs = vi.getAllLanguagesForStringValues();
  const lang = langs[0] || { lang: 1033, codepage: 1200 };
  vi.setStringValues(lang, {
    CompanyName: '1dollardesk',
    ProductName: name,
    FileDescription: name + ' 원격 데스크톱',
    LegalCopyright: 'Copyright (C) ' + new Date().getFullYear() + ' 1dollardesk',
    OriginalFilename: '1dollar-desk.exe',
    InternalName: '1dollar-desk',
    FileVersion: verText,
    ProductVersion: verText,
  });
  vi.setFileVersion(v[0], v[1], v[2], v[3], lang.lang);
  vi.setProductVersion(v[0], v[1], v[2], v[3], lang.lang);
  vi.outputToResourceEntries(res.entries);

  // 아이콘 (실패해도 버전 정보는 넣는다)
  if (fs.existsSync(ico)) {
    try {
      const iconFile = ResEdit.Data.IconFile.from(fs.readFileSync(ico));
      const groups = ResEdit.Resource.IconGroupEntry.fromEntries(res.entries);
      const gid = groups.length ? groups[0].id : 1;
      const glang = groups.length ? groups[0].lang : 1033;
      ResEdit.Resource.IconGroupEntry.replaceIconsForResource(res.entries, gid, glang, iconFile.icons.map(i => i.data));
    } catch (e) {
      console.log('[경고] 아이콘을 넣지 못했습니다: ' + e.message);
    }
  }

  res.outputResource(exeObj);
  out = Buffer.from(exeObj.generate());
} catch (e) {
  warn('exe 를 읽거나 고치지 못했습니다: ' + e.message);
}

// 백신이 방금 만든 exe 를 검사하느라 잠깐 잡고 있을 수 있어 몇 번 다시 시도한다
for (let i = 1; i <= 10; i++) {
  try {
    fs.writeFileSync(exe, out);
    console.log('exe 정보 기록 완료: ' + path.basename(exe) + ' ' + verText);
    process.exit(0);
  } catch (e) {
    if (i === 10) warn('exe 에 쓰지 못했습니다 (' + e.code + '). 백신이 파일을 잡고 있거나 앱이 실행 중일 수 있습니다.');
    console.log('       exe 가 사용 중이라 ' + i + '초 뒤 다시 시도합니다... (' + e.code + ')');
    sleep(i * 1000);
  }
}
