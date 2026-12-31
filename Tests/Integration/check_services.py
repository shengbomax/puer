"""Exercise the native connectors with synthetic inputs on macOS loopback only."""
from pathlib import Path
import os
import hashlib
import plistlib
import json
import subprocess
import sys
import tempfile
import threading
from http.server import BaseHTTPRequestHandler,ThreadingHTTPServer
from urllib.parse import parse_qs,urlsplit
routes=[]
class Fixture(BaseHTTPRequestHandler):
    def log_message(self,*args): pass
    def respond(self,obj,status=200):
        d=json.dumps(obj).encode()
        self.send_response(status);self.send_header('Content-Type','application/json')
        self.send_header('Content-Length',str(len(d)));self.end_headers();self.wfile.write(d)
    def do_GET(self):
        u=urlsplit(self.path)
        params=parse_qs(u.query)
        routes.append(u.path)
        if u.path=='/api/search' and params=={'q':['Example A+B 测试'],'n':['5']}:
            self.respond([{'entry':'example-private-note','additional':{'heading':'fake'}}])
        elif u.path=='/api/v1/vaults/fictional/contacts' and params=={'query':['Example A+B 测试']} and self.headers.get('Authorization')=='Bearer synthetic':
            self.respond({'data':[{'attributes':{'name':'example-private-contact','phone':'hidden'}}]})
        else: self.respond({},400)
    def do_POST(self):
        data=json.loads(self.rfile.read(int(self.headers['Content-Length'])))
        routes.append(self.path)
        if self.path=='/analyze' and data=={'language':'en','text':'Synthetic Example\x1fExample excerpt','score_threshold':0.4}:
            self.respond([{'entity_type':'OTHER','start':0,'end':9}])
        else:self.respond({},503)

def main():
    root = Path(__file__).resolve().parents[2]
    os.chdir(root)
    build = root / ".build"
    build.mkdir(exist_ok=True)
    with tempfile.TemporaryDirectory(dir=build) as tmp:
        work = Path(tmp)
        # Reuse the same app sources, with just the GUI entry point replaced by the probe.
        desk = work / "TestDesk.swift"
        desk.write_text(Path("Sources/Desk.swift").read_text().replace("\n@main\n", "\n"))
        sources = [str(p) for p in sorted(Path("Sources").glob("*.swift")) if p.name != "Desk.swift"]
        sources.extend(str(p) for p in sorted(Path("Tests").glob("*.swift")))
        sources.extend([str(desk), "Tests/Integration/Services.swift", "Tests/Integration/Welcome.swift", "Tests/Integration/Upgrade.swift", "Tests/Integration/Research.swift", "Tests/Integration/Bench.swift", "Tests/Integration/Live.swift"])
        app = work / "QA.app"
        binary = app / "Contents/MacOS/QA"
        binary.parent.mkdir(parents=True)
        info = plistlib.loads(Path("Info.plist").read_bytes())
        info.update(CFBundleIdentifier="app.wudengcha.mac.qa", CFBundleExecutable="QA",
                    CFBundleName="QA", CFBundleDisplayName="QA")
        (app / "Contents/Info.plist").write_bytes(plistlib.dumps(info))
        subprocess.run(["ditto","Resources",str(app / "Contents/Resources")],check=True)
        subprocess.run(["ditto","Tools/Artwork/Detective.png",str(app / "Contents/Resources/Detective.png")],check=True)
        subprocess.run(["swiftc","-swift-version","5","-module-cache-path",str(build / ("modules-"+hashlib.sha256(os.fsencode(root)).hexdigest()[:12])),
                        "-target",os.uname().machine+"-apple-macos14.0","-parse-as-library",*sources,"-o",str(binary)],check=True)
        subprocess.run(["codesign","--force","--sign","-",str(app)],check=True)
        if len(sys.argv)==2 and sys.argv[1] in ('--search-matrix','--retest-public','--scholar-public'):
            subprocess.run([str(binary),sys.argv[1]],check=True,timeout=1500)
            return
        if len(sys.argv)==3 and sys.argv[1] in ('--google-once','--public-pages'):
            subprocess.run([str(binary),*sys.argv[1:]],check=True,timeout=170)
            return
        if len(sys.argv)>=3 and sys.argv[1]=='--research':
            subprocess.run([str(binary),*sys.argv[1:]],check=True,timeout=100)
            return
        if len(sys.argv)==4 and sys.argv[1] in ('--package','--published'):
            subprocess.run([str(binary),*sys.argv[1:]],check=True,timeout=900 if sys.argv[1]=="--published" else 300)
            return
        subprocess.run([str(binary),"--welcome"],check=True,timeout=16)
        with ThreadingHTTPServer(("127.0.0.1",0),Fixture) as server:
            thread = threading.Thread(target=server.serve_forever, daemon=True)
            thread.start()
            try:
                env = dict(os.environ, PUER_TEST_PORT=str(server.server_port))
                status = subprocess.call([str(binary)],env=env,timeout=80)
            finally:
                server.shutdown()
                thread.join()
        print("Simulated calls",len(routes))
        if status or len(routes)!=6:
            sys.exit(2)


if __name__=="__main__":
    main()
