"""Check the release identity before packaging or publishing. No network access."""
from pathlib import Path
import hashlib, json, plistlib, re, subprocess

root = Path(__file__).resolve().parents[1]
def read(path):
    return (root / path).read_text(encoding='utf-8')
def require(condition, label):
    if not condition:
        raise SystemExit('FAIL ' + label)

record = json.loads(read('Docs/desktop.json'))
version, files = record['version'], record['packages']
require(re.fullmatch(r'[0-9]+\.[0-9]+\.[0-9]+', version), 'invalid release version')
info = plistlib.loads((root / 'Info.plist').read_bytes())
require(info['CFBundleDisplayName'] == info['CFBundleName'] == '普尔查', 'app display name')
require(info['CFBundleShortVersionString'] == version and int(info['CFBundleVersion']) == record['macBuild'], 'Mac build')
for f in ['Windows/package.json','Windows/package-lock.json','Windows/compat/package-lock.json']:
    package = json.loads(read(f))
    require(package['version'] == version, f)
    if 'packages' in package:
        require(package['packages']['']['version'] == version, f + ' root version')
        require(package['packages']['node_modules/electron']['version'].split('.')[0] == ('43' if 'compat/' in f else '45'), f + ' runtime')
require('class="ver">'+version+'<' in read('Resources/Research.html'), 'workspace version')
require("const version='"+version+"'" in read('Accounts/Cloud/Account.js'), 'account window version')
require('applicationNameForUserAgent = AppRelease.current.webAgent' in read('Sources/Preview.swift'), 'web preview identity')
require(not re.search(r'(?:Puer|Wudengcha)(?:-Mac)?/\d', ''.join(f.read_text() for f in (root/'Sources').glob('*.swift'))), 'hardcoded Swift user agent')
project = root / '普尔查.xcodeproj/project.pbxproj'
require(project.is_file() and len(list(root.glob('*.xcodeproj/project.pbxproj')))==1, 'project name')
objects = plistlib.loads(project.read_bytes())['objects']
phase, = [o for o in objects.values() if o['isa']=='PBXSourcesBuildPhase']
compiled = [objects[objects[key]['fileRef']]['path'] for key in phase['files']]
sources = [p.name for folder in ('Sources','Tests') for p in (root/folder).glob('*.swift')]
require(sorted(compiled) == sorted(sources), 'Xcode source membership')
for f in ('README.md','Docs/Account.md','Docs/Build.md','Docs/Validation.md','Linux/README.md'):
    require(version in read(f).splitlines()[0], 'document headline ' + f)
for f in [root/'README.md',*(root/'Docs').glob('*.md'),root/'Linux/README.md']:
    body = f.read_text()
    for link in re.findall(r'\]\(([^\s)]+)\)',body):
        if link.startswith(('https://','http://','#','mailto:')):
            continue
        target = (f.parent / link.split('#')[0]).resolve()
        require(root in target.parents and target.exists(), f.name+' broken link '+link)
    require(not re.search(r'Puer-(?!'+re.escape(version)+r'-)\d+\.\d+',body), f.name+' references another installer version')
models = {'mac':'macOS-universal.dmg','windows':'Windows-x64.exe','windows-arm64':'Windows-arm64.exe','windows-x86':'Windows-x86.exe'}
models.update({'linux-'+cpu+'-'+ext.split('.')[0]: 'Linux-'+cpu+'.'+ext for cpu in ('x64','arm64') for ext in ('deb','rpm','tar.xz')})
require(set(models) == set(files), 'missing or unexpected target')
require(len(set(item['sha256'][:12] for item in files.values()))==len(models), 'duplicate package identifier')
for key, suffix in models.items():
    item = files[key]
    require(item['name']=='Puer-'+version+'-'+suffix, key+' filename')
    require(10_000_000<item['size']<250_000_000 and re.fullmatch('[0-9a-f]{64}',item['sha256']), key+' digest or length')
    if '/releases/download/' in read('README.md'):
        require('/releases/download/'+version+'/'+item['name']+')' in read('README.md'), key+' missing README download')
for name, targets in [('mac-desktop',['mac']),('windows',['mac','windows']),('verify-download',['mac','windows']),('linux',[]),('distribute',[])]:
    f = '.github/workflows/'+name+'.yml'
    body = read(f)
    require(version in body.splitlines()[0] and '雾灯查' not in body, f+' title')
    for key in targets:
        require(files[key]['sha256'] in body, f+' digest '+key)
    require(not re.search(r'Puer-(?!'+re.escape(version)+r'-)\d+\.\d+',body), f+' stale release')
require('CFBundleExecutable' in read('.github/workflows/mac-desktop.yml'), 'Mac executable metadata')
if (root/'.git').exists():
    tracked = subprocess.check_output(['git','ls-files','-z'],cwd=root).decode().split('\0')
    for name in filter(None,tracked):
        require(not re.search(r'(^|/)(?:admin|cloud/migrations|\.env[^/]*|node_modules|public\.json|xcuserdata|dist)(/|$)|\.(?:sql|db|sqlite|pem|p12|key|exe|dmg|deb|rpm)$', name, re.I), 'private or generated file '+name)
print('PASS Puer',version,'·',len(files),'downloads ·',len(compiled),'Swift files · project, documentation and workflows')
