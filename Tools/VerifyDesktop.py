"""Verify local release inputs offline. --published and --website check the live release."""
from pathlib import Path
import argparse, hashlib, json, plistlib, re, subprocess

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
    require('/releases/download/'+version+'/'+item['name']+')' in read('README.md'), key+' missing README download')
for name, targets in [('mac-desktop',['mac']),('windows',['mac','windows']),('verify-download',['mac','windows']),('linux',[]),('distribute',[])]:
    f = '.github/workflows/'+name+'.yml'
    body = read(f)
    require(version in body.splitlines()[0] and '雾灯查' not in body, f+' title')
    require('contents: write' not in body and 'PUER_DRAFT_' not in body, f+' must be read-only')
    require(not re.search('wudengcha-(?:driver|install)|wudengchainstall', body, re.I), f+' stale staging path')
    for key in targets:
        require(files[key]['sha256'] in body, f+' digest '+key)
    require(not re.search(r'Puer-(?!'+re.escape(version)+r'-)\d+\.\d+',body), f+' stale release')
require('CFBundleExecutable' in read('.github/workflows/mac-desktop.yml'), 'Mac executable metadata')
if (root/'.git').exists():
    tracked = subprocess.check_output(['git','ls-files','-z'],cwd=root).decode().split('\0')
    for name in filter(None,tracked):
        require(not re.search(r'(^|/)(?:admin|cloud/migrations|\.env[^/]*|node_modules|public\.json|xcuserdata|dist)(/|$)|\.(?:sql|db|sqlite|pem|p12|key|exe|dmg|deb|rpm)$', name, re.I), 'private or generated file '+name)
print('PASS Puer',version,'·',len(files),'downloads ·',len(compiled),'Swift files · project, documentation and workflows')

readme=read('README.md')
repo='shengbomax/wudengcha'
downloads='https://github.com/'+repo+'/releases/download/'+version+'/'
manifest_name='Puer-'+version+'-SHA256SUMS.txt'
require(set(re.findall(re.escape(downloads)+r'([^\s)]+)',readme))=={p['name'] for p in files.values()}|{manifest_name}, 'README release links')
require('/tag/'+version+')' in readme and '发布前检查' not in readme,'stable release link')
require('| 检查更新 | ⌘U |' not in readme and '不支持 Intel' not in readme,'instructions')
for platform in ('mac','windows','linux'):
    require('https://shengbomax.top/puer/'+platform+'/' in readme, 'missing guide '+platform)
mac_check=read('.github/workflows/mac-desktop.yml')
require("VERSION: '"+version+"'" in mac_check and 'IMAGE: '+files['mac']['name'] in mac_check, 'Mac release pin')
require('CFBundleVersion raw -o - "$app/Contents/Info.plist")" == '+str(record['macBuild'])+' ]]' in mac_check, 'Mac build pin')
require('cpu: arm64' in mac_check and 'cpu: x86_64' in mac_check, 'both Mac runners')
require('Puer-'+version+'-Windows-$cpu.exe' in read('Windows/tests/installed.ps1'),'Windows installer version')
require("proof['version']=='"+version+"'" in read('Windows/tests/linux-accept.py'),'Linux runtime version')
require("'/download/"+version+"/'" in read('Windows/tests/download.cjs'),'download verification version')
require("packageName('"+version+"',host)" in read('Windows/platform.cjs'),'update display version')
require(len(list((root/'.github/workflows').glob('*.yml')))==5, 'review workflow coverage')
print('PASS release links, read-only workflows, platform matrix, correct guide and build pins')

def online(website):
    from urllib.request import Request, build_opener, HTTPRedirectHandler
    from urllib.parse import urlsplit
    from html.parser import HTMLParser
    from time import sleep
    class Redirect(HTTPRedirectHandler):
        def redirect_request(self, req, fp, code, msg, headers, newurl):
            u=urlsplit(newurl)
            if u.scheme!='https' or u.netloc not in ('release-assets.githubusercontent.com','objects.githubusercontent.com','github-releases.githubusercontent.com'):
                raise ValueError('Unexpected origin')
            return super().redirect_request(req,fp,code,msg,headers,newurl)
    opener=build_opener(Redirect)
    def get(url):
        for attempt in range(4):
            try:
                request=Request(url,headers={'User-Agent':'Puer-Release-Validation/'+version,'Accept-Encoding':'identity','Cache-Control':'no-cache'})
                with opener.open(request,timeout=35) as response:
                    body=response.read(2_000_001)
                    if response.status!=200 or len(body)>2_000_000:
                        raise ValueError('Unexpected response length')
                    return body.decode('utf8')
            except Exception:
                if attempt==3:raise SystemExit('FAIL public request '+urlsplit(url).path) from None
                sleep(2**attempt)
    api='https://api.github.com/repos/'+repo
    about=json.loads(get(api))
    require(about['default_branch']=='main' and about['homepage']=='https://puer.shengbomax.top/' and not about['archived'] and not about['disabled'],'repository settings')
    require(all(s in about['description'] for s in ['普尔查','macOS','Intel','Windows','Linux','ARM64','x86']), 'repository description')
    release=json.loads(get(api+'/releases/latest'))
    require(not release['draft'] and not release['prerelease'] and release['tag_name']==version and version in release['name'], 'latest public release')
    assets={a['name']:a for a in release['assets']}
    regular={p['name']:p for p in files.values()}
    compat_win='Wudengcha-'+version+'-Windows-x64.exe'
    compat_mac='Wudengcha-'+version+'-macOS-arm64.dmg'
    require(len(assets)==len(release['assets']) and set(assets)==set(regular)|{compat_win,compat_mac,manifest_name,'SHA256SUMS.txt'},'release attachments')
    for name,item in assets.items():
        require(item['state']=='uploaded' and item['browser_download_url']==downloads+name and re.fullmatch('sha256:[0-9a-f]{64}',item['digest']),name)
        if name in regular:
            require(item['digest']=='sha256:'+regular[name]['sha256'] and item['size']==regular[name]['size'],name+' metadata')
    require(assets[compat_win]['digest']==assets[files['windows']['name']]['digest'],'Windows compatibility installer')
    manifest=''.join(item['sha256']+'  '+item['name']+'\n' for item in files.values())
    require(get(downloads+manifest_name)==manifest, 'release checksum file')
    full=get(downloads+'SHA256SUMS.txt').splitlines()
    require(len(full)==len(regular)+2 and set(full)=={assets[n]['digest'][7:]+'  '+n for n in list(regular)+[compat_win,compat_mac]}, 'compatibility checksum file')
    print('PASS public repository, current release, all assets and compatibility files')
    if not website:return
    home='https://shengbomax.top/puer/'
    landing=get('https://puer.shengbomax.top/')
    require(version in landing and all(home+s in landing for s in ('mac/','windows/','linux/')), 'product site')
    class Page(HTMLParser):
        def __init__(self):
            super().__init__()
            self.links=[]
            self.scripts=[]
        def handle_starttag(self,tag,attrs):
            data=dict(attrs)
            if tag=='a':self.links.append(data)
            if tag=='script' and data.get('src'):self.scripts.append(data['src'])
    require(get(home+'files/SHA256SUMS.txt')==manifest,'website checksum file')
    for target in ('','mac','windows','linux'):
        raw=get(home+(target+'/' if target else ''))
        require('普尔查' in raw and version in raw and not re.search('不支持 Intel|雾灯查|归一查',raw), 'website version '+target)
        page=Page()
        page.feed(raw)
        expected={k for k in files if k.startswith(target)}
        for kind in ('data-package','data-backup'):
            controls=[a[kind] for a in page.links if kind in a]
            require(len(controls)==len(expected) and set(controls)==expected,'website '+kind+' '+target)
        for a in page.links:
            k=a.get('data-package')
            if not k:continue
            v=files[k]
            route=k if k in ('mac','windows') else 'desktop'
            url='/puer/files/'+route+'?v='+v['sha256'][:12]
            require(a.get('download')==v['name'] and a['href']==url,k+' URL')
            if target:require(v['sha256'] in raw.lower(),k+' displayed checksum')
        if target:require('/Puer-'+version+'-'+('Mac' if target=='mac' else target.title())+'-Guide.pdf?' in raw,target+' PDF')
        else:
            for path in ('transfer.js','platform.js'):
                scripts=[v for v in page.scripts if v.startswith('/puer/'+path+'?v=')]
                require(len(scripts)==1,'missing script '+path)
                content=get('https://shengbomax.top'+scripts[0])
                require(scripts[0].endswith(hashlib.sha256(content.encode()).hexdigest()[:12]),'cached script '+path)
    for key,item in files.items():
        page_info=json.loads(get(home+'files/'+key+'.json?v='+item['sha256'][:12]))
        require(all(page_info[k]==item[k] for k in ('name','sha256','size')),key+' website JSON')
        require(sum(p['size'] for p in page_info['parts'])==item['size'],key+' website length')
    print('PASS both sites, installation guides, ten checked controls, backups, displayed digests and scripts')

parser=argparse.ArgumentParser(description=__doc__)
parser.add_argument('--published',action='store_true',help='check the public repository and release')
parser.add_argument('--website',action='store_true',help='also check both official sites and all three guides')
args=parser.parse_args()
if args.published or args.website:online(args.website)
