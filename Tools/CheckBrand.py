"""Inspect names in the client tree or packaged Mac without accessing user data."""
from pathlib import Path
import html, json, plistlib, re, sys, unicodedata
PRODUCT = '普尔查'
FORMER = re.compile(pattern=r'[雾霧][灯燈][查査]?|[归歸]一查|普[洱而]查|wu[ _-]?deng[ _-]?cha|gui[ _-]?yi[ _-]?cha|(?<![a-z0-9])w[d]c[-_.]|早期工程[仅只]供查阅|公开仓库中[仅]?保留的早期|源码[不未]随安装包',flags=re.IGNORECASE)
TEXT = {'.cjs','.js','.ts','.mjs','.yml','.yaml','.html','.css','.swift','.ps1','.py','.txt','.md','.sh','.pairs','.json','.plist','.pbxproj','.nsh','.strings','.xml','.desktop'}
PUBLIC = {'Sources','Tests','Accounts','Service','Localization','Linux','Windows','Tools','Docs','Resources','普尔查.xcodeproj','.github'}
SKIP={'node_modules','.build','.git','xcuserdata','dist','__pycache__','assets','local-ui'}
def normalize(body):
    v=unicodedata.normalize('NFKC',html.unescape(body))
    return re.sub(r'\\u([0-9a-fA-F]{4})',lambda m:chr(int(m[1],16)),v).replace(chr(0x200B),'').replace(chr(0xFEFF),'')
def files(root):
    for f in root.iterdir():
        if f.is_symlink():continue
        if f.is_file() and f.suffix in TEXT:yield f
        if not f.is_dir() or f.name not in PUBLIC:continue
        for p in f.rglob('*'):
            if SKIP.intersection(p.relative_to(root).parts) or p.is_symlink() or not p.is_file():continue
            if any(x.endswith('.xcworkspace')for x in p.parts):continue
            if p.relative_to(root).as_posix().startswith(('Windows/service/','Windows/account/')):continue
            if p.name=='public.json' or p.suffix not in TEXT:continue
            yield p
def audit(root):
    errors=[]
    def check(test,name):
        if not test:errors.append(name)
    info=plistlib.loads((root/'Info.plist').read_bytes())
    for k in ('CFBundleExecutable','CFBundleDisplayName','CFBundleName'):
        check(info[k]==PRODUCT,'Info.plist '+k)
    check(info['CFBundleIdentifier']=='top.shengbomax.puer.mac','Mac application identity')
    objects=plistlib.loads((root/'普尔查.xcodeproj/project.pbxproj').read_bytes())['objects']
    build=[x['buildSettings'] for x in objects.values() if 'PRODUCT_BUNDLE_IDENTIFIER' in x.get('buildSettings',{})]
    check(len(build)==2,'Xcode build configurations')
    for b in build:
        check(b.get('PRODUCT_NAME')==PRODUCT and b.get('EXECUTABLE_NAME') in (PRODUCT,'$(PRODUCT_NAME)'),'Xcode executable')
        check(b.get('PRODUCT_BUNDLE_IDENTIFIER')==info['CFBundleIdentifier'],'Xcode compatibility')
    js=json.loads((root/'Windows/package.json').read_text())
    check(js['productName']==PRODUCT and js['name']=='puer-client','Windows and Linux application names')
    check(js['build']['appId']=='top.shengbomax.puer.client','Windows application identity')
    check(js['build']['linux']['executableName']=='puer','Linux command')
    for lock in ('package-lock.json','compat/package-lock.json'):
        data=json.loads((root/'Windows'/lock).read_text())
        for item in (data,data['packages']['']):
            check(item['name']==js['name']=='puer-client' and item['version']==js['version'],lock)
    desktop=(root/'Windows/build-linux.py').read_text()
    check('Name=普尔查' in desktop and 'Name[zh_CN]=普尔查' in desktop and 'StartupWMClass=top.shengbomax.puer.client' in desktop,'Linux desktop integration')
    check('Package: puer-client' in desktop and 'Name: puer-client' in desktop and 'top.shengbomax.puer.client.desktop' in desktop,'Linux package identity')
    check('puer.research' in (root/'Resources/ResearchCore.js').read_text(),'Project identity')
    check('puer.cloud.connection.v1' in (root/'Sources/AIConnector.swift').read_text(),'AI settings identity')
    check('top.shengbomax.puer.mac.session' in (root/'Sources/CloudSession.swift').read_text(),'Session identity')
    check('client-profile.cjs' in js['build']['files'] and 'legacy.cjs' not in js['build']['files'],'Profile isolation')
    check((root/'Tests/PuerChecks.swift').is_file(),'client verification source')
    check(js['version']==info['CFBundleShortVersionString'],'Mac and Windows version')
    prompt='PUER_OK'
    for f in ('Sources/Providers.swift','Sources/ReportSheet.swift','Windows/analysis.cjs','Localization/Client.pairs'):
        body=(root/f).read_text()
        check(body.count(prompt)>=(1 if f=='Sources/ReportSheet.swift'else 2),f+' test reply')
    for p in files(root):
        rel=p.relative_to(root).as_posix()
        check(not FORMER.search(normalize(rel)),rel+' filename')
        body=normalize(p.read_text())
        if (rel.startswith(('Accounts/','Localization/','.github/workflows/')) or rel=='README.md' or
                (rel.startswith(('Docs/','Linux/')) and rel.endswith('.md') and rel not in ('Docs/Validation.md','Docs/Credits.md')) or
                (rel.startswith('Windows/') and '/tests/' not in rel and p.suffix in {'.js','.cjs','.css','.html'}) or
                (rel.startswith('Resources/') and p.suffix in {'.js','.css','.html'})):
            for previous in re.findall(r'(?<![.0-9])0[.]([0-9]+)[.]([0-9]+)(?![.0-9])',body):
                prior='0.'+'.'.join(previous)
                check(prior==js['version'],rel+' stale version '+prior)
        for i,line in enumerate(body.splitlines(),1):
            for found in re.findall(r'(?:普尔查|Puer(?:-(?:Mac|Windows|Linux|Desktop))?)[ /-]+(?:v)?(\d+\.\d+(?:\.\d+)?)(?=$|[^.0-9]|\.(?![0-9]))',line):
                if rel.startswith(('Tests/','Windows/tests/','Tools/')) or rel=='Sources/OnlineUpdate.swift':continue
                check(found==js['version'],rel+' old branded version at '+str(i))
            check(not FORMER.search(line),rel+' line '+str(i))
    return errors
if __name__=='__main__':
    root=Path(__file__).resolve().parents[1]
    if len(sys.argv)>2 or (len(sys.argv)==2 and sys.argv[1] not in (str(root), str(root)+'/') and not (sys.argv[1]=='.' and Path.cwd()==root)):
        raise SystemExit('Check only the source tree containing this script')
    errors=audit(root)
    if errors:
        for error in errors:print('CHECK',error)
        print('FAIL',len(errors),'name checks')
        sys.exit(1)
    print('PASS public product names, executables, prompts and independent identities')
