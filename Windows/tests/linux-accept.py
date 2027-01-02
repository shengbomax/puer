"""Run in a disposable desktop session with a new session keyring."""
import os,platform,subprocess as sp,tempfile,json,sys
from pathlib import Path
arch={'x86_64':'x64','aarch64':'arm64'}[platform.machine()]
root=Path(__file__).resolve().parents[1]
# Each child inherits its own private temp directory, independent of TMPDIR.
def require(value,reason):
 if not value:raise RuntimeError(reason)
require(os.getuid()!=0 and arch==os.environ['PUER_ARCH'],'Linux verification failed')
require((Path('/opt/puer-client/chrome-sandbox').stat().st_mode&0o4777)==0o4755,'Linux verification failed')
require(Path('/opt/puer-client/chrome-sandbox').stat().st_uid==0,'Linux verification failed')
require((root/'dist').resolve()==root/'dist','Invalid archive path')
for ext in ('rpm','tar.xz'):
 archive=root/f'dist/Puer-0.6.8-Linux-{arch}.{ext}'
 require(archive.is_file() and archive.resolve()==archive,'Unexpected archive input')
def desktop_check(file):
 lines=file.read_text().splitlines()
 for entry in ('Name=普尔查','Name[zh_CN]=普尔查','Name[en]=Puer','StartupWMClass=top.shengbomax.puer.client','Exec=/opt/puer-client/puer','Icon=top.shengbomax.puer.client'):
  require(lines.count(entry)==1,entry)
 sp.run(['/usr/bin/desktop-file-validate',str(file)],check=True,timeout=20)
 print('PASS Linux menu, icon, executable and display names',flush=True)
desktop_check(Path('/usr/share/applications/top.shengbomax.puer.client.desktop'))
checks=set('public-markup first-run skip keyword-only multi-term preview-intent save-to-list simulated-deepseek report update-intent renderer-isolation packaged-resources five-default-sources masked-preview studio-isolation project-save selection-capture report-anchors project-reopen provider-icons antigravity-login-guide gemini-api-option antigravity-recheck simulated-antigravity simulated-antigravity-report two-query-modes phone-consent ip-chain private-report private-revoke privacy-local privacy-mixed-row privacy-dedup privacy-file privacy-revoke privacy-project-isolation scholar-offline privacy-comparison owner-report progressive-results retry-source connection-timeline no-legacy-ip-request process-counters'.split())
accounts=set('cloud-start isolated-account no-local-code register bilingual-account guest-capabilities guest-ipc bilingual-home no-guest-project keyring-roundtrip'.split())
def verify(exe,form,flag,marker,expected):
 with tempfile.TemporaryDirectory(prefix='puer-verify-',dir='/tmp') as slot:
  temp=Path(slot)
  runcheck(exe,form,flag,marker,expected,temp)
def runcheck(exe,form,flag,marker,expected,temp):
 runtime={k:v for k,v in os.environ.items() if not k.upper().startswith(('GH_','GITHUB_','ACTIONS_','RUNNER_')) and k.upper() not in ('LD_PRELOAD','NODE_OPTIONS','NODE_PATH','ELECTRON_RUN_AS_NODE','PUER_PUBLIC_JSON')}
 with sp.Popen([str(exe),flag,'--password-store=gnome-libsecret'],cwd=temp,stdin=sp.DEVNULL,env={**runtime,'TMPDIR':str(temp)}) as p:
  try:code=p.wait(timeout=115)
  except sp.TimeoutExpired:
   p.kill()
   raise
  require(code==0,(form,flag,code))
  record,=temp.glob(f'PuerAccountQA-*/{marker}-{p.pid}.json')
  require(record.resolve()==record and record.is_file() and record.stat().st_size<65536,'Invalid UI proof')
  proof=json.loads(record.read_text())
  require(proof['arch']==arch and proof['platform']=='linux' and proof['format']==form and proof['version']=='0.6.8','Linux verification failed')
  require(expected.issubset(proof['checks']),expected.difference(proof['checks']))
  print('PASS Linux',arch,form,flag,len(proof['checks']),flush=True)
def check(exe,form):
 binary=Path(exe)
 require(form in ('deb','rpm','tar.xz'),'Unexpected package format')
 if form=='deb':require(binary==Path('/opt/puer-client/puer'),'Unexpected DEB executable')
 elif form=='rpm':require(binary==folder/'opt/puer-client/puer','Unexpected RPM executable')
 else:require(binary==folder/'puer-client/puer','Unexpected archive executable')
 require(form in {'deb','rpm','tar.xz'} and binary.name=='puer' and binary.is_file()
         and binary.is_absolute() and binary.resolve()==binary and os.access(binary,os.X_OK),'Invalid application path')
 verify(exe,form,'--verify-ui','Puer-verification',checks)
 verify(exe,form,'--verify-cloud-ui','Puer-account',accounts)
check('/opt/puer-client/puer','deb')
require(sp.run(['/usr/bin/unshare','-Ur','/usr/bin/true'],timeout=20).returncode==0,'This runner lacks unprivileged namespaces')
with tempfile.TemporaryDirectory(prefix='puer-archives-',dir='/tmp') as scratch:
 folder=Path(scratch)
 sp.run(['/bin/tar','-xJf',root/f'dist/Puer-0.6.8-Linux-{arch}.tar.xz','-C',folder],check=True,timeout=150)
 check(folder/'puer-client/puer','tar.xz')
with tempfile.TemporaryDirectory(prefix='puer-rpm-',dir='/tmp') as scratch:
 folder=Path(scratch)
 with sp.Popen(['/usr/bin/rpm2cpio',root/f'dist/Puer-0.6.8-Linux-{arch}.rpm'],stdout=sp.PIPE) as proc:
  sp.run(['/usr/bin/cpio','-idm','--quiet','--no-absolute-filenames'],cwd=folder,stdin=proc.stdout,check=True,timeout=150)
  require(proc.wait(timeout=60)==0,'Linux verification failed')
 desktop_check(folder/'usr/share/applications/top.shengbomax.puer.client.desktop')
 check(folder/'opt/puer-client/puer','rpm')
