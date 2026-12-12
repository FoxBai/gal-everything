"""Run the native client against a keyless loopback Chat Completions fixture.

A real self-hosted server can be selected with GAL_STUDY_API and GAL_STUDY_MODEL.
The fixture is a transport test. Its elapsed time is not model throughput.
"""
import json, os, subprocess, sys, threading
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from urllib.parse import urlsplit


class Completions(BaseHTTPRequestHandler):
    def log_message(self, *args):
        pass

    def do_POST(self):
        if self.path != '/v1/chat/completions' or 'Authorization' in self.headers:
            self.send_error(400)
            return
        data=json.loads(self.rfile.read(int(self.headers['Content-Length'])))
        assert data['model']=='study-local'
        system,user=data['messages']
        assert system['role']=='system' and user['role']=='user'
        lines=json.loads(user['content'][user['content'].rindex('\n['):])
        patches=[dict(cmd_index=line['cmd_index'],text=f'第{i+1}句本机接口回写测试。')
                 for i,line in enumerate(lines[:2])]
        response={'choices':[{'message':{'role':'assistant','content':json.dumps(patches,ensure_ascii=False)}}]}
        payload=json.dumps(response,ensure_ascii=False).encode()
        self.send_response(200)
        self.send_header('Content-Type','application/json; charset=utf-8')
        self.send_header('Content-Length',str(len(payload)))
        self.end_headers()
        self.wfile.write(payload)


def run(base,model,mode):
    env=dict(os.environ,GAL_STUDY_API=base,GAL_STUDY_MODEL=model,GAL_STUDY_MODE=mode)
    return subprocess.run(sys.argv[1:],env=env).returncode


if __name__=='__main__':
    base=os.environ.get('GAL_STUDY_API')
    if base:
        if urlsplit(base).hostname not in ('127.0.0.1','localhost','::1'):
            raise SystemExit('Only local servers are accepted for material trials')
        sys.exit(run(base,os.environ['GAL_STUDY_MODEL'],'local-server'))
    with ThreadingHTTPServer(('127.0.0.1',0),Completions) as server:
        threading.Thread(target=server.serve_forever,daemon=True).start()
        try:
            status=run(f'http://127.0.0.1:{server.server_port}/v1/','study-local','fixture')
        finally:
            server.shutdown()
        sys.exit(status)
